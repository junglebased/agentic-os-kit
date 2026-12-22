#!/bin/bash
# windows/ klasöründeki iki Python aracını geçici bir klasörde sınar: iyi örnek geçmeli, kötü örnek kırılmalı.
set -u
K="$(cd "$(dirname "$0")/.." && pwd)"; fail=0
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp "$K"/windows/*.py "$T/"
A(){ python3 "$T/arsenal.py" "$@"; }; L(){ python3 "$T/skill_learn.py" "$@"; }
ok(){ local want=$1 name=$2 got; shift 2; "$@" >"$T/out" 2>&1; got=$?
  if [ $got = "$want" ]; then echo "PASS $name"; else echo "FAIL $name (çıkış $got)"; head -5 "$T/out"; fail=1; fi; }
has(){ if grep -q -- "$1" "$T/out"; then echo "PASS $2"; else echo "FAIL $2"; fail=1; fi; }
W="import sys; open(sys.argv[1], 'w').write('a')"

python3 -m json.tool "$K/windows/arsenal.example.json" >/dev/null && echo "PASS örnek liste okunuyor" || { echo "FAIL örnek liste"; fail=1; }
echo x > "$T/tool"
printf '[{"id":"py","use":"Görüntü ışığı","check":"python3","commercial":"evet"},{"id":"tool","use":"x","check":"%s/tool","commercial":"evet"}]' "$T" > "$T/arsenal.json"
ok 0 "denenmemiş araç hata sayılmaz" A status; has "denenmedi" "denenmedi yazıyor"
ok 0 "cp1252 konsolda Türkçe harf çökertmez (alet dolabı)" env PYTHONIOENCODING=cp1252 python3 "$T/arsenal.py" status
ok 0 "gerçek çıktı kanıt sayılır" A prove py --out "$T/o" -- python3 -c "$W" "$T/o"
touch -t 202001010000 "$T/tool"
ok 1 "eski dosya kanıt sayılmaz" A prove tool --out "$T/tool" -- python3 -c pass
ok 1 "olmayan komut başarısız" A prove py --out "$T/z" -- no-such-command
ok 1 "bozuk araç alarm verir" A status; has "bozuk" "bozuk yazıyor"
ok 0 "onarılan araç yeniden kanıtlı" A prove py --out "$T/o2" -- python3 -c "$W" "$T/o2"
ok 0 "ikinci araç kanıtlı" A prove tool --out "$T/o3" -- python3 -c "$W" "$T/o3"
ok 0 "temiz durum" A status
mv "$T/tool" "$T/moved"; ok 1 "kaybolan araç alarm verir" A status

ok 1 "kayıt yoksa ölçülmedi" L report; has "OLCULMEDI" "ölçülmedi yazıyor"
hook(){ printf '%s' "$1" | L hook; }
S='{"tool_name":"Skill","tool_input":{"skill":"demo-ışık"}}'
hook "$S"; hook "$S"; ok 0 "kullanım kaydediliyor" hook "$S"
ok 0 "cp1252 konsolda Türkçe harf çökertmez (skill hafızası)" env PYTHONIOENCODING=cp1252 python3 "$T/skill_learn.py" report
ok 0 "rapor" L report; has "dersi yok" "derssiz skill işaretlendi"
ok 0 "ders yazılıyor" L lesson "demo-ışık" "Kısa yaz"
ok 0 "ders hatırlatılıyor" hook "$S"; has "additionalContext" "ders Claude'a gidiyor"
ok 0 "bozuk girdi işi durdurmaz" hook "bozuk"
before=$(wc -l < "$T/skill-use.jsonl"); hook '{"tool_name":"Bash","tool_input":{}}'
[ "$before" = "$(wc -l < "$T/skill-use.jsonl")" ] && echo "PASS başka araç kaydedilmez" || { echo "FAIL başka araç kaydedildi"; fail=1; }
exit $fail
