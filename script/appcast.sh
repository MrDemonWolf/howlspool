#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

# Only the protected release job receives the exported Sparkle seed.
: "${SPARKLE_PRIVATE_KEY:?Missing Sparkle signing key}"
public_key="$(plutil -extract SUPublicEDKey raw -o - apps/native/HowlSpool/Info.plist)"
: "${DIST:?Missing verified release directory}"
tool="$DIST/../build/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update"
sign_update() {
  printf '%s\n' "$SPARKLE_PRIVATE_KEY" | "$tool" --ed-key-file - "$@"
}

cd "$DIST"
images=(HowlSpool-*.dmg)
[[ ${#images[@]} == 1 && -f "${images[0]}" ]]
file="${images[0]}"
[[ "$file" =~ ^HowlSpool-([0-9]+\.[0-9]+\.[0-9]+)-([1-9][0-9]*)-arm64\.dmg$ ]]
version="${BASH_REMATCH[1]}"
build="${BASH_REMATCH[2]}"
feed=appcast.xml
if [[ "$GITHUB_REF_NAME" != "v$version" ]]; then
  [[ "$GITHUB_REF_NAME" == "v$version-nightly."* && "${GITHUB_REF_NAME##*.}" =~ ^[0-9]+$ ]]
  [[ "$GITHUB_REF_NAME" == "v$version-nightly.${GITHUB_REF_NAME##*.}" ]]
  feed=appcast-nightly.xml
fi
shasum -a 256 -c "$file.sha256"
signature="$(sign_update -p "$file")"
swift - "$file" "$signature" "$public_key" <<'SWIFT'
import CryptoKit
import Foundation
let args = CommandLine.arguments
let key = try Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: args[3])!)
let image = try Data(contentsOf: URL(fileURLWithPath: args[1]))
guard key.isValidSignature(Data(base64Encoded: args[2])!, for: image) else {
    fatalError("The update signature does not match the app's public key")
}
SWIFT
cat > "$feed" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>HowlSpool</title>
    <item>
      <title>HowlSpool $GITHUB_REF_NAME ($build)</title>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <enclosure url="https://github.com/MrDemonWolf/howlspool/releases/download/$GITHUB_REF_NAME/$file"
        length="$(stat -f %z "$file")" type="application/octet-stream" sparkle:edSignature="$signature"/>
    </item>
  </channel>
</rss>
XML
sign_update "$feed"
sign_update --verify "$feed"
xmllint --noout "$feed"
