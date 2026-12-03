#!/usr/bin/env bash
# One time: creates the certificate that signs PokeNotch's releases and stores it, all on
# its own. Running it again is safe: an existing certificate is never replaced.
#
# Every release signed with the same certificate is the same app to macOS, so permissions
# such as Input Monitoring (typing EXP) survive an update. It's self-signed: it doesn't
# replace an Apple Developer ID, and macOS still asks for "Open Anyway" on first install.
#
#   - The certificate and its private key stay in this Mac's login Keychain ("PokeNotch
#     Release"). That's the copy to keep if you move to another Mac.
#   - A copy goes to the repository's secrets on GitHub (RELEASE_CERT_P12 and
#     RELEASE_CERT_PASSWORD), where only workflows of the repository can use it.
#   - Its fingerprint goes to scripts/release-cert-sha1.txt, to be committed. It isn't secret.
#
# The private key is never printed. Losing every copy means everyone has to allow typing
# once more on the next version.
set -euo pipefail
cd "$(dirname "$0")/.."

REPO="${POKENOTCH_REPO:-kizzcross/poke-notch}"
NAME="PokeNotch Release"
FINGERPRINT_FILE="scripts/release-cert-sha1.txt"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
OPENSSL=/usr/bin/openssl

command -v gh >/dev/null || { echo "✗ Install the GitHub CLI first: brew install gh"; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "✗ Sign in to GitHub first: gh auth login"; exit 1; }

secrets="$(gh secret list --repo "$REPO" | cut -f1)"
have_secret() { printf '%s\n' "$secrets" | grep -qx "$1"; }

if [ -s "$FINGERPRINT_FILE" ]; then
  if have_secret RELEASE_CERT_P12 && have_secret RELEASE_CERT_PASSWORD; then
    echo "✓ Already set up. Nothing was changed."
    exit 0
  fi
  echo "✗ $FINGERPRINT_FILE is set, but GitHub doesn't have the certificate."
  echo "  Export \"$NAME\" from Keychain Access on the Mac that has it and store it again."
  echo "  A new certificate would make everyone allow typing once more."
  exit 1
fi
if have_secret RELEASE_CERT_P12 || security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "✗ There's already a \"$NAME\" certificate, but no $FINGERPRINT_FILE. Nothing was changed."
  exit 1
fi

umask 077
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK:?}"' EXIT
cat > "$WORK/cert.conf" <<CONF
[ req ]
distinguished_name = dn
x509_extensions = v3
prompt = no
[ dn ]
CN = $NAME
[ v3 ]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
basicConstraints = critical, CA:false
CONF

echo "▸ Creating the certificate…"
"$OPENSSL" req -x509 -newkey rsa:2048 -nodes -keyout "$WORK/key" -out "$WORK/crt" -days 9125 -config "$WORK/cert.conf" 2>/dev/null
"$OPENSSL" rand -hex 24 | tr -d '\n' > "$WORK/pass"
"$OPENSSL" pkcs12 -export -inkey "$WORK/key" -in "$WORK/crt" -out "$WORK/release.p12" -passout "file:$WORK/pass" -name "$NAME"
FINGERPRINT="$("$OPENSSL" x509 -in "$WORK/crt" -noout -fingerprint -sha1 | sed 's/.*=//' | tr -d ':\n' | tr 'A-F' 'a-f')"

echo "▸ Keeping it in this Mac's Keychain…"
security import "$WORK/release.p12" -k "$KEYCHAIN" -P "$(cat "$WORK/pass")" -T /usr/bin/codesign >/dev/null

echo "▸ Storing it on GitHub…"
base64 -i "$WORK/release.p12" | gh secret set RELEASE_CERT_P12 --repo "$REPO" >/dev/null
gh secret set RELEASE_CERT_PASSWORD --repo "$REPO" < "$WORK/pass" >/dev/null

printf '%s\n' "$FINGERPRINT" > "$FINGERPRINT_FILE"
echo "✓ Releases have a fixed signature now. Fingerprint: $FINGERPRINT"
echo "  Commit $FINGERPRINT_FILE."
