#!/bin/bash
# Builds a Universal Release of Citron and packs it into a DMG.
#
#   scripts/make-dmg.sh <version> <build-number> [output-dir]
#   scripts/make-dmg.sh 0.1.1 42 build
#
# Output: <output-dir>/Citron-<version>.dmg and a .sha256 file next to it.
# Used by .github/workflows/release.yml; also works on your own Mac.
#
# Signing:
# - DEVELOPER_ID_TEAM set (e.g. UEC72C3E2Y), with the "Developer ID
#   Application" certificate in a keychain: archive + export signed with
#   Developer ID (hardened runtime, timestamp), DMG signed too.
#   If NOTARY_APPLE_ID and NOTARY_PASSWORD are also set, the DMG is
#   notarised by Apple and stapled, so it opens without any warning.
# - Otherwise: ad-hoc signature (free; people confirm once with Open Anyway).
set -euo pipefail

VERSION="${1:?version, e.g. 0.1.1}"
BUILD="${2:?build number, e.g. 1}"
OUT="${3:-build}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
DERIVED="$OUT/DerivedData"
TEAM="${DEVELOPER_ID_TEAM:-}"
# When this copy was built (for the "this copy is a few months old" reminder).
BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

if [ -n "$TEAM" ]; then
  echo "Signing with Developer ID (team $TEAM)"
  ARCHIVE="$OUT/Citron.xcarchive"
  EXPORT="$OUT/export"
  rm -rf "$ARCHIVE" "$EXPORT"
  xcodebuild \
    -project "$ROOT/Citron.xcodeproj" \
    -scheme Citron \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "$DERIVED" \
    -archivePath "$ARCHIVE" \
    MARKETING_VERSION="$VERSION" \
    CURRENT_PROJECT_VERSION="$BUILD" \
    CITRON_BUILD_DATE="$BUILD_DATE" \
    DEVELOPMENT_TEAM="$TEAM" \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="Developer ID Application" \
    ENABLE_HARDENED_RUNTIME=YES \
    OTHER_CODE_SIGN_FLAGS="--timestamp" \
    archive

  # Export re-signs everything inside (including Sparkle's helpers) for
  # Developer ID distribution.
  OPTIONS="$OUT/ExportOptions.plist"
  cat > "$OPTIONS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Developer ID Application</string>
</dict>
</plist>
PLIST
  xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT" -exportOptionsPlist "$OPTIONS"
  APP="$EXPORT/Citron.app"
  codesign --verify --deep --strict --verbose=2 "$APP"
  codesign --display --verbose=2 "$APP" 2>&1 | grep -E "Authority=Developer ID Application|TeamIdentifier|Runtime" || true
else
  echo "No DEVELOPER_ID_TEAM: ad-hoc signature"
  xcodebuild \
    -project "$ROOT/Citron.xcodeproj" \
    -scheme Citron \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "$DERIVED" \
    MARKETING_VERSION="$VERSION" \
    CURRENT_PROJECT_VERSION="$BUILD" \
    CITRON_BUILD_DATE="$BUILD_DATE" \
    CODE_SIGNING_ALLOWED=NO \
    build
  APP="$DERIVED/Build/Products/Release/Citron.app"
  # Apple silicon only runs signed code; ad-hoc is the free minimum.
  # No hardened runtime: with an ad-hoc signature it would stop Sparkle's
  # framework from loading.
  codesign --force --deep --sign - "$APP"
  codesign --verify --deep --strict --verbose=2 "$APP"
fi
echo "Architectures: $(lipo -archs "$APP/Contents/MacOS/Citron")"

# The app must carry the version and build number we asked for: Sparkle
# compares the build number (CFBundleVersion) with the update feed, and a
# wrong one makes it offer the same update forever.
ACTUAL_VERSION="$(defaults read "$APP/Contents/Info.plist" CFBundleShortVersionString)"
ACTUAL_BUILD="$(defaults read "$APP/Contents/Info.plist" CFBundleVersion)"
if [ "$ACTUAL_VERSION" != "$VERSION" ] || [ "$ACTUAL_BUILD" != "$BUILD" ]; then
  echo "error: Citron.app says $ACTUAL_VERSION ($ACTUAL_BUILD), expected $VERSION ($BUILD)" >&2
  exit 1
fi
echo "Version: $ACTUAL_VERSION ($ACTUAL_BUILD)"

STAGE="$OUT/dmg"
rm -rf "$STAGE"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/Citron.app"
ln -s /Applications "$STAGE/Applications"

DMG="$OUT/Citron-$VERSION.dmg"
rm -f "$DMG"
hdiutil create -volname "Citron $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG"

if [ -n "$TEAM" ]; then
  codesign --sign "Developer ID Application" --timestamp "$DMG"
  if [ -n "${NOTARY_APPLE_ID:-}" ] && [ -n "${NOTARY_PASSWORD:-}" ]; then
    echo "Notarising (this takes a few minutes)…"
    xcrun notarytool submit "$DMG" \
      --apple-id "$NOTARY_APPLE_ID" \
      --team-id "$TEAM" \
      --password "$NOTARY_PASSWORD" \
      --wait
    xcrun stapler staple "$DMG"
    xcrun stapler validate "$DMG"
    # Gatekeeper's verdict, as a downloaded copy would get it.
    spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
  else
    echo "No NOTARY_APPLE_ID / NOTARY_PASSWORD: signed but not notarised"
  fi
fi

(cd "$OUT" && shasum -a 256 "Citron-$VERSION.dmg" > "Citron-$VERSION.dmg.sha256")
cat "$DMG.sha256"
