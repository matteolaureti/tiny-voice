<p align="center"><img src="docs/icon.png" width="104" alt=""></p>
<h1 align="center">Tiny Voice</h1>
<p align="center"><strong>Offline dictation with automatic language detection for Apple Silicon.</strong></p>
<p align="center">75 languages and variants · 38 packs · macOS 15+ · GPL-3.0-or-later</p>

<p align="center"><img src="docs/preview.gif" width="360" alt="The floating audio meter and live caption update while dictating a sentence."></p>

**[Download Tiny Voice for Apple Silicon (ZIP)](../../releases/download/v0.6.1/Tiny-Voice-0.6.1-arm64.zip)** · [Disk image (DMG)](../../releases/download/v0.6.1/Tiny-Voice-0.6.1-arm64.dmg) · [Release notes and checksums](../../releases/tag/v0.6.1)

Hold **Control + Option + D** in a text field, speak, then release to type.
Leave the language set to **Automatic** and switch languages between
dictations without touching a menu. Live captions, automatic copying, text
insertion and the shortcut are all configurable.

Tiny Voice is an independent native Mac app built on [TinyASR](https://github.com/dkaraush/tinyasr),
the speech recognition library and models released by
[Telegram Messenger](https://huggingface.co/TelegramMessenger/TinyASR).
Speech recognition and language detection run on your Mac, even offline.

## Storage and memory

| Download | Installed with four languages | Memory while open | Peak memory in short replays |
| ---: | ---: | ---: | ---: |
| **41.4 MB** ZIP | **82.6 MB** | **106 MB** | **136–147 MB** |

Measured on a MacBook Air M1 with 8 GB of memory. Disk usage includes the app
and its working model. The open-app value is a snapshot of the installed
release. Peaks come from eight short runs of the replay test app and can
vary with dictation length and language pack.

## Automatic language detection

The standard edition comes with **🇬🇧 English, 🇪🇸 Spanish, 🇮🇹 Italian and
🇵🇹 Portuguese** in one shared pack. No account or first-run model download
is needed. Add more from **Settings → Language**. For example, installing
the French and German pack brings the automatic choices to six.

TinyLID listens to speech detected by Silero and selects one of the installed
languages for each dictation. The first caption can change as more speech
arrives. For a particular writing system, choose it manually.

### Supported languages

Bold entries are included. TinyASR counts the two Kurdish varieties and
the two Norwegian written standards separately. The table groups additional
scripts and regional variants under their language names.

| A–G | G–N | N–V |
| --- | --- | --- |
| 🇿🇦 Afrikaans | 🇬🇷 Greek | 🇳🇴 Norwegian (Nynorsk) |
| 🇦🇱 Albanian | 🇮🇳 Gujarati | 🇮🇳 Odia |
| 🇪🇹 Amharic | 🇮🇱 Hebrew | 🇮🇷 Persian |
| 🌍 Arabic | 🇮🇳 Hindi | 🇵🇱 Polish |
| 🇦🇲 Armenian | 🇭🇺 Hungarian | 🇵🇹 **Portuguese** |
| 🇮🇳 Assamese | 🇮🇸 Icelandic | 🇮🇳 Punjabi |
| 🇦🇿 Azerbaijani | 🇮🇩 Indonesian | 🇷🇴 Romanian |
| 🌐 Bashkir | 🇮🇹 **Italian** | 🇷🇺 Russian |
| 🇧🇾 Belarusian | 🇯🇵 Japanese | 🇷🇸 Serbian |
| 🇧🇩 Bengali | 🇮🇳 Kannada | 🇱🇰 Sinhala |
| 🇧🇦 Bosnian | 🇰🇿 Kazakh | 🇸🇰 Slovak |
| 🇧🇬 Bulgarian | 🇰🇭 Khmer | 🇸🇮 Slovenian |
| 🇲🇲 Burmese | 🇰🇷 Korean | 🇪🇸 **Spanish** |
| 🇭🇰 Cantonese | ☀️ Kurdish (Kurmanji) | 🇸🇪 Swedish |
| 🇨🇳 Chinese | ☀️ Kurdish (Sorani) | 🇹🇯 Tajik |
| 🇭🇷 Croatian | 🇰🇬 Kyrgyz | 🇮🇳 Tamil |
| 🇨🇿 Czech | 🇱🇦 Lao | 🌐 Tatar |
| 🇩🇰 Danish | 🇱🇻 Latvian | 🇮🇳 Telugu |
| 🇳🇱 Dutch | 🇱🇹 Lithuanian | 🇹🇭 Thai |
| 🇬🇧 **English** | 🇲🇰 Macedonian | 🇹🇷 Turkish |
| 🇪🇪 Estonian | 🇲🇾 Malay | 🇹🇲 Turkmen |
| 🇫🇮 Finnish | 🇮🇳 Malayalam | 🇺🇦 Ukrainian |
| 🇫🇷 French | 🇮🇳 Marathi | 🇵🇰 Urdu |
| 🇬🇪 Georgian | 🇲🇳 Mongolian | 🇺🇿 Uzbek |
| 🇩🇪 German | 🇳🇴 Norwegian (Bokmål) | 🇻🇳 Vietnamese |

The [pack catalog](dictation/packs.json) lists all 94 recognition codes,
including Arabic varieties, Simplified and Traditional Chinese, Japanese
scripts, and Latin and Cyrillic options for Serbian and Uzbek.
The app interface follows macOS in English, French, German, Italian,
Portuguese or Spanish, with English as the fallback.

## Performance on Apple Silicon

| Improvement | Result on Apple M1 |
| --- | --- |
| **Automatic language detection** | Correctly identified all 12 synthetic clips across the four included languages in each of six runs. |
| **Faster final text** | Adaptive timing with captions on cut median release-to-text time by **24%** in replay, from **515 ms to 393 ms**, compared with a fixed delay and captions off. Both configurations made the same number of word errors. |
| **Local file processing** | With automatic detection, **56.3 s** of synthetic audio took **0.85 s** to process (about **66×** real time). On 44 private recordings under heavier load, the median was **12.8×** real time. |
| **On-demand models** | The starter model takes **36.9 MB** after extraction. Installing every recognition pack would take **1.56 GB** for models alone. |

The app uses a lightweight decoder for live captions and the TinyASR Rust
decoder with beam width 8 for the final text. Four CPU workers share the
work. The decoder reuses buffers and skips candidates below the beam cutoff.
At key release, Tiny Voice can finish early after silence or keep up to
200 ms of trailing audio when speech may still be present.

The language test measures selection on synthetic speech. The latency
comparison used eight real-time replays and excludes text insertion.
[See the test methods, accuracy results and limitations](docs/BENCHMARKS.md).

## Install and set up

1. Expand the ZIP or open the DMG. Drag **Tiny Voice** into Applications
   and launch it from there. Both downloads include the same Developer ID
   signed and Apple-notarized app. The outer disk image is unsigned.
2. Allow **Microphone** to record. **Accessibility** enables insertion in
   other apps. Copying works without it.
3. Choose a shortcut and try speaking for up to five minutes at a time.
   If a field rejects insertion or focus changes, use **Copy**.

Already used an earlier build? Tiny Voice remembers completed setup.
Open **Settings → Show guide** to walk through it again.

## Language packs and privacy

Installing or removing a pack affects all languages in that pack. Additional downloads are
about 30–40 MB each. Tiny Voice checks SHA-256 hashes before and after
decompression and saves each model atomically. An update preserves the
existing selection, including packs you removed.

The app fetches models from the pinned upstream GitHub revision.
[Hugging Face](https://huggingface.co/TelegramMessenger/TinyASR) hosts the
model card and training resources. Installed packs live in
`~/Library/Application Support/TinyVoce/Models/` for compatibility with
earlier builds. The compressed starter copy stays inside the signed app.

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

The default build includes the starter pack. Set `TV_STARTER=0` to build a
smaller app with language and voice detection only. Install a recognition
pack from Settings before dictating.

## Development

```sh
make check              # Model verification, removal and silence handling
.build/Check --network  # Optional end-to-end French/German pack download
make test               # Also check the UI, insertion and synthetic dictation
make replay             # Build the local latency measurement tool
python3 scripts/starter_benchmark.py  # Test the four starter languages
```

The multilingual benchmark uses the Samantha, Mónica, Luciana and Alice system voices.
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
