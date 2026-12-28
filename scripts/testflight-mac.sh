#!/bin/bash
# Archive Prayers and upload it to TestFlight from this Mac.
#
#   scripts/testflight-mac.sh           archive, upload, print the build number
#   scripts/testflight-mac.sh --check   everything except the upload: the same
#                                       archive, exported to a signed .ipa here
#
# Signing and upload go through the Apple account signed in to Xcode
# (Settings > Accounts). There are no passwords or keys here, and none belong
# here: this repository is public.
#
# It never revokes, resets or deletes a certificate. If this Mac has no usable
# development certificate it stops, so that making one stays a decision and not
# a side effect. The distribution certificate is cloud-managed: Apple holds it,
# it is not in the keychain, and so it cannot be checked for up front.

set -euo pipefail

usage() { sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'; }
die()   { echo "STOP: $*" >&2; exit 1; }

destination=upload
case "${1:-}" in
  "")       ;;
  --check)  destination=export ;;
  *)        usage >&2; exit 2 ;;
esac

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

# --- 1. nothing uncommitted -------------------------------------------------
# A build should be traceable to a commit, and nothing here should ever need
# to discard work to get going.
changes="$(git status --porcelain)" || die "git status failed; nothing was built."
if [ -n "$changes" ]; then
  echo "$changes" >&2
  die "there are uncommitted changes. Commit them first; nothing was built."
fi

# --- 2. ios/Content matches its generators ----------------------------------
# The same guard the GitHub workflow runs: never ship an app whose prayers no
# longer match the source they were generated from.
python3 build.py >/dev/null
python3 export_content.py >/dev/null
changes="$(git status --porcelain -- ios/Content)" || die "git status failed; nothing was built."
if [ -n "$changes" ]; then
  echo "$changes" >&2
  die "ios/Content is out of date. The regenerated files are in place: review and commit them, then run this again."
fi

# --- 3. the recordings are here ---------------------------------------------
# ios/Music is gitignored, so a fresh clone builds happily without any audio.
tracks="$(find ios/Music -name '*.mp3' | wc -l | tr -d ' ')" || true
[ "${tracks:-0}" -gt 0 ] || die "ios/Music has no recordings. See ios/NATIVE.md (python3 export_music.py)."

# --- 4. a development certificate exists already ----------------------------
team="$(sed -nE 's/^[[:space:]]*DEVELOPMENT_TEAM:[[:space:]]*([A-Z0-9]+).*/\1/p' ios/project.yml | sed -n 1p)"
[ -n "$team" ] || die "could not read DEVELOPMENT_TEAM from ios/project.yml"

# find-identity -v still lists revoked certificates, marked CSSMERR_..., and
# the name does not say which team one belongs to. So: not revoked, and the
# certificate's own OU is this team.
identities() { security find-identity -v -p codesigning; }
live="$(identities | grep -v CSSMERR | grep 'Apple Development: ' || true)"
dev=""
pem=""
while IFS= read -r line; do
  pem="$pem$line"$'\n'
  case "$line" in *"END CERTIFICATE"*) ;; *) continue ;; esac
  info="$(printf '%s' "$pem" | openssl x509 -noout -subject -fingerprint -sha1)"
  pem=""
  case "$info" in *"OU=$team"*|*"OU = $team"*) ;; *) continue ;; esac
  sha="$(printf '%s\n' "$info" | sed -n 's/.*Fingerprint=//p' | tr -d ':')"
  case "$live" in *"$sha"*) dev="$sha" ;; esac
done < <(security find-certificate -a -c "Apple Development: " -p)
[ -n "$dev" ] \
  || die "no usable Apple Development certificate for team $team on this Mac. Signing would need a new one: ask before creating it."

work="$(mktemp -d "${TMPDIR:-/tmp}/prayers-testflight.XXXXXX")"
identities | grep -oE '[0-9A-F]{40}' | sort -u > "$work/identities.before"

# --- 5. build number --------------------------------------------------------
# App Store Connect rejects a number it has seen. A UTC timestamp cannot
# collide and always sorts forward.
build="$(date -u +%y%m%d%H%M)"
echo "build $build  ($(git rev-parse --abbrev-ref HEAD) @ $(git rev-parse --short HEAD), $tracks recordings)"
echo "logs  $work"

