<p align="center"><img src="docs/icon.png" width="104" alt=""></p>
<h1 align="center">Tiny Voice</h1>
<p align="center">Push-to-talk dictation for Apple Silicon. Speech stays on your Mac.</p>

<p align="center"><img src="docs/preview.gif" width="360" alt="The floating audio meter and live caption update while dictating a sentence."></p>

Hold **Control + Option + D** in a text field. Speak, then release the keys.
Tiny Voice shows an optional live caption, copies the final text, and can insert
it into the field where you started. Customize the shortcut and each of these
behaviors during setup or in Settings.

Tiny Voice uses native AppKit, a Rust build of [TinyASR](https://github.com/dkaraush/tinyasr)
with beam width 8, TinyLID for spoken language detection, and Silero for voice
activity detection. Inference runs on the CPU. Once the language packs are
installed, dictation works offline.

## Build and run

This is a **source release**. The GitHub ZIP contains source and build scripts.
There is currently no notarized app download.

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

See [M1 measurements and methodology](docs/BENCHMARKS.md) for historical
accuracy, batch throughput, and shortcut release latency. These measure
different parts of the system.

## License

Tiny Voice is independent software released under the
[GNU GPL version 3 or later](LICENSE). See [third-party notices](THIRD_PARTY.md)
for model provenance, runtime changes and additional licenses.
