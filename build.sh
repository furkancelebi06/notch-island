#!/bin/bash
# Notch Island'ı derler ve build/Notch Island.app paketini oluşturur.
# Kullanım: ./build.sh          → derler
#           ./build.sh --zip    → derler ve paylaşmak için build/NotchIsland.zip oluşturur
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Notch Island.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

compile() {
  swiftc -O -swift-version 5 \
    -target arm64-apple-macosx14.0 \
    -sdk "$1" \
    -module-name NotchIsland \
    $(find Sources -name '*.swift') \
    -o "$APP/Contents/MacOS/NotchIsland"
}

# Önce varsayılan SDK'yı dene; derleyiciyle uyumsuzsa diğer kurulu SDK'ları sırayla dene.
SDKS=()
[ -n "${SDK:-}" ] && SDKS+=("$SDK")
SDKS+=("$(xcrun --show-sdk-path)")
for s in $(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX[0-9]*.sdk 2>/dev/null | sort -rV); do SDKS+=("$s"); done

LOG="$(mktemp)"
built=0
for s in "${SDKS[@]}"; do
  if compile "$s" 2>"$LOG"; then built=1; echo "SDK: $s"; break; fi
done
if [ $built -eq 0 ]; then cat "$LOG"; echo "Derleme başarısız."; exit 1; fi

# "Şu an çalan" yardımcısı (YouTube Music, tarayıcılar vb. için). perl içinde çalıştığı için arm64e de gerekir.
clang -dynamiclib -fobjc-arc -arch arm64 -arch arm64e -isysroot "$s" -mmacosx-version-min=14.0 \
  -framework Foundation Helper/NowPlaying.m -o "$APP/Contents/Resources/NowPlaying.dylib"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# İmza: "Notch Island Self-Signed" sertifikası varsa onunla imzala (Tools/setup_signing.sh oluşturur).
# Sabit bir sertifikayla imzalanınca macOS izinleri (kamera, Erişilebilirlik) güncellemelerde korunur;
# geçici (ad-hoc) imzada her derleme yeni bir uygulama sayılır ve izinler yeniden istenir.
KC="$HOME/Library/Keychains/notchisland-signing.keychain-db"
IDENTITY=""
if [ -f "$KC" ]; then
  security unlock-keychain -p "" "$KC" 2>/dev/null || true
  IDENTITY=$(security find-identity -p codesigning "$KC" 2>/dev/null | awk '/Notch Island Self-Signed/ {print $2; exit}')
fi
SIGN="${IDENTITY:--}"
[ "$SIGN" = "-" ] && echo "Uyarı: kalıcı imza sertifikası yok, geçici imza kullanılıyor (izinler her derlemede yeniden istenir). Tools/setup_signing.sh ile oluşturabilirsin."
codesign --force --sign "$SIGN" "$APP/Contents/Resources/NowPlaying.dylib"
codesign --force --deep --sign "$SIGN" "$APP"
echo "Hazır: $(pwd)/$APP"

if [ "${1:-}" = "--zip" ]; then
  rm -f build/NotchIsland.zip
  ditto -c -k --keepParent "$APP" build/NotchIsland.zip
  echo "Zip: $(pwd)/build/NotchIsland.zip"
fi
