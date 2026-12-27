#!/bin/bash
# Fetch a pinned Sparkle binary distribution for the release build only.
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.11.1
digest=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
base="$PWD/.build/sparkle"
mkdir -p "$base"
archive="$base/dist.tar.xz"
if ! echo "$digest  $archive" | shasum -a 256 -c - >/dev/null 2>&1; then
    curl -q --proto '=https' -fsSL --retry 3 -o "$archive" \
      "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz"
fi
echo "$digest  $archive" | shasum -a 256 -c -
tar -xf "$archive" -C "$base"
codesign --verify --deep --strict "$base/Sparkle.framework"
