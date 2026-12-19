---
name: aos-file
description: Use when the user says "/aos-file", "dosyala", "düzenle", "inbox'ı boşalt", "bu dosya nereye", downloads or creates files that need a home, or a folder is messy. Files things into the right Area with date-first names, never deletes, archives instead.
---
# aos-file — dosyalama (PARA yöntemi)

Yapı: `<kök>/<Area>/{00 Inbox, <proje klasörleri>, 99 Archive}` + `00 System` (kurallar, kuyruk, profil).
- Proje = bitişi olan iş · Area = süren sorumluluk · Kaynak = ileride lazım olabilecek bilgi · Arşiv = biten.

Akış:
1. Önce `_MAP.md`'ye bak (`grep`), dosyanın gideceği Area'yı bul.
2. Ad: `YYYYMMDD <kısa açıklama>.<uzantı>` (kullanıcının seçtiği dilde).
3. Taşıma listesini önce göster (kaynak → hedef, kaç dosya). Kullanıcı "tamam" deyince taşı. Silme YOK; mükerrer olanı `99 Archive/duplicates/`'e.
4. Bitince `map-build`. Taşınanların listesini `00 Inbox/YYYYMMDD-filing-log.md`'ye yaz.

Gizli dosya (şifre, anahtar, ortam dosyası) görürsen içini açma, adını söyle, kasaya taşımayı öner.