# --- 6. archive -------------------------------------------------------------
( cd ios && xcodegen generate -q )

archive="$work/Prayers.xcarchive"
echo "archiving..."
if ! ( cd ios && xcodebuild archive \
        -project Prayers.xcodeproj \
        -scheme Prayers \
        -configuration Release \
        -destination 'generic/platform=iOS' \
        -archivePath "$archive" \
        -derivedDataPath "$work/derived" \
        -allowProvisioningUpdates \
        CURRENT_PROJECT_VERSION="$build" \
        COMPILER_INDEX_STORE_ENABLE=NO ) > "$work/archive.log" 2>&1; then
  grep -E 'error:|\*\* ' "$work/archive.log" | sort -u | head -20 >&2 || true
  die "archive failed. Full log: $work/archive.log"
fi

# What was archived is what was meant: every bundle carries this build number
# and a signature that verifies, and the recordings made it in.
app="$archive/Products/Applications/Prayers.app"
[ -d "$app" ] || die "the archive has no Prayers.app in it"
for bundle in "$app" "$app"/PlugIns/*.appex; do
  [ -d "$bundle" ] || continue
  got="$(plutil -extract CFBundleVersion raw "$bundle/Info.plist")"
  [ "$got" = "$build" ] || die "$(basename "$bundle") is build $got, expected $build"
  codesign --verify --strict "$bundle" || die "$(basename "$bundle") does not verify"
done
[ "$(find "$app/Music" -name '*.mp3' | wc -l | tr -d ' ')" -gt 0 ] \
  || die "the archived app has no recordings in it"

# --- 7. export, and upload unless --check -----------------------------------
cat > "$work/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>teamID</key><string>$team</string>
<key>signingStyle</key><string>automatic</string>
<key>uploadSymbols</key><true/>
<key>manageAppVersionAndBuildNumber</key><false/>
<key>destination</key><string>$destination</string>
</dict></plist>
PLIST

if [ "$destination" = upload ]; then echo "uploading..."; else echo "exporting (no upload)..."; fi
if ! xcodebuild -exportArchive \
      -archivePath "$archive" \
      -exportOptionsPlist "$work/export.plist" \
      -exportPath "$work/out" \
      -allowProvisioningUpdates > "$work/export.log" 2>&1; then
  grep -iE 'error|\*\* ' "$work/export.log" | head -20 >&2 || true
  die "$destination failed. Full log: $work/export.log"
fi
grep -q 'EXPORT SUCCEEDED' "$work/export.log" \
  || die "xcodebuild did not report EXPORT SUCCEEDED. Full log: $work/export.log"

# --- 8. certificates are as they were ---------------------------------------
identities | grep -oE '[0-9A-F]{40}' | sort -u > "$work/identities.after"
if ! diff "$work/identities.before" "$work/identities.after" >/dev/null; then
  echo "WARNING: the signing identities on this Mac changed during the build:" >&2
  diff "$work/identities.before" "$work/identities.after" >&2 || true
fi

if [ "$destination" = export ]; then
  ipa="$work/out/Prayers.ipa"
  [ -f "$ipa" ] || die "no Prayers.ipa was exported"
  mkdir -p "$work/ipa" && ditto -xk "$ipa" "$work/ipa"
  for bundle in "$work/ipa/Payload/Prayers.app" "$work/ipa/Payload/Prayers.app"/PlugIns/*.appex; do
    [ -d "$bundle" ] || continue
    codesign --verify --strict "$bundle" || die "exported $(basename "$bundle") does not verify"
    signer="$(codesign -dvv "$bundle" 2>&1)"
    grep -q "^Authority=Apple Distribution: .*($team)" <<< "$signer" \
      || die "exported $(basename "$bundle") is not signed by Apple Distribution for team $team"
  done
  echo "CHECK PASSED: build $build archived, exported and verified. Nothing was uploaded."
else
  echo "Uploaded build $build to App Store Connect."
  echo "Apple still has to process it before it shows in TestFlight; if it never appears, check email from Apple."
fi
