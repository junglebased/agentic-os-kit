#!/usr/bin/env python3
"""Agentic OS Kit installer (the mechanical half).

Claude asks the questions (INSTALL.md) and writes the answers to a profile JSON.
This script turns that profile into folders, rules, guards and tools. It never
deletes: existing files are backed up as <file>.bak-<timestamp> before a change,
and a re-run only refreshes the kit's own managed parts. What it changed is recorded
in ~/.agentic-os/install-manifest.json, so aos-uninstall can put everything back.

  python3 install.py --profile ~/.agentic-os/profile.json [--home DIR] [--dry-run] [--shell auto|zsh|bash]
  python3 install.py --example > profile.json      # profile skeleton
"""
import argparse, datetime, hashlib, json, os, re, shutil, stat, sys

KIT_VERSION = "0.1.0"
HERE = os.path.dirname(os.path.abspath(__file__))
KIT = os.path.join(HERE, "kit")
BEGIN, END = "<!-- agentic-os-kit:begin", "<!-- agentic-os-kit:end -->"
ZSH_MARK = "# agentic-os-kit PATH"

EXAMPLE = {
    "name": "Ad Soyad", "name_short": "Ad", "lang": "tr",
    "root": "~/AgenticOS", "vault": "~/.vault",
    "style": "short",  # short | normal
    "adhd": False,
    "claude_plan": "Pro",
    "areas": [{"name": "Personal", "about": "kişisel işler", "projects": []}],
    "profile_notes": {"İş": "", "Hedef (3 ay)": "", "Araçlar": ""},
    "extra_hold": [],
    "selected": {"connectors": [], "tools": [], "plugins": [], "routines": []},
    "weekly_day": "Pazartesi",
    "stamp": False,
    "custom_rules": [],
    "custom_tools": [],
}

DENY = ["Bash(rm -rf /*)", "Bash(rm -rf ~*)", "Bash(rm -rf $HOME*)", "Bash(sudo *)",
        "Bash(git push --force*)", "Bash(git push -f *)", "Bash(git push * --force*)"]
ASK = ["Bash(rm *)", "Bash(git branch -D*)", "Bash(git push * main)", "Bash(gh repo delete*)",
       "Bash(vercel --prod*)"]


def log(msg, st):
    st["log"].append(msg)
    print(msg)


def read(path):
    """Text with its line endings untouched (newline=""), so the user's own lines stay byte for byte."""
    with open(path, encoding="utf-8", newline="") as f:
        return f.read()


def sha(data):
    return hashlib.sha256(data).hexdigest()


def stop(path, problem, todo):
    raise SystemExit(f"DURDU: hiçbir dosyana dokunmadım.\n  Dosya: {path}\n  Sorun: {problem}\n  Ne yapmalı: {todo}")


def preflight(claude, rc):
    """Everything that could stop the install is checked here, before the first write."""
    path = os.path.join(claude, "settings.json")
    fix = ("Claude'a şunu yaz: \"settings.json dosyamı önce yedekle, sonra düzelt\". "
           "Bitince kurucuyu tekrar koş.")
    if os.path.exists(path):
        try:
            s = json.loads(read(path))
        except json.JSONDecodeError as e:
            stop(path, f"ayar dosyası bozuk, okunamıyor (satır {e.lineno}, karakter {e.colno}; "
                       "çoğunlukla eksik ya da fazla bir virgül, tırnak veya parantez).", fix)
        except (UnicodeDecodeError, OSError) as e:
            stop(path, f"ayar dosyası okunamıyor ({e.__class__.__name__}).", fix)
        shape = "ayar dosyasının yapısı beklenen gibi değil: %s"
        if not isinstance(s, dict):
            stop(path, shape % "en dışta { } olmalı.", fix)
        for outer, inners in (("permissions", ("deny", "ask")), ("hooks", ("PreToolUse",))):
            if not isinstance(s.get(outer, {}), dict):
                stop(path, shape % f'"{outer}" bölümü {{ }} olmalı.', fix)
            for k in inners:
                if not isinstance(s.get(outer, {}).get(k, []), list):
                    stop(path, shape % f'"{outer}.{k}" bölümü [ ] olmalı.', fix)
        for e in s.get("hooks", {}).get("PreToolUse", []):
            if not isinstance(e, dict) or not isinstance(e.get("hooks", []), list) \
                    or not all(isinstance(h, dict) for h in e.get("hooks", [])):
                stop(path, shape % '"hooks.PreToolUse" içindeki her öğe { } olmalı.', fix)
    for path in (os.path.join(claude, "CLAUDE.md"), rc):
        if not os.path.exists(path):
            continue
        try:
            t = read(path)
        except (UnicodeDecodeError, OSError) as e:
            stop(path, f"dosya okunamıyor ({e.__class__.__name__}).", "Dosyayı UTF-8 olarak kaydet, sonra kurucuyu tekrar koş.")
        if t.count(BEGIN) != t.count(END) or t.count(BEGIN) > 1:
            stop(path, "kitin kural bloğu yarım kalmış ya da birden çok (begin/end satırları eşleşmiyor).",
                 "Fazla ya da eksik agentic-os-kit satırını düzelt, sonra kurucuyu tekrar koş.")


