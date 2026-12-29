#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/.."

fail() { echo "Release stopped. $*" >&2; exit 1; }

mode="${1:-check}"
case "$mode" in
  check|sign|notarize) ;;
  *) fail "Usage: $0 [check|sign|notarize]" ;;
esac
[[ $# -le 1 ]] || fail "Expected a single release mode."
team="$(plutil -extract teamID raw -o - script/ExportOptions.plist)"
client="${HOWLSPOOL_TWITCH_CLIENT_ID:-}"
if [[ -z "$client" && -z "${GITHUB_ACTIONS:-}" && -f apps/native/HowlSpool/Config.xcconfig ]]; then
  client="$(awk '/^HOWLSPOOL_TWITCH_CLIENT_ID *=/ {print $3}' apps/native/HowlSpool/Config.xcconfig)"
fi
[[ "$client" =~ ^[A-Za-z0-9]{1,80}$ ]] || fail "Set the public HOWLSPOOL_TWITCH_CLIENT_ID."

public_key="${HOWLSPOOL_SPARKLE_PUBLIC_KEY:-}"
if [[ -n "$public_key" || "$mode" == notarize ]]; then
  [[ "$public_key" =~ ^[A-Za-z0-9+/]{43}=$ ]] || fail "Set the HowlSpool Sparkle public key."
fi
build_number="$(date -u +%s)"
mkdir -p DerivedData
work="$(mktemp -d "$PWD/DerivedData/Release.XXXXXX")"
archive="$work/HowlSpool.xcarchive"
app="$archive/Products/Applications/HowlSpool.app"
signing=(CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=)
if [[ "$mode" != check ]]; then
  signing=(CODE_SIGN_IDENTITY="Developer ID Application" DEVELOPMENT_TEAM="$team" OTHER_CODE_SIGN_FLAGS=--timestamp)
fi

xcodebuild -project apps/native/HowlSpool.xcodeproj -scheme HowlSpool \
  -configuration Release -destination 'generic/platform=macOS' -quiet \
  -derivedDataPath "$work/build" -archivePath "$archive" ARCHS=arm64 ONLY_ACTIVE_ARCH=NO \
  CURRENT_PROJECT_VERSION="$build_number" HOWLSPOOL_SPARKLE_PUBLIC_KEY="$public_key" \
  COMPILER_INDEX_STORE_ENABLE=NO HOWLSPOOL_TWITCH_CLIENT_ID="$client" "${signing[@]}" archive
if [[ "$mode" != check ]]; then
  xcodebuild -exportArchive -archivePath "$archive" -exportPath "$work/export" \
    -exportOptionsPlist script/ExportOptions.plist -quiet
  app="$work/export/HowlSpool.app"
fi

verify_developer_id() {
  grep -q '^Authority=Developer ID Application:' <<< "$1" || fail "Expected Developer ID Application."
  grep -qx "TeamIdentifier=$team" <<< "$1" || fail "Incorrect Apple team."
  grep -q '^Timestamp=.' <<< "$1" || fail "Missing secure timestamp."
}

verify_app() {
  local bundle="$1" info="$1/Contents/Info.plist" signature
  codesign --verify --deep --strict "$bundle"
  signature="$(codesign -dvvv "$bundle" 2>&1)"
  grep -Eq '^CodeDirectory .*flags=0x[[:xdigit:]]+\([^)]*runtime[,)]' <<< "$signature" || fail "Hardened runtime is missing."
  if [[ "$mode" != check ]]; then verify_developer_id "$signature"; fi
  [[ "$(plutil -extract CFBundleIdentifier raw -o - "$info")" == com.mrdemonwolf.howlspool ]] || fail "Wrong bundle ID."
  [[ "$(plutil -extract TwitchClientID raw -o - "$info")" == "$client" ]] || fail "Incorrect Twitch Client ID."
  [[ "$(lipo -archs "$bundle/Contents/MacOS/HowlSpool")" == arm64 ]] || fail "Expected an arm64 executable."
  plutil -extract NSBluetoothAlwaysUsageDescription raw -o - "$info" | grep -i printer >/dev/null ||
    fail "Missing Bluetooth printer explanation."
  [[ -s "$bundle/Contents/Resources/HowlSpool.icns" ]] || fail "Missing app icon."
  [[ -x "$bundle/Contents/Frameworks/Sparkle.framework/Sparkle" ]] || fail "Missing Sparkle."
  [[ "$(plutil -extract SUPublicEDKey raw -o - "$info")" == "$public_key" ]] || fail "Wrong update key."
  [[ "$(plutil -extract CFBundleVersion raw -o - "$info")" == "$build_number" ]] || fail "Wrong build."
  codesign -d --entitlements - --xml "$bundle" 2>/dev/null | plutil -convert json -o - - |
    jq -e '. == {"com.apple.security.app-sandbox":true,"com.apple.security.device.bluetooth":true,
      "com.apple.security.files.user-selected.read-only":true,"com.apple.security.network.client":true,
      "com.apple.security.temporary-exception.mach-lookup.global-name":
        ["com.mrdemonwolf.howlspool-spks","com.mrdemonwolf.howlspool-spki"]}' >/dev/null ||
    fail "Review the release entitlements."
  plutil -convert json -o - "$bundle/Contents/Resources/PrivacyInfo.xcprivacy" |
    jq -e '.NSPrivacyTracking == false and any(.NSPrivacyAccessedAPITypes[];
      .NSPrivacyAccessedAPIType == "NSPrivacyAccessedAPICategoryUserDefaults" and
      (.NSPrivacyAccessedAPITypeReasons | index("CA92.1") != null))' >/dev/null || fail "Review the privacy manifest."
  cmp LICENSE "$bundle/Contents/Resources/LICENSE"
  cmp assets/NOTICE.txt "$bundle/Contents/Resources/NOTICE.txt"
}

