#!/bin/bash
# Создаёт самоподписанный code-signing сертификат и кладёт его в login Keychain.
# CN фиксирован: designated requirement стабилен между пересборками.
set -u
CN="Apple Distribution: trustd-helper"
KC="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -v -p codesigning 2>/dev/null | grep -q "trustd-helper"; then
  echo "identity present"
  exit 0
fi

TMP=$(mktemp -d)
openssl req -x509 -newkey rsa:2048 -nodes -keyout "$TMP/key.pem" -out "$TMP/cert.pem" \
  -days 3650 -subj "/CN=$CN" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" \
  -addext "basicConstraints=critical,CA:false" 2>/dev/null || exit 1
openssl pkcs12 -export -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1 -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$TMP/id.p12" \
  -passout pass:trustd 2>/dev/null || exit 1

security import "$TMP/id.p12" -k "$KC" -P trustd -T /usr/bin/codesign -T /usr/bin/security 2>/dev/null || exit 1
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k trustd "$KC" >/dev/null 2>&1 || true
rm -rf "$TMP"

if security find-identity -v -p codesigning 2>/dev/null | grep -q "trustd-helper"; then
  echo "identity created"
else
  echo "identity import failed"
  exit 1
fi
