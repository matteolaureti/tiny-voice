#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
make runtime
more=()
if [[ "$1" == Dictation ]]; then more=(-framework NaturalLanguage -framework AudioToolbox -framework UniformTypeIdentifiers dictation/Translation.mm dictation/TranslationPacks.mm dictation/Downloads.mm dictation/TranslatePanel.mm dictation/Personal.mm dictation/Library.mm dictation/AudioImport.mm dictation/Shortcut.mm dictation/Design.mm dictation/Setup.mm dictation/Overlay.mm dictation/Insertion.mm); fi
if [[ "${TV_SPARKLE:-0}" == 1 && "$1" == Dictation ]]; then
    more+=(-DTV_SPARKLE=1 -F.build/sparkle -framework Sparkle -Wl,-rpath,@executable_path/../Frameworks)
fi
clang++ -DTV_REPLAY_TEST="${TV_REPLAY_TEST:-0}" -O3 -std=c++17 -fobjc-arc -mmacosx-version-min=15.0 -Ivendor/tinyasr/include -Ivendor/tinytranslate/include -framework AVFAudio -framework AVFoundation -framework Foundation -framework CoreMedia -framework QuartzCore -framework AppKit -framework Carbon -framework ApplicationServices -lz ${more[@]+"${more[@]}"} dictation/Draft.mm dictation/Packs.mm dictation/Engine.mm "dictation/$1.mm" .build/libtinyvoice.a -o ".build/$1"
