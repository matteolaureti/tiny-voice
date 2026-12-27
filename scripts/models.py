"""Fetch the pinned on-device models. No access tokens or Python packages required."""
import argparse
import gzip
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / ".build/models"
CATALOG = json.loads((ROOT / "dictation/packs.json").read_text())
BASE = "https://raw.githubusercontent.com/dkaraush/tinyasr/" + CATALOG["revision"] + "/models/"
AUX = {
    "silero_vad.onnx": ("4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13",
                        "f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31"),
    "tinylid.bin": ("3c5a84e8ef21c8245f07a9fe1f3ea2c0bf1366b2a2db7ecc26668d491ecf8e79",
                    "fd4535843d26625a3267b5ca269e145007c62188da718672930bb409653e64bc"),
}


def verify(data, expected):
    return hashlib.sha256(data).hexdigest() == expected


def save(path, data):
    with tempfile.NamedTemporaryFile(dir=DEST, delete=False) as out:
        out.write(data)
    Path(out.name).replace(path)


def fetch(name, compressed, raw):
    archive = DEST / (name + ".gz")
    target = DEST / name
    data = archive.read_bytes() if archive.is_file() else b""
    if not verify(data, compressed):
        print(f"Downloading {archive.name}", flush=True)
        data = subprocess.check_output(["curl", "--proto", "=https", "-fsSL", "--retry", "3",
                                        "--max-time", "180", BASE + archive.name])
        if not verify(data, compressed):
            raise ValueError(f"Bad compressed checksum for {name}")
        save(archive, data)
    if not target.is_file() or not verify(target.read_bytes(), raw):
        uncompressed = gzip.decompress(data)
        if not verify(uncompressed, raw):
            raise ValueError(f"Bad checksum for {name}")
        save(target, uncompressed)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--slim", action="store_true")
    args = parser.parse_args()
    DEST.mkdir(parents=True, exist_ok=True)
    for model, hashes in AUX.items():
        fetch(model, *hashes)
    if not args.slim:
        pack = next(p for p in CATALOG["packs"] if p["name"] == "en-es-it-pt")
        fetch(pack["name"] + ".tzf", pack["compressed"], pack["sha256"])
