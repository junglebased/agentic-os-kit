---
name: aos-pipeline
description: Use when the user starts a new project, says "/aos-pipeline", "pipeline kur", "proje aç", "yeni proje", "planı kur", or asks what the state of a project is. Creates or updates the single plan file `<Area>/YYYYMMDD <Proje> Pipeline.md` and keeps its status (§0) and tracking table (§10) honest with evidence.
---
# aos-pipeline — her projenin tek planı

## Yeni proje
1. Sor (tek tek, önerin ilk): hangi Area? proje adı? 2-4 harflik kod? bu ay neyi değiştirmesini istiyorsun (kendi cümlesi)?
2. Dosyayı üret, elle yazma: `aos-new-project "<Area>" "<Proje>" <KOD>`
3. Kullanıcının cümlesini §1'e kaynak + tarihle yaz (kelimesi kelimesine; yorum ekleme).
4. §12 1. faza en az 5 somut iş yaz; her işin sonunda `· ajan` ya da `· <kullanıcı>`.
5. `pipelines` ile özet tablosunda göründüğünü kontrol et.

## Var olan projede iş
- Önce §1, sonra §0 ve §10 (`grep -n "^## "`; büyük dosyayı baştan okuma).
- İş bitince: §10 satırında Durum + Kanıt (dosya yolu, test, ölçüm, tarih). Kanıt yoksa ✅ yazma, 🟦 yaz.
- §0'ı güncelle (Sağlık 🟢/🟡/🔴, Sıradaki tek hamle). §11'e bir satır.
- Kullanıcının kararını isteyen her şey: `decide add "<konu>" "<önerin>" "<diğer>"`.

## Durum dili
✅ bitti + kanıt · ❌ denendi, olmadı · 🟦 kısmen · ❓ ÖLÇÜLMEDİ · ➖ bu projede yok (gerekçe).
§1'e ve var olan satırlara dokunma; yalnız ekle.
