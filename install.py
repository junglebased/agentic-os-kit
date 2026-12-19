#!/usr/bin/env python3
"""Agentic OS Kit installer (the mechanical half).

Claude asks the questions (INSTALL.md) and writes the answers to a profile JSON.
This script turns that profile into folders, rules, guards and tools. It never
deletes: existing files are backed up as <file>.bak-<timestamp> before a change,
and a re-run only refreshes the kit's own managed parts.

  python3 install.py --profile ~/.agentic-os/profile.json [--home DIR] [--dry-run]
  python3 install.py --example > profile.json      # profile skeleton
"""
import argparse, datetime, json, os, re, shutil, stat, sys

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


def backup(path, st):
    if os.path.exists(path):
        b = f"{path}.bak-{st['stamp']}"
        if not st["dry"]:
            shutil.copy2(path, b)
        log(f"yedek: {b}", st)


def write(path, text, st, overwrite=True):
    if os.path.exists(path):
        if not overwrite:
            log(f"var, dokunulmadı: {path}", st); return
        if open(path, encoding="utf-8").read() == text:
            return
        backup(path, st)
    if not st["dry"]:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        open(path, "w", encoding="utf-8").write(text)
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
    old = open(path, encoding="utf-8").read() if os.path.exists(path) else ""
    if BEGIN in old and END in old:
        new = re.sub(re.escape(BEGIN) + r".*?" + re.escape(END), block.strip(), old, flags=re.S)
    else:
        new = (old.rstrip() + "\n\n" if old.strip() else "") + block.strip() + "\n"
    write(path, new if new.endswith("\n") else new + "\n", st)


def merge_settings(path, hook_cmd, st):
    s = {}
    if os.path.exists(path):
        try:
            s = json.load(open(path, encoding="utf-8"))
        except json.JSONDecodeError:
            raise SystemExit(f"{path} geçerli JSON değil; elle düzelt, sonra tekrar koş (dokunulmadı)")
    perm = s.setdefault("permissions", {})
    for key, vals in (("deny", DENY), ("ask", ASK)):
        cur = perm.setdefault(key, [])
        for v in vals:
            if v not in cur:
                cur.append(v)
    vault = st["vault_rel"]
    for r in (f"Read({vault}/**)", f"Edit({vault}/**)", f"Write({vault}/**)"):
        if r not in perm["deny"]:
            perm["deny"].append(r)
    pre = s.setdefault("hooks", {}).setdefault("PreToolUse", [])
    if not any(hook_cmd in json.dumps(h) for h in pre):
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
            if os.path.exists(dp) and open(dp, "rb").read() == data:
                continue
            if os.path.exists(dp):
                backup(dp, st)
            if not st["dry"]:
                os.makedirs(os.path.dirname(dp), exist_ok=True)
                open(dp, "wb").write(data)
                if mode or os.access(sp, os.X_OK):
                    os.chmod(dp, os.stat(dp).st_mode | stat.S_IXUSR | stat.S_IXGRP)
            log(f"kopya: {dp}", st)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--profile")
    ap.add_argument("--home", default=os.path.expanduser("~"))
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--example", action="store_true")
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
    rc = os.path.join(home, ".zshrc")
    line = f'export PATH="{os.path.join(aos, "bin")}:$PATH"  {ZSH_MARK}\nexport AOS_ROOT="{root}"  {ZSH_MARK}\n'
    old = open(rc, encoding="utf-8").read() if os.path.exists(rc) else ""
    if ZSH_MARK not in old:
        write(rc, old + ("\n" if old and not old.endswith("\n") else "") + line, st)

    if not st["dry"]:
        os.makedirs(aos, exist_ok=True)
        with open(os.path.join(aos, "install-log.txt"), "a", encoding="utf-8") as f:
            f.write(f"\n## {st['stamp']} v{KIT_VERSION}\n" + "\n".join(st["log"]) + "\n")
    print(f"\nKURULUM {'(deneme, hiçbir şey yazılmadı) ' if st['dry'] else ''}TAMAM: {len(st['log'])} işlem. Doğrula: {os.path.join(aos, 'bin', 'aos-verify')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
