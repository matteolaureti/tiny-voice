#!/bin/bash
set -euo pipefail
app=$1
mode=${SIGNING_MODE:-development}
identity=${SIGNING_IDENTITY:-}
timestamp=--timestamp=none
case "$mode" in
    development) kind="Apple Development:" ;;
    distribution) kind="Developer ID Application:"; timestamp=--timestamp ;;
    adhoc) identity=-; echo "Ad hoc build. Permission grants may expire on rebuild." >&2 ;;
    *) echo "Use development, distribution or adhoc for SIGNING_MODE." >&2; exit 2 ;;
esac
if [[ "$mode" != adhoc ]]; then
    identities=$(security find-identity -p codesigning -v | awk -v kind="\"$kind" 'index($0,kind){print $2}')
    if [[ -z "$identity" ]]; then identity="$identities"; fi
    if ! [[ "$identity" =~ ^[[:xdigit:]]{40}$ ]] || ! grep -Fxiq "$identity" <<<"$identities"; then
        echo "Select one valid $kind identity using SIGNING_IDENTITY (certificate fingerprint)." >&2
        echo "For local testing without a certificate, explicitly use SIGNING_MODE=adhoc." >&2
        exit 1
    fi
fi
framework="$app/Contents/Frameworks/Sparkle.framework"
if [[ -d "$framework" ]]; then
    version="$framework/Versions/B"
    # Sign inside out. The microphone entitlement belongs only to the host app.
    for helper in "$version"/XPCServices/*.xpc "$version"/{Autoupdate,Updater.app} "$framework"; do
        codesign --force --options runtime "$timestamp" --sign "$identity" "$helper"
    done
fi
codesign --force --options runtime "$timestamp" --entitlements dictation/TinyVoice.entitlements --sign "$identity" "$app"
codesign --verify --deep --strict "$app"
if [[ -d "${2:-}" && "$mode" != adhoc ]]; then
    if ! bash script/check_identity.sh "$2" "$app"; then
        echo "Identity changed. Move the old build out of dist before switching identities." >&2
        exit 1
    fi
fi
