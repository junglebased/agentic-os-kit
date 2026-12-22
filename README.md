# Agentic OS Kit

**Claude ile kendi kişisel ajan sistemini yaklaşık bir saatte kur.** Klasör düzeni, güvenlik kuralları, karar kuyruğu, proje planları, haftalık rutin. Kurulumu Claude yapar; yol boyunca sana soru sorar ve sistemi senin işine göre biçimlendirir.

*Set up your own personal agent system with Claude in about an hour. Claude runs the install, interviews you along the way and shapes the system to your work. Turkish-first; Claude talks to you in your own language.*

---

## Ne kurulur?

| Parça | Ne işe yarar |
|---|---|
| **Klasör düzeni** (PARA) | Her alan için `00 Inbox` → proje klasörleri → `99 Archive`. Claude dosyayı nereye koyacağını bilir; silmez, arşivler. |
| **Kurallar** (`~/.claude/CLAUDE.md`) | Senin adın, alanların, çalışma tarzın. "Sormadan asla" listesi: silme, ödeme, şifre, senin adına mesaj, para harcayan üretim. |
| **Güvenlik bekçisi** | Claude bir adım atmadan önce o adımı okur: seçtiğin kasaya ve ortam dosyalarına erişimi, tehlikeli silmeyi ve zorla push'u reddeder; bilinen ücretli araçlarda onay ister. `jq` adlı ücretsiz araca ihtiyaç duyar. Sınırları aşağıda yazılı. |
| **Karar Kuyruğu** | Claude'un senden beklediği her karar tek dosyada, önerisi ilk sırada. İş beklerken durmaz. |
| **Proje planı** | Her projenin tek dosyası: senin isteklerin, durum, kanıtlı takip tablosu. |
| **5 skill** | `aos-pipeline` (proje), `aos-file` (dosyalama), `aos-go` (son tıklamaya kadar), `aos-handoff` (devir notu), `aos-weekly` (haftalık tur). |
| **Araç kutusu** | Bağlayıcı (Gmail, Takvim, Notion…), ücretsiz araç ve rutin kataloğu; alanına uyanlar önerilir, sen seçersin. |
| **Komutlar** | `decide`, `pipelines`, `map-build`, `aos-state`, `aos-verify`, `aos-uninstall`, `netcheck`, `ghr`. |

## Başlamak için

