#!/bin/zsh
# Make a self-signed code-signing certificate in the login keychain, once per Mac.
# build-app.sh signs with it when present. macOS then remembers Lectern by this
# certificate, not by the binary's hash, so a keychain "Always Allow" (Brave Safe
# Storage) survives rebuilds.
#
# Usage: tools/make-signing-cert.sh
set -euo pipefail

NAME="Lectern Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "\"$NAME\" is already in the login keychain."
  exit 0
fi

DIR=$(mktemp -d)
trap 'rm -rf "$DIR"' EXIT

# The system LibreSSL writes a PKCS#12 file that `security import` reads.
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -subj "/CN=$NAME" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" \
  -addext "basicConstraints=critical,CA:false" \
  -keyout "$DIR/key.pem" -out "$DIR/cert.pem" 2>/dev/null
PASS=$(uuidgen)
/usr/bin/openssl pkcs12 -export -inkey "$DIR/key.pem" -in "$DIR/cert.pem" \
  -name "$NAME" -passout "pass:$PASS" -out "$DIR/identity.p12"

# -T lets codesign use the private key without asking.
security import "$DIR/identity.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign
echo "Added \"$NAME\" to the login keychain."