def save_manifest(st):
    path = os.path.join(st["aos"], "install-manifest.json")
    os.makedirs(st["aos"], exist_ok=True)
    with open(path + ".tmp", "w", encoding="utf-8") as f:
        json.dump(st["man"], f, ensure_ascii=False, indent=1)
    os.replace(path + ".tmp", path)


def track(path, before, after, st):
    """Remember a change outside the kit's own folder. before is None when the file did not exist.
    pristine: the untouched original is stored, so uninstall can restore it exactly."""
    if st["dry"] or not path.startswith((st["claude"] + os.sep, st["rc"])):
        return
    rel = os.path.relpath(path, st["home"])
    e = st["man"]["files"].get(rel)
    if e is None:
        old_kit = before is not None and (BEGIN.encode() in before or ZSH_MARK.encode() in before
                                          or b"/hooks/global-guard.sh" in before)
        e = {"existed": before is not None, "pristine": not old_kit}
        if before is not None and not old_kit:
            keep = os.path.join(st["aos"], "originals", rel)
            os.makedirs(os.path.dirname(keep), exist_ok=True)
            os.chmod(os.path.join(st["aos"], "originals"), 0o700)
            with open(keep, "wb") as f:
                f.write(before)
        st["man"]["files"][rel] = e
    elif before is None or sha(before) != e["after"]:
        e["pristine"] = False  # edited by the user since the last install
    e["after"] = sha(after)
    save_manifest(st)


def make_parent(path, st):
    d, new = os.path.dirname(path), []
    while not os.path.isdir(d):
        new.append(d)
        d = os.path.dirname(d)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if path.startswith(st["claude"] + os.sep):
        st["man"]["dirs"] += [r for r in (os.path.relpath(n, st["home"]) for n in new) if r not in st["man"]["dirs"]]


def backup(path, st):
    if os.path.exists(path):
        b, n = f"{path}.bak-{st['stamp']}", 1
        while os.path.exists(b):  # never overwrite an earlier backup
            n += 1
            b = f"{path}.bak-{st['stamp']}-{n}"
        if not st["dry"]:
            shutil.copy2(path, b)
        log(f"yedek: {b}", st)


def write(path, text, st, overwrite=True):
    if os.path.exists(path):
        if not overwrite:
            log(f"var, dokunulmadı: {path}", st); return
        if read(path) == text:
            return
        backup(path, st)
    if not st["dry"]:
        before = open(path, "rb").read() if os.path.exists(path) else None
        make_parent(path, st)
        track(path, before, text.encode("utf-8"), st)
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(text)
    log(f"yazıldı: {path}", st)


def mkdir(path, st):
    if not os.path.isdir(path):
        if not st["dry"]:
            os.makedirs(path, exist_ok=True)
        log(f"klasör: {path}", st)


def render(tpl, vals):
    t = open(os.path.join(KIT, "templates", tpl), encoding="utf-8").read()
    for k, v in vals.items():
        t = t.replace("{{" + k + "}}", v)
    left = re.findall(r"{{[A-Z_]+}}", t)
    if left:
        raise SystemExit(f"şablonda doldurulmamış alan: {tpl} {sorted(set(left))}")
    return t


