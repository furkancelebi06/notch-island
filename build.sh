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

cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --deep --sign - "$APP"
echo "Hazır: $(pwd)/$APP"

if [ "${1:-}" = "--zip" ]; then
  rm -f build/NotchIsland.zip
  ditto -c -k --keepParent "$APP" build/NotchIsland.zip
  echo "Zip: $(pwd)/build/NotchIsland.zip"
fi