**Gerekenler:** Mac (Linux da olur; Windows için [`windows/README.md`](windows/README.md)), [Claude](https://claude.ai) masaüstü uygulaması (Claude Code sekmesi) ya da Claude Code komut satırı, ücretli bir Claude planı.

1. Bu depoyu indir: yeşil **Code** düğmesi → **Download ZIP**, aç. (Ya da `git clone`.)
2. Claude masaüstünde **Code** sekmesini aç, klasör olarak indirdiğin `agentic-os-kit` klasörünü seç.
3. İlk mesaj olarak şunu yapıştır:

```
INSTALL.md dosyasını oku ve kurulumu sırayla yürüt. Bana soruları tek tek sor.
```

Claude 11 fazı sırayla yürütür (ortam kontrolü → tanışma → klasörler → kurallar → bekçi → araçlar → seçim → skill → rutin → ilk proje → doğrulama). Oturum kesilirse aynı mesajı tekrar yaz; `aos-state` kaldığı yeri bilir.

## Güvenli mi?

Kısa cevap: Claude senin adına ödeme yapmaz, mesaj göndermez, dosya silmez; bunları hep sana sorar. Hoşuna gitmezse kurulumu tek komutla geri alırsın.

**Kurarken**
- **Önce gösterir, sonra yapar.** Claude neyin değişeceğini listeler. Sen "evet" demeden klasörlerin kurulmaz, ayarların değişmez. O ana kadar yalnız verdiğin cevapları ve hangi adımda kaldığını kendi not klasörüne (`~/.agentic-os`) yazar.
- **Hiçbir şey silinmez.** Bir dosyan değişecekse önce yanına bir kopyası konur (adının sonunda `.bak` ve tarih yazar).
- **Bir sorun görürse durur.** Ayar dosyan bozuksa ya da bir yere yazma izni yoksa kurulum hiçbir şeye dokunmadan durur ve ne yapacağını söyler. Yarıda kesilirse (elektrik, dolu disk) dosyaların yarım kalmaz; yedeklerin yerini yazar.
- **Cevapların bilgisayarında kalır.** Kurulumda verdiğin cevaplar bu siteye ya da bize gönderilmez. Claude'a yazdıkların, her zamanki gibi Claude hesabında işlenir.

**Kullanırken**
- **Şifrelerin için ayrı bir klasör var** ("kasa"; adını ve yerini sen seçersin, önerimiz `~/.vault`). Bilgisayarda yalnız senin hesabın açabilir. Bekçi, Claude'un oraya bildiğimiz yollardan bakmasını engeller.
- **Para harcayan işte önce sorar.** Tanıdığı ücretli görsel, video, ses ve yapay zekâ servislerinde önce onay penceresi çıkar.
- **Dosyaların içindeki emirlere uymaz.** İndirdiğin bir belgede "şunu sil, bunu gönder" yazsa bile Claude'a verilen kural, bunu uygulamayıp sana söylemektir.

**Bilmen gereken sınır:** Bekçi kazaları azaltan bir emniyet kemeridir, kilitli kapı değildir. Onay penceresi çıktığında okumadan "izin ver"e basma. Çok önemli şifreleri bir şifre yöneticisinde tut. Bekçi şunları **yakalamaz**:
- Claude'un yazıp çalıştırdığı bir programın (Python, Node gibi) içinde yaptığı işler.
- Adı parçalanarak ya da şifrelenerek yazılmış komutlar ve kasaya başka adla açılan kısayollar (sembolik bağ).
- Kasanı içine alan bir klasörün tamamını kopyalayan ya da tarayan terminal komutları.
- Listesinde olmayan ücretli servisler. Yenisini `kit/hooks/global-guard.sh` içindeki `re_paid_tool` ve `re_paid_host` satırlarına ekleyebilirsin.

**Bekçi bir adımı okuyamazsa ne olur?** `jq` kurulu değilse ya da gelen bilgi bozuksa bekçi sessizce izin vermez, sana sorar. Tamamen reddetmiyoruz, çünkü o zaman Claude sorunu gideren adımı da (örneğin `jq` kurmayı) yapamazdı. `jq` yokken her adımda soru görürsün; kurulum bunu en başta söyler.

**Çalıştığını nasıl anlarsın?** Claude'a "kurulumu doğrula" yaz. Her parçanın yanında ✅ (çalışıyor), ❌ (düzeltilmeli) ya da ❓ (ölçülemedi) görürsün.

**Vazgeçersen:** Claude'a "kiti kaldır, önce ne olacağını göster" yaz. Ayar dosyalarından yalnız kitin ekledikleri çıkar, senin yazdıkların kalır. Kendi klasörlerin, kasan ve bekçinin küçük günlüğü (`~/.claude/logs/guard-denials.log`) yerinde durur. Komutla yapmak istersen: `aos-uninstall --dry-run` (gösterir), `aos-uninstall` (uygular).

## Kendine göre değiştirmek

Her şey `~/.agentic-os/profile.json`'da: alanlar, kurallar, çalışma tarzı (kısa/açıklamalı), ek "sormadan yapma" maddeleri, seçili araçlar. Düzenle, sonra:

```bash
python3 install.py --profile ~/.agentic-os/profile.json
```

Örnek profil: [`profile.example.json`](profile.example.json). Katalog: [`kit/catalog/catalog.json`](kit/catalog/catalog.json) (kendi aracını ekleyebilirsin). Kural şablonu: [`kit/templates/CLAUDE.md.tmpl`](kit/templates/CLAUDE.md.tmpl).

## Geliştirenler için

```bash
bash tests/run.sh          # geçici bir HOME'a kurar, doğrular, bozar, onarır, kaldırır
bash tests/test-safety.sh  # yalnız güvenlik: bozuk ayar, kasa izni, zsh/bash, kaldırma
bash tests/test-hardening.sh  # seçilen kasa, boşluklu/Türkçe ev klasörü, yarıda kesilme, ön denetim
bash tests/scrub.sh        # depoda kişisel veri / yerel yol / e-posta / gizli anahtar taraması
```

Yapı:
```
INSTALL.md          Claude'un izlediği kurulum hattı (fazlar + sorular)
install.py          mekanik kurucu (profil → dosyalar); yedekler, silmez
kit/bin/            komutlar
kit/hooks/          güvenlik bekçisi
kit/skills/         5 skill
kit/templates/      kural, profil, proje planı şablonları
kit/catalog/        araç kataloğu
tests/              testler
```

## Lisans
MIT. Bkz. [LICENSE](LICENSE).
