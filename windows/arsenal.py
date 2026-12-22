"""Alet dolabi: hangi arac var, hangisi KANITLI calisiyor, hangisi bozuldu.
python arsenal.py status
python arsenal.py prove <id> --out <uretilen dosya> -- <komut ...>
python arsenal.py bench <id>
Durumlar: kanitli | bayat (kanit 45 gunden eski) | denenmedi | bozuk (son deneme basarisiz) | yok"""
import json
import pathlib
import shutil
import subprocess
import sys
import time

if hasattr(sys.stdout, "reconfigure"):  # Windows konsolu Turkce harfte cokmesin
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
HERE = pathlib.Path(__file__).resolve().parent
LIST, LOG = HERE / "arsenal.json", HERE / "proof.jsonl"
STALE_DAYS = 45


def runs():
    if not LOG.exists():
        return []
    return [json.loads(x) for x in LOG.read_text(encoding="utf-8").splitlines() if x.strip()]


def installed(t):
    c = t["check"]
    return pathlib.Path(c).exists() if ("/" in c or "\\" in c) else shutil.which(c) is not None


def state(t, log):
    if not installed(t):
        return "yok"
    mine = [r for r in log if r["id"] == t["id"]]
    if not mine:
        return "denenmedi"
    if not mine[-1]["ok"]:
        return "bozuk"
    return "bayat" if time.time() - mine[-1]["ts"] > STALE_DAYS * 86400 else "kanitli"


def status(tools):
    log, bad = runs(), 0
    for t in tools:
        s = state(t, log)
        lost = s == "yok" and any(r["id"] == t["id"] and r["ok"] for r in log)
        bad += s == "bozuk" or lost
        print(f"{s:10} {t['id']:14} {t['use']}" + ("  << ONCE CALISIYORDU" if lost else "")
              + ("" if t.get("commercial") == "evet" else f"  [ticari: {t.get('commercial', 'bilinmiyor')}]"))
    return 1 if bad else 0


def prove(tools, tid, out, cmd):
    if tid not in [t["id"] for t in tools]:
        sys.exit(f"'{tid}' arsenal.json icinde yok")
    if not cmd:
        sys.exit("komut verilmedi")
    t0 = time.time()
    try:
        code = subprocess.run([shutil.which(cmd[0]) or cmd[0]] + cmd[1:]).returncode  # Windows'ta .cmd de bulunur
    except OSError as e:
        print(e)
        code = 127
    f = pathlib.Path(out)
    fresh = f.is_file() and f.stat().st_size > 0 and f.stat().st_mtime >= t0 - 2
    ok = code == 0 and fresh
    rec = {"id": tid, "ts": round(t0), "date": time.strftime("%Y-%m-%d %H:%M"), "ok": ok, "code": code,
           "seconds": round(time.time() - t0, 1), "out": str(f), "bytes": f.stat().st_size if f.is_file() else 0}
    with open(LOG, "a", encoding="utf-8") as h:
        h.write(json.dumps(rec, ensure_ascii=False) + "\n")
    print("KANITLI" if ok else "BASARISIZ", rec)
    return 0 if ok else 1


def main():
    arg = sys.argv[1:]
    tools = json.loads(LIST.read_text(encoding="utf-8"))
    if arg[:1] == ["status"]:
        return status(tools)
    if arg[:1] == ["bench"] and len(arg) == 2:
        for r in runs():
            if r["id"] == arg[1]:
                print(r["date"], "ok " if r["ok"] else "HATA", r["seconds"], "sn", r["out"])
        return 0
    if arg[:1] == ["prove"] and len(arg) > 5 and arg[2] == "--out" and arg[4] == "--":
        return prove(tools, arg[1], arg[3], arg[5:])
    print(__doc__)
    return 2


sys.exit(main())
