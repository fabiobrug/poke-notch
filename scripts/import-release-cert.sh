#!/usr/bin/env bash
# CI only: puts the release certificate (scripts/setup-signing.sh) in a keychain of its own
# that exists only while the workflow runs.
#
# Environment: RELEASE_CERT_P12 (base64), RELEASE_CERT_PASSWORD, RUNNER_TEMP
set -euo pipefail
[ "${GITHUB_ACTIONS:-}" = "true" ] || { echo "✗ This only runs on GitHub Actions: it changes the keychain search list."; exit 1; }
: "${RELEASE_CERT_P12:?}" "${RELEASE_CERT_PASSWORD:?}" "${RUNNER_TEMP:?}"

KEYCHAIN="$RUNNER_TEMP/pokenotch-release.keychain-db"
P12="$RUNNER_TEMP/pokenotch-release.p12"
trap 'rm -f "${P12:?}"' EXIT
umask 077
PASSWORD="$(/usr/bin/openssl rand -hex 24)"
printf '%s' "$RELEASE_CERT_P12" | base64 --decode > "$P12"
security create-keychain -p "$PASSWORD" "$KEYCHAIN"
security set-keychain-settings -lut 7200 "$KEYCHAIN"
security unlock-keychain -p "$PASSWORD" "$KEYCHAIN"
security import "$P12" -k "$KEYCHAIN" -P "$RELEASE_CERT_PASSWORD" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$PASSWORD" "$KEYCHAIN" >/dev/null
security list-keychains -d user -s "$KEYCHAIN" $(security list-keychains -d user | tr -d '"')
echo "▸ The release certificate is ready"
