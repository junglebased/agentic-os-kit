#!/bin/bash
# Kit testleri: geçici bir HOME'a kurar, doğrular, bozar (kırmızı), tekrar kurar (yeşil), ikinci kurulumun
# değişiklik yapmadığını ve var olan kullanıcı dosyalarının korunduğunu gösterir. Gerçek HOME'a dokunmaz.
set -u
K="$(cd "$(dirname "$0")/.." && pwd)"; fail=0
export SHELL=/bin/zsh   # PATH satırının hedefi testi koşan kişinin kabuğuna bağlı kalmasın; bash yolu test-safety.sh'te
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME="$T"   # hiçbir adım gerçek HOME'a yazmasın (bekçi günlüğü dahil)
pass(){ echo "PASS $1"; }
bad(){ echo "FAIL $1"; fail=1; }

# önceden var olan kullanıcı dosyaları (korunmalı)
mkdir -p "$T/.claude"
printf '# benim kuralım\n- eski kural\n' > "$T/.claude/CLAUDE.md"
printf '{"permissions":{"allow":["Bash(ls *)"]},"model":"opus"}\n' > "$T/.claude/settings.json"
printf 'alias ll="ls -la"\n' > "$T/.zshrc"

sed "s#__HOME__#$T#" "$K/tests/fixture-profile.json" > "$T/profile.json"

# 0. deneme kipi hiçbir şey yazmaz
python3 "$K/install.py" --profile "$T/profile.json" --home "$T" --dry-run >/dev/null || bad "dry-run çalışmadı"
[ ! -d "$T/.agentic-os" ] && pass "dry-run diske yazmadı" || bad "dry-run diske yazdı"

# 1. kurulum
python3 "$K/install.py" --profile "$T/profile.json" --home "$T" > "$T/i1.log" 2>&1 && pass "kurulum koştu" || { bad "kurulum hata verdi"; cat "$T/i1.log"; }
AOS_HOME="$T" bash "$T/.agentic-os/bin/aos-verify" > "$T/v1.log" 2>&1 && pass "doğrulama yeşil" || { bad "doğrulama kırmızı"; grep '❌' "$T/v1.log"; }

# 2. kullanıcı dosyaları korundu
grep -q "eski kural" "$T/.claude/CLAUDE.md" && pass "eski CLAUDE.md içeriği duruyor" || bad "eski CLAUDE.md içeriği kayboldu"
python3 -c "import json,sys;s=json.load(open(sys.argv[1]));assert s['model']=='opus' and 'Bash(ls *)' in s['permissions']['allow']" "$T/.claude/settings.json" && pass "eski settings.json alanları duruyor" || bad "settings.json'da kullanıcı alanı kayboldu"
grep -q 'alias ll' "$T/.zshrc" && pass ".zshrc korundu" || bad ".zshrc bozuldu"
ls "$T/.claude/" | grep -q "CLAUDE.md.bak-" && pass "değişmeden önce yedek alındı" || bad "yedek yok"

# 3. ikinci kurulum: değişiklik yok, blok tek
python3 "$K/install.py" --profile "$T/profile.json" --home "$T" > "$T/i2.log" 2>&1
n=$(grep -c "^yazıldı\|^kopya\|^klasör" "$T/i2.log")
[ "$n" = 0 ] && pass "ikinci kurulum değişiklik yapmadı" || { bad "ikinci kurulum $n değişiklik yaptı"; grep "^yazıldı\|^kopya\|^klasör" "$T/i2.log"; }
[ "$(grep -c 'agentic-os-kit:begin' "$T/.claude/CLAUDE.md")" = 1 ] && pass "kural bloğu tek" || bad "kural bloğu çoğaldı"
[ "$(grep -c 'agentic-os-kit PATH' "$T/.zshrc")" = 2 ] && pass "PATH satırı çoğalmadı" || bad "PATH satırı çoğaldı"

