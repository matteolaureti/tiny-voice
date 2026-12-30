# Tiny Voice guide

[Download Tiny Voice](../README.md#tiny-voice) · [Compatibility](#intel-macs-and-macos-catalina) ·
[Shortcuts](#dictate-hands-free) ·
[Translation](#dictate--translate-beta) · [Audio files](#transcribe-an-audio-file) ·
[Writing systems](#mandarin-cantonese-japanese-and-korean) ·
[Privacy](#language-packs-and-privacy) · [Build from source](#build-from-source)

## Install and set up

1. [Download the DMG](../README.md#tiny-voice) and open it. Drag **Tiny Voice**
   to **Applications** and open the app from there.
2. Allow **Microphone** to record. **Accessibility** enables insertion in
   other apps. Copying works without it.
3. Click in a text field, hold **Control + Option + D** and speak. Release
   to finish. You can dictate for up to five minutes at a time. If the field
   rejects insertion or focus changes, use **Copy**.

For automatic insertion, place the cursor in a text field and use the global
shortcut. With **Copy to clipboard** and **Insert into the active app** on,
Tiny Voice sends **⌘V** to the original app after checking the field and the
clipboard revision. It never presses Return. If macOS shows access enabled
but Tiny Voice reports it as denied after a development build, remove the
old Tiny Voice entry under **Privacy & Security → Accessibility**, then add
the signed app from **Applications** and enable it again.

In **Settings → Dictation**, click the shortcut, hold **Control + Option**
and release to save. To include a letter, press it before releasing the
modifiers. Press **Esc** to cancel. Choose a different shortcut if you use
Control + Option for VoiceOver or other commands. A modifier-only shortcut
starts listening as soon as the combination is held.

Already used an earlier build? Tiny Voice remembers completed setup.
Open **Settings → Show guide** to walk through it again.

### Other downloads

The <a href="../../../releases/tag/v0.9.1">0.9.1 release</a> also includes a
<a href="../../../releases/download/v0.9.1/Tiny-Voice-0.9.1-arm64.zip">ZIP (41.6 MB)</a>.
Extract it and drag **Tiny Voice** to **Applications**. Both downloads contain
the same app, signed with Developer ID and notarized by Apple. The outer disk
image is unsigned.

### Intel Macs and macOS Catalina

Tiny Voice 0.9.1 requires **Apple silicon and macOS 15 or later**.
The [release script](../script/release.sh) ships only an `arm64` executable.
The [app bundle](../script/build_and_run.sh) and the [compiled code](../script/compile.sh)
both set macOS 15.0 as their minimum. On an Intel Mac, updating macOS alone
will not make this download run.

The speech and translation engines use the CPU. They can compile for Intel
without Metal or the Neural Engine. The [standard build](../script/runtime.sh)
targets Apple silicon. An experimental Intel command-line test under Rosetta
on an M1 produced text and detected the expected language for all 12 synthetic
starter clips. This does not establish compatibility on a physical Intel Mac
or on Catalina.

Lowering the version number alone would leave Catalina with calls to APIs
introduced in macOS 11. Examples include [system icons](../dictation/Design.mm),
[audio file types](../dictation/AudioImport.mm) and the
[file picker](../dictation/Dictation.mm). An Intel port for Catalina would
need alternative implementations, packaging changes and testing on that
hardware. There is no supported way to build the full app for Catalina today.

### Get updates

Choose **Check for Updates…** from the waveform menu.

To update in the background, open **Automatic updates** and turn on
**Check for Updates Automatically**. Enable **Install Updates Automatically**
to let Sparkle download and install updates. Leave installation off to
review each update yourself.

## A waveform in the menu bar

Tiny Voice opens the guide on first launch and stays in the menu bar
after setup. Click the waveform to copy the last transcript,
transcribe a recording or open **Settings**. The gear in the main window
also opens Settings directly. Go to **Language → Manage…** to add or remove
language packs. Closing the window keeps the shortcut active. Choose
**Quit Tiny Voice** to stop the app.

### Dictate hands-free

Double-tap your shortcut to keep listening after you let go. A lock and
timer appear next to the waveform. Press the shortcut once more or click
the red stop button to finish. Press **Esc** or click **×** to discard
the recording and restore your previous transcript.

Hands-free dictation is on by default. Turn it off in **Settings → Dictation**
to use hold-to-talk only. A regular hold still finishes on release. Only
a first tap of 220 ms or less waits up to 300 ms for a second press.

### Dictate & Translate (beta)

Speak in one language and insert the translation in another. Tiny Voice uses
[TinyTranslate](https://github.com/dkaraush/tinytranslate) on your Mac.
The translation shortcut starts **off**. Your usual shortcut still dictates
in the language you speak.

1. In the main window, choose **Translate into**. Destinations you can
   use offline appear first with a checkmark.
2. Open **Speech languages** and choose the pair you need. To add a language
   you speak, choose **Language packs** in the same menu.
3. Turn on **Translation shortcut**. Click the keys to change them.
4. Focus a text field and hold **Control + Shift + T**. Release to translate.
   You can also double-tap for hands-free dictation. Press **Esc** to cancel
   before delivery.

<p align="center"><img src="home.png" width="510" alt="Tiny Voice with English selected for translation, three available source languages and Control Shift T enabled."></p>

**Prefer the mouse?** Once a pair is ready, use **Hold to translate** beside
**Hold to dictate**. The button works even with the translation shortcut off.
It shows the result in Tiny Voice and follows your clipboard preference.
Use the shortcut to insert a translation in another app.

**Keep working while packs download.** Queue more pairs, change the destination
or close the window. Tiny Voice shows the progress of each download and lets
you cancel individual requests. You can dictate with installed languages while
a new one downloads. A new speech pack becomes available after the current
dictation finishes. Keep Tiny Voice running until the downloads finish.

Choose **…** in the main window or **Dictate & Translate** in the waveform
menu to open [translation settings](translate.png) and manage all pairs.

Tiny Voice detects the spoken language from your installed speech packs,
even if you set a fixed language for ordinary dictation. Choose from
**82 output languages**. A destination needs no speech pack. Speech variants
can share a translation model. Kurdish translation uses Kurmanji. Sorani
input is unsupported. If you already speak the target language, Tiny Voice
keeps the transcript.

| Example | Extra download | Extra disk space |
| --- | ---: | ---: |
| Italian → English, first pair | 44.5 MiB | 50.5 MiB |
| Add Spanish → English | 9.9 MiB | 11.5 MiB |
| Add English → Italian | 13.8 MiB | 15.8 MiB |

Translation weights are optional. **Installed packs** lists directions
across all destinations. Removing a direction keeps files used by others.

With **Live transcription** on, the overlay shows your speech as you dictate.
Translation starts from the corrected final transcript and appears progressively
after release. Only the completed result goes to the clipboard or active app,
according to your dictation preferences. Use **Original** in Tiny Voice or
**Copy original** in the waveform menu to recover the source.

Tiny Voice tries to preserve names, dictionary spellings, URLs, email addresses,
numbers and technical identifiers. If a direction is missing or a protected
item fails validation, the source stays in Tiny Voice and automatic delivery
is skipped. Names can go undetected and translation can change the meaning.
Check important messages before sending.

[See translation latency, delivery and memory use on M1](BENCHMARKS.md#dictate--translate-beta).

### Personal dictionary

In the waveform menu, choose **Personal dictionary**. Enter what the recognizer
usually writes on the left and the spelling you want on the right, then click
**Add**. Select a row to edit or remove it. You can also use the book icon
in Settings.

| Recognized text | Write as |
| --- | --- |
| git hub | GitHub |
| tiny voice | Tiny Voice |
| mac os | macOS |

Corrections apply to final dictation and imported file text before copying or
insertion. Live captions still show the recognizer’s draft. Entries work across
languages and match whole words or phrases, ignoring case. The longest match
wins and replacements run once. Spacing and punctuation can affect matching,
especially in scripts without spaces. The dictionary supports up to 500 entries
of 160 UTF-16 code units per field. It does not retrain the speech model.

### Local history

History starts **off**. Open **History** in the waveform menu or click the
clock in Settings. Choose **1, 7 or 30 days** to keep up to 100 completed
microphone dictations. Search the text, select a result to read it, then
choose **Copy** or **Remove**. **Clear all** keeps your duration setting.
Turning history off deletes saved entries after confirmation.

History stores the final corrected text, language and time on this Mac.
For translated dictations, it saves the original and translation together
as one entry. Search either text and switch between them before copying.
It excludes audio, drafts, cancelled dictations and imported files. Tiny Voice
expires entries while running and checks again on launch and wake. If the
app is closed at expiry, cleanup runs on the next launch. Clearing history
leaves the current window and system clipboard unchanged.

### Transcribe an audio file

Choose **Transcribe Audio File…** in the waveform menu, click the document
icon in Tiny Voice or press **⌘O** in the app. Select a local recording and
click **Transcribe**. Tiny Voice converts the audio in memory, uses your
selected language or automatic detection, and shows the text in the window.
Use **Copy transcript** when you want it on the clipboard.

File transcription runs without playing the recording and has no five-minute
dictation limit. Click **Cancel** to stop and keep your previous transcript.
A percentage appears when the decoder reports the duration.

- macOS handles formats including MP3, M4A, AAC, WAV, FLAC, AIFF and CAF.
  Codec support, including Ogg and Opus, depends on the macOS version.
- For other files, such as WebM and WMA, Tiny Voice can offer to use an
  existing local FFmpeg installation. It asks first and shows the executable
  path. FFmpeg is optional and is never bundled or downloaded by the app.
  The fallback streams audio through pipes and disables network protocols.
  Encrypted files and formats that require seeking may fail.

## Four languages in one 36.9 MB model

**🇬🇧 English · 🇪🇸 Spanish · 🇮🇹 Italian · 🇵🇹 Portuguese**

The app occupies 45.8 MB, including a compressed copy of the starter pack.
On first launch it expands that pack locally. Add only the languages you use
from **Settings → Language**. Most packs take 30–40 MB to download.
Installing all 38 packs would take 1.56 GB for the models alone.

TinyLID selects a language from the installed packs for each dictation.
Early captions can change as more speech arrives. You can also select
a particular writing system manually.

The [pack catalog](../dictation/packs.json) lists all 94 recognition codes,
including Arabic varieties, Simplified and Traditional Chinese, Japanese
scripts, and Latin and Cyrillic options for Uzbek.
The app interface follows macOS in English, French, German, Italian,
Portuguese or Spanish, with English as the fallback.

[See all 75 supported languages and variants](../README.md#speech-languages).

### Mandarin, Cantonese, Japanese and Korean

| Language | Writing options | Download | On disk |
| --- | --- | ---: | ---: |
| 🇨🇳 🇹🇼 Mandarin | 简体中文 · 繁體中文 | 37.2 MB | 49.9 MB |
| 🇭🇰 Cantonese | 粵語 · separate voice model | 39.7 MB | 44.4 MB |
| 🇯🇵 Japanese | 日本語 · ひらがな · カタカナ | 38.8 MB | 43.3 MB |
| 🇰🇷 Korean | 한글 | 37.8 MB | 42.2 MB |

**One Mandarin download covers both scripts.** Say the same sentence and
get 今天下午我们一起去图书馆吧。 or 今天下午我們一起去圖書館吧。

With **Automatic** selected, Tiny Voice follows the first matching language
in your Mac’s preferred languages. For Chinese, an explicit script wins.
Otherwise it uses that language’s region, then the Mac’s region. Taiwan,
Hong Kong and Macao default to Traditional. Other regions default to Simplified.

In **Settings → Language → Writing system**, choose Chinese, Japanese or
Uzbek and pick a script. Choose **Mac** to follow the system again. Japanese
defaults to standard writing and Uzbek to Latin unless a supported script
is specified. A manually selected dictation language always takes priority.

**Mixing languages?** Tiny Voice selects one recognition language per recording.
In a small synthetic test it kept “GitHub” and “Zoom” in Mandarin sentences,
but missed “pull request” and “Python”. It often dropped Italian or Japanese
when the speaker switched languages. For longer switches, start a new dictation.

[Compare Tiny Voice and upstream TinyASR on 24 mixed clips](MIXED_LANGUAGE.md)

## Language packs and privacy

Installing or removing a pack affects all languages in that pack.
Tiny Voice checks SHA-256 hashes before and after
decompression and saves each model atomically. An update preserves the
existing selection, including packs you removed.

The app downloads models from pinned upstream GitHub revisions. Optional
translation downloads come from [TinyTranslate](https://github.com/dkaraush/tinytranslate/tree/f288daba198a8ff34afe7817fe2fa82f6eebfdb7/models)
and live in `~/Library/Application Support/TinyVoce/Translation/`.
For speech recognition,
[Hugging Face](https://huggingface.co/TelegramMessenger/TinyASR) hosts the
model card and training resources. Installed packs live in
`~/Library/Application Support/TinyVoce/Models/` for compatibility with
earlier builds. The compressed starter copy stays inside the signed app.

- The app processes microphone audio in memory. It has no analytics, account
  system, transcription service or saved audio history. Model requests expose
  the requested pack and normal network metadata to GitHub.
- Personal dictionary and optional history files live in
  `~/Library/Application Support/TinyVoce/Personal/`. The directory is marked
  for exclusion from backups. Files have owner-only permissions and no
  additional app-level encryption. Software running as your user could read them.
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
Read [Signing and updates](SIGNING.md) before switching identities.

The default build includes the starter pack. Set `TV_STARTER=0` to build a
smaller app with language and voice detection only. Install a recognition
pack from Settings before dictating.

## Development

Silero detects speech. A lightweight decoder handles live captions while
the TinyASR Rust decoder uses beam width 8 for final text. Four CPU workers
share the work. The decoder reuses buffers and skips candidates below
the beam cutoff. The translation path uses TinyTranslate with beam width 2
and two Rust worker threads. It warms one direction while recording and
unloads the translation model after about 90 seconds of inactivity.

```sh
make check              # Model verification, removal and silence handling
.build/Check --network  # Optional end-to-end French/German pack download
make test               # UI, insertion, stereo M4A import and synthetic dictation
bash script/test_translation.sh --online  # Optional download and speech-to-translation test
make replay             # Build the local latency measurement tool
python3 scripts/starter_benchmark.py  # Test the four starter languages
```

The multilingual benchmark uses the Samantha, Mónica, Luciana and Alice system voices.
The UI and synthetic dictation tests require a graphical macOS session and
the English Samantha system voice. The replay app uses a separate bundle ID.
The insertion tests use simulated fields and an isolated pasteboard.

To measure your own audio, run `python3 scripts/benchmark.py /path/to/wavs`
after building Replay. The wrapper prints aggregate metrics. See the
[benchmark guide](BENCHMARKS.md) for scoring and real-time replay.