def expand(p, home):
    return os.path.join(home, p[2:]) if p.startswith("~/") else p


def validate(p):
    miss = [k for k in ("name", "root", "areas") if not p.get(k)]
    if miss:
        raise SystemExit(f"profilde eksik alan: {miss}")
    names = [a["name"] for a in p["areas"]]
    if len(names) != len(set(names)):
        raise SystemExit("aynı adlı iki Area var")
    for n in names:
        if "/" in n or n.startswith("."):
            raise SystemExit(f"geçersiz Area adı: {n}")


def style_block(p):
    if p.get("style") == "short" or p.get("adhd"):
        s = ["- Cevap \"Şimdi yap:\" + TEK adımla başlar; en çok 3 adım, sohbette en çok 8 satır, ayrıntı dosyaya.",
             "- Tablo yığını, gerekçe dökümü, seçenek listesi yok. Gerekirse tek soru, önerin ilk.",
             "- Komut verirken TEK şey: bir betik ya da tek blok; eski komutları tekrar yazma."]
    else:
        s = ["- Önce sonuç, sonra kısa gerekçe. Seçenek gerekiyorsa en çok 3, önerin ilk."]
    if p.get("adhd"):
        s.append("- Uzun işte araya \"şu an neredeyiz\" tek satırı koy; bitişi her zaman açık söyle.")
    return "\n".join(s)


def areas_block(p, root):
    rows = ["| Area | Ne için | Klasör |", "|---|---|---|"]
    for a in p["areas"]:
        rows.append(f"| {a['name']} | {a.get('about','')} | `{root}/{a['name']}` |")
    return "\n".join(rows)


def profile_block(p):
    out = []
    for k, v in (p.get("profile_notes") or {}).items():
        out.append(f"- **{k}:** {v or 'ÖLÇÜLMEDİ (sorulmadı)'}")
    sel = p.get("selected", {})
    for k in ("connectors", "tools", "plugins", "routines"):
        out.append(f"- **Seçilen {k}:** {', '.join(sel.get(k, [])) or '—'}")
    return "\n".join(out)


def toolkit_md(p, root):
    cat = json.load(open(os.path.join(KIT, "catalog", "catalog.json"), encoding="utf-8"))
    sel = p.get("selected", {})
    chosen = set(sel.get("connectors", []) + sel.get("tools", []) + sel.get("plugins", []) + sel.get("routines", []))
    lines = [f"# Araç kutusu · {p['name']}", "",
             "Seçtiğin (✅) ve sonra kurabileceğin araçlar. İstediğin zaman Claude'a 'şunu da kur' de.", "",
             "| | Tür | Ad | Ne işe yarar | Maliyet | Nasıl kurulur |", "|---|---|---|---|---|---|"]
    for i in sorted(cat["items"], key=lambda x: (x["name"] not in chosen, x["kind"], x["name"])):
        mark = "✅" if i["name"] in chosen else "·"
        lines.append(f"| {mark} | {i['kind']} | {i['name']} | {i['why'].replace('|','/')} | {i['cost']} | {i['install'].replace('|','/')} |")
    for c in p.get("custom_tools", []):
        lines.append(f"| ✅ | özel | {c.get('name','')} | {c.get('why','').replace('|','/')} | {c.get('cost','?')} | {c.get('install','').replace('|','/')} |")
    return "\n".join(lines) + "\n"


def merge_claude_md(path, block, st):
    old = read(path) if os.path.exists(path) else ""
    if BEGIN in old:
        new = re.sub(re.escape(BEGIN) + r".*?" + re.escape(END), lambda _: block.strip(), old, flags=re.S)
    else:
        sep = "" if not old else "\n" if old.endswith("\n") else "\n\n"
        new = old + sep + block.strip() + "\n"
    write(path, new, st)


