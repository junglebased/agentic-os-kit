---
name: aos-go
description: Use when the user says "/aos-go", "son tıklamaya kadar götür", "hazırla ben onaylayayım", "go", or hands over a multi-step job they want done non-stop up to the point only they can decide. Prepares everything, then lists the remaining clicks/approvals on one card.
---
# aos-go — son tıklamaya kadar

1. İşi adımlara böl. Ajanın yapabildiği her adımı yap (taslak, dosya, kurulum, test).
2. Dur ve karta yaz: yalnız kullanıcının yapabileceği/karar vereceği adımlar (ödeme, gönderim, giriş, silme, yayın, kredi).
3. Kart: `decide add "<iş>: son adımlar" "<önerin>" "<diğer>"` ve sohbette en çok 3 satır:
   - Şimdi yap: <tek adım, nerede, ne görürsün, kaç dk>
   - Sonra bana "go" yaz.
4. Kullanıcı "go" yazınca YALNIZ kartta listelenenleri yap; yeni iş ekleme. Para/gönderim/silme yine açık "evet" ister.
