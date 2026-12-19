---
name: aos-handoff
description: Use when the context is getting long, the session is about to end, the user says "/aos-handoff", "devir", "handoff", "yarın devam", or a task moves to a new session. Writes a short handoff note so the next session continues without re-discovering everything.
---
# aos-handoff — devir notu

Dosya: ilgili Area'nın `00 Inbox/YYYYMMDD-handoff-<iş>.md`. Var olanın üstüne yazma.

Şablon (en çok 30 satır):
```
# Devir · <iş> · <tarih saat>
## Durum (3 satır)
## Bitti (kanıtıyla: dosya, test, link)
## Yarım (tam olarak nerede kaldı, hangi dosya:satır)
## Sıradaki tek adım
## Kullanıcıdan bekleyen (Karar Kuyruğu ID'si)
## Okunacak dosyalar (en çok 5)
```
Sonra: proje pipeline'ının §0'ını güncelle ve §11'e "devir notu yazıldı: <yol>" ekle.
Yeni oturumun ilk mesajı için kullanıcıya tek satır ver: `<devir dosyası yolu> dosyasını oku ve sıradaki adımdan devam et.`