verify_app "$app"
version="$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")"
build="$(plutil -extract CFBundleVersion raw -o - "$app/Contents/Info.plist")"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$build" =~ ^[1-9][0-9]*$ ]] || fail "Check the Xcode version and build number."
echo "Verified HowlSpool $version ($build) for Apple silicon in $mode mode."
if [[ "$mode" != check && -n "${GITHUB_ACTIONS:-}" && "${GITHUB_REF%%-nightly.*}" != "refs/tags/v$version" ]]; then
  fail "The release tag must match v$version."
fi

file="HowlSpool-$version-$build-arm64.dmg"
image="$work/$file"
mkdir "$work/staging"
ditto "$app" "$work/staging/HowlSpool.app"
ln -s /Applications "$work/staging/Applications"
hdiutil create -quiet -srcfolder "$work/staging" -volname HowlSpool -fs HFS+ -format UDZO "$image"
if [[ "$mode" != check ]]; then
  identity="$(codesign -dvvv "$app" 2>&1 | sed -n 's/^Authority=\(Developer ID Application:.*\)/\1/p')"
  codesign --sign "$identity" --timestamp --identifier com.mrdemonwolf.howlspool.dmg "$image"
  codesign --verify --strict "$image"
  verify_developer_id "$(codesign -dvvv "$image" 2>&1)"
fi
hdiutil verify -quiet "$image"
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$work/mounted" "$image"
trap 'hdiutil detach -quiet "$work/mounted"' EXIT
verify_app "$work/mounted/HowlSpool.app"
[[ "$(readlink "$work/mounted/Applications")" == /Applications ]] || fail "Missing Applications link."
hdiutil detach -quiet "$work/mounted"
trap - EXIT
if [[ "$mode" == check ]]; then
  echo "Ad hoc archive and disk image verified. No Apple submission."
  exit 0
elif [[ "$mode" == sign ]]; then
  echo "Signed disk image before notarization: $image"
  exit 0
fi

# Keep the submission ID available even when Apple takes longer than the wait limit.
auth=(--keychain-profile "${HOWLSPOOL_NOTARY_PROFILE:-HowlSpool}")
if [[ -n "${HOWLSPOOL_NOTARY_KEYCHAIN:-}" ]]; then
  auth+=(--keychain "$HOWLSPOOL_NOTARY_KEYCHAIN")
fi
xcrun notarytool submit "$image" "${auth[@]}" --no-wait --output-format json > "$work/submission.json"
submission="$(jq -er '.id | select(test("^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$"; "i"))' "$work/submission.json")"
echo "Apple submission $submission"
if ! xcrun notarytool wait "$submission" "${auth[@]}" --timeout 30m --output-format json > "$work/status.json" ||
   ! jq -e --arg id "$submission" '.status == "Accepted" and (.id // $id) == $id' "$work/status.json" >/dev/null; then
  # The notary log can include file paths. Keep it out of the public Actions log.
  xcrun notarytool log "$submission" "${auth[@]}" "$work/notary-log.json" || true
  fail "Apple has not accepted $submission. Check its status before retrying."
fi
xcrun stapler staple "$image"
xcrun stapler validate "$image"
codesign --verify --strict "$image"
spctl --assess --type open --context context:primary-signature -v "$image"
mkdir "$work/dist"
mv "$image" "$work/dist/"
(cd "$work/dist" && shasum -a 256 "$file" > "$file.sha256" && shasum -a 256 -c "$file.sha256")
echo "Notarized release: $work/dist/$file"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "directory=$work/dist" >> "$GITHUB_OUTPUT"
fi
