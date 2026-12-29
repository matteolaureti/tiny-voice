#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
make runtime
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
python3 - "$dir" <<'PY'
import gzip, hashlib, json, pathlib, sys
out = pathlib.Path(sys.argv[1])
catalog = json.loads(pathlib.Path("dictation/translate.json").read_text())
langs = catalog["languages"]
keys = {"core"} | {code + suffix for code in langs for suffix in ("", "_in", "_out")}
assert len(set(langs)) == 82 and keys == set(catalog["parts"])
for part in catalog["parts"].values():
    assert 0 < part["bytes"] <= 32*1024*1024 and 0 < part["download"] <= 32*1024*1024
    assert len(bytes.fromhex(part["sha256"])) == len(bytes.fromhex(part["compressed"])) == 32
fixture = {"revision": "a" * 40, "languages": ["en", "es", "it"], "parts": {}}
for key in ["core"] + [lang + s for lang in fixture["languages"] for s in ("", "_in", "_out")]:
    raw = key.encode() * 100
    data = gzip.compress(raw)
    (out / key).write_bytes(data)
    fixture["parts"][key] = dict(download=len(data), bytes=len(raw),
        compressed=hashlib.sha256(data).hexdigest(), sha256=hashlib.sha256(raw).hexdigest())
(out / "manifest.json").write_text(json.dumps(fixture))
PY
clang++ -O2 -fobjc-arc -std=c++17 -mmacosx-version-min=15.0 -Ivendor/tinytranslate/include \
  -framework Foundation -framework NaturalLanguage -lz tests/translation.mm \
  dictation/{Translation,TranslationPacks,Packs}.mm .build/libtinyvoice.a -o .build/TestTranslation
.build/TestTranslation "$dir" "$@"
if [[ "${1:-}" == --online ]]; then
    TV_TEST_TRANSLATION_PACKS="$dir" ./script/build_and_run.sh --test
fi
