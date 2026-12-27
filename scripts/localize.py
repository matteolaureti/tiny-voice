"""Generate native .lproj resources and validate each localized format string."""
import csv
from pathlib import Path
import plistlib
import re
import sys

ROOT = Path(__file__).resolve().parents[1] / "dictation"
MIC = "Tiny Voice uses the microphone to transcribe your voice on this Mac."


def build(dest):
    with (ROOT / "Translations.csv").open(encoding="utf-8") as file:
        reader = csv.reader(file, delimiter="|")
        languages = next(reader)
        tables = {lang: {} for lang in languages}
        for row in reader:
            if len(row) != len(languages) or not all(row) or row[0] in tables["en"]:
                raise ValueError(f"Bad translation row {reader.line_num}")
            for lang, value in zip(languages, row):
                fmt = r"%[.0-9l]*[@fud]"
                if re.findall(fmt, value) != re.findall(fmt, row[0]):
                    raise ValueError(f"Format mismatch in {lang} for {row[0]}")
                tables[lang][row[0]] = value
    keys = {MIC}
    for path in ROOT.glob("*.mm"):
        keys.update(re.findall(r'TV\(@"([^"]+)"\)', path.read_text()))
    difference = keys.symmetric_difference(tables["en"])
    if difference:
        raise ValueError(f"Missing or unused translations: {difference}")
    for lang, values in tables.items():
        folder = dest / f"{lang}.lproj"
        folder.mkdir(parents=True, exist_ok=True)
        info = {"NSMicrophoneUsageDescription": values.pop(MIC)}
        for name, items in [("Localizable", values), ("InfoPlist", info)]:
            (folder / f"{name}.strings").write_bytes(plistlib.dumps(items, fmt=plistlib.FMT_BINARY))
    print(f"{len(keys)} strings, {len(tables)} languages")


if __name__ == "__main__":
    build(Path(sys.argv[1]))
