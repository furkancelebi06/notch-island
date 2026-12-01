#!/bin/bash
# Notch Island'ı derler ve build/Notch Island.app paketini oluşturur.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Notch Island.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -swift-version 5 \
  -target arm64-apple-macosx14.0 \
  -sdk /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk \
  -module-name NotchIsland \
  $(find Sources -name '*.swift') \
  -o "$APP/Contents/MacOS/NotchIsland"

cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --deep --sign - "$APP"

echo "Hazır: $(pwd)/$APP"
