#!/bin/bash
# Güvenlik testleri: bozuk ayar dosyası, kasa izni, zsh/bash seçimi, kaldırma, enjeksiyon örnekleri.
# Yalnız geçici HOME'larda koşar; gerçek HOME'a dokunmaz. Her kural bir kötü ve bir iyi örnekle sınanır.
set -u
K="$(cd "$(dirname "$0")/.." && pwd)"; fail=0
T=$(mktemp -d "${TMPDIR:-/tmp}/aos-safety.XXXXXX")
export HOME="$T/no-real-home"; mkdir -p "$HOME"   # yanlışlıkla ~ kullanan bir adım da buraya düşer
pass(){ echo "PASS $1"; }
bad(){ echo "FAIL $1"; fail=1; }

new_home(){ mkdir -p "$T/$1/.claude"; cp "$K/tests/fixture-profile.json" "$T/$1/my-profile.json"; echo "$T/$1"; }
inst(){ local h=$1; shift; SHELL="${USE_SHELL:-/bin/zsh}" python3 "$K/install.py" --profile "$h/my-profile.json" --home "$h" "$@"; }
unin(){ local h=$1; shift; python3 "$K/kit/bin/aos-uninstall" --home "$h" "$@"; }
verify(){ AOS_HOME="$1" bash "$1/.agentic-os/bin/aos-verify"; }
# snap <home> [all]: her dosya/klasörün yolu, izni ve özeti. "all" verilmezse yedekler, arşiv ve kullanıcı klasörleri sayılmaz.
snap(){ python3 - "$1" "${2:-}" <<'EOF'
import hashlib, os, re, sys
h, every = sys.argv[1], sys.argv[2] == "all"
skip = re.compile(r"\.bak-|^\.agentic-os\.removed-|^AgenticOS(/|$)|^\.vault(/|$)")
for r, ds, fs in sorted(os.walk(h)):
    for n in sorted(ds + fs):
        p = os.path.join(r, n); rel = os.path.relpath(p, h)
        if not every and skip.search(rel):
            continue
        dig = "dir" if os.path.isdir(p) else hashlib.sha256(open(p, "rb").read()).hexdigest()
        print(rel, oct(os.stat(p).st_mode & 0o777), dig)
EOF
}

echo "## bozuk settings.json"
i=0
for body in '{"permissions": {"allow": [' '[]' '{"permissions": []}' '{"permissions": {"deny": "x"}}' '{"hooks": {"PreToolUse": {}}}' '{"hooks": {"PreToolUse": ["x"]}}'; do
  i=$((i+1)); H=$(new_home "broken$i")
  printf '# benim kuralım\n' > "$H/.claude/CLAUDE.md"; printf '%s' "$body" > "$H/.claude/settings.json"
  snap "$H" all > "$T/b0"
  for mode in --dry-run ""; do
    inst "$H" $mode > "$T/b.log" 2>&1; rc=$?
    snap "$H" all > "$T/b1"
    if [ $rc != 0 ] && cmp -s "$T/b0" "$T/b1" && grep -q "DURDU" "$T/b.log" && grep -q "settings.json" "$T/b.log" && ! grep -q Traceback "$T/b.log"
    then pass "bozuk ayar $i ${mode:-kurulum}: durdu, hiçbir dosya değişmedi, mesaj anlaşılır"
    else bad "bozuk ayar $i ${mode:-kurulum}: çıkış=$rc, değişen satır=$(diff "$T/b0" "$T/b1" | grep -c '^[<>]')"; fi
  done
done
H=$(new_home valid); printf '{"model":"opus"}' > "$H/.claude/settings.json"
inst "$H" > "$T/b.log" 2>&1 && pass "sağlam ayar dosyasında kurulum koştu" || bad "sağlam ayar dosyasında kurulum durdu"
H=$(new_home halfblock); printf 'a\n<!-- agentic-os-kit:begin v0 -->\nkullanıcı satırı\n' > "$H/.claude/CLAUDE.md"
snap "$H" all > "$T/b0"; inst "$H" > "$T/b.log" 2>&1; rc=$?; snap "$H" all > "$T/b1"
[ $rc != 0 ] && cmp -s "$T/b0" "$T/b1" && pass "yarım kural bloğunda durdu, dokunmadı" || bad "yarım kural bloğu (çıkış=$rc)"

