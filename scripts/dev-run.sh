#!/usr/bin/env bash
# Dev build + STABLE re-sign + relaunch.
#
# PokeNotch's keyboard tracking uses a CGEvent tap that needs Input Monitoring.
# Ad-hoc signed builds change identity each rebuild, so macOS drops the TCC grant.
# Re-signing every build with the same self-signed "PokeNotch Dev" cert keeps the
# grant stable across rebuilds. Create the cert once with scripts/make-dev-cert.sh.
#
# Never goes backwards. The app this launches is the one the user lives in, and
# several checkouts/worktrees of this repo exist side by side. Every launch records
# the commit it was built from (see STAMP below); a checkout whose HEAD doesn't
# contain that commit (an older branch, a stale worktree, a sibling branch missing
# newer work) is refused, so running this from the wrong folder can't swap the
# user's app for an older version. A failed build never relaunches anything.
# Override only when the user asked for an older build: POKENOTCH_ALLOW_OLDER=1.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DERIVED="build/DerivedData"
APP="$DERIVED/Build/Products/Debug/PokeNotch.app"
IDENTITY="${POKENOTCH_SIGN_IDENTITY:-PokeNotch Dev}"
STAMP_DIR="$HOME/Library/Application Support/PokeNotch-dev"
STAMP="$STAMP_DIR/last-launch.txt"

HEAD_SHA="$(git rev-parse HEAD)"
HEAD_SHORT="$(git rev-parse --short HEAD)"
BRANCH="$(git rev-parse --abbrev-ref HEAD)"

stamp_field() { sed -n "s/^$1=//p" "$STAMP" 2>/dev/null | head -1; }

if [[ -f "$STAMP" && "${POKENOTCH_ALLOW_OLDER:-0}" != "1" ]]; then
  LAST_SHA="$(stamp_field commit)"
  if [[ -n "$LAST_SHA" ]] && ! git merge-base --is-ancestor "$LAST_SHA" HEAD 2>/dev/null; then
    echo "✗ Not launching: this checkout doesn't contain the PokeNotch version that was last launched." >&2
    echo "  here:           $BRANCH @ $HEAD_SHORT  ($ROOT)" >&2
    echo "  last launched:  $(stamp_field branch) @ ${LAST_SHA:0:7}  ($(stamp_field dir), $(stamp_field at))" >&2
    echo "  Launching this would bring back an older app (missing features, old icon)." >&2
    echo "  Fix: rebase or merge this branch onto $(stamp_field branch) (or work in a worktree" >&2
    echo "  made from it), then run this again." >&2
    echo "  Only if the user asked for an older build: POKENOTCH_ALLOW_OLDER=1 $0" >&2
    exit 1
  fi
fi

echo "▸ Building $BRANCH @ $HEAD_SHORT…"
LOG="$(mktemp -t pokenotch-build)"
if ! xcodebuild -project PokeNotch.xcodeproj -scheme PokeNotch -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM="" build >"$LOG" 2>&1; then
  grep -E "error:" "$LOG" | grep -v "Copy Bundle" | head -20 >&2 || true
  echo "✗ Build failed — not relaunching (the running app is left as it is). Log: $LOG" >&2
  exit 1
fi
echo "** BUILD SUCCEEDED **"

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

mkdir -p "$STAMP_DIR"
{
  echo "commit=$HEAD_SHA"
  echo "branch=$BRANCH"
  echo "dir=$ROOT"
  echo "uncommitted=$([[ -n "$(git status --porcelain)" ]] && echo yes || echo no)"
  echo "at=$(date '+%Y-%m-%d %H:%M')"
} >"$STAMP"
echo "✓ Running $BRANCH @ $HEAD_SHORT."
