#!/bin/bash
# Bu Mac'te kalıcı bir kendinden imzalı kod imzalama sertifikası oluşturur.
# build.sh bunu bulursa uygulamayı onunla imzalar; böylece macOS kamera ve Erişilebilirlik
# izinlerini güncellemeler arasında hatırlar. Bir kez çalıştırman yeterli.
set -euo pipefail
NAME="Notch Island Self-Signed"
KC="$HOME/Library/Keychains/notchisland-signing.keychain-db"

if [ -f "$KC" ] && security find-identity -p codesigning "$KC" | grep -q "$NAME"; then
  echo "Sertifika zaten var: $KC"; exit 0
fi

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
openssl req -x509 -newkey rsa:2048 -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -days 7300 -nodes \
  -subj "/CN=$NAME" \
  -addext "extendedKeyUsage=critical,codeSigning" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "basicConstraints=critical,CA:false"
openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/id.p12" -passout pass:notch -name "$NAME"

[ -f "$KC" ] || security create-keychain -p "" "$KC"
security set-keychain-settings "$KC"
security unlock-keychain -p "" "$KC"
security import "$TMP/id.p12" -k "$KC" -P notch -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "" "$KC" >/dev/null

# codesign'ın bulabilmesi için anahtarlığı arama listesine ekle.
existing=$(security list-keychains -d user | tr -d '"' | xargs)
case "$existing" in *notchisland-signing*) ;; *) security list-keychains -d user -s $existing "$KC" ;; esac
echo "Hazır. Artık ./build.sh bu sertifikayla imzalayacak."
