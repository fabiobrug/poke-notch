#!/usr/bin/env bash
# Signs build/release/PokeNotch.zip and writes build/release/appcast.xml, the file every
# installed PokeNotch reads to know there's a new version. The release workflow runs it.
#
# Environment:
#   TAG=v1.4.0            the release's tag (its zip is what gets downloaded)
#   SPARKLE_PRIVATE_KEY   the signing key, read from standard input by Sparkle's tool. It's
#                         never written to disk or passed as an argument. Without it, the
#                         key in this Mac's Keychain is used (scripts/setup-updates.sh).
#   POKENOTCH_REPO        owner/name (default kizzcross/poke-notch)
set -euo pipefail
cd "$(dirname "$0")/.."

: "${TAG:?set TAG, for example TAG=v1.4.0}"
REPO="${POKENOTCH_REPO:-kizzcross/poke-notch}"
OUT="build/release"
ZIP="$OUT/PokeNotch.zip"
APP="${POKENOTCH_APP:-build/DerivedData-release/Build/Products/Release/PokeNotch.app}"
PUBLIC_KEY="$(tr -d '[:space:]' < scripts/update-public-key.txt)"

SIGN_UPDATE="${SIGN_UPDATE:-}"
if [ -z "$SIGN_UPDATE" ]; then
  for dir in build/DerivedData-release build/DerivedData; do
    tool="$dir/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update"
    if [ -x "$tool" ]; then SIGN_UPDATE="$tool"; break; fi
  done
fi
[ -n "$SIGN_UPDATE" ] || { echo "✗ Sparkle's sign_update isn't here. Run scripts/make-dmg.sh first."; exit 1; }

plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Contents/Info.plist"; }
SHORT="$(plist CFBundleShortVersionString)"
BUILD="$(plist CFBundleVersion)"
MINIMUM="$(plist LSMinimumSystemVersion)"
[ "$(plist SUPublicEDKey)" = "$PUBLIC_KEY" ] || { echo "✗ This build doesn't carry scripts/update-public-key.txt."; exit 1; }

if [ -n "${SPARKLE_PRIVATE_KEY:-}" ]; then
  SIGNATURE="$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SIGN_UPDATE" --ed-key-file - -p "$ZIP")"
else
  SIGNATURE="$("$SIGN_UPDATE" --account pokenotch -p "$ZIP")"
fi
# A key that doesn't match would leave everyone unable to update: stop the release here.
swift scripts/verify-update.swift "$PUBLIC_KEY" "$SIGNATURE" "$ZIP"

LENGTH="$(stat -f %z "$ZIP")"
PAGE="https://github.com/$REPO/releases/tag/$TAG"
cat > "$OUT/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>PokeNotch</title>
    <item>
      <title>PokeNotch $SHORT</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$SHORT</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$MINIMUM</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>$PAGE</sparkle:fullReleaseNotesLink>
      <description><![CDATA[
        <p><b>PokeNotch $SHORT is out.</b> <a href="$PAGE">See what's new</a></p>
        <p>Your save is kept, and a copy of it is made when the new version opens.</p>
        <p>If typing stops earning Exp., turn PokeNotch off and on again in System Settings, Privacy &amp; Security, Input Monitoring.</p>
        <hr>
        <p><b>Saiu o PokeNotch $SHORT.</b> <a href="$PAGE">Veja as novidades</a></p>
        <p>Seu jogo continua salvo, e uma c&oacute;pia dele &eacute; feita quando a vers&atilde;o nova abre.</p>
        <p>Se a digita&ccedil;&atilde;o parar de dar Exp., desligue e ligue o PokeNotch em Ajustes do Sistema, Privacidade e Seguran&ccedil;a, Monitoramento de Entrada.</p>
      ]]></description>
      <enclosure url="https://github.com/$REPO/releases/download/$TAG/PokeNotch.zip" length="$LENGTH" type="application/octet-stream" sparkle:edSignature="$SIGNATURE"/>
    </item>
  </channel>
</rss>
XML
xmllint --noout "$OUT/appcast.xml"
echo "✓ Signed PokeNotch $SHORT ($BUILD) and wrote $OUT/appcast.xml"
