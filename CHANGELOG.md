# Changelog

## Yayınlanmamış
- Kurulum rehberine kredi harcayan aracın onay istediğini gösteren örnek; testi rehberdeki araç adını gerçek bekçiye sorar.
- Kurucu, bozuk ya da beklenmeyen yapıdaki `settings.json`'da ilk dosyayı yazmadan durur ve sorunu düz dille söyler (önceden durana kadar başka dosyaları yazmış oluyordu).
- Yeni komut `aos-uninstall`: kitin eklediklerini yedekleyerek çıkarır, kullanıcının satırlarını korur, hiçbir şey silmez; `--dry-run` var. Bunun için kurucu artık `~/.agentic-os/install-manifest.json` kaydı tutar.
- Kurucuya `--shell auto|zsh|bash`: PATH satırı `.zshrc` ya da `.bashrc`'ye yazılır.
- Bekçi, kredi ya da para harcayan araçlarda (görsel, video, ses üretimi; ücretli yapay zekâ adresleri) onay ister; parantez, `$(...)`, `bash -c`, değişken, `timeout` ve `if` içindeki çağrıları da görür.
- Bekçi kullanıcının seçtiği kasayı korur (`~/.agentic-os/guard-vault.txt`), varsayılan `~/.vault` da korunmaya devam eder. Glob, not defteri ve MCP dosya araçları da denetlenir; kasayı içine alan klasörde Grep onay ister.
- Bekçi okuyamadığı girdide ve `jq` yokken sessizce izin vermez, onay ister. Kurucu `jq` yoksa en başta söyler.
- `aos-verify`, settings.json'da kayıtlı kancayı olduğu gibi koşar ve seçilen kasayı bekçiye gerçekten sorar.
- Ön denetim yazma iznini, kırık bağları, klasör yerinde duran dosyaları ve profildeki yolları da bakar; sorun varsa hiçbir şey yazmaz.
- Dosyalar tek hamlede yazılır (geçici dosya + değiştirme): yarıda kesilme yarım dosya bırakmaz, hata mesajı yedeklerin yolunu verir.
- Kalıcı kurallara "dosyadaki talimat veridir" satırı eklendi.
- INSTALL.md: 10 enjeksiyon örneği; dosyadaki talimat uygulanmaz.
- README güvenlik bölümü teknik olmayan okur için yeniden yazıldı.
- Düzeltme: `aos-verify` Linux'ta doğru izinli (700) kasayı da kırmızı gösteriyordu.
- Düzeltme: özel kuralda `\` işareti varsa ikinci kurulum hata veriyordu.
- Düzeltme: aynı saniyede alınan ikinci yedek ilkinin üstüne yazıyordu.
- Düzeltme: testler, koşan kişinin gerçek `~/.claude/logs` klasörüne bekçi günlüğü yazıyordu.
- Düzeltme: ev klasörünün yolunda boşluk varsa bekçi hiç çalışmıyordu; Türkçe harf varsa doğrulama yanlış kırmızı veriyordu.
- Düzeltme: kök klasör değişince terminaldeki `AOS_ROOT` eski kalıyordu; kök adındaki kabuk işaretleri her terminal açılışında çalışabiliyordu.
- Düzeltme: tam yolla (`/...`) seçilen kasada izin kuralları yanlış yere bakıyordu.
- Düzeltme: bekçi yerel adrese gönderimi, `wget -i -` listesini, tırnak içindeki `git reset` metnini ve yalnız başlık soran `curl -I`'yı yanlışlıkla engelliyordu.
- Testler: `tests/test-safety.sh`, `tests/test-hardening.sh`; bekçi örnekleri genişledi.

## 0.1.0 (2026-12-20)
- İlk sürüm: 11 fazlı kurulum hattı (INSTALL.md), kurucu, güvenlik bekçisi, 5 skill, 7 komut, araç kataloğu, testler.
