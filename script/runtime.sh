#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
export MACOSX_DEPLOYMENT_TARGET=15.0
flags=(--crate-type rlib --cfg 'feature="std"' --cfg 'feature="c-api"'
       -C opt-level=3 -C codegen-units=1 -C panic=abort -C embed-bitcode=yes
       --remap-path-prefix "$PWD=.")
rustc --edition 2024 --crate-name tinyasr "${flags[@]}" vendor/tinyasr/src/lib.rs -o .build/libtinyasr.rlib
rustc --edition 2021 --crate-name tinytranslate "${flags[@]}" -C target-cpu=apple-m1 \
    vendor/tinytranslate/src/lib.rs -o .build/libtinytranslate.rlib
rustc --edition 2021 --crate-name tinyvoice --crate-type staticlib \
    --extern tinyasr=.build/libtinyasr.rlib --extern tinytranslate=.build/libtinytranslate.rlib \
    -C opt-level=3 -C codegen-units=1 -C panic=abort -C lto=thin --remap-path-prefix "$PWD=." \
    dictation/Runtime.rs -o .build/libtinyvoice.a
