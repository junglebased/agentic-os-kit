---
name: aos-weekly
description: Use when the user says "/aos-weekly", "haftalık", "hafta planı", "pazartesi planı", "haftayı kapat", or on the weekly review day. Reviews all project pipelines, the decision queue and paid services, then writes this week's plan.
---
# aos-weekly — haftalık tur (en çok 15 dk)

1. `pipelines` (tüm projelerin §0'ı) + `decide list` (açık kararlar) + `map-build --check` (dağınık Area).
2. Her proje için tek soru: bu hafta tek en önemli hamle ne? Öneriyi sen yap, kullanıcı seçsin.
3. Yaz: `00 System/YYYYMMDD Week Plan.md` — en çok 5 hamle; her biri: proje, iş, kim, bitti sayılır.
4. Her pipeline'ın §0 "Sıradaki" satırını bu planla eşle; §11'e satır.
5. Ücretli hizmetler: `00 System/Paid Services.md`'de bu ay yeni satır ya da kullanılmayan var mı? Varsa `decide add`.
6. 7 günden eski açık karar varsa en üstte göster.
