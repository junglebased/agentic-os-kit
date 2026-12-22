# Changelog

## Yayınlanmamış
- Kurucu, bozuk ya da beklenmeyen yapıdaki `settings.json`'da ilk dosyayı yazmadan durur ve sorunu düz dille söyler (önceden durana kadar başka dosyaları yazmış oluyordu).
- Yeni komut `aos-uninstall`: kitin eklediklerini yedekleyerek çıkarır, kullanıcının satırlarını korur, hiçbir şey silmez; `--dry-run` var. Bunun için kurucu artık `~/.agentic-os/install-manifest.json` kaydı tutar.
- Kurucuya `--shell auto|zsh|bash`: PATH satırı `.zshrc` ya da `.bashrc`'ye yazılır.
- Bekçi, kredi ya da para harcayan araçlarda (görsel, video, ses üretimi; ücretli yapay zekâ adresleri) onay ister.
- INSTALL.md: 10 enjeksiyon örneği; dosyadaki talimat uygulanmaz.
- README güvenlik bölümü teknik olmayan okur için yeniden yazıldı.
- Düzeltme: `aos-verify` Linux'ta doğru izinli (700) kasayı da kırmızı gösteriyordu.
- Düzeltme: özel kuralda `\` işareti varsa ikinci kurulum hata veriyordu.
- Düzeltme: aynı saniyede alınan ikinci yedek ilkinin üstüne yazıyordu.
- Düzeltme: testler, koşan kişinin gerçek `~/.claude/logs` klasörüne bekçi günlüğü yazıyordu.
- Testler: `tests/test-safety.sh`; bekçi örnekleri 14'ten 26'ya çıktı.

## 0.1.0 (2026-12-20)
- İlk sürüm: 11 fazlı kurulum hattı (INSTALL.md), kurucu, güvenlik bekçisi, 5 skill, 7 komut, araç kataloğu, testler.
