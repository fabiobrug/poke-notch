#!/usr/bin/env bash
# Builds a Release PokeNotch.app (Apple Silicon + Intel) and packages it for download:
#
#   build/release/PokeNotch.dmg     drag-to-Applications disk image
#   build/release/PokeNotch.zip     the same app, zipped
#   build/release/SHA256SUMS.txt    checksums of both
#
# The file names never carry the version, so one link always serves the newest release:
#   https://github.com/kizzcross/poke-notch/releases/latest/download/PokeNotch.dmg
# The GitHub Release workflow (.github/workflows/release.yml) runs this script.
#
# Environment (all optional):
#   VERSION=1.2.0                 CFBundleShortVersionString (default: the project's MARKETING_VERSION)
#   BUILD_NUMBER=42               CFBundleVersion (default: the project's CURRENT_PROJECT_VERSION)
#   POKENOTCH_UPDATES=1           turn on automatic updates in this build (releases only)
#   POKENOTCH_SIGN_IDENTITY=...   codesign identity. Default: "PokeNotch Dev" when that cert is
#                                 in the keychain (scripts/make-dev-cert.sh), otherwise ad-hoc.
#   POKENOTCH_CERT_SHA1=...       stop unless the app is signed with this certificate (releases):
#                                 another one, or none, would cost everyone their permissions
#
# There's no Apple Developer ID yet, so the app isn't notarized and macOS asks the user to
# allow it on first open. See docs/RELEASING.md.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG=Release
DERIVED="build/DerivedData-release"
OUT="build/release"
APP="$DERIVED/Build/Products/$CONFIG/PokeNotch.app"
IDENTITY="${POKENOTCH_SIGN_IDENTITY:-PokeNotch Dev}"
LOG="$OUT/xcodebuild.log"

rm -rf "$OUT"
mkdir -p "$OUT"

OVERRIDES=()
[ -n "${VERSION:-}" ] && OVERRIDES+=("MARKETING_VERSION=$VERSION")
[ -n "${BUILD_NUMBER:-}" ] && OVERRIDES+=("CURRENT_PROJECT_VERSION=$BUILD_NUMBER")

echo "▸ Building $CONFIG (arm64 + x86_64)…"
# `${OVERRIDES[@]+…}` keeps bash 3.2 (macOS's /bin/bash) happy when the array is empty under `set -u`.
if ! xcodebuild -project PokeNotch.xcodeproj -scheme PokeNotch -configuration "$CONFIG" \
  -destination 'generic/platform=macOS' -derivedDataPath "$DERIVED" \
  ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM="" \
  ${OVERRIDES[@]+"${OVERRIDES[@]}"} \
  clean build >"$LOG" 2>&1; then
  grep -E "error:" "$LOG" | head -40 || tail -40 "$LOG"
  echo "✗ Build failed. Full log: $LOG"
  exit 1
fi
[ -d "$APP" ] || { echo "✗ Build finished but there's no app at $APP"; exit 1; }

SHORT="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist")"
echo "  PokeNotch $SHORT ($BUILD), $(lipo -archs "$APP/Contents/MacOS/PokeNotch")"

# Automatic updates: only release builds know where to look and whose signature to trust.
if [ "${POKENOTCH_UPDATES:-}" = "1" ]; then
  KEY_FILE="scripts/update-public-key.txt"
  [ -s "$KEY_FILE" ] || { echo "✗ There's no $KEY_FILE. Run scripts/setup-updates.sh first."; exit 1; }
  PUBLIC_KEY="$(tr -d '[:space:]' < "$KEY_FILE")"
  REPO_SLUG="${POKENOTCH_REPO:-kizzcross/poke-notch}"
  PLIST="$APP/Contents/Info.plist"
  set_key() { /usr/libexec/PlistBuddy -c "Delete :$1" "$PLIST" >/dev/null 2>&1 || true; /usr/libexec/PlistBuddy -c "Add :$1 $2 $3" "$PLIST"; }
  set_key SUFeedURL string "https://github.com/$REPO_SLUG/releases/latest/download/appcast.xml"
  set_key SUPublicEDKey string "$PUBLIC_KEY"
  # Nothing is unpacked before its signature checks out, and nothing installs without a click.
  set_key SUVerifyUpdateBeforeExtraction bool true
  set_key SUAllowsAutomaticUpdates bool false
  echo "▸ Automatic updates are on in this build"