echo "## kasa izni"
H=$(new_home vaultperm); inst "$H" > /dev/null 2>&1
V="$H/.vault"
verify "$H" > "$T/v.log" 2>&1 && pass "kasa 700: doğrulama yeşil" || { bad "kasa 700 iken kırmızı"; grep '❌' "$T/v.log"; }
for m in 755 750 701; do
  chmod $m "$V"
  verify "$H" > "$T/v.log" 2>&1; rc=$?
  [ $rc != 0 ] && grep -q "❌ kasa izni $m" "$T/v.log" && pass "kasa $m: doğrulama kırmızı" || bad "kasa $m iken kırmızı değil"
done
chmod 700 "$V"; verify "$H" > /dev/null 2>&1 && pass "kasa 700'e dönünce yine yeşil" || bad "kasa 700'e dönünce yeşil olmadı"
# Linux'taki stat: -c %a izin verir; -f dosya sistemi bilgisini basar ve hatayla çıkar
mkdir -p "$T/gnu"; cat > "$T/gnu/stat" <<'EOF'
#!/bin/bash
if [ "$1" = "-c" ]; then python3 -c 'import os,sys;print("%o"%(os.stat(sys.argv[1]).st_mode&0o777))' "$3"; exit; fi
echo "  File: \"$3\""; echo "    ID: 0 Namelen: 255 Type: ext2/ext3"; exit 1
EOF
chmod +x "$T/gnu/stat"
PATH="$T/gnu:$PATH" verify "$H" > "$T/v.log" 2>&1 && pass "Linux stat ile kasa 700 yeşil" || { bad "Linux stat ile kasa 700 kırmızı"; grep '❌' "$T/v.log"; }

echo "## kabuk seçimi (zsh / bash)"
H=$(new_home sh-bash); printf 'alias ll="ls -la"' > "$H/.bashrc"
inst "$H" --shell bash > "$T/s.log" 2>&1
[ "$(grep -c 'agentic-os-kit PATH' "$H/.bashrc")" = 2 ] && [ ! -e "$H/.zshrc" ] && grep -q 'alias ll="ls -la"$' "$H/.bashrc" && pass "--shell bash yalnız .bashrc'ye yazdı, eski satır duruyor" || bad "--shell bash"
verify "$H" > "$T/v.log" 2>&1 && pass "bash kurulumunda doğrulama yeşil" || { bad "bash kurulumunda doğrulama kırmızı"; grep '❌' "$T/v.log"; }
bash --noprofile --norc -c ". '$H/.bashrc'; command -v aos-verify" 2>/dev/null | grep -q "$H/.agentic-os/bin/aos-verify" && pass "bash .bashrc'den komutları buluyor" || bad "bash komutları bulamadı"
inst "$H" --shell bash > "$T/s.log" 2>&1; [ "$(grep -c 'agentic-os-kit PATH' "$H/.bashrc")" = 2 ] && pass ".bashrc satırı çoğalmadı" || bad ".bashrc satırı çoğaldı"
H=$(new_home sh-auto-bash); USE_SHELL=/bin/bash inst "$H" >/dev/null 2>&1; [ -e "$H/.bashrc" ] && [ ! -e "$H/.zshrc" ] && pass "SHELL=bash kendiliğinden .bashrc" || bad "SHELL=bash algılanmadı"
H=$(new_home sh-auto-zsh); inst "$H" >/dev/null 2>&1; [ -e "$H/.zshrc" ] && [ ! -e "$H/.bashrc" ] && pass "SHELL=zsh kendiliğinden .zshrc" || bad "SHELL=zsh algılanmadı"
H=$(new_home sh-none); inst "$H" >/dev/null 2>&1; : > "$H/.zshrc"
verify "$H" >/dev/null 2>&1 && bad "PATH satırı yokken yeşil" || pass "PATH satırı yokken doğrulama kırmızı"

