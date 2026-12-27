<p align="center"><img src="docs/icon.png" width="104" alt=""></p>
<h1 align="center">Tiny Voice</h1>
<p align="center">Hold a shortcut. Speak. Release to type.</p>
<p align="center"><strong>Offline dictation for Apple Silicon · macOS 15+ · GPL-3.0-or-later</strong></p>

<p align="center"><img src="docs/preview.gif" width="360" alt="The floating audio meter and live caption update while dictating a sentence."></p>

**[Download Tiny Voice for Apple Silicon (ZIP)](../../releases/download/v0.6.1/Tiny-Voice-0.6.1-arm64.zip)** · [Disk image (DMG)](../../releases/download/v0.6.1/Tiny-Voice-0.6.1-arm64.dmg) · [Release notes and checksums](../../releases/tag/v0.6.1)

Hold **Control + Option + D** in a text field. Tiny Voice shows an optional
live caption while you speak. Release to copy the final text or insert it
into the app where you started. Customize the shortcut and these behaviors
during setup or in Settings.

Tiny Voice is an independent Mac app built on [TinyASR](https://github.com/dkaraush/tinyasr),
the speech recognition library and models released by
[Telegram Messenger](https://huggingface.co/TelegramMessenger/TinyASR).
One **32.2 MB** compressed pack covers English, Italian, Spanish and Portuguese.
After installation, dictation runs on your Mac without a network connection.

## What fits in one language pack?

We tested the standard pack on a MacBook Air with an Apple M1 and 8 GB of memory.
The same **44 Italian recordings** contained **16 min 5 s** of speech and
**1,875 reference words**. Lower word error rate (WER) is better.

| Recognizer | Word errors | WER |
| --- | ---: | ---: |
| **Tiny Voice · automatic language detection** | **105** | **5.60%** |
| Tiny Voice · Italian selected | 105 | 5.60% |
| MacParakeet V3 · raw CLI | 119 | 6.35% |

TinyLID identified Italian on **44 of 44** recordings. Automatic selection
matched the fixed-language error count. Tiny Voice made 14 fewer word errors
than MacParakeet V3 on this private development set. Results can differ for
other speakers and languages.

### How soon is the text ready?

We replayed the same eight clips at real speed and measured from simulated
key release to final text. Each configuration made 11 errors in 248 words.

| Configuration | Median | Under 250 ms | Live caption before release |
| --- | ---: | ---: | ---: |
| Fixed 200 ms tail, captions off | 515 ms | 0/8 | Off |
| **Adaptive tail, captions on** | **393 ms** | **4/8** | **8/8** |

The median fell by **122 ms**. Five of eight pairs were faster. The
recognizer keeps listening briefly if speech may still be present. When
the ending is quiet, it can finish sooner. The small test changed two
settings together and excludes keyboard delivery and text insertion.

### How fast is file transcription?

On this busy M1, Tiny Voice transcribed **16 min 5 s** of audio at
**12.8× real time** with automatic language selection. Choosing Italian
in advance reached **20.7×**. Both modes made the same number of word errors
in every pass.

| Standard pack | Median total time over three warm runs | WER |
| --- | ---: | ---: |
| Automatic | 75.18 s | 5.60% |
| Italian selected | 46.66 s | 5.60% |

Earlier development tests of the serial, fixed-language Rust runner reached
**48.9×** (19.72 s), alongside **51.1×** (18.88 s) for MacParakeet V3.
Those were separate CLI runs with different timing boundaries. System load
had a substantial impact. These figures describe the time needed to process
a folder of recordings.

See [measurements, limitations and reproduction steps](docs/BENCHMARKS.md)
for all runs, including slower results and the historical four-file throughput
experiment. The recordings and transcripts are private.

## Under the hood

- **Native macOS** — AppKit, AVFoundation, a configurable global shortcut and a
  floating level meter. The app captures audio in memory.
- **Two decoding paths** — a lightweight draft updates the live caption. The
  final Rust decoder uses beam width 8 with four CPU workers. It reuses scratch
  buffers and skips candidates below the beam cutoff.
- **On-device language selection** — Silero detects voice activity and TinyLID
  chooses a language from the installed packs. The first draft uses the last
  language or a system preference while the detector listens.
- **Small models** — TinyASR uses INT4 weights. Install additional packs
  independently and remove the ones you no longer need.

## Install the standard edition

1. Download the app ZIP above and double-click to expand it, or open the DMG.
2. Drag **Tiny Voice** to Applications. Eject the disk image if you used one.
3. Launch Tiny Voice from Applications. Complete setup to choose a shortcut
   and permissions.

The app in both downloads is signed with Developer ID and notarized by Apple.
The outer disk image is unsigned. The attached `SHA256SUMS` file covers both
downloads. **Code → Download ZIP** contains the source tree.

## Build from source

Use an Apple Silicon Mac running macOS 15 or newer, Xcode with the macOS SDK
and command-line tools, Python 3, and a recent stable [Rust toolchain](https://rustup.rs/)
with the 2024 edition. Run these commands from the repository root.

```sh
# For local testing without an Apple signing certificate
SIGNING_MODE=adhoc make app
open "dist/Tiny Voice.app"
```

For regular use, choose **one signing method from the first build**. If your
keychain has an Apple Development identity, use `make app` instead. Ad hoc
signatures can trigger new permission requests after every build.
Read [Signing and updates](docs/SIGNING.md) before switching identities.

## First run

1. Choose a language or let Tiny Voice identify one of the installed languages.
2. Allow Microphone for recording. Grant Accessibility if you want to insert
   text in other apps. Copying works without Accessibility.
3. Pick an available shortcut. Hold it while speaking for up to five minutes.
   The live draft may change when the final decoder finishes.

If the focused app or field changes, automatic insertion may be skipped.
Some editors restrict Accessibility. Use **Copy** when direct insertion fails.

## Languages and downloads

| Component | Availability |
| --- | --- |
| App interface | English, French, German, Italian, Portuguese and Spanish, selected by macOS with English fallback |
| Starter pack | English, Spanish, Italian and Portuguese in one shared model |
| Full catalog | 38 packs total covering 75 languages according to TinyASR. The 94 catalog codes include writing systems and variants. |

The default build fetches TinyLID, Silero and the compressed starter pack.
On a fresh installation the app expands the starter pack locally (32.2 MB
compressed, 36.9 MB installed). To build without any bundled speech recognition
pack, use `TV_STARTER=0 make app` with your chosen signing mode. This smaller app
still includes language and voice detection. Download a pack before dictating.

Use the pack manager to add or remove a whole pack. Additional downloads are
about 30–40 MB each. The app fetches them from the upstream GitHub repository
at the revision in [packs.json](dictation/packs.json). It verifies sizes and
SHA-256 hashes before and after decompression, then saves the result atomically.
[Hugging Face](https://huggingface.co/TelegramMessenger/TinyASR) hosts the model
card and training resources. You do not need a token or a Hugging Face account.

Installed packs live in `~/Library/Application Support/TinyVoce/Models/` for
compatibility with earlier builds. Removing a pack deletes its installed copy.
The compressed starter copy remains inside the signed app. Updates respect an
existing models directory, even if you have removed every pack.

## Privacy

- The app processes microphone audio in memory. It has no analytics, account
  system, transcription service or saved audio history. Model requests expose
  the requested pack and normal network metadata to GitHub.
- **Auto-copy is on by default.** Clipboard managers and Universal Clipboard
  may retain or sync the text. Insertion can also temporarily use the clipboard
  for a paste fallback. Disable both behaviors to keep results in the app.
- The packaged edition uses [Sparkle](https://sparkle-project.org/) for
  optional update checks via GitHub. It asks for permission on the second
  launch. You can change that choice in the app menu. Local builds from
  `make app` omit Sparkle.
- The replay tool prints filenames and transcripts. Keep its output private.
  Please use synthetic examples for bug reports.

## Development

```sh
make check              # Model verification, removal and silence handling
.build/Check --network  # Optional end-to-end French/German pack download
make test               # Also check the UI, insertion and synthetic dictation
make replay             # Build the local latency measurement tool
```

The UI and synthetic dictation tests require a graphical macOS session and
the English Samantha system voice. The replay app uses a separate bundle ID.
The insertion tests use simulated fields and an isolated pasteboard.

To measure your own audio, run `python3 scripts/benchmark.py /path/to/wavs`
after building Replay. The wrapper prints aggregate metrics. See the
[benchmark guide](docs/BENCHMARKS.md) for scoring and real-time replay.

## License

Tiny Voice is independent software released under the
[GNU GPL version 3 or later](LICENSE). See [third-party notices](THIRD_PARTY.md)
for model provenance, runtime changes and additional licenses.
