#!/usr/bin/env bash
# Builds a Release .app and packages it into a distributable .dmg (drag-to-Applications).
#
# Signing: uses the local "PokeNotch Dev" self-signed cert if present (runs locally,
# but other Macs will show a Gatekeeper prompt). For clean distribution, sign with a
# Developer ID Application cert and notarize (see docs/RELEASE.md).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CONFIG=Release
DERIVED="build/DerivedData"
APP="$DERIVED/Build/Products/$CONFIG/PokeNotch.app"
IDENTITY="${POKENOTCH_SIGN_IDENTITY:-PokeNotch Dev}"

echo "▸ Building $CONFIG…"
xcodebuild -project PokeNotch.xcodeproj -scheme PokeNotch -configuration "$CONFIG" \
  -destination 'platform=macOS' -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM="" build \
  | grep -E "error:|BUILD SUCCEEDED|BUILD FAILED" | grep -v "Copy Bundle" || true

[ -d "$APP" ] || { echo "✗ Build failed (no app at $APP)"; exit 1; }

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" 2>/dev/null || echo 1.0)"
DMG="build/PokeNotch-$VERSION.dmg"

if security find-identity -p codesigning 2>/dev/null | grep -q "$IDENTITY"; then
  echo "▸ Signing with '$IDENTITY'…"
  codesign --force --deep --sign "$IDENTITY" "$APP"
else
  echo "⚠︎ '$IDENTITY' not found — the .app stays ad-hoc signed."
fi

echo "▸ Staging…"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/PokeNotch.app"
ln -s /Applications "$STAGE/Applications"

echo "▸ Creating $DMG…"
rm -f "$DMG"
hdiutil create -volname "PokeNotch" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"

echo "✓ Done: $DMG"
ls -lh "$DMG"
