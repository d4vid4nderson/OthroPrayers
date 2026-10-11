#!/bin/bash
# Archives the app and optionally uploads it to TestFlight.
#
#   ./ios/archive.sh                # archive + export only
#   ./ios/archive.sh --upload       # also upload to App Store Connect
#   ./ios/archive.sh --upload-only  # upload the IPA already exported
#
# Credentials are the App Store Connect API key pair. The private key itself
# lives in ~/.appstoreconnect/private_keys/ where xcodebuild and altool look
# for it; only the two identifiers are read from here:
#
#   export ASC_ISSUER_ID=... ASC_KEY_ID=...     # or put them in ios/asc.env
set -euo pipefail
cd "$(dirname "$0")"

PROJECT="Prayers.xcodeproj"
SCHEME="Prayers"
BUILD_DIR="build"
ARCHIVE="$BUILD_DIR/$SCHEME.xcarchive"
EXPORT_DIR="$BUILD_DIR/export"
TEAM_ID="RN599658F9"

UPLOAD=false
UPLOAD_ONLY=false
while [ $# -gt 0 ]; do
  case "$1" in
    --upload)      UPLOAD=true; shift ;;
    --upload-only) UPLOAD=true; UPLOAD_ONLY=true; shift ;;
    *) echo "usage: $0 [--upload|--upload-only]"; exit 2 ;;
  esac
done

ASC_ENV="asc.env"
if [ -f "$ASC_ENV" ]; then
  # shellcheck disable=SC1090
  set -a; . "$ASC_ENV"; set +a
fi

# Credentials are checked up front. Validating them after the archive means
# finding out about a typo three minutes too late.
if $UPLOAD; then
  if [ -z "${ASC_ISSUER_ID:-}" ] || [ -z "${ASC_KEY_ID:-}" ]; then
    echo "ERROR: set ASC_ISSUER_ID and ASC_KEY_ID, or write them to ios/$ASC_ENV"
    echo "  (both are at App Store Connect -> Users and Access -> Integrations)"
    exit 1
  fi
  KEY_FILE="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
  if [ ! -f "$KEY_FILE" ]; then
    echo "ERROR: no key file at $KEY_FILE"
    echo "  Available: $(ls "$HOME/.appstoreconnect/private_keys/" 2>/dev/null \
      | sed -E 's/AuthKey_(.*)\.p8/\1/' | paste -sd' ' -)"
    exit 1
  fi
  export ASC_ISSUER_ID ASC_KEY_ID
  echo "==> Credentials look well-formed (key $ASC_KEY_ID)"
fi

if $UPLOAD_ONLY; then
  IPA=$(find "$EXPORT_DIR" -name "*.ipa" 2>/dev/null | head -1)
  [ -n "$IPA" ] || { echo "ERROR: no IPA in ios/$EXPORT_DIR — run without --upload-only first."; exit 1; }
  echo "==> Uploading existing build: $IPA ($(du -h "$IPA" | cut -f1))"
  xcrun altool --upload-app -f "$IPA" -t ios \
    --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID" 2>&1 | tail -8
  exit 0
fi

# --- Preflight -------------------------------------------------------------
# The content model is generated from build.py, and an archive built from a
# stale one ships prayers the book has already corrected. This only warns:
# regenerating here would rewrite every page of the website as a side effect
# of making a build, which is not a thing a build script should do.
echo "==> Preflight"
if [ Content/content.json -ot ../build.py ]; then
  echo "    ! ios/Content is older than build.py — run:"
  echo "        python3 build.py && python3 export_content.py"
fi

# Every upload needs a build number App Store Connect has not seen; it rejects
# a repeat outright, which is a slow way to find out.
CURRENT=$(grep -E '^ *CURRENT_PROJECT_VERSION' project.yml | sed -E 's/.*: *"?([0-9]+)"?.*/\1/')
NEXT=$((CURRENT + 1))
sed -i '' -E "s/^( *CURRENT_PROJECT_VERSION: ).*/\1\"$NEXT\"/" project.yml
MARKETING=$(grep -E '^ *MARKETING_VERSION' project.yml | sed -E 's/.*: *"?([0-9.]+)"?.*/\1/')
echo "    version $MARKETING build $NEXT"

xcodegen generate >/dev/null
rm -rf "$ARCHIVE" "$EXPORT_DIR"

# --- Archive ---------------------------------------------------------------
echo "==> Archiving (this builds the app and the widgets)"
xcodebuild archive \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates \
  | grep -E "error:|ARCHIVE" || true

[ -d "$ARCHIVE" ] || { echo "    ARCHIVE FAILED"; exit 1; }
echo "    archived -> ios/$ARCHIVE"

# --- What the archive has to be carrying -----------------------------------
# Two things ship silently broken if a build setting is dropped, and neither
# shows up at runtime as anything but the feature quietly not happening: the
# alternate icon needs two settings on the asset catalogue, and the App Group
# the theme crosses to the widgets on needs an entitlement on both targets and
# a provisioning profile that carries it. Both are asserted here, where a
# failure costs a minute rather than a TestFlight round trip.
APP="$ARCHIVE/Products/Applications/Prayers.app"
APPEX="$APP/PlugIns/PrayersWidgets.appex"
GROUP="group.com.orthoprayers.western"

entitled() {
  codesign -d --entitlements - "$1" 2>/dev/null | grep -q "$GROUP"
}
echo "==> Checking the archive"
entitled "$APP"   || { echo "    MISSING: the app is not entitled to $GROUP"; exit 1; }
entitled "$APPEX" || { echo "    MISSING: the widgets are not entitled to $GROUP"; exit 1; }
/usr/libexec/PlistBuddy -c \
  "Print :CFBundleIcons:CFBundleAlternateIcons:AppIcon-Terminal" \
  "$APP/Info.plist" >/dev/null 2>&1 \
  || { echo "    MISSING: AppIcon-Terminal is not in the bundle"; exit 1; }
[ -d "$APPEX/Metadata.appintents" ] \
  || { echo "    MISSING: the widgets have no AppIntents metadata, so the"; \
       echo "             Edit Widget sheet will have nothing to offer"; exit 1; }
echo "    icon, App Group and widget configuration all present"

# --- Export ----------------------------------------------------------------
cat > "$BUILD_DIR/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>destination</key><string>export</string>
</dict>
</plist>
PLIST

echo "==> Exporting"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$BUILD_DIR/ExportOptions.plist" \
  -exportPath "$EXPORT_DIR" \
  -allowProvisioningUpdates \
  | grep -E "error:|EXPORT" || true

IPA=$(find "$EXPORT_DIR" -name "*.ipa" | head -1)
[ -n "$IPA" ] || { echo "    EXPORT FAILED"; exit 1; }
echo "    exported -> ios/$IPA ($(du -h "$IPA" | cut -f1))"

if ! $UPLOAD; then
  echo
  echo "Done. To upload:  ./ios/archive.sh --upload"
  exit 0
fi

# --- Upload ----------------------------------------------------------------
echo "==> Validating with App Store Connect"
xcrun altool --validate-app -f "$IPA" -t ios \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID" 2>&1 | tail -5

echo "==> Uploading"
xcrun altool --upload-app -f "$IPA" -t ios \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID" 2>&1 | tail -8

echo
echo "Uploaded build $NEXT. Processing takes a few minutes; once it finishes,"
echo "add it to a TestFlight group to install it."
