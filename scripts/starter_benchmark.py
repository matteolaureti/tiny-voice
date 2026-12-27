"""Check automatic language selection with synthetic speech from the four starter voices."""
import argparse
import json
from pathlib import Path
import re
import statistics
import subprocess
import tempfile
import wave

ROOT = Path(__file__).resolve().parents[1]
VOICES = {
    "en": ("Samantha", [
        "Tomorrow morning I will take the train to the coast and have lunch with my friends.",
        "Please move the meeting to Thursday and send everyone a copy of the agenda.",
        "The library stays open until eight on Wednesdays during the summer.",
    ]),
    "es": ("Mónica", [
        "Mañana por la mañana voy a tomar el tren a la costa para almorzar con mis amigos.",
        "Por favor, cambia la reunión al jueves y envía a todos una copia del orden del día.",
        "Durante el verano la biblioteca abre hasta las ocho los miércoles.",
    ]),
    "pt": ("Luciana", [
        "Amanhã de manhã vou pegar o trem para o litoral e almoçar com os meus amigos.",
        "Por favor, mude a reunião para quinta-feira e envie a pauta para toda a equipe.",
        "Durante o verão a biblioteca fica aberta até as oito nas quartas-feiras.",
    ]),
    "it": ("Alice", [
        "Domani mattina prenderò il treno per andare al mare e pranzare con i miei amici.",
        "Per favore sposta la riunione a giovedì e manda a tutti una copia del programma.",
        "Durante l'estate la biblioteca rimane aperta fino alle otto del mercoledì.",
    ]),
}


def samples(folder):
    for index in range(3):
        for language, (voice, sentences) in VOICES.items():
            audio = folder / f"{language}-{index}.aiff"
            clip = audio.with_suffix(".wav")
            subprocess.run(["say", "-v", voice, "-r", "150", "-o", audio, sentences[index]], check=True)
            subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16@16000", "-c", "1", audio, clip],
                           check=True)
            yield language, clip


def measure_peak(clips, app):
    # The replay test bundle has its own identifier and never opens a microphone.
    for expected, clip in clips[:len(VOICES)]:
        result = clip.with_suffix(".json")
        run = subprocess.run(["/usr/bin/time", "-l", app, "-TestPacks", ROOT / ".build/models",
                              "-TestWav", clip, "-TestOutput", result],
                             capture_output=True, timeout=90, check=True, text=True)
        stats = json.loads(result.read_text())
        peak = re.search(r"(\d+)\s+peak memory footprint", run.stderr)
        if not peak or not stats["ok"] or set(stats["languages"]) != set(VOICES):
            raise RuntimeError("Expected macOS time -l and only the four starter languages")
        print(f'{expected} detected={stats["language"]} peak_bytes={peak[1]}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--memory", action="store_true",
                        help="also launch the Sparkle replay test app once per language")
    args = parser.parse_args()
    app = ROOT / ".build/update-test/Tiny Voice.app/Contents/MacOS/TinyVoice"
    if args.memory and not app.is_file():
        parser.error("Build the isolated --test-package target first")
    with tempfile.TemporaryDirectory() as temp:
        clips = list(samples(Path(temp)))
        files = [path for _, path in clips]
        with wave.open(str(files[0])) as audio:
            if audio.getframerate() != 16000 or audio.getnchannels() != 1:
                raise RuntimeError("Expected 16 kHz mono audio")
        durations = []
        for number in range(3):
            run = subprocess.run([".build/Replay", "auto", "batch", files[0], *files], cwd=ROOT,
                                 check=True, stdout=subprocess.PIPE)
            rows = [json.loads(line) for line in run.stdout.splitlines()][1:]
            if [r["file"] for r in rows] != [p.name for p in files]:
                raise RuntimeError("Incomplete replay")
            correct = sum(row["language"] == expected and bool(row["text"].strip())
                          for row, (expected, _) in zip(rows, clips))
            duration = sum(row["duration"] for row in rows)
            durations.append(sum(row["seconds"] for row in rows))
            print(f"pass={number + 1} detected={correct}/{len(rows)} "
                  f"audio_s={duration:.3f} processing_s={durations[-1]:.3f}")
        print(f"median_speed={duration / statistics.median(durations):.1f}x")
        if args.memory:
            measure_peak(clips, app)


if __name__ == "__main__":
    main()
