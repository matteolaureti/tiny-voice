#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-run}
export TV_SPARKLE=0
case "$mode" in
    --package)
        export TV_SPARKLE=1 TV_REPLAY_TEST=0 TV_STARTER=1
        identifier=local.tinyvoce.beam8
        case "${SIGNING_MODE:-}" in
            distribution|development) output=".build/package-$SIGNING_MODE" ;;
            *) echo "Use script/release.sh for packaging." >&2; exit 2 ;;
        esac
        bash script/sparkle.sh ;;
    --test|--test-package)
        export TV_REPLAY_TEST=1 SIGNING_MODE=adhoc TV_STARTER=1
        output=.build/replay-test
        identifier=local.tinyvoice.replay
        if [[ "$mode" == --test-package ]]; then
            export TV_SPARKLE=1 SIGNING_MODE=development
            output=.build/update-test
            bash script/sparkle.sh
        fi ;;
    --build|--verify|run) export TV_REPLAY_TEST=0; output=dist; identifier=local.tinyvoce.beam8 ;;
    *) echo 'Usage: script/build_and_run.sh [--test|--build|--verify]' >&2; exit 2 ;;
esac
mkdir -p "$output"
destination="$PWD/$output/Tiny Voice.app"
for pid in $(pgrep -x TinyVoice || true); do
    if [[ "$(ps -p "$pid" -o command=)" == "$destination/Contents/MacOS/TinyVoice"* ]]; then
        echo "Quit Tiny Voice before updating this build." >&2
        exit 1
    fi
done
# Stage, sign and verify before replacing a working app.
stage=$(mktemp -d "$PWD/$output/.stage.XXXXXX")
app="$stage/Tiny Voice.app"
contents="$app/Contents"
bash script/compile.sh Dictation
mkdir -p "$contents/MacOS" "$contents/Resources"
mkdir -p .build/Voice.iconset
clang++ -O2 -std=c++17 -fobjc-arc -mmacosx-version-min=15.0 -framework Foundation -framework AppKit dictation/Icon.mm dictation/Design.mm -o .build/VoiceIcon
.build/VoiceIcon .build/Voice.iconset
iconutil -c icns .build/Voice.iconset -o "$contents/Resources/Voice.icns"
cp .build/Dictation "$contents/MacOS/TinyVoice"
# Rust archive members can retain absolute object paths in Mach-O debug symbols.
# Drop these before signing and scan raw bytes, including the string table.
xcrun strip -S -x "$contents/MacOS/TinyVoice"
python3 scripts/check_binary.py "$contents/MacOS/TinyVoice"
if [[ "${TV_STARTER:-1}" == 0 && "$mode" != --test ]]; then
    python3 scripts/models.py --slim
else
    python3 scripts/models.py
    cp .build/models/en-es-it-pt.tzf.gz "$contents/Resources/"