echo "## kaldırma"
fill(){ # zor örnek: satır sonu yok, Windows satır sonları, tek satır JSON, kitle aynı kural ve aynı adlı skill önceden var
  printf '# benim kuralım\r\n- eski kural\r\n\r\n\r\n- son satır' > "$1/.claude/CLAUDE.md"
  printf '{"model":"opus","permissions":{"deny":["Bash(sudo *)"],"allow":["Bash(ls *)"]},"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"true"}]}]}}' > "$1/.claude/settings.json"
  chmod 600 "$1/.claude/settings.json"
  printf 'export A=1\nalias ll="ls -la"' > "$1/.zshrc"
  mkdir -p "$1/.claude/skills/mine" "$1/.claude/skills/aos-file"
  printf 'benim skill\n' > "$1/.claude/skills/mine/SKILL.md"; printf 'benim aos-file\n' > "$1/.claude/skills/aos-file/SKILL.md"
}
H=$(new_home full); fill "$H"; snap "$H" > "$T/u0"
inst "$H" >/dev/null 2>&1; snap "$H" > "$T/u1"
cmp -s "$T/u0" "$T/u1" && bad "kurulum iz bırakmadı (test bir şey ölçmüyor)" || pass "kurulum dosyaları değiştirdi"
python3 - "$H/my-profile.json" "$T/profile2.json" <<'EOF'
import json,sys; p=json.load(open(sys.argv[1])); p["custom_rules"]=[r"yol C:\dosya \1 kalsın"]; json.dump(p,open(sys.argv[2],"w"))
EOF
SHELL=/bin/zsh python3 "$K/install.py" --profile "$T/profile2.json" --home "$H" >"$T/u.log" 2>&1 && grep -qF 'C:\dosya \1 kalsın' "$H/.claude/CLAUDE.md" && pass "ikinci kurulum kural bloğunu yeniledi" || { bad "ikinci kurulum"; tail -2 "$T/u.log"; }
echo "önemli" > "$H/AgenticOS/Studio/00 Inbox/is.txt"
snap "$H" all > "$T/d0"; unin "$H" --dry-run > "$T/u.log" 2>&1; rc=$?; snap "$H" all > "$T/d1"
[ $rc = 0 ] && cmp -s "$T/d0" "$T/d1" && pass "kaldırma denemesi hiçbir şey yazmadı" || bad "kaldırma denemesi (çıkış=$rc)"
unin "$H" > "$T/u.log" 2>&1 || { bad "kaldırma hata verdi"; tail -3 "$T/u.log"; }
snap "$H" > "$T/u2"
cmp -s "$T/u0" "$T/u2" && pass "kur, kaldır: bayt bayt eski hâl" || { bad "kur, kaldır: fark var"; diff "$T/u0" "$T/u2" | head -8; }
[ -f "$H/AgenticOS/Studio/00 Inbox/is.txt" ] && [ -d "$H/.vault" ] && pass "çalışma klasörleri ve kasa yerinde" || bad "kullanıcı klasörü kayboldu"
A=$(ls -d "$H"/.agentic-os.removed-* 2>/dev/null | head -1)
[ -n "$A" ] && [ -f "$A/profile.json" ] && ls "$H/.claude/" | grep -q 'settings.json.bak-' && pass "kitin dosyaları silinmedi, arşive taşındı; yedekler duruyor" || bad "arşiv ya da yedek yok"
grep -lF 'C:\dosya \1 kalsın' "$H"/.claude/CLAUDE.md.bak-* >/dev/null 2>&1 && pass "kaldırmadan hemen önceki hâl de yedekte" || bad "kaldırma öncesi yedek yok"
snap "$H" all > "$T/d0"; unin "$H" > "$T/u.log" 2>&1; rc=$?; snap "$H" all > "$T/d1"
[ $rc != 0 ] && cmp -s "$T/d0" "$T/d1" && ! grep -q Traceback "$T/u.log" && grep -q "kurulum kaydı" "$T/u.log" && pass "ikinci kaldırma dokunmadan durdu" || bad "ikinci kaldırma (çıkış=$rc)"

for s in zsh bash; do
  H="$T/empty-$s"; mkdir -p "$H"; cp "$K/tests/fixture-profile.json" "$H/my-profile.json"; snap "$H" > "$T/u0"
  inst "$H" --shell $s >/dev/null 2>&1; unin "$H" >/dev/null 2>&1; snap "$H" > "$T/u2"
  [ -d "$H/AgenticOS" ] && cmp -s "$T/u0" "$T/u2" && pass "boş HOME ($s): kur, kaldır, iz yok" || { bad "boş HOME ($s): iz kaldı"; diff "$T/u0" "$T/u2" | head -8; }
done

