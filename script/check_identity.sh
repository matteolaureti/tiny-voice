#!/bin/bash
set -euo pipefail
for app in "$1" "$2"; do
    codesign --verify --strict "$app"
    codesign -dvvv "$app" 2>&1 | grep '^Authority=' >/dev/null || { echo "A certificate is required." >&2; exit 1; }
done
requirement() { codesign -d -r- "$1" 2>&1 | sed -n 's/^designated => //p'; }
a=$(requirement "$1")
b=$(requirement "$2")
[[ -n "$a" && -n "$b" ]]
codesign --verify --strict -R="$a" "$2"
codesign --verify --strict -R="$b" "$1"
echo "The two builds satisfy each other's designated requirements."
