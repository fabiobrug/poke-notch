#!/usr/bin/env bash
# Dev build + STABLE re-sign + relaunch.
#
# PokeNotch's keyboard tracking uses a CGEvent tap that needs Input Monitoring.
# Ad-hoc signed builds change identity each rebuild, so macOS drops the TCC grant.
# Re-signing every build with the same self-signed "PokeNotch Dev" cert keeps the
# grant stable across rebuilds. Create the cert once with scripts/make-dev-cert.sh.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DERIVED="build/DerivedData"
APP="$DERIVED/Build/Products/Debug/PokeNotch.app"
IDENTITY="${POKENOTCH_SIGN_IDENTITY:-PokeNotch Dev}"

echo "▸ Building…"
xcodebuild -project PokeNotch.xcodeproj -scheme PokeNotch -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM="" build \
  | grep -E "error:|BUILD SUCCEEDED|BUILD FAILED" | grep -v "Copy Bundle" || true

if security find-identity -p codesigning 2>/dev/null | grep -q "$IDENTITY"; then
  echo "▸ Re-signing with '$IDENTITY' (stable identity for TCC)…"
  codesign --force --deep --sign "$IDENTITY" --timestamp=none "$APP"
else
  echo "⚠︎ Signing identity '$IDENTITY' not found — run scripts/make-dev-cert.sh first."
  echo "  (Running ad-hoc; Input Monitoring grant will not persist across rebuilds.)"
fi

echo "▸ Relaunching…"
pkill -f "PokeNotch.app/Contents/MacOS/PokeNotch" 2>/dev/null || true
sleep 1
open "$APP"
echo "✓ Running."
