# Notch Island

MacBook'un çentiğini iPhone'daki Dynamic Island gibi etkileşimli hale getiren küçük bir macOS uygulaması. Swift ve SwiftUI ile yazıldı.

Çentiğin üzerine fareyle gelince aşağı doğru açılır. Kapalıyken de çentiğin iki yanında küçük canlı göstergeler belirir.

## Özellikler

- **🎵 Müzik:** Spotify ve Apple Music'te çalan şarkı, albüm kapağı, ilerleme çubuğu ve oynat/durdur/ileri/geri düğmeleri. Kapalıyken çentiğin yanında kapak ve oynayan ekolayzır çubukları.
- **🔋 Şarj:** kablo takılınca çentiğin yanında pil yüzdesi ve şimşek simgesi.
- **🔊 Ses / ☀️ Parlaklık:** tuşlarla değiştirince çentiğin yanında seviye çubuğu. Açık hâldeyken kaydırıcıyla ayarlanabilir.
- **⏱ Zamanlayıcı:** hazır süreler, duraklatma ve +1 dk ekleme. Çalışırken çentiğin yanında geri sayım görünür.
- **📁 Dosya rafı:** dosyayı çentiğe sürükle, sonra raftan istediğin yere sürükle.
- **📅 Takvim:** yaklaşan etkinlikler.
- **📷 Ayna:** kamerayla hızlıca kendine bakma.

## Gereksinimler

- Çentikli bir MacBook (çentiksiz ekranlarda da ekranın üst ortasında çalışır)
- macOS 14 Sonoma veya üstü
- Xcode ya da Command Line Tools (`xcode-select --install`)

## Kurulum

```bash
git clone https://github.com/furkancelebi06/notch-island.git
cd notch-island
./build.sh
open "build/Notch Island.app"
```

`build.sh` içinde SDK yolu sabit yazılı (`MacOSX26.5.sdk`). Senin bilgisayarında farklıysa `xcrun --show-sdk-path` çıktısıyla değiştirebilirsin.

Menü çubuğundaki kapsül simgesinden **Girişte otomatik başlat** seçeneğini açabilir ya da uygulamadan çıkabilirsin.

## İzinler

İlk kullanımda macOS şu izinleri ister:

| İzin | Neden |
|---|---|
| Otomasyon (Spotify / Müzik) | Çalan şarkıyı okumak ve kontrol etmek |
| Takvim | Yaklaşan etkinlikleri göstermek |
| Kamera | Ayna özelliği |

Spotify bilgisi görünmüyorsa **Sistem Ayarları → Gizlilik ve Güvenlik → Otomasyon** bölümünde Notch Island altındaki kutuları aç.

## Bilinen sınırlamalar

- Ses ve parlaklık tuşlarına basınca macOS'un kendi göstergesi de çıkmaya devam eder.
- Başka uygulamaların bildirimleri gösterilemez, çünkü macOS buna izin vermiyor.
- Parlaklık, macOS'un gizli `DisplayServices` çerçevesiyle okunur. İleride bir macOS güncellemesiyle çalışmayı bırakabilir.
