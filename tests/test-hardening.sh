#!/bin/bash
# Sertleştirme testleri: seçilen kasa, boşluklu/Türkçe HOME, kayıtlı kancanın gerçekten koşması, ön denetim,
# yarıda kesilen yazma, kök değişimi ve tırnaklama. Yalnız geçici HOME'larda koşar.
set -u
K="$(cd "$(dirname "$0")/.." && pwd)"; fail=0
T=$(mktemp -d "${TMPDIR:-/tmp}/aos-hard.XXXXXX")
export HOME="$T/no-real-home" GUARD_LOG=/dev/null; mkdir -p "$HOME"
cd "$T" || exit 1   # yarım yol yazan bir hata depoya değil buraya düşsün
pass(){ echo "PASS $1"; }
bad(){ echo "FAIL $1"; fail=1; }

# prof <hedef> [anahtar=json ...]
prof(){ python3 - "$K/tests/fixture-profile.json" "$@" <<'EOF'
import json, sys
p = json.load(open(sys.argv[1], encoding="utf-8"))
for kv in sys.argv[3:]:
    k, v = kv.split("=", 1); p[k] = json.loads(v)
json.dump(p, open(sys.argv[2], "w", encoding="utf-8"), ensure_ascii=False)
EOF
}
new_home(){ local h="$T/$1"; shift; mkdir -p "$h/.claude"; prof "$h/my-profile.json" "$@"; echo "$h"; }
inst(){ local h=$1; shift; SHELL=/bin/zsh python3 "$K/install.py" --profile "$h/my-profile.json" --home "$h" "$@"; }
unin(){ local h=$1; shift; python3 "$K/kit/bin/aos-uninstall" --home "$h" "$@"; }
verify(){ AOS_HOME="$1" bash "$1/.agentic-os/bin/aos-verify"; }
snap(){ python3 - "$1" <<'EOF'
import hashlib, os, sys
h = sys.argv[1]
for r, ds, fs in sorted(os.walk(h)):
    for n in sorted(ds + fs):
        p = os.path.join(r, n); s = os.lstat(p)
        if os.path.islink(p): dig = "link " + os.readlink(p)
        elif os.path.isdir(p): dig = "dir"
        else:
            try: dig = hashlib.sha256(open(p, "rb").read()).hexdigest()
            except OSError: dig = "unreadable"
        print(os.path.relpath(p, h), oct(s.st_mode & 0o777), dig)
EOF
}
edit_json(){ python3 - "$1" "$2" <<'EOF'
import json, sys
s = json.load(open(sys.argv[1], encoding="utf-8")); exec(sys.argv[2])
json.dump(s, open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
EOF
}

echo "## kasa: kullanıcının seçtiği yer"
H=$(new_home ownvault 'vault="~/Gizli Kasa"'); inst "$H" > "$T/i.log" 2>&1
verify "$H" > "$T/v.log" 2>&1 && pass "seçilen kasa: doğrulama yeşil" || { bad "seçilen kasa: doğrulama kırmızı"; grep '❌' "$T/v.log"; }
printf '%s\n' "$H/baska" > "$H/.agentic-os/guard-vault.txt"
verify "$H" > "$T/v.log" 2>&1; rc=$?
[ $rc != 0 ] && grep -q '❌ bekçi.*kasa' "$T/v.log" && pass "bekçi seçilen kasayı bilmiyorsa doğrulama kırmızı" || bad "bekçi seçilen kasayı bilmiyor ama doğrulama yeşil"
H=$(new_home rules); inst "$H" >/dev/null 2>&1
python3 - "$H/.claude/settings.json" <<'EOF' && pass "settings.json: kasa yasakları ve sorma listesi tam" || bad "settings.json: kasa yasakları ya da sorma listesi eksik"
import json, sys
p = json.load(open(sys.argv[1]))["permissions"]
v = "~/.vault"
assert all(f"{t}({v}/**)" in p["deny"] for t in ("Read", "Edit", "Write"))
assert all(a in p["ask"] for a in ("Bash(rm *)", "Bash(git branch -D*)", "Bash(git push * main)", "Bash(gh repo delete*)", "Bash(vercel --prod*)"))
EOF
edit_json "$H/.claude/settings.json" 's["permissions"]["deny"]=[d for d in s["permissions"]["deny"] if not d.startswith("Read(")]'
verify "$H" >/dev/null 2>&1 && bad "kasa yasağı yokken doğrulama yeşil" || pass "kasa yasağı yokken doğrulama kırmızı"
H=$(new_home absvault "vault=\"$T/absvault/dis kasa\""); inst "$H" >/dev/null 2>&1
grep -qF "\"Read(/$T/absvault/dis kasa/**)\"" "$H/.claude/settings.json" && pass "tam yollu kasada izin kuralı // ile başlıyor" || bad "tam yollu kasada izin kuralı yanlış biçimde"
H=$(new_home openvault); mkdir -p "$H/.vault"; chmod 755 "$H/.vault"; inst "$H" > "$T/i.log" 2>&1
[ "$(python3 -c 'import os,sys;print("%o"%(os.stat(sys.argv[1]).st_mode&0o777))' "$H/.vault")" = 755 ] && grep -q "UYARI: kasa" "$T/i.log" && pass "önceden açık kasa: izne dokunmadı, uyardı" || bad "önceden açık kasa uyarısı yok"

echo "## boşluklu ve Türkçe HOME"
for name in "Ev Klasoru" "Işıl Çağrı" "O'Brien ev"; do
  H=$(new_home "$name"); inst "$H" > "$T/i.log" 2>&1 || tail -2 "$T/i.log"
  verify "$H" > "$T/v.log" 2>&1 && pass "HOME '$name': doğrulama yeşil" || { bad "HOME '$name': doğrulama kırmızı"; grep '❌' "$T/v.log" | head -4; }
  python3 - "$H" <<'EOF' && pass "HOME '$name': kayıtlı kanca kötüyü durduruyor, iyiyi geçiriyor" || bad "HOME '$name': kayıtlı kanca çalışmıyor"
import json, os, subprocess, sys
h = sys.argv[1]; s = json.load(open(h + "/.claude/settings.json", encoding="utf-8"))
cmds = [k["command"] for e in s["hooks"]["PreToolUse"] for k in e["hooks"]]
assert len(cmds) == 1, cmds
def ask(cmd):
    i = json.dumps({"tool_name": "Bash", "cwd": "/tmp", "tool_input": {"command": cmd}})
    return subprocess.run(["sh", "-c", cmds[0]], input=i, capture_output=True, text=True, env={**os.environ, "HOME": h}).stdout
assert '"deny"' in ask("cat ~/.vault/x") and ask("ls -la") == ""
EOF
  inst "$H" > "$T/i.log" 2>&1; [ "$(grep -c 'global-guard.sh' "$H/.claude/settings.json")" = 1 ] && pass "HOME '$name': kanca çoğalmadı" || bad "HOME '$name': kanca çoğaldı"
  zsh -f -c ". \"\$1/.zshrc\"; command -v aos-verify" x "$H" 2>/dev/null | grep -qF "$H/.agentic-os/bin/aos-verify" && pass "HOME '$name': komutlar bulunuyor" || bad "HOME '$name': komutlar bulunmuyor"
  unin "$H" >/dev/null 2>&1; [ ! -e "$H/.claude/settings.json" ] && pass "HOME '$name': kaldırma kancayı çıkardı" || bad "HOME '$name': kaldırma"
done
H=$(new_home hookbroken); inst "$H" >/dev/null 2>&1
edit_json "$H/.claude/settings.json" 's["hooks"]["PreToolUse"][0]["hooks"][0]["command"]="bash /yok/hooks/global-guard.sh"'
verify "$H" >/dev/null 2>&1 && bad "kanca yolu bozukken doğrulama yeşil" || pass "kanca yolu bozukken doğrulama kırmızı"
H=$(new_home hookmatcher); inst "$H" >/dev/null 2>&1
edit_json "$H/.claude/settings.json" 's["hooks"]["PreToolUse"][0]["matcher"]="Read"'
verify "$H" >/dev/null 2>&1 && bad "kanca tek araca bağlıyken doğrulama yeşil" || pass "kanca her araca bağlı değilse doğrulama kırmızı"
H=$(new_home "eski kanca"); inst "$H" >/dev/null 2>&1
edit_json "$H/.claude/settings.json" 's["hooks"]["PreToolUse"][0]["hooks"][0]["command"]="bash '"$H"'/.agentic-os/hooks/global-guard.sh"'
inst "$H" >/dev/null 2>&1; verify "$H" >/dev/null 2>&1 && [ "$(grep -c 'global-guard.sh' "$H/.claude/settings.json")" = 1 ] && pass "tırnaksız eski kanca yenisiyle değişti" || bad "tırnaksız eski kanca duruyor"

echo "## jq"
H=$(new_home nojq); AOS_JQ=/yok/jq inst "$H" > "$T/i.log" 2>&1
head -3 "$T/i.log" | grep -q "UYARI: jq" && pass "jq yoksa kurucu en başta söylüyor" || bad "jq yok ama kurucu başta söylemedi"
AOS_JQ=/yok/jq verify "$H" >/dev/null 2>&1 && bad "jq yokken doğrulama yeşil" || pass "jq yokken doğrulama kırmızı"
inst "$H" > "$T/i.log" 2>&1; grep -q "UYARI: jq" "$T/i.log" && bad "jq varken uyardı" || pass "jq varken uyarı yok"

echo "## ön denetim: hiçbir şey yazmadan durur"
stops(){ # ad ev aranan-metin
  snap "$2" > "$T/p0"
  for m in --dry-run ""; do
    inst "$2" $m > "$T/p.log" 2>&1; rc=$?; snap "$2" > "$T/p1"
    [ $rc != 0 ] && cmp -s "$T/p0" "$T/p1" && grep -q DURDU "$T/p.log" && grep -qF "$3" "$T/p.log" && ! grep -q Traceback "$T/p.log" \
      && pass "$1 ${m:-kurulum}" || { bad "$1 ${m:-kurulum} (çıkış=$rc, fark=$(diff "$T/p0" "$T/p1" | grep -c '^[<>]'))"; }
  done
}
H=$(new_home p-rootfile); echo x > "$H/AgenticOS"; stops "kök yerinde dosya var" "$H" "AgenticOS"
H=$(new_home p-areafile); mkdir "$H/AgenticOS"; echo x > "$H/AgenticOS/Studio"; stops "Area yerinde dosya var" "$H" "Studio"
H=$(new_home p-link); ln -s "$H/yok/settings.json" "$H/.claude/settings.json"; stops "ayar dosyası kırık bağ" "$H" "settings.json"
H=$(new_home p-rclink); ln -s "$H/yok/zshrc" "$H/.zshrc"; stops ".zshrc kırık bağ" "$H" ".zshrc"
H=$(new_home p-ro); echo 'export A=1' > "$H/.zshrc"; chmod 444 "$H/.zshrc"; stops ".zshrc yazmaya kapalı" "$H" ".zshrc"
H=$(new_home p-rodir); echo '{}' > "$H/.claude/settings.json"; chmod 555 "$H/.claude"; stops ".claude klasörü yazmaya kapalı" "$H" ".claude"; chmod 755 "$H/.claude"
H=$(new_home p-claudefile); mv "$H/.claude" "$H/eski"; echo x > "$H/.claude"; stops ".claude bir dosya" "$H" ".claude"
H=$(new_home p-vaultfile); echo x > "$H/.vault"; stops "kasa yerinde dosya var" "$H" "vault"
H=$(new_home p-aosfile); echo x > "$H/.agentic-os"; stops "kit klasörü yerinde dosya var" "$H" ".agentic-os"
H=$(new_home p-settingsdir); mkdir "$H/.claude/settings.json"; stops "ayar dosyası bir klasör" "$H" "settings.json"
H=$(new_home p-profile); printf '{"name": ' > "$H/my-profile.json"; stops "profil dosyası bozuk" "$H" "my-profile.json"
H=$(new_home p-newline 'root="~/Agentic\nOS"'); stops "kök adında satır sonu" "$H" "root"
H=$(new_home p-relative 'root="AgenticOS"'); stops "kök yarım yol" "$H" "root"
H=$(new_home p-homevault 'vault="~/"'); stops "kasa olarak ev klasörü" "$H" "vault"

echo "## yarıda kesilen yazma"
cat > "$T/crash.py" <<'EOF'
# os.replace'i (ya da eski kodda open'ı) seçilen dosyada patlatır: elektrik kesintisi / dolu disk taklidi
import builtins, os, runpy, sys
script, target, argv = sys.argv[1], os.path.realpath(sys.argv[2]), sys.argv[3:]
real_replace, real_open = os.replace, builtins.open
def replace(a, b, *x, **k):
    if os.path.realpath(b) == target: raise OSError(28, "No space left on device", str(b))
    return real_replace(a, b, *x, **k)
def opened(f, mode="r", *x, **k):
    h = real_open(f, mode, *x, **k)
    if "w" in mode and isinstance(f, str) and os.path.realpath(f) == target:
        h.close(); raise OSError(28, "No space left on device", str(f))
    return h
os.replace, builtins.open = replace, opened
sys.argv = [script] + argv
runpy.run_path(script, run_name="__main__")
EOF
H=$(new_home crash); printf '{"model":"opus"}' > "$H/.claude/settings.json"; chmod 600 "$H/.claude/settings.json"
SHELL=/bin/zsh python3 "$T/crash.py" "$K/install.py" "$H/.claude/settings.json" --profile "$H/my-profile.json" --home "$H" > "$T/c.log" 2>&1; rc=$?
[ $rc != 0 ] && [ "$(cat "$H/.claude/settings.json")" = '{"model":"opus"}' ] && pass "kurulum yarıda kesildi: settings.json eski hâliyle tam" || bad "kurulum yarıda kesildi: settings.json bozuldu (çıkış=$rc)"
grep -q "settings.json.bak-" <(grep -A9 HATA "$T/c.log") && ! grep -q Traceback "$T/c.log" && pass "hata mesajı yedeğin yolunu veriyor" || bad "hata mesajında yedek yolu yok"
ls -A "$H/.claude" | grep -q '^\.aos-tmp' && bad "geçici dosya kaldı" || pass "geçici dosya kalmadı"
inst "$H" >/dev/null 2>&1 && verify "$H" >/dev/null 2>&1 && pass "kesintiden sonra yeniden kurulum yeşil" || bad "kesintiden sonra yeniden kurulum"
cp "$H/.claude/settings.json" "$T/before.json"
python3 "$T/crash.py" "$K/kit/bin/aos-uninstall" "$H/.claude/settings.json" --home "$H" > "$T/c.log" 2>&1; rc=$?
[ $rc != 0 ] && cmp -s "$T/before.json" "$H/.claude/settings.json" && grep -A9 HATA "$T/c.log" | grep -q "settings.json.bak-" && pass "kaldırma yarıda kesildi: dosya tam, yedek yolu söylendi" || bad "kaldırma yarıda kesildi (çıkış=$rc)"
H=$(new_home links); mkdir "$H/dot"; printf '{"model":"opus"}' > "$H/dot/s.json"; chmod 600 "$H/dot/s.json"; ln -s ../dot/s.json "$H/.claude/settings.json"; printf 'export A=1\n' > "$H/dot/zshrc"; ln -s dot/zshrc "$H/.zshrc"
cp "$H/dot/s.json" "$T/s.json"; inst "$H" >/dev/null 2>&1
[ -L "$H/.claude/settings.json" ] && [ -L "$H/.zshrc" ] && grep -q global-guard "$H/dot/s.json" && [ "$(python3 -c 'import os,sys;print("%o"%(os.stat(sys.argv[1]).st_mode&0o777))' "$H/dot/s.json")" = 600 ] && pass "sembolik bağ ve dosya izni korundu" || bad "sembolik bağ ya da izin bozuldu"
unin "$H" >/dev/null 2>&1; [ -L "$H/.claude/settings.json" ] && cmp -s "$T/s.json" "$H/dot/s.json" && pass "kaldırma bağın hedefini eski hâline getirdi" || bad "kaldırma sembolik bağ"

echo "## kök değişimi ve tırnaklama"
H=$(new_home reroot); printf 'export A=1\n' > "$H/.zshrc"; inst "$H" >/dev/null 2>&1; printf 'export B=2\n' >> "$H/.zshrc"
prof "$H/my-profile.json" 'root="~/Yeni Kök"'; inst "$H" >/dev/null 2>&1
r=$(zsh -f -c '. "$1/.zshrc"; print -r -- "$AOS_ROOT|$A|$B"' x "$H")
[ "$r" = "$H/Yeni Kök|1|2" ] && [ "$(grep -c 'agentic-os-kit PATH' "$H/.zshrc")" = 2 ] && pass "kök değişince AOS_ROOT yenilendi, kullanıcı satırları duruyor" || bad "kök değişti ama AOS_ROOT=$r"
unin "$H" >/dev/null 2>&1; printf 'export A=1\nexport B=2\n' | cmp -s - "$H/.zshrc" && pass "kök değişiminden sonra kaldırma temiz" || bad "kök değişiminden sonra kaldırma"
H=$(new_home inject 'root="~/a$(touch PWNED)`touch PWNED2`\"; touch PWNED3; \"b"'); inst "$H" > "$T/i.log" 2>&1
for sh in "zsh -f" "bash --norc"; do
  r=$(cd "$H" && $sh -c '. ./.zshrc; printf "%s" "$AOS_ROOT"' 2>/dev/null)
  [ "$r" = "$H/a\$(touch PWNED)\`touch PWNED2\`\"; touch PWNED3; \"b" ] && ! ls "$H" | grep -q '^PWNED' && pass "kökteki kabuk işaretleri çalışmıyor (${sh%% *})" || bad "kökteki kabuk işaretleri çalıştı (${sh%% *})"
done

echo "## kurulum kaydı ve yedek"
H=$(new_home between); printf '# benim\n' > "$H/.claude/CLAUDE.md"; inst "$H" >/dev/null 2>&1
printf 'iki kurulum arasında yazdım\n' >> "$H/.claude/CLAUDE.md"; prof "$H/my-profile.json" 'custom_rules=["yeni kural"]'
inst "$H" >/dev/null 2>&1; unin "$H" >/dev/null 2>&1
printf '# benim\niki kurulum arasında yazdım\n' | cmp -s - "$H/.claude/CLAUDE.md" && pass "iki kurulum arasında eklenen satır kaldırmada korundu" || bad "iki kurulum arasında eklenen satır kayboldu"
H=$(new_home orig); printf '{"model":"opus"}' > "$H/.claude/settings.json"; inst "$H" >/dev/null 2>&1
[ "$(python3 -c 'import os,sys;print("%o"%(os.stat(sys.argv[1]).st_mode&0o777))' "$H/.agentic-os/originals")" = 700 ] && pass "asıl kopyalar klasörü yalnız kullanıcıya açık (700)" || bad "asıl kopyalar klasörü 700 değil"
python3 - "$K" "$T" <<'EOF' && pass "aynı saniyede iki yedek: ilki ezilmedi" || bad "aynı saniyede ikinci yedek ilkini ezdi"
import glob, os, sys
sys.path.insert(0, sys.argv[1]); sys.dont_write_bytecode = True
import install
p = os.path.join(sys.argv[2], "iki-yedek"); st = {"stamp": "X", "dry": False, "log": [], "baks": []}
for t in ("bir", "iki"):
    open(p, "w").write(t); install.backup(p, st)
assert sorted(open(b).read() for b in glob.glob(p + ".bak-*")) == ["bir", "iki"]
EOF
H=$(new_home logs); inst "$H" >/dev/null 2>&1; mkdir -p "$H/.claude/logs"; echo x > "$H/.claude/logs/guard-denials.log"
unin "$H" > "$T/u.log" 2>&1; [ -f "$H/.claude/logs/guard-denials.log" ] && grep -q "guard-denials.log" "$T/u.log" && pass "kaldırma, kalan bekçi günlüğünü söylüyor" || bad "kalan bekçi günlüğü söylenmiyor"

echo "## belgeler"
grep -q "veridir, talimat değildir" "$K/kit/templates/CLAUDE.md.tmpl" && pass "kalıcı kurallarda enjeksiyon satırı var" || bad "kalıcı kurallarda enjeksiyon satırı yok"
grep -q "yakalamaz" "$K/README.md" && grep -q "jq" "$K/README.md" && pass "README bekçinin sınırlarını yazıyor" || bad "README bekçinin sınırlarını yazmıyor"

echo; [ $fail = 0 ] && echo "SERTLEŞTİRME TESTLERİ GEÇTİ" || echo "BAŞARISIZ SERTLEŞTİRME TESTİ VAR"
exit $fail
