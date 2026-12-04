# Notch Island

MacBook'un çentiğini iPhone'daki Dynamic Island gibi etkileşimli hale getiren küçük bir macOS uygulaması. Swift ve SwiftUI ile yazıldı.

Çentiğin üzerine fareyle gelince aşağı doğru açılır. Kapalıyken de çentiğin iki yanında küçük canlı göstergeler belirir.

## Özellikler

- **🎵 Müzik:** Spotify, Apple Music, YouTube Music, Safari, Chrome, VLC… sistemde ne çalıyorsa: şarkı, kapak, ilerleme çubuğu ve oynat/durdur/ileri/geri. Kapalıyken çentiğin yanında kapak ve oynayan ekolayzır çubukları.
- **☀️ Parlaklık ve ses:** ekran parlaklığı, **klavye ışığı**, **harici monitör parlaklığı** (DDC destekli monitörlerde) ve ses kaydırıcıları. Tuşlarla değiştirince çentiğin yanında seviye çubuğu.
- **🖥 Sistem:** anlık CPU ve GPU kullanımı, son 60 saniyenin grafiği, çekirdek başına yük ve bellek kullanımı.
- **⏱ Zamanlayıcı ve kronometre:** hazır süreler, duraklatma, +1 dk; kronometrede tur kaydı. Çalışırken çentiğin yanında süre görünür.
- **🔋 Cihaz pilleri:** Mac, AirPods (kulaklıklar ve kutu), Magic Mouse / Keyboard / Trackpad ve pil bilgisi veren diğer Bluetooth aygıtları.
- **📅 Takvim:** yaklaşan etkinlikler.
- **📷 Ayna:** kamerayla hızlıca kendine bakma.
- **🖐 Kısayol menüsü:** trackpad'e dört parmakla dokununca imlecin yanında dairesel menü açılır: önceki/sonraki şarkı, ekran görüntüsü, renk seçici (HEX kodu panoya kopyalanır) ve İndirilenler klasörü. İmleci dilime götürüp tıkla, kapatmak için Esc ya da dışarı tıkla.
- **🛑 ⌘Q koruması:** yanlışlıkla ⌘Q'ya basınca uygulama kapanmaz; çıkmak için ⌘Q'ya basılı tutman gerekir (varsayılan 3 sn). Basılı tutarken çentikte ilerleme çubuğu dolar.
- **💧 Liquid Glass:** macOS 26 Tahoe'da açılan ada cam görünümündedir.
- **⚙️ Ayarlar:** adada hangi bölümlerin ve hangi göstergelerin görüneceğini kendin seç. Çentikteki ⚙️ simgesinden ya da menü çubuğundaki kapsül simgesinden açılır.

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

İzinlerin (kamera, Erişilebilirlik) her derlemede yeniden istenmemesi için bir kez `Tools/setup_signing.sh` çalıştır: bu Mac'te kendinden imzalı bir sertifika oluşturur ve `build.sh` uygulamayı onunla imzalar. Sertifika yoksa geçici (ad-hoc) imza kullanılır.

`build.sh`, derleyiciyle uyumlu olan SDK'yı kendisi bulur. Belirli bir SDK kullanmak istersen: `SDK=/yol/MacOSX.sdk ./build.sh`.

## İzinler

İlk kullanımda macOS şu izinleri ister:

| İzin | Neden |
|---|---|
| Otomasyon (Spotify / Müzik) | Yalnızca yedek yöntem devreye girerse: çalan şarkıyı okumak |
| Takvim | Yaklaşan etkinlikleri göstermek |
| Kamera | Ayna özelliği |
| Erişilebilirlik | ⌘Q koruması (klavyeyi dinlemek için) |

⌘Q koruması çalışmıyorsa **Sistem Ayarları → Gizlilik ve Güvenlik → Erişilebilirlik** bölümünde Notch Island'ı aç. İzin yoksa menü çubuğundaki kapsül simgesinde de "⌘Q koruması için izin ver" satırı görünür.

1.1.1 sürümünden itibaren uygulama sabit bir sertifikayla imzalanıyor, bu yüzden kamera ve Erişilebilirlik izinleri güncellemelerde korunuyor. 1.1.1'e geçerken bu izinleri **bir kez** yeniden vermen gerekir. Listede Notch Island **açık görünüyor ama koruma yine de çalışmıyorsa** bu, eski sürümden kalan kayıttır: menü çubuğundaki kapsül simgesinden **"⌘Q koruması için izin ver…"** seçeneğine bas. Uygulama eski kaydı kendisi silip yeni izin ister. Elle yapmak istersen Terminal'de `tccutil reset Accessibility com.local.notchisland` çalıştırıp izni yeniden ver.

## Bilinen sınırlamalar

- Müzik bilgisi macOS'un gizli `MediaRemote` çerçevesinden okunur (uygulamanın içindeki küçük bir yardımcı `/usr/bin/perl` üzerinden çalışır). Çalışmazsa Spotify ve Apple Music için AppleScript'e geri döner.
- Klavye ışığı (`CoreBrightness`) ve harici monitör parlaklığı (DDC/CI) gizli arayüzlerle ayarlanır. Bazı monitörler DDC desteklemez; özellikle bazı Mac'lerin dahili HDMI girişinde çalışmayabilir.
- Ses ve parlaklık tuşlarına basınca macOS'un kendi göstergesi de çıkmaya devam eder.
- Dört parmak algılama, macOS'un gizli `MultitouchSupport` çerçevesini kullanır. İleride bir macOS güncellemesiyle çalışmayı bırakabilir.
- Başka uygulamaların bildirimleri gösterilemez, çünkü macOS buna izin vermiyor.
- Parlaklık, macOS'un gizli `DisplayServices` çerçevesiyle okunur. İleride bir macOS güncellemesiyle çalışmayı bırakabilir.