def merge_settings(path, hook_cmd, st):
    s = json.loads(read(path)) if os.path.exists(path) else {}  # shape checked in preflight
    added = st["man"]["settings"]
    added["hook"] = hook_cmd
    for key in ("permissions", "hooks"):
        if key not in s and key not in added["created"]:
            added["created"].append(key)
    vault = st["vault_rel"]
    perm = s.setdefault("permissions", {})
    for key, vals in (("deny", DENY + [f"{t}({vault}/**)" for t in ("Read", "Edit", "Write")]), ("ask", ASK)):
        if key not in perm and f"permissions.{key}" not in added["created"]:
            added["created"].append(f"permissions.{key}")
        cur = perm.setdefault(key, [])
        for v in vals:
            if v not in cur:
                cur.append(v)
                if v not in added[key]:
                    added[key].append(v)
    hooks = s.setdefault("hooks", {})
    if "PreToolUse" not in hooks and "hooks.PreToolUse" not in added["created"]:
        added["created"].append("hooks.PreToolUse")
    pre = hooks.setdefault("PreToolUse", [])
    if not any(h.get("command") == hook_cmd for e in pre for h in e.get("hooks", [])):
        pre.append({"matcher": "*", "hooks": [{"type": "command", "command": hook_cmd}]})
    text = json.dumps(s, ensure_ascii=False, indent=2) + "\n"
    write(path, text, st)


def copy_tree(src, dst, st, mode=None):
    for r, _, fs in os.walk(src):
        for f in fs:
            if f.endswith(".pyc"):
                continue
            sp = os.path.join(r, f)
            dp = os.path.join(dst, os.path.relpath(sp, src))
            data = open(sp, "rb").read()
            before = open(dp, "rb").read() if os.path.exists(dp) else None
            if before == data:
                if os.path.relpath(dp, st["home"]) not in st["man"]["files"]:
                    track(dp, None, data, st)  # same content as the kit's own file: ours
                continue
            if os.path.exists(dp):
                backup(dp, st)
            if not st["dry"]:
                make_parent(dp, st)
                track(dp, before, data, st)
                with open(dp, "wb") as f:
                    f.write(data)
                if mode or os.access(sp, os.X_OK):
                    os.chmod(dp, os.stat(dp).st_mode | stat.S_IXUSR | stat.S_IXGRP)
            log(f"kopya: {dp}", st)


