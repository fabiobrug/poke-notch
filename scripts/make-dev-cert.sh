#!/usr/bin/env bash
# Creates a self-signed "PokeNotch Dev" code-signing certificate in the login
# keychain, so dev builds have a STABLE identity and macOS keeps the Input
# Monitoring (TCC) grant across rebuilds. Run once. Safe to re-run (idempotent-ish).
set -euo pipefail

NAME="PokeNotch Dev"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if security find-identity -p codesigning 2>/dev/null | grep -q "$NAME"; then
  echo "✓ '$NAME' already present."
  exit 0
fi

cat > "$TMP/cert.conf" <<'EOF'
[ req ]
distinguished_name = dn
x509_extensions = v3
prompt = no
[ dn ]
CN = PokeNotch Dev
[ v3 ]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
basicConstraints = critical, CA:false
EOF

openssl req -x509 -newkey rsa:2048 -nodes -keyout "$TMP/k.key" -out "$TMP/c.crt" -days 3650 -config "$TMP/cert.conf"
# -legacy: Apple's `security` can't verify OpenSSL 3's default PKCS12 MAC.
openssl pkcs12 -export -legacy -inkey "$TMP/k.key" -in "$TMP/c.crt" -out "$TMP/id.p12" -passout pass:pokenotch -name "$NAME"
security import "$TMP/id.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P pokenotch -T /usr/bin/codesign -A

echo "✓ Imported '$NAME'. It is self-signed (untrusted by Gatekeeper) — that's fine"
echo "  for local dev; it only provides a stable identity for TCC."
