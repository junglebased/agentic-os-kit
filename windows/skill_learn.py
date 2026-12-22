"""Skill hafizasi. Hook her skill kullanimini yazar, o skill'in derslerini Claude'a hatirlatir.
python skill_learn.py hook                  (Claude Code cagirir, elle calistirilmaz)
python skill_learn.py lesson <skill> "ders"
python skill_learn.py report                (haftalik tur okur)"""
import json
import pathlib
import sys
import time

if hasattr(sys.stdout, "reconfigure"):  # Windows konsolu Turkce harfte cokmesin
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
HERE = pathlib.Path(__file__).resolve().parent
USE, LESSONS = HERE / "skill-use.jsonl", HERE / "lessons"


def file_for(skill):
    return LESSONS / ("".join(c if c.isalnum() or c in "-_" else "_" for c in skill) + ".md")


def hook():
    try:
        d = json.loads(sys.stdin.buffer.read().decode("utf-8"))
        skill = (d.get("tool_input") or {}).get("skill")
        if d.get("tool_name") != "Skill" or not skill:
            return
        with open(USE, "a", encoding="utf-8") as f:
            f.write(json.dumps({"ts": round(time.time()), "skill": skill}, ensure_ascii=False) + "\n")
        p = file_for(skill)
        if p.exists():
            tail = "\n".join(p.read_text(encoding="utf-8").splitlines()[-12:])
            print(json.dumps({"hookSpecificOutput": {"hookEventName": "PostToolUse",
                  "additionalContext": f"{skill} icin onceki dersler:\n{tail}"}}))
    except Exception as e:  # hook asla isi durdurmaz
        print(f"skill_learn: {e}", file=sys.stderr)


def report():
    if not USE.exists():
        print("OLCULMEDI: hic skill kullanimi yazilmamis. Hook bagli mi?")
        return 1
    rows = [json.loads(x) for x in USE.read_text(encoding="utf-8").splitlines() if x.strip()]
    now, week, total = time.time(), {}, {}
    for r in rows:
        total[r["skill"]] = total.get(r["skill"], 0) + 1
        if now - r["ts"] < 7 * 86400:
            week[r["skill"]] = week.get(r["skill"], 0) + 1
    print("Bu hafta:")
    for s, n in sorted(week.items(), key=lambda x: -x[1]):
        p = file_for(s)
        k = len(p.read_text(encoding="utf-8").splitlines()) if p.exists() else 0
        print(f"  {n:3} kez  {s}  ders: {k}" + ("  << cok kullaniliyor, dersi yok" if n >= 3 and not k else ""))
    print("Bu hafta kullanilmayan:", ", ".join(sorted(set(total) - set(week))) or "yok")
    return 0


arg = sys.argv[1:]
if arg == ["hook"]:
    hook()
elif arg == ["report"]:
    sys.exit(report())
elif len(arg) == 3 and arg[0] == "lesson":
    LESSONS.mkdir(exist_ok=True)
    with open(file_for(arg[1]), "a", encoding="utf-8") as f:
        f.write(f"- {time.strftime('%Y-%m-%d')}: {arg[2]}\n")
    print("yazildi:", file_for(arg[1]))
else:
    print(__doc__)
    sys.exit(2)
