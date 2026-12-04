# Notch Island

MacBook'un çentiğini iPhone'daki Dynamic Island gibi etkileşimli hale getiren küçük bir macOS uygulaması. Swift ve SwiftUI ile yazıldı.

Çentiğin üzerine fareyle gelince aşağı doğru açılır. Kapalıyken de çentiğin iki yanında küçük canlı göstergeler belirir.

## Özellikler

- **🎵 Müzik:** Spotify ve Apple Music'te çalan şarkı, albüm kapağı, ilerleme çubuğu ve oynat/durdur/ileri/geri düğmeleri. Kapalıyken çentiğin yanında kapak ve oynayan ekolayzır çubukları.
- **🔋 Şarj:** kablo takılınca çentiğin yanında pil yüzdesi ve şimşek simgesi.
- **🔊 Ses / ☀️ Parlaklık:** tuşlarla değiştirince çentiğin yanında seviye çubuğu. Açık hâldeyken kaydırıcıyla ayarlanabilir.
- **⏱ Zamanlayıcı:** hazır süreler, duraklatma ve +1 dk ekleme. Çalışırken çentiğin yanında geri sayım görünür.
- **🖥 Sistem:** anlık CPU ve GPU kullanımı, son 60 saniyenin grafiği, çekirdek başına yük ve bellek kullanımı.
- **🖐 Kısayol menüsü:** trackpad'e dört parmakla dokununca imlecin yanında dairesel menü açılır: önceki/sonraki şarkı, ekran görüntüsü, renk seçici (HEX kodu panoya kopyalanır) ve İndirilenler klasörü. İmleci dilime götürüp tıkla, kapatmak için Esc ya da dışarı tıkla. Menü çubuğundan kapatılabilir.
- **📅 Takvim:** yaklaşan etkinlikler.
- **📷 Ayna:** kamerayla hızlıca kendine bakma.

## Gereksinimler

- Apple Silicon (M1, M2, M3, M4…) işlemcili bir Mac. Çentikli MacBook'ların hepsi zaten böyle.
- macOS 14 Sonoma veya üstü
- Çentiksiz bir Mac'te de çalışır, ekranın üst ortasında görünür.

## Kurulum (kolay yol)

1. **[Buradan NotchIsland.zip dosyasını indir](https://github.com/furkancelebi06/notch-island/releases/latest/download/NotchIsland.zip)**
2. İndirilenler klasöründe zip'e çift tıkla. İçinden **Notch Island** uygulaması çıkar.
3. **Notch Island**'ı **Uygulamalar (Applications)** klasörüne sürükle.
4. Uygulamaya çift tıklayıp aç.

### "Açılamıyor" / "Apple doğrulayamadı" uyarısı çıkarsa

Uygulama Apple'a ücretli geliştirici hesabıyla imzalatılmadığı için macOS ilk açılışta uyarı verir. Bu normal, iki yoldan biriyle açabilirsin:

**Yol 1: Ayarlardan izin ver**
1. Uyarıda **Bitti**'ye bas (Çöp Sepeti'ne taşıma!).
2. **Sistem Ayarları → Gizlilik ve Güvenlik** bölümüne git.
3. En aşağıda *"Notch Island" engellendi* yazısının yanındaki **Yine de Aç** düğmesine bas ve şifreni gir.
4. Uygulamayı tekrar aç, çıkan pencerede yine **Aç** de.

**Yol 2: Terminal ile (tek satır)**

Terminal'i aç, aşağıdaki satırı yapıştır ve Enter'a bas:

```bash
xattr -dr com.apple.quarantine "/Applications/Notch Island.app" && open "/Applications/Notch Island.app"
```

### Açıldı mı?

- Uygulamanın Dock'ta simgesi olmaz, bu normal.
- Fareyi **çentiğin üzerine** götür, aşağı doğru açılacak.
- Menü çubuğunda bir **kapsül simgesi** belirir. Buradan **Girişte otomatik başlat** seçeneğini açabilir ya da uygulamadan çıkabilirsin.

## Kaynak koddan derleme (geliştiriciler için)

Command Line Tools gerekir (`xcode-select --install`).

```bash
git clone https://github.com/furkancelebi06/notch-island.git
cd notch-island
./build.sh            # build/Notch Island.app oluşturur
./build.sh --zip      # ayrıca paylaşılabilir build/NotchIsland.zip oluşturur
```

`build.sh`, derleyiciyle uyumlu olan SDK'yı kendisi bulur. Belirli bir SDK kullanmak istersen: `SDK=/yol/MacOSX.sdk ./build.sh`.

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
- Dört parmak algılama, macOS'un gizli `MultitouchSupport` çerçevesini kullanır. İleride bir macOS güncellemesiyle çalışmayı bırakabilir.
- Başka uygulamaların bildirimleri gösterilemez, çünkü macOS buna izin vermiyor.
- Parlaklık, macOS'un gizli `DisplayServices` çerçevesiyle okunur. İleride bir macOS güncellemesiyle çalışmayı bırakabilir.