# 4. kırmızı: bir Area klasörünü boz, doğrulayıcı yakalamalı
mv "$T/AgenticOS/Studio/99 Archive" "$T/moved-away"
AOS_HOME="$T" bash "$T/.agentic-os/bin/aos-verify" > "$T/v2.log" 2>&1 && bad "bozuk kurulum yeşil göründü" || pass "doğrulayıcı bozukluğu yakaladı (kırmızı)"
python3 "$K/install.py" --profile "$T/profile.json" --home "$T" >/dev/null 2>&1
AOS_HOME="$T" bash "$T/.agentic-os/bin/aos-verify" >/dev/null 2>&1 && pass "yeniden kurulum onardı (yeşil)" || bad "yeniden kurulum onarmadı"

# 5. araçlar uçtan uca
export AOS_ROOT="$T/AgenticOS" AOS_KIT="$T/.agentic-os/kit" AOS_PROFILE="$T/.agentic-os/profile.json" AOS_STATE="$T/state.json"
B="$T/.agentic-os/bin"
f=$("$B/aos-new-project" "Studio" "Spring Workshop" BA) && [ -f "$f" ] && pass "aos-new-project dosya üretti" || bad "aos-new-project"
grep -q "{{" "$f" && bad "pipeline şablonunda boş alan" || pass "pipeline alanları dolu"
"$B/aos-new-project" "Studio" "Spring Workshop" BA | grep -q "zaten var" && pass "pipeline üstüne yazmadı" || bad "pipeline üstüne yazdı"
"$B/aos-new-project" "Yok" "X" X >/dev/null 2>&1 && bad "olmayan Area kabul edildi" || pass "olmayan Area reddedildi"
"$B/pipelines" | grep -q "Spring Workshop" && pass "pipelines özeti projeyi görüyor" || bad "pipelines özeti"
"$B/decide" add "Atölye fiyatı" "500 TL" "750 TL" >/dev/null && "$B/decide" close D1 "500 TL" >/dev/null && grep -q "kapandı" "$AOS_ROOT/00 System/Decisions.md" && pass "decide aç/kapat" || bad "decide"
"$B/map-build" >/dev/null && [ -f "$AOS_ROOT/Studio/_MAP.md" ] && [ -f "$AOS_ROOT/_MAP.md" ] && pass "map-build haritaları üretti" || bad "map-build"
"$B/map-build" --check | grep -q "SAPMA: yok" && pass "map-build --check temiz" || bad "map-build --check sapma gördü"
touch "$AOS_ROOT/Studio/00 Inbox/new.txt"; "$B/map-build" --check | grep -q "Studio" && pass "map-build sapmayı yakaladı" || bad "map-build sapmayı kaçırdı"
"$B/aos-state" next | grep -q P0-check && "$B/aos-state" done P0-check "test" >/dev/null && "$B/aos-state" next | grep -q P1-interview && pass "aos-state ilerliyor" || bad "aos-state"
"$B/aos-state" skip P2-folders >/dev/null 2>&1 && bad "gerekçesiz skip kabul edildi" || pass "gerekçesiz skip reddedildi"

# 6. bekçi testleri
GUARD="$T/.agentic-os/hooks/global-guard.sh" bash "$K/tests/test-global-guard.sh" | grep -q "all pass" && pass "bekçi testleri" || bad "bekçi testleri"

# 7. güvenlik testleri (geçici klasörleri $T içinde kalır)
TMPDIR="$T" bash "$K/tests/test-safety.sh" > "$T/safety.log" 2>&1; rc=$?; grep '^FAIL' "$T/safety.log"
[ $rc = 0 ] && pass "güvenlik testleri ($(grep -c '^PASS' "$T/safety.log") kontrol)" || bad "güvenlik testleri"
TMPDIR="$T" bash "$K/tests/test-hardening.sh" > "$T/hard.log" 2>&1; rc=$?; grep '^FAIL' "$T/hard.log"
[ $rc = 0 ] && pass "sertleştirme testleri ($(grep -c '^PASS' "$T/hard.log") kontrol)" || bad "sertleştirme testleri"

echo; [ $fail = 0 ] && echo "TÜM TESTLER GEÇTİ" || echo "BAŞARISIZ TEST VAR"
exit $fail
