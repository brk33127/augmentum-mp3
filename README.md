# Augmentum MP3

YouTube linkini yapıştır, sesi en yüksek kalitede (320 kbps) MP3 olarak indir. Kapak resmi ve şarkı bilgileri dosyaya eklenir.

Tamamen kendi bilgisayarında çalışır: hiçbir sunucuya veya üçüncü taraf siteye veri gönderilmez.

## Gereksinimler (Windows)

```powershell
winget install yt-dlp.yt-dlp
winget install Gyan.FFmpeg
```

## Kullanım

1. `baslat.bat` dosyasına çift tıkla.
2. Tarayıcıda `http://localhost:8765` kendiliğinden açılır.
3. Linki yapıştır, **İndir**'e bas. MP3 İndirilenler klasörüne gelir.

Siyah pencere açık kaldığı sürece araç çalışır, kapatınca durur.

## Dosyalar

| Dosya | Görevi |
|---|---|
| `baslat.bat` | Aracı başlatır |
| `server.ps1` | Yerel sunucu: yt-dlp ile indirir, ffmpeg ile MP3'e çevirir |
| `index.html` | Tarayıcıda açılan arayüz |

## Güvenlik

- Sunucu yalnızca `localhost` üzerinden dinler, ağdaki diğer cihazlar erişemez.
- Başka web sitelerinin bu yerel sunucuyu kullanması engellenir (Host, Origin ve Sec-Fetch-Site kontrolleri, özel başlık zorunluluğu).
- Sadece `youtube.com` / `youtu.be` linkleri kabul edilir; link, komut satırı seçeneği olarak yorumlanamayacak şekilde yt-dlp'ye iletilir.
- Sayfa, sıkı bir Content-Security-Policy ile sunulur.

## Sorun giderme

İndirme birden çalışmaz olursa genelde yt-dlp'yi güncellemek çözer:

```powershell
winget upgrade yt-dlp.yt-dlp
```

## Not

Yalnızca indirme hakkına sahip olduğun içerikler için ve kişisel kullanım amacıyla kullan. YouTube Kullanım Şartları'na ve telif haklarına uymak kullanıcının sorumluluğundadır.