def pick_shell(choice):
    """auto: the login shell; if that is neither zsh nor bash, the system's default one."""
    if choice != "auto":
        return choice
    name = os.path.basename(os.environ.get("SHELL", ""))
    return name if name in ("zsh", "bash") else "zsh" if sys.platform == "darwin" else "bash"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile")
    ap.add_argument("--home", default=os.path.expanduser("~"))
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--example", action="store_true")
    ap.add_argument("--shell", choices=("auto", "zsh", "bash"), default="auto",
                    help="PATH satırı hangi dosyaya: zsh -> ~/.zshrc, bash -> ~/.bashrc (auto: kullandığın kabuk)")
    a = ap.parse_args()
    if a.example:
        print(json.dumps(EXAMPLE, ensure_ascii=False, indent=1)); return 0
    if not a.profile:
        ap.error("--profile gerekli")
    p = json.load(open(os.path.expanduser(a.profile), encoding="utf-8"))
    validate(p)
    home = os.path.abspath(a.home)
    st = {"dry": a.dry_run, "log": [], "stamp": datetime.datetime.now().strftime("%Y%m%d-%H%M%S"),
          "vault_rel": p.get("vault", "~/.vault")}
    root = expand(p["root"], home)
    vault = expand(p.get("vault", "~/.vault"), home)
    aos = os.path.join(home, ".agentic-os")
    claude = os.path.join(home, ".claude")
    rc = os.path.join(home, "." + pick_shell(a.shell) + "rc")
    st.update(home=home, aos=aos, claude=claude, rc=rc)
    preflight(claude, rc)
    man = os.path.join(aos, "install-manifest.json")
    st["man"] = json.loads(read(man)) if os.path.exists(man) else {
        "version": 1, "files": {}, "dirs": [], "settings": {"deny": [], "ask": [], "created": [], "hook": ""}}
    today = datetime.date.today().isoformat()
    short = p.get("name_short") or p["name"].split()[0]

    # 1. kit files
    copy_tree(os.path.join(KIT, "bin"), os.path.join(aos, "bin"), st, mode=True)
    copy_tree(os.path.join(KIT, "hooks"), os.path.join(aos, "hooks"), st, mode=True)
    copy_tree(os.path.join(KIT, "templates"), os.path.join(aos, "kit", "templates"), st)
    copy_tree(os.path.join(KIT, "catalog"), os.path.join(aos, "kit", "catalog"), st)
    write(os.path.join(aos, "profile.json"), json.dumps(p, ensure_ascii=False, indent=1) + "\n", st)

    # 2. folders
    mkdir(os.path.join(root, "00 System"), st)
    for ar in p["areas"]:
        base = os.path.join(root, ar["name"])
        for sub in ("00 Inbox", "99 Archive"):
            mkdir(os.path.join(base, sub), st)
        write(os.path.join(base, "README.md"), render("area/README.md", {"AREA": ar["name"]}), st, overwrite=False)
    if not os.path.isdir(vault):
        mkdir(vault, st)
        if not st["dry"]:
            os.chmod(vault, 0o700)
    elif os.stat(vault).st_mode & 0o777 != 0o700:
        print(f"UYARI: kasa klasörü başkalarına da açık olabilir: {vault}. Yalnız sana açmak için: chmod 700 \"{vault}\"")

    # 3. system docs
    vals = {"NAME": p["name"], "NAME_SHORT": short, "DATE": today}
    write(os.path.join(root, "00 System", "Profile.md"), render("Profile.md.tmpl", {**vals, "PROFILE_BLOCK": profile_block(p)}), st)
    write(os.path.join(root, "00 System", "Paid Services.md"),
          render("Paid-Services.md.tmpl", {**vals, "CLAUDE_PLAN": p.get("claude_plan", "?")}), st, overwrite=False)
    write(os.path.join(root, "00 System", "Toolkit.md"), toolkit_md(p, root), st)

    # 4. rules (global CLAUDE.md, managed block only)
    extra = "\n".join(f"- {x}" for x in p.get("extra_hold", []))
    block = render("CLAUDE.md.tmpl", {**vals, "KIT_VERSION": KIT_VERSION, "ROOT": p["root"],
                                      "LANG": p.get("lang", "tr"), "VAULT": p.get("vault", "~/.vault"),
                                      "EXTRA_HOLD": extra, "STYLE_BLOCK": style_block(p),
                                      "AREAS_BLOCK": areas_block(p, p["root"]),
                                      "STAMP_BLOCK": ("# Cevap damgası\nHer cevabın sonuna tek satır: `🕒 <tarih saat> · <proje> · Durum: <bitti / devam ediyor / senden bekliyor: ...>`\n\n" if p.get("stamp") else ""),
                                      "CUSTOM_RULES": "\n".join(f"- {x}" for x in p.get("custom_rules", []))})
    merge_claude_md(os.path.join(claude, "CLAUDE.md"), block, st)

    # 5. guard + permissions
    hook_cmd = f"bash {os.path.join(aos, 'hooks', 'global-guard.sh')}"
    merge_settings(os.path.join(claude, "settings.json"), hook_cmd, st)

    # 6. skills
    copy_tree(os.path.join(KIT, "skills"), os.path.join(claude, "skills"), st)

    # 7. PATH for the shell Claude uses
    line = f'export PATH="{os.path.join(aos, "bin")}:$PATH"  {ZSH_MARK}\nexport AOS_ROOT="{root}"  {ZSH_MARK}\n'
    old = read(rc) if os.path.exists(rc) else ""
    if ZSH_MARK not in old:
        write(rc, old + ("\n" if old and not old.endswith("\n") else "") + line, st)

    if not st["dry"]:
        save_manifest(st)
        with open(os.path.join(aos, "install-log.txt"), "a", encoding="utf-8") as f:
            f.write(f"\n## {st['stamp']} v{KIT_VERSION}\n" + "\n".join(st["log"]) + "\n")
    print(f"\nKURULUM {'(deneme, hiçbir şey yazılmadı) ' if st['dry'] else ''}TAMAM: {len(st['log'])} işlem. Doğrula: {os.path.join(aos, 'bin', 'aos-verify')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
