<h1 align="center"><img src="docs/icon.png" width="72" alt=""><br>Tiny Voice</h1>

<p align="center"><strong>Offline dictation and translation for Mac</strong></p>

<p align="center">
  <a href="../../releases/download/v0.9.1/Tiny-Voice-0.9.1-arm64.dmg"><img src="docs/download-mac.svg" width="236" alt="Download Tiny Voice for Mac as a DMG (42.8 MB)"></a><br>
  <a href="../../releases/download/v0.9.1/Tiny-Voice-0.9.1-arm64.dmg">Tiny Voice 0.9.1 · DMG · 42.8 MB</a> · Free
</p>

## Minimum requirements

You need **Apple silicon** and **macOS 15 (Sequoia) or later**. [Check your Mac](https://support.apple.com/en-us/116943).<br>
Intel Macs and macOS 10.15 Catalina are unsupported. [See compatibility details](docs/GUIDE.md#intel-macs-and-macos-catalina).

## Install and set up

1. **Open the downloaded DMG.** Drag **Tiny Voice** into the **Applications** folder.
2. **Launch it from Applications.** Allow **Microphone** to dictate and **Accessibility** for automatic insertion.
3. **Click in a text field.** Hold <kbd>Control</kbd>&nbsp;+&nbsp;<kbd>Option</kbd>&nbsp;+&nbsp;<kbd>D</kbd> while you speak. Release to finish.

<p align="center"><img src="docs/preview.gif" width="360" alt="A live caption updates as someone dictates a sentence about catching a train."></p>

Tiny Voice copies your text by default. If you skip Accessibility, paste with
<kbd>⌘V</kbd>. Click the waveform in the **menu bar** to change your shortcut or open Settings.

[Guide](docs/GUIDE.md) · [Languages](#speech-languages) · [Benchmarks](#performance-on-apple-m1) · [Privacy](docs/GUIDE.md#language-packs-and-privacy)

## What you can do

- **Dictate hands-free.** Double-tap your shortcut to start. Press it again to finish or **Esc** to cancel.
- **[Dictate and translate](docs/GUIDE.md#dictate--translate-beta) (beta).** Choose from 82 output languages, download the pair and enable **Control + Shift + T**. Release the keys to translate.
- **[Transcribe a recording](docs/GUIDE.md#transcribe-an-audio-file).** Choose **Transcribe Audio File…** in the menu bar to open an MP3, M4A, WAV, FLAC or another supported file.
- **Save corrections** in your [personal dictionary](docs/GUIDE.md#personal-dictionary) or turn on [local history](docs/GUIDE.md#local-history) to find a past dictation.

## Speech languages

**🇬🇧 English · 🇪🇸 Spanish · 🇮🇹 Italian · 🇵🇹 Portuguese** work offline from the first launch.

Tiny Voice supports **75 languages and variants** across 38 packs. Add the ones
you need in **Settings → Language**. Tiny Voice detects one language per
recording. Audio stays on your Mac. No account is required.

[Choose a writing system](docs/GUIDE.md#mandarin-cantonese-japanese-and-korean)
for Mandarin, Japanese or Uzbek, or let Tiny Voice follow your Mac.
One Mandarin pack covers both 简体中文 and 繁體中文. Cantonese has its own pack.

<details>
<summary><strong>Show all 75 languages and variants</strong></summary>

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

</details>

## Performance on Apple M1

We tested Tiny Voice **0.9.1** on an **8 GB MacBook Air** with 44 recordings
from development, totaling 16 minutes and 5 seconds. Automatic language
detection picked Italian correctly on all 44. The CPU was mostly idle before
each test, though macOS often reported memory pressure.

### How long after you let go?

Tiny Voice starts transcribing while you speak. The median wait from simulated
key release to final text was **124 ms**. In **32 of 44** replays, the text was
ready in under 250 ms.

<p align="center">
  <a href="docs/BENCHMARKS.md#shortcut-release"><img src="docs/benchmarks/release-latency.svg" width="480" alt="Median time from simulated release to final text. Tiny Voice 124 ms, Tiny Voice with a fixed 200 ms wait 313 ms, Parakeet V3 via FluidAudio 490 ms."></a>
</p>

Tiny Voice can finish early when it hears silence. With both engines waiting
the full 200 ms for trailing speech, the medians were **313 ms** for Tiny Voice
and **490 ms** for Parakeet V3. We timed both engines before paste, using
MacParakeet’s V3 recognition path through FluidAudio for comparison.

### How fast does it transcribe files?

With the models already loaded, Tiny Voice transcribed all 44 files in
**11.57 seconds** at **83.4× real time**. Parakeet V3 took **11.64 seconds**.
The median times across four runs were effectively tied.

<p align="center">
  <a href="docs/BENCHMARKS.md#file-recognition"><img src="docs/benchmarks/throughput.svg" width="346" alt="Median warm file speed over four runs. Tiny Voice 83.4× real time, Parakeet V3 via FluidAudio 82.9×."></a>
  <a href="docs/BENCHMARKS.md#word-errors"><img src="docs/benchmarks/word-errors.svg" width="346" alt="Word errors across 1,875 reference words in full files. Tiny Voice 102 (5.44%), Parakeet V3 via FluidAudio 119 (6.35%)."></a>
</p>

The word error rate on these files was **5.44%** for Tiny Voice and **6.35%**
for V3. Results can change with the speaker, language and microphone.

### How much memory and storage does it use?

| What we measured | Size |
| --- | ---: |
| App with four languages on disk | **82.8 MB** |
| Memory in the background | **148.4 MB** |
| Peak memory, 16 s of dictation | **167.0 MB** |
| Peak memory, same clip with translation | **232.5 MB** |

Memory figures are medians from separate tests.

### How long does translation take?

TinyTranslate returned English text for **43 of 44** Italian recordings.
The median wait from release was **215 ms** for those 43 results. Tiny Voice
withheld one translation because it couldn't preserve a protected term.

[See the full results, test conditions and data](docs/BENCHMARKS.md)

## Credits and license

Tiny Voice is an independent, open-source app built with [TinyASR](https://github.com/dkaraush/tinyasr),
speech models from [Telegram Messenger](https://huggingface.co/TelegramMessenger/TinyASR)
and [TinyTranslate](https://github.com/dkaraush/tinytranslate).

[GNU GPL version 3 or later](LICENSE) · [Third-party notices](THIRD_PARTY.md) · [Developer guide](docs/GUIDE.md#build-from-source)
