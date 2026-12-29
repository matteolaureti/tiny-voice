#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
bundle=.build/UITest.app/Contents
mkdir -p "$bundle/MacOS"
python3 scripts/localize.py "$bundle/Resources"
cat > "$bundle/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.tinyvoice.uitest</string>
<key>CFBundleExecutable</key><string>TestInterface</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
</dict></plist>
PLIST
clang++ -fobjc-arc -std=c++17 -mmacosx-version-min=15.0 -framework Foundation -framework AppKit -framework Carbon -framework ApplicationServices -framework AVFoundation -framework QuartzCore -framework ImageIO tests/interface.mm dictation/{Downloads,TranslatePanel,TranslationPacks,Setup,Design,Insertion,Shortcut,Packs,Personal,Library}.mm -lz -o "$bundle/MacOS/TestInterface"
for lang in it en es fr de pt; do
    "$bundle/MacOS/TestInterface" -AppleLanguages "($lang)" -Expected "$lang"
done
"$bundle/MacOS/TestInterface" -AppleLanguages "(ja)" -Expected en
clang++ -fobjc-arc -std=c++17 -framework AppKit -framework Foundation -framework Carbon -framework ApplicationServices tests/insertion.mm -o .build/TestInsertion
.build/TestInsertion
clang++ -fobjc-arc -std=c++17 -framework Foundation tests/personal.mm dictation/Personal.mm -o .build/TestPersonal
.build/TestPersonal
