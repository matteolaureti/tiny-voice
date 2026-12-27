"""Measure local mono 16 kHz WAVs. Emit only aggregate results by default."""
import argparse
import json
import math
from pathlib import Path
import re
import statistics
import subprocess
import unicodedata


def words(text):
    text = unicodedata.normalize("NFC", text.casefold()).replace("’", "'").replace("‘", "'")
    return re.findall(r"[^\W_]+(?:'[^\W_]+)*", re.sub(r"\bokay\b", "ok", text))


def errors(ref, hyp):
    previous = list(range(len(hyp) + 1))
    for index, word in enumerate(ref, start=1):
        current = [index]
        for j, candidate in enumerate(hyp):
            current.append(min(current[-1] + 1, previous[j + 1] + 1,
                               previous[j] + (word != candidate)))
        previous = current
    return previous[-1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--language", default="auto")
    parser.add_argument("--speed", default="batch", help="batch or a prefix speed from 1 to 100")
    parser.add_argument("--references", action="store_true", help="score against adjacent UTF-8 .txt files")
    parser.add_argument("--warmup", type=Path, help="discard the first run of this file")
    args = parser.parse_args()
    files = sorted(args.folder.resolve().glob("*.wav"))
    if not files:
        parser.error("No WAV files found")
    inputs = ([args.warmup.resolve()] if args.warmup else []) + files
    proc = subprocess.run([".build/Replay", args.language, args.speed, *inputs],
                          cwd=Path(__file__).resolve().parents[1], stdout=subprocess.PIPE)
    if proc.returncode:
        parser.error(f"Replay failed with code {proc.returncode}")
    rows = [json.loads(line) for line in proc.stdout.splitlines()]
    if [row["file"] for row in rows] != [p.name for p in inputs]:
        parser.error("Incomplete replay")
    if args.warmup:
        rows.pop(0)
    duration = sum(row["duration"] for row in rows)
    stats = dict(clips=len(rows), audio_s=round(duration, 2))
    if args.speed == "batch":
        elapsed = sum(row["seconds"] for row in rows)
        stats.update(processing_s=round(elapsed, 3), realtime_multiple=round(duration / elapsed, 2))
    else:
        times = sorted(row["key_ms"] for row in rows)
        stats.update(median_ms=round(statistics.median(times), 2),
                     p90_ms=round(times[math.ceil(0.9 * len(times)) - 1], 2),
                     under_250_ms=sum(t < 250 for t in times),
                     with_preview=sum(row["partials"] > 0 for row in rows))
    if args.references:
        total = count = 0
        for path, row in zip(files, rows):
            ref = words(path.with_suffix(".txt").read_text(encoding="utf-8"))
            count += errors(ref, words(row["text"]))
            total += len(ref)
        if not total:
            parser.error("Empty references")
        stats.update(reference_words=total, errors=count, wer_percent=round(100 * count / total, 2))
    print(json.dumps(stats, indent=2))


if __name__ == "__main__":
    main()
