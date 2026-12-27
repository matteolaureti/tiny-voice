#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-run}
case "$mode" in
    --test) export TV_REPLAY_TEST=1 SIGNING_MODE=adhoc; output=.build/replay-test; identifier=local.tinyvoice.replay ;;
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
if [[ "${TV_STARTER:-1}" == 0 && "$mode" != --test ]]; then
    python3 scripts/models.py --slim
else
    python3 scripts/models.py
    cp .build/models/en-es-it-pt.tzf.gz "$contents/Resources/"
fi
cp dictation/packs.json .build/models/{tinylid.bin,silero_vad.onnx} "$contents/Resources/"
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
<key>CFBundleVersion</key><string>6</string>
<key>CFBundleShortVersionString</key><string>0.6.0</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSMicrophoneUsageDescription</key><string>Tiny Voice uses the microphone to transcribe your voice on this Mac.</string>
</dict></plist>
PLIST
python3 scripts/localize.py "$contents/Resources"
plutil -replace CFBundleIdentifier -string "$identifier" "$contents/Info.plist"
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
    --test)
        tmp=$(mktemp -d)
        trap 'rm -f "$tmp"/{voice.aiff,voice.wav,result.json}; rmdir "$tmp"' EXIT
        say -v Samantha -o "$tmp/voice.aiff" 'Tomorrow morning I am taking the train to London. This is a sample recording for the speech recognition test.'
        afconvert -f WAVE -d LEI16@16000 -c 1 "$tmp/voice.aiff" "$tmp/voice.wav"
        open -n -g "$app" --args -TestPacks "$PWD/.build/models" -TestWav "$tmp/voice.wav" -TestOutput "$tmp/result.json"
        for ((i=0;i<300;i++)); do
            if [[ -s "$tmp/result.json" ]]; then
                cat "$tmp/result.json"
                python3 -c 'import json,sys; v=json.load(open(sys.argv[1])); assert v["ok"] and v["language"]=="en" and set(v["languages"])=={"it","en","es","pt"} and v["key_ms"]>0 and v["partials"]>0' "$tmp/result.json"
                exit 0
            fi
            sleep .25
        done
        echo 'No replay result after 75 seconds' >&2; exit 1;;
    --build) exit 0;;
    --verify) open -n "$app"; sleep 3; pgrep -f "^$contents/MacOS/TinyVoice" >/dev/null;;
    run) open -n "$app";;
    *) echo 'Usage: script/build_and_run.sh [--test|--build|--verify]' >&2; exit 2;;
esac
