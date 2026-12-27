#!/bin/bash
# Build the standard app in isolation. Never upload or replace the local app.
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-preview}
export TV_REPOSITORY=${TV_REPOSITORY:-$(git remote get-url origin | sed -E 's#^https://github.com/##;s#^git@github.com:##;s#\.git$##')}
[[ "$TV_REPOSITORY" =~ ^[a-zA-Z0-9_-]+/[a-zA-Z0-9._-]+$ ]] || exit 2
case "$mode" in
    preview) export SIGNING_MODE=development ;;
    distribution)
        git diff --quiet HEAD -- || { echo "Commit the reviewed source first." >&2; exit 1; }
        export SIGNING_MODE=distribution
        export SIGNING_IDENTITY=${SIGNING_IDENTITY:-$(security find-identity -v -p codesigning | awk '/"Developer ID Application:/{print $2}')}
        [[ "$SIGNING_IDENTITY" =~ ^[[:xdigit:]]{40}$ ]] || { echo "Select one Developer ID Application identity." >&2; exit 1; }
        profile=${NOTARY_PROFILE:-TinyVoice}
        xcrun notarytool history --keychain-profile "$profile" >/dev/null ;;
    *) echo 'Usage: script/release.sh preview|distribution' >&2; exit 2 ;;
esac
./script/build_and_run.sh --package
app="$PWD/.build/package-$SIGNING_MODE/Tiny Voice.app"
plist="$app/Contents/Info.plist"
info() { plutil -extract "$1" raw "$plist"; }
version=$(info CFBundleShortVersionString)
build=$(info CFBundleVersion)
identifier=$(info CFBundleIdentifier)
name="Tiny-Voice-$version-arm64"
[[ -s "$app/Contents/Resources/en-es-it-pt.tzf.gz" ]]
[[ "$(lipo -archs "$app/Contents/MacOS/TinyVoice")" == arm64 ]]
codesign --verify --deep --strict "$app"
mkdir -p dist
work=$(mktemp -d "$PWD/.build/dmg.XXXXXX")
out="$work/release"
mkdir "$out" "$work/root" "$work/mount"
notarize() {
    xcrun notarytool submit "$1" --keychain-profile "$profile" --wait --output-format json > "$work/$2.json"
    python3 -c 'import json,sys; v=json.load(open(sys.argv[1])); print(v["id"],v["status"]); sys.exit(v["status"]!="Accepted")' "$work/$2.json"
    xcrun stapler staple "$3"
    xcrun stapler validate "$3"
}
if [[ "$mode" == distribution ]]; then
    codesign -dvv "$app" 2>&1 | grep '^Authority=Developer ID Application:' >/dev/null
    ditto -c -k --keepParent "$app" "$work/notary.zip"
    notarize "$work/notary.zip" app "$app"
    syspolicy_check distribution "$app"
    spctl --assess --type execute "$app"
else
    name="$name-LOCAL-PREVIEW"
fi
ditto --noextattr --norsrc "$app" "$work/root/Tiny Voice.app"
ln -s /Applications "$work/root/Applications"
dmg="$out/$name.dmg"
hdiutil create -quiet -fs HFS+ -format UDZO -volname "Tiny Voice" -srcfolder "$work/root" "$dmg"
if [[ "$mode" == distribution ]]; then
    codesign --sign "$SIGNING_IDENTITY" --timestamp "$dmg"
    notarize "$dmg" dmg "$dmg"
    codesign --verify --strict "$dmg"
    spctl --assess --type open --context context:primary-signature "$dmg"
fi
hdiutil verify -quiet "$dmg"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$work/mount" "$dmg"
trap 'hdiutil detach -quiet "$work/mount"' EXIT
[[ "$(readlink "$work/mount/Applications")" == /Applications ]]
mounted="$work/mount/Tiny Voice.app"
codesign --verify --deep --strict "$mounted"
# Compare links themselves, without traversing Sparkle's framework aliases.
python3 - "$app" "$mounted" <<'PYTHON'
import hashlib
import os
from pathlib import Path
import sys

def manifest(root):
    for path in root.rglob("*"):
        if path.is_symlink():
            value = ("link", os.readlink(path))
        elif path.is_file():
            value = ("file", hashlib.sha256(path.read_bytes()).digest())
        else:
            value = ("dir",)
        yield path.relative_to(root), value

if dict(manifest(Path(sys.argv[1]))) != dict(manifest(Path(sys.argv[2]))):
    sys.exit("Mounted bundle differs from the staged application")
PYTHON
if [[ "$mode" == distribution ]]; then
    xcrun stapler validate "$mounted"
    spctl --assess --type execute "$mounted"
fi
hdiutil detach -quiet "$work/mount"
trap - EXIT
if [[ "$mode" == distribution ]]; then
    git archive --format=zip --prefix="tiny-voice-$version/" -o "$out/$name-source.zip" HEAD
    git rev-parse HEAD > "$out/SOURCE_COMMIT"
    signer=.build/sparkle/bin/sign_update
    signature=$("$signer" --account "$identifier" -p "$dmg")
    "$signer" --account "$identifier" --verify "$dmg" "$signature"
    cat > "$out/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Tiny Voice</title>
    <sparkle:bundleIdentifier>$identifier</sparkle:bundleIdentifier>
    <item>
      <title>Tiny Voice $version</title>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$(info LSMinimumSystemVersion)</sparkle:minimumSystemVersion>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %T +0000')</pubDate>
      <enclosure url="https://github.com/$TV_REPOSITORY/releases/download/v$version/$name.dmg" length="$(stat -f %z "$dmg")" type="application/octet-stream" sparkle:edSignature="$signature"/>
    </item>
  </channel>
</rss>
XML
    "$signer" --account "$identifier" "$out/appcast.xml"
    "$signer" --account "$identifier" --verify "$out/appcast.xml"
    (cd "$out" && shasum -a 256 *.zip *.dmg appcast.xml SOURCE_COMMIT > SHA256SUMS)
else
    (cd "$out" && shasum -a 256 *.dmg > SHA256SUMS)
fi
(cd "$out" && shasum -a 256 -c SHA256SUMS)
dest=$(mktemp -d "$PWD/dist/$mode-$version.XXXXXX")
mv "$out" "$dest/assets"
echo "Verified $mode artifacts in $dest/assets"
