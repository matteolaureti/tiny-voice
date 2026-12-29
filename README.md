<p align="center"><img src="docs/icon.png" width="88" alt="Tiny Voice"></p>

<h1 align="center">Offline Dictation and Translation for Mac with Tiny Voice</h1>

<p align="center"><strong>Hold to dictate or double-tap to go hands-free.</strong><br>
Dictate in 75 languages and variants. Translate into 82 languages on your Mac.</p>

<p align="center"><a href="../../releases/download/v0.9.0/Tiny-Voice-0.9.0-arm64.zip"><strong>Download for Mac · 41.6 MB</strong></a> &nbsp; · &nbsp; <a href="../../releases/download/v0.9.0/Tiny-Voice-0.9.0-arm64.dmg">DMG</a> &nbsp; · &nbsp; <a href="../../releases/tag/v0.9.0">Release notes</a><br>
Apple Silicon · macOS 15+ · Free and open source</p>

| **76.7× real time** | **106 MB of RAM** | **82.7 MB on disk** |
| :---: | :---: | :---: |
| 44 files · Auto · M1 | Dictation only · M1 | 4 speech languages included |

<p align="center"><img src="docs/preview.gif" width="360" alt="A live caption follows the speaker as they dictate a sentence about catching a train."></p>

## Dictate where you already write

Click a text field in your editor, email or chat. Hold **Control + Option + D**
and speak. Release the keys to insert the final text.

- **[Dictate and translate](#dictate--translate-beta).** Choose your target
  language in the main window. Use a separate shortcut or hold the
  translation button.
- **Switch languages between messages.** Automatic detection picks from your
  installed languages each time you dictate.
- **Keep the script you use on your Mac.** Dictate Mandarin in Simplified
  or Traditional Chinese. Set your [writing preferences](#mandarin-cantonese-japanese-and-korean)
  once and leave language detection on.
- **See what the app heard.** A floating caption follows your voice while
  you speak. Hide it in Settings if you prefer a clear screen.
- **Choose where your words go.** Insert into the focused field, copy to the
  clipboard or keep the transcript inside Tiny Voice. You can change the shortcut.
- **Keep names and spellings consistent.** Add a correction such as
  “git hub” → “GitHub” to your [personal dictionary](#personal-dictionary).
- **Recover a recent dictation.** Turn on [local history](#local-history)
  to search and copy a previous transcript.
- **Work offline.** The four included languages are ready on first launch.
  You can dictate without an account or a connection.

Tiny Voice is an independent Mac app built with [TinyASR](https://github.com/dkaraush/tinyasr),
the open-source speech recognition library and models from
[Telegram Messenger](https://huggingface.co/TelegramMessenger/TinyASR).

## 16 min 5 s of audio in 12.58 seconds

The headline measurements come from earlier dictation builds with the
starter pack. See [the translation measurements](docs/BENCHMARKS.md#dictate--translate-beta)
for release latency and peak memory with the optional translator enabled.

On an **M1 MacBook Air with 8 GB of RAM**, Tiny Voice processed 44 recordings
one at a time with automatic language detection. Across five warm runs,
the median was **76.7× real time**. Four runs passed the 66× mark from our
earlier test on short synthetic clips.

<p align="center"><img src="docs/benchmarks/throughput.png" width="560" alt="Five runs on 44 files reached 60.4×, 77.6×, 84.0×, 76.7× and 66.1× real time. The dashed line marks 66×."></p>

All 44 recordings were in Italian. Tiny Voice identified the language
every time. In three more runs on **12 synthetic clips across four languages**,
it picked the right language for all 12 and processed them at a median of
54.5× real time.

Background work matters. During an earlier session with builds running,
the engine processed the same 44 recordings at a median of 12.8×.

### How soon do the words appear?

Live captions appear as you speak. When you release the shortcut, Tiny Voice
can finish early after silence or keep up to 200 ms of trailing speech.
Across eight real-time replays, the median wait for final text fell from
**515 ms to 393 ms** when we replaced a fixed delay and turned on
live captions. That’s **24% less waiting** with the same word error count.
The timer stops before insertion into the active app.

### How accurate was it?

<p align="center"><img src="docs/benchmarks/word-errors.png" width="560" alt="Tiny Voice made 105 word errors and MacParakeet V3 made 119 on 1,875 reference words. Lower is better."></p>

On the same 44 recordings, the word error rate was **5.60% for Tiny Voice**
and **6.35% for MacParakeet V3**.
We used these recordings during development. Results can change with
the speaker, language and microphone.

[See all five runs, the MacParakeet V3 comparison and how to repeat the tests](docs/BENCHMARKS.md)

## Four languages in one 36.9 MB model

**🇬🇧 English · 🇪🇸 Spanish · 🇮🇹 Italian · 🇵🇹 Portuguese**

The app occupies 45.8 MB, including a compressed copy of the starter pack.
On first launch it expands that pack locally. Add only the languages you use
from **Settings → Language**. Most packs take 30–40 MB to download.
Installing all 38 packs would take 1.56 GB for the models alone.

TinyLID selects a language from the installed packs for each dictation.
Early captions can change as more speech arrives. You can also select
a particular writing system manually.

We measured **106 MB** of memory with the earlier dictation app open.
Short dictation replays peaked at **136–147 MB** in the test app.
[Longer recordings and batch processing can use more](docs/BENCHMARKS.md).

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

[Compare Tiny Voice and upstream TinyASR on 24 mixed clips](docs/MIXED_LANGUAGE.md)

<details>
<summary><strong>Explore all 75 languages and variants across 38 packs</strong></summary>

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
scripts, and Latin and Cyrillic options for Uzbek.
The app interface follows macOS in English, French, German, Italian,
Portuguese or Spanish, with English as the fallback.

</details>

## A waveform in the menu bar

Starting with 0.6.2, Tiny Voice opens the guide on first launch and stays in
the menu bar after setup. Click the waveform to copy the last transcript,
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

<p align="center"><img src="docs/home.png" width="510" alt="Tiny Voice with English selected for translation, three available source languages and Control Shift T enabled."></p>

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
menu to open [translation settings](docs/translate.png) and manage all pairs.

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

[See the M1 test results](docs/BENCHMARKS.md#dictate--translate-beta) for
three timed replays in each mode and 320 multilingual translation checks.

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

## Install and set up

1. Expand the ZIP or open the DMG. Drag **Tiny Voice** into Applications
   and launch it from there. Both downloads include the same Developer ID
   signed and Apple-notarized app. The outer disk image is unsigned.
2. Allow **Microphone** to record. **Accessibility** enables insertion in
   other apps. Copying works without it.
3. Choose a shortcut and try speaking for up to five minutes at a time.
   If a field rejects insertion or focus changes, use **Copy**.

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

### Get updates

On 0.6.1, open the app and choose **Tiny Voice → Check for Updates…**.
From 0.6.2 onward, choose **Check for Updates…** from the waveform menu.

To update in the background, open **Automatic updates** and turn on
**Check for Updates Automatically**. Enable **Install Updates Automatically**
to let Sparkle download and install updates. Leave installation off to
review each update yourself.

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
Read [Signing and updates](docs/SIGNING.md) before switching identities.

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
[benchmark guide](docs/BENCHMARKS.md) for scoring and real-time replay.

## License

Tiny Voice is independent software released under the
[GNU GPL version 3 or later](LICENSE). See [third-party notices](THIRD_PARTY.md)
for model provenance, runtime changes and additional licenses.
