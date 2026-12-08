#!/bin/bash
# Builds a Universal Release of Citron and packs it into a DMG.
#
#   scripts/make-dmg.sh <version> <build-number> [output-dir]
#   scripts/make-dmg.sh 0.1.0 42 build
#
# Output: <output-dir>/Citron-<version>.dmg and a .sha256 file next to it.
# Used by .github/workflows/release.yml; also works on your own Mac.
set -euo pipefail

VERSION="${1:?version, e.g. 0.1.0}"
BUILD="${2:?build number, e.g. 1}"
OUT="${3:-build}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
DERIVED="$OUT/DerivedData"

xcodebuild \
  -project "$ROOT/Citron.xcodeproj" \
  -scheme Citron \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$DERIVED" \
  MARKETING_VERSION="$VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD" \
  CODE_SIGNING_ALLOWED=NO \
  build

APP="$DERIVED/Build/Products/Release/Citron.app"

# When this copy was built (for the "this copy is a few months old" reminder).
plutil -insert CitronBuildDate -date "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$APP/Contents/Info.plist"

# Ad-hoc signature: free, no Apple account needed. Apple silicon only runs
# signed code, so a completely unsigned app wouldn't open at all; with an
# ad-hoc signature people confirm once with Open Anyway.
# No hardened runtime here: it's only needed for notarisation, and with an
# ad-hoc signature it would stop frameworks (Sparkle) from loading.
# When Developer ID signing is switched on, this step is replaced — see
# docs/RELEASING.md.
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
echo "Architectures: $(lipo -archs "$APP/Contents/MacOS/Citron")"

STAGE="$OUT/dmg"
rm -rf "$STAGE"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/Citron.app"
ln -s /Applications "$STAGE/Applications"

DMG="$OUT/Citron-$VERSION.dmg"
rm -f "$DMG"
hdiutil create -volname "Citron $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"
(cd "$OUT" && shasum -a 256 "Citron-$VERSION.dmg" > "Citron-$VERSION.dmg.sha256")
cat "$DMG.sha256"
