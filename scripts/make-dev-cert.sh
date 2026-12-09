#!/bin/zsh
# Create a self-signed code-signing identity "iWM Dev" in the login keychain.
#
# Why: macOS ties privacy grants (Accessibility, Screen Recording) to an app's signing identity.
# Ad-hoc signatures change on every rebuild, which resets the grant. A stable identity keeps it.
#
# Run once. Trusting the certificate for code signing asks for your login password.
# Remove later with: security delete-identity -c "iWM Dev"
set -euo pipefail

NAME="iWM Dev"
if security find-identity -v -p codesigning | grep -q "\"$NAME\""; then
    echo "Identity \"$NAME\" already present."
    exit 0
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat > "$tmp/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
EOF

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$tmp/key.pem" -out "$tmp/cert.pem" -config "$tmp/cert.cnf"

# -legacy: the macOS keychain cannot read the PKCS#12 encryption OpenSSL 3+ uses by default.
pass=$(openssl rand -hex 16)
openssl pkcs12 -export -legacy -inkey "$tmp/key.pem" -in "$tmp/cert.pem" \
    -name "$NAME" -out "$tmp/id.p12" -passout "pass:$pass"

security import "$tmp/id.p12" -k ~/Library/Keychains/login.keychain-db \
    -P "$pass" -T /usr/bin/codesign
security add-trusted-cert -r trustRoot -p codeSign \
    -k ~/Library/Keychains/login.keychain-db "$tmp/cert.pem"

security find-identity -v -p codesigning | grep "\"$NAME\""
