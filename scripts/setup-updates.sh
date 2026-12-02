#!/usr/bin/env bash
# One time: creates the key that signs PokeNotch's updates and stores it, all on its own.
# Running it again is safe: an existing key is never replaced.
#
#   - The private key is made by Sparkle's own tool and kept in this Mac's Keychain
#     (account "pokenotch"). That's the copy to keep if you move to another Mac.
#   - A copy goes to the repository's secrets on GitHub (SPARKLE_PRIVATE_KEY), where only
#     the release workflow can use it. Nobody can read it back from there.
#   - The public key goes to scripts/update-public-key.txt, to be committed. It isn't secret.
#
# The private key is never printed. Losing every copy means everyone has to install the
# next version by hand once.
set -euo pipefail
cd "$(dirname "$0")/.."

REPO="${POKENOTCH_REPO:-kizzcross/poke-notch}"
ACCOUNT="pokenotch"
SECRET="SPARKLE_PRIVATE_KEY"
KEY_FILE="scripts/update-public-key.txt"

command -v gh >/dev/null || { echo "✗ Install the GitHub CLI first: brew install gh"; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "✗ Sign in to GitHub first: gh auth login"; exit 1; }

TOOL=""
for dir in build/DerivedData build/DerivedData-release; do
  candidate="$dir/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys"
  if [ -x "$candidate" ]; then TOOL="$candidate"; break; fi
done
if [ -z "$TOOL" ]; then
  echo "▸ Fetching Sparkle's tools…"
  xcodebuild -resolvePackageDependencies -project PokeNotch.xcodeproj -scheme PokeNotch \
    -derivedDataPath build/DerivedData >/dev/null
  TOOL="build/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_keys"
fi

COMMITTED=""
[ -s "$KEY_FILE" ] && COMMITTED="$(tr -d '[:space:]' < "$KEY_FILE")"

if PUBLIC="$("$TOOL" --account "$ACCOUNT" -p 2>/dev/null)" && [ -n "$PUBLIC" ]; then
  echo "▸ This Mac already has the key"
elif [ -n "$COMMITTED" ]; then
  echo "✗ $KEY_FILE is already set, but its private key isn't in this Mac's Keychain."
  echo "  Run this on the Mac that has it. A new key would cut off everyone who already updates with the old one."
  exit 1
else
  echo "▸ Creating the key…"
  "$TOOL" --account "$ACCOUNT" >/dev/null
  PUBLIC="$("$TOOL" --account "$ACCOUNT" -p)"
fi
PUBLIC="$(printf '%s' "$PUBLIC" | tr -d '[:space:]')"
if [ -n "$COMMITTED" ] && [ "$COMMITTED" != "$PUBLIC" ]; then
  echo "✗ The key in this Mac's Keychain isn't the one in $KEY_FILE. Nothing was changed."
  exit 1
fi

if gh secret list --repo "$REPO" | cut -f1 | grep -qx "$SECRET"; then
  echo "▸ GitHub already has it"
else
  echo "▸ Storing it on GitHub…"
  umask 077
  WORK="$(mktemp -d)"
  trap 'rm -rf "$WORK"' EXIT
  "$TOOL" --account "$ACCOUNT" -x "$WORK/key" >/dev/null
  gh secret set "$SECRET" --repo "$REPO" < "$WORK/key" >/dev/null
  rm -f "$WORK/key"
fi

printf '%s\n' "$PUBLIC" > "$KEY_FILE"
echo "✓ Automatic updates are ready. Public key: $PUBLIC"
echo "  Commit $KEY_FILE if it changed. From the next release on, everyone updates with one click."