fi

# Apple Silicon refuses to run unsigned code, so the bundle is always signed: with the
# stable dev identity when it's there (keeps the Input Monitoring grant across updates),
# otherwise ad-hoc.
if security find-identity -p codesigning 2>/dev/null | grep -q "$IDENTITY"; then
  SIGN="$IDENTITY"
  echo "▸ Signing with '$IDENTITY'…"
else
  SIGN="-"
  echo "▸ Signing ad-hoc ('$IDENTITY' isn't in the keychain)…"
fi
codesign --force --deep --timestamp=none --sign "$SIGN" "$APP"
codesign --verify --deep --strict --all-architectures "$APP"
if [ -n "${POKENOTCH_CERT_SHA1:-}" ]; then
  codesign -d -r- "$APP" 2>/dev/null | grep -qi "certificate leaf = H\"$POKENOTCH_CERT_SHA1\"" \
    || { echo "✗ The app isn't signed with the release certificate ($POKENOTCH_CERT_SHA1)."; exit 1; }
  echo "▸ Signed with the release certificate"
fi

echo "▸ Zipping…"
ditto -c -k --keepParent "$APP" "$OUT/PokeNotch.zip"

echo "▸ Creating the disk image…"
# The pretty window (background, icon layout, volume icon) comes from dmgbuild,
# which writes Finder's layout itself: no Finder/AppleScript, so it works on CI
# too. It's installed once into a local venv; without it (offline), a plain image.
DMGBUILD=""
if command -v dmgbuild >/dev/null 2>&1; then
  DMGBUILD="$(command -v dmgbuild)"
else
  VENV="build/dmgbuild-venv"
  if [ ! -x "$VENV/bin/dmgbuild" ]; then
    python3 -m venv "$VENV" >/dev/null 2>&1 && "$VENV/bin/pip" install -q "dmgbuild>=1.6,<2" >/dev/null 2>&1 || true
  fi
  [ -x "$VENV/bin/dmgbuild" ] && DMGBUILD="$VENV/bin/dmgbuild"
fi

built=false
if [ -n "$DMGBUILD" ]; then
  # hdiutil sometimes fails with "Resource busy" on CI runners; a retry clears it.
  for attempt in 1 2 3; do
    if "$DMGBUILD" -s scripts/dmg/dmgbuild-settings.py -D app="$APP" \
         -D background="scripts/dmg/background.tiff" PokeNotch "$OUT/PokeNotch.dmg" >/dev/null; then
      built=true
      break
    fi
    echo "  dmgbuild failed, retrying…"
    sleep 5
  done
fi
if [ "$built" != true ]; then
  echo "⚠︎ dmgbuild unavailable: making a plain disk image"
  STAGE="$(mktemp -d)"
  trap 'rm -rf "$STAGE"' EXIT
  cp -R "$APP" "$STAGE/PokeNotch.app"
  ln -s /Applications "$STAGE/Applications"
  for attempt in 1 2 3; do
    if hdiutil create -volname "PokeNotch" -srcfolder "$STAGE" -ov -format UDZO "$OUT/PokeNotch.dmg" >/dev/null; then
      break
    fi
    [ "$attempt" = 3 ] && { echo "✗ hdiutil failed 3 times"; exit 1; }
    echo "  hdiutil failed, retrying…"
    sleep 5
  done
fi

(cd "$OUT" && shasum -a 256 PokeNotch.dmg PokeNotch.zip > SHA256SUMS.txt)

echo "✓ PokeNotch $SHORT is ready:"
ls -lh "$OUT"/PokeNotch.dmg "$OUT"/PokeNotch.zip
