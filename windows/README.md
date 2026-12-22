# Windows'ta kullanmak

Kitin tamamı Mac ve Linux için yazıldı. Windows'ta iki yol var.

| Yol | Ne alırsın | Kime uyar |
|---|---|---|
| **A · WSL** | Kitin tamamı, Windows içinde çalışan bir Linux'ta | Sıfırdan düzen kurmak isteyene |
| **B · Doğrudan Windows** | Yalnız iki küçük araç: alet dolabı ve skill hafızası | Windows'ta zaten çalışan bir düzeni olana |

> **Deneme durumu:** iki araç Mac'te iyi ve bozuk örneklerle sınandı. Bu rehberin adımları gerçek bir Windows bilgisayarında **henüz denenmedi**. Takılırsan hatayı bir "issue" olarak yaz.

## A · WSL ile kitin tamamı

1. PowerShell'i yönetici olarak aç, `wsl --install` yaz, bilgisayarı yeniden başlat. Ubuntu açılınca kendine bir kullanıcı adı ve şifre belirle.
2. Ubuntu penceresinde gerekli programları kur:

   ```bash
   sudo apt update && sudo apt install -y git jq python3 zsh curl
   ```

   `jq` şart: güvenlik bekçisi onsuz çalışmaz.
3. Claude Code'u **Ubuntu'nun içinde** kur ([resmî anlatım](https://code.claude.com/docs/en/setup)). Windows'taki Claude ile Ubuntu'daki Claude ayrı ayar klasörleri kullanır; kit yalnız kurulduğu tarafta geçerlidir.
4. Depoyu Ubuntu'nun ev klasörüne indir ve orada `claude` aç:

   ```bash
   git clone https://github.com/junglebased/agentic-os-kit.git ~/agentic-os-kit && cd ~/agentic-os-kit && claude
   ```

5. İlk mesaj: `INSTALL.md dosyasını oku ve kurulumu sırayla yürüt. Bana soruları tek tek sor.`

Bilmen gerekenler:

- Windows dosyaların Ubuntu'da `/mnt/c/...` altında görünür. Kök klasörü Ubuntu'nun ev klasöründe tutmak daha hızlıdır.
- INSTALL.md'deki `brew install` satırlarının yerine `sudo apt install` kullan. Şifre isteyen komutu Claude değil sen çalıştırırsın.
- 0.1.0'da PATH satırı yalnız `~/.zshrc` dosyasına yazılır. Ubuntu bash ile açılıyorsa aynı satırları `~/.bashrc` dosyasına da ekle.
- 0.1.0'da `aos-verify`, Linux'ta doğru ayarlanmış kasayı kırmızı gösterebilir.

## B · Doğrudan Windows'ta iki araç

**Gerekenler:** [Python](https://www.python.org/downloads/windows/) ve Claude Code. İki betik de ek paket istemez, internete bağlanmaz.

> Bu yolda kitin **güvenlik bekçisi yoktur**. Silme, ödeme, gönderme ve şifre kurallarını kendi `CLAUDE.md` dosyana yaz, gizli klasörlerini Claude Code izin ayarlarında yasakla.

Bu klasördeki `arsenal.py`, `skill_learn.py` ve `arsenal.example.json` dosyalarını örneğin `C:\agentic-os` klasörüne kopyala. Üçüncüsünün adını `arsenal.json` yap.

### 1. Alet dolabı

Hangi araç kurulu, hangisi gerçekten çalışıyor, hangisi bozuldu. "Kuruldu" kanıt sayılmaz; araç gerçek bir dosya üretmelidir.

`arsenal.json` içindeki her satır bir araçtır. `check` alanına komut adını ya da tam yolu yaz (`C:/Tools/x.exe`).

```powershell
python C:\agentic-os\arsenal.py status
python C:\agentic-os\arsenal.py prove ffmpeg --out C:\agentic-os\test.mp4 -- ffmpeg -y -f lavfi -i testsrc=duration=1 C:\agentic-os\test.mp4
python C:\agentic-os\arsenal.py bench ffmpeg
```

| Durum | Anlamı |
|---|---|
| kanitli | Gerçek bir dosya üretti |
| bayat | Son kanıt 45 günden eski |
| denenmedi | Kurulu ama hiç kanıtlanmadı |
| bozuk | Son deneme başarısız |
| yok | Bulunamadı |

`bench` geçmiş süreleri listeler. Bir güncelleme işi yavaşlattıysa burada görürsün.

### 2. Skill hafızası

Claude bir skill kullanınca kayda geçer. O skill için yazdığın dersler varsa aynı anda hatırlatılır.

`%USERPROFILE%\.claude\settings.json` dosyasının önce bir kopyasını al. Sonra `hooks` bölümüne ekle; `PostToolUse` zaten varsa listeye yeni öğe olarak koy:

```json
"PostToolUse": [
  {
    "matcher": "Skill",
    "hooks": [
      { "type": "command", "command": "python C:/agentic-os/skill_learn.py hook", "timeout": 10 }
    ]
  }
]
```

Yeni bir oturum aç. Ders yazmak ve özeti görmek için:

```powershell
python C:\agentic-os\skill_learn.py lesson my-skill "Cevap üç cümleyi geçmesin"
python C:\agentic-os\skill_learn.py report
```

Sınırı: yalnız Claude'un skill aracıyla açtığı kullanımları görür. `/skill-adi` yazarak başlattıkların sayılmayabilir.

### 3. Haftalık öğrenme

Haftada bir Claude'a şunu yapıştır:

```
arsenal.py status ve skill_learn.py report çalıştır. Bozuk araçları en üste yaz.
Bu hafta düzelttiğim işlerden en çok 5 ders çıkar ve lesson komutuyla kaydet.
Aynı ders üç kez çıktıysa o skill için bir değişiklik öner, eski ve yeni metni yan yana göster.
Ben onaylamadan hiçbir skill'i ve kuralı değiştirme.
```

İki araç Mac ve Linux'ta da çalışır; yolları kendine göre yaz.

## Geliştirenler için

```bash
bash tests/test-windows-tools.sh
```
