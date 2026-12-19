#!/bin/bash
# Depoda kişisel/yerel iz taraması. Paylaşmadan önce yeşil olmalı.
# Genel kontroller depoda; kişiye özel yasak kelimeler (isimler, marka adları) depo DIŞINDA bir dosyadan okunur:
#   SCRUB_TERMS=/yol/terms.txt bash tests/scrub.sh   (satır başına bir kelime; dosya yoksa yalnız genel kontroller)
K="$(cd "$(dirname "$0")/.." && pwd)"; fail=0
files=$(cd "$K" && git ls-files 2>/dev/null; cd "$K" && git ls-files --others --exclude-standard 2>/dev/null)
[ -z "$files" ] && files=$(cd "$K" && find . -type f -not -path './.git/*' | sed 's#^\./##')
scan() { # name regex
  local hits
  hits=$(cd "$K" && printf '%s\n' "$files" | grep -v '^tests/scrub.sh$' | while IFS= read -r f; do [ -f "$f" ] && grep -nIE -- "$2" "$f" /dev/null; done)
  if [ -n "$hits" ]; then echo "FAIL $1"; echo "$hits" | head -10 | sed 's/^/   /'; fail=1; else echo "PASS $1"; fi
}
scan "yerel kullanıcı yolu yok" '/Users/[a-z]|/home/[a-z]'
scan "e-posta adresi yok" '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.(com|net|org|io|dev|earth|co)'
scan "API anahtarı / token yok" '(sk-[A-Za-z0-9]{20,}|ghp_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|xox[bp]-)'
scan "claude.ai artifact linki yok" 'claude\.ai/artifact/'
if [ -n "${SCRUB_TERMS:-}" ] && [ -f "$SCRUB_TERMS" ]; then
  re=$(grep -v '^\s*$' "$SCRUB_TERMS" | paste -sd'|' -)
  hits=$(cd "$K" && printf '%s\n' "$files" | grep -v '^tests/scrub.sh$' | while IFS= read -r f; do [ -f "$f" ] && grep -nIiE -- "$re" "$f" /dev/null; done)
  if [ -n "$hits" ]; then echo "FAIL özel yasak kelimeler"; echo "$hits" | head -20 | sed 's/^/   /'; fail=1; else echo "PASS özel yasak kelimeler"; fi
else
  echo "SKIP özel yasak kelimeler (SCRUB_TERMS verilmedi)"
fi
exit $fail