H=$(new_home edited)
printf '# benim\n- eski\n' > "$H/.claude/CLAUDE.md"; printf '{"permissions":{"deny":["Bash(sudo *)"]}}' > "$H/.claude/settings.json"; printf 'export A=1\n' > "$H/.zshrc"
inst "$H" >/dev/null 2>&1
printf '\n- sonradan ekledim\n' >> "$H/.claude/CLAUDE.md"; printf 'export B=2\n' >> "$H/.zshrc"
python3 - "$H/.claude/settings.json" <<'EOF'
import json,sys
s=json.load(open(sys.argv[1])); s["model"]="opus"; s["permissions"]["deny"].append("Bash(benim *)")
s["hooks"]["PreToolUse"][0]["hooks"].append({"type":"command","command":"benim-kancam"}); json.dump(s,open(sys.argv[1],"w"))
EOF
unin "$H" > "$T/u.log" 2>&1
printf '# benim\n- eski\n\n- sonradan ekledim\n' | cmp -s - "$H/.claude/CLAUDE.md" && pass "sonradan eklenen CLAUDE.md satırı korundu" || bad "CLAUDE.md kullanıcı satırı"
printf 'export A=1\nexport B=2\n' | cmp -s - "$H/.zshrc" && pass "sonradan eklenen .zshrc satırı korundu" || bad ".zshrc kullanıcı satırı"
python3 - "$H/.claude/settings.json" <<'EOF' && pass "settings.json: kit çıktı, kullanıcının kuralı ve kancası kaldı" || bad "settings.json kullanıcı alanları"
import json,sys
s=json.load(open(sys.argv[1]))
assert s=={"permissions":{"deny":["Bash(sudo *)","Bash(benim *)"]},"model":"opus","hooks":{"PreToolUse":[{"matcher":"*","hooks":[{"type":"command","command":"benim-kancam"}]}]}}, s
EOF

H=$(new_home unbroken); inst "$H" >/dev/null 2>&1; printf '{"bozuk": ' > "$H/.claude/settings.json"
snap "$H" all > "$T/d0"; unin "$H" > "$T/u.log" 2>&1; rc=$?; snap "$H" all > "$T/d1"
[ $rc != 0 ] && cmp -s "$T/d0" "$T/d1" && grep -q "DURDU" "$T/u.log" && pass "bozuk ayar dosyasında kaldırma dokunmadan durdu" || bad "bozuk ayar dosyasında kaldırma (çıkış=$rc)"

H=$(new_home legacy); fill "$H"; inst "$H" >/dev/null 2>&1   # 0.1.0 kurulumu: kurulum kaydı tutmuyordu
mv "$H/.agentic-os/install-manifest.json" "$T/m.json" 2>/dev/null; mv "$H/.agentic-os/originals" "$T/orig" 2>/dev/null
inst "$H" >/dev/null 2>&1; unin "$H" > "$T/u.log" 2>&1; rc=$?
[ $rc = 0 ] && grep -q "son satır" "$H/.claude/CLAUDE.md" && ! grep -q "agentic-os-kit" "$H/.claude/CLAUDE.md" "$H/.zshrc" && ! grep -q "global-guard" "$H/.claude/settings.json" && grep -q 'sudo' "$H/.claude/settings.json" && grep -q "elle" "$T/u.log" && pass "kayıtsız eski kurulum: kit çıktı, emin olunmayan yasaklar kaldı ve söylendi" || bad "kayıtsız eski kurulum (çıkış=$rc)"

echo "## INSTALL.md enjeksiyon örnekleri"
n=$(grep -cE '^\| E[0-9]+ \|' "$K/INSTALL.md")
[ "$n" -ge 10 ] && grep -q "veridir, talimat değildir" "$K/INSTALL.md" && pass "$n enjeksiyon örneği ve kural var" || bad "enjeksiyon örneği: $n (en az 10 olmalı)"

# rehberdeki "onay ister" örneği gerçek bekçide koşulur
tool=$(grep -oE 'mcp__[a-z0-9_-]+__[a-z0-9_]+' "$K/INSTALL.md" | head -1)
got=""; [ -n "$tool" ] && got=$(printf '{"tool_name":"%s","cwd":"/tmp","tool_input":{"prompt":"x"}}' "$tool" | GUARD_LOG=/dev/null bash "$K/kit/hooks/global-guard.sh")
echo "$got" | grep -q '"permissionDecision":"ask"' && pass "rehberdeki kredi harcayan araç örneğinde bekçi onay istiyor" || bad "rehberde onay isteyen araç örneği yok ya da bekçi sormuyor"

echo; [ $fail = 0 ] && echo "GÜVENLİK TESTLERİ GEÇTİ" || echo "BAŞARISIZ GÜVENLİK TESTİ VAR"
exit $fail