fi
cp dictation/translate.json dictation/packs.json .build/models/{tinylid.bin,silero_vad.onnx} "$contents/Resources/"
cp vendor/tinytranslate/LICENSE-EXCEPTION.md "$contents/Resources/TinyTranslate-LICENSE-EXCEPTION.md"
cp LICENSE THIRD_PARTY.md dictation/*-LICENSE.txt "$contents/Resources/"
chmod 644 "$contents/Resources/"*
cat > "$contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Tiny Voice</string>
<key>CFBundleDisplayName</key><string>Tiny Voice</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleIconFile</key><string>Voice.icns</string>
<key>CFBundleExecutable</key><string>TinyVoice</string>
<key>CFBundleIdentifier</key><string>local.tinyvoce.beam8</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>16</string>
<key>CFBundleShortVersionString</key><string>0.9.1</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSMicrophoneUsageDescription</key><string>Tiny Voice uses the microphone to transcribe your voice on this Mac.</string>
</dict></plist>
PLIST
python3 scripts/localize.py "$contents/Resources"
plutil -replace CFBundleIdentifier -string "$identifier" "$contents/Info.plist"
if [[ "$TV_SPARKLE" == 1 ]]; then
    mkdir -p "$contents/Frameworks"
    ditto --noextattr --norsrc .build/sparkle/Sparkle.framework "$contents/Frameworks/Sparkle.framework"
    cp .build/sparkle/LICENSE "$contents/Resources/Sparkle-LICENSE.txt"
    key=$(.build/sparkle/bin/generate_keys --account local.tinyvoce.beam8 -p)
    [[ "$key" =~ ^[A-Za-z0-9+/]{43}=$ ]] || exit 1
    plutil -insert SUPublicEDKey -string "$key" "$contents/Info.plist"
    plutil -insert SUFeedURL -string "https://github.com/${TV_REPOSITORY:?}/releases/latest/download/appcast.xml" "$contents/Info.plist"
    for flag in SUVerifyUpdateBeforeExtraction SURequireSignedFeed SURequireFeedBundleIdentifier; do
        plutil -insert "$flag" -bool YES "$contents/Info.plist"
    done
    if [[ "$mode" == --test-package ]]; then
        plutil -insert SUEnableAutomaticChecks -bool NO "$contents/Info.plist"
    fi
    plutil -insert SUSendsSystemProfile -bool NO "$contents/Info.plist"
fi
bash script/sign.sh "$app" "$destination"
python3 - "$stage" "$destination" <<'PY'
from pathlib import Path
import shutil
import sys
stage, destination = map(Path, sys.argv[1:])
old = stage / "previous.app"
if destination.is_symlink():
    raise ValueError("Refusing to replace a symlink")
if destination.exists():
    destination.rename(old)
try:
    (stage / destination.name).rename(destination)
except OSError:
    if old.exists():
        old.rename(destination)
    raise
if old.is_dir():
    shutil.rmtree(old)
stage.rmdir()
PY
app="$destination"
contents="$app/Contents"
echo "Built $output/Tiny Voice.app"
case "$mode" in
    --test|--test-package)
        tmp=$(mktemp -d)
        trap 'rm -f "$tmp"/{voice.aiff,voice.wav,voice.m4a,result.json}; rmdir "$tmp"' EXIT
        say -v Samantha -o "$tmp/voice.aiff" 'Tomorrow morning I am taking the train to London. This is a sample recording for the speech recognition test.'
        afconvert -f WAVE -d LEI16@16000 -c 1 "$tmp/voice.aiff" "$tmp/voice.wav"
        afconvert -f m4af -d aac@44100 -c 2 "$tmp/voice.aiff" "$tmp/voice.m4a"
        options=()
        if [[ -n "${TV_TEST_TRANSLATION_PACKS:-}" ]]; then
            options=(-TestTranslate it -TestTranslationPacks "$TV_TEST_TRANSLATION_PACKS")
        fi
        open -n -g "$app" --args -TestAudio "$tmp/voice.m4a" -TestMenu YES -SetupComplete YES -TestPacks "$PWD/.build/models" -TestWav "$tmp/voice.wav" -TestOutput "$tmp/result.json" ${options[@]+"${options[@]}"}
        for ((i=0;i<300;i++)); do
            if [[ -s "$tmp/result.json" ]]; then
                cat "$tmp/result.json"
                python3 -c 'import json,sys; v=json.load(open(sys.argv[1])); assert v["ok"] and v["language"]=="en" and set(v["languages"])=={"it","en","es","pt"} and v["key_ms"]>0 and v["partials"]>0' "$tmp/result.json"
                if [[ -n "${TV_TEST_TRANSLATION_PACKS:-}" ]]; then
                    python3 -c 'import json,sys; v=json.load(open(sys.argv[1])); assert v["translated"] and v["translation_partials"]>0 and v["output_language"]=="it"' "$tmp/result.json"
                fi
                exit 0
            fi
            sleep .25
        done
        echo 'No replay result after 75 seconds' >&2; exit 1;;
    --build|--package) exit 0;;
    --verify) open -n "$app"; sleep 3; pgrep -f "^$contents/MacOS/TinyVoice" >/dev/null;;
    run) open -n "$app";;
    *) echo 'Usage: script/build_and_run.sh [--test|--build|--verify]' >&2; exit 2;;
esac
