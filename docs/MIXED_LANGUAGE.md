# How well does Tiny Voice handle mixed speech?

On 24 synthetic clips, widening the beam from 4 to 8 **did not reduce errors**.
Tiny Voice at beam 8 took **2.795 s** to transcribe 84.73 s with automatic
detection. Upstream TinyASR at its default beam 4 took **2.118 s**.
At the same beam width of 8, Tiny Voice took **11% less time** than upstream.

## What came through

| Speech in one recording | Clips | Edits / reference units | Mixed error rate ↓ |
| --- | ---: | ---: | ---: |
| Mandarin with embedded English terms | 8 | 4 / 94 | 4.26% |
| Mandarin → English | 4 | 0 / 55 | 0% |
| English → Mandarin | 4 | 0 / 48 | 0% |
| Mandarin → Italian | 4 | 15 / 52 | 28.85% |
| Mandarin → English → Italian | 2 | 4 / 26 | 15.38% |
| Mandarin → English → Japanese | 2 | 11 / 28 | 39.29% |
| **Mixed total** | **24** | **34 / 303** | **11.22%** |
| Mandarin only, separate controls | 4 | 0 / 58 | 0% |

All four configurations had the same error count on each clip. In automatic
mode, TinyLID selected Simplified Chinese for every mixed recording, including
the four that started in English. Forcing Simplified Chinese yielded the same
scores. Automatic detection chooses **one language per recording**.

- Both engines returned “我刚刚在 GitHub 上创建了一个新的项目。” correctly.
- Both replaced “Python” with “皮肤” and missed “pull request”.
- On clip 23, beam 4 turned “Andiamo a Roma” into “And the amarulum.”
  Beam 8 dropped it. Both cost three edits. The other 23 mixed transcripts
  were identical across beam widths.

Fourteen of the 16 Mandarin–English clips had no normalized errors. The eight
clips with Italian or Japanese account for 30 of the 34 errors. These short,
clean, synthesized examples can expose failures. They cannot establish accuracy
on natural bilingual speech or prove the beams equivalent across languages.

## Time to transcribe the 24 mixed clips

| Rust runtime | Beam | Auto median (range), s | Auto speed | Fixed zh-Hans median, s |
| --- | ---: | ---: | ---: | ---: |
| Upstream TinyASR | 4, default | 2.118 (2.111–2.171) | 40.0× | 2.280 |
| Upstream TinyASR | 8 | 3.145 (3.098–4.074) | 26.9× | 3.763 |
| Tiny Voice | 4, experimental | 1.832 (1.809–1.865) | 46.2× | 1.801 |
| Tiny Voice | 8, shipping | 2.795 (2.784–2.800) | 30.3× | 2.909 |

The runtime changes preserved the transcript on all clips at the same beam.
Beam 4 was fastest in this test. Tiny Voice 0.7.2 keeps beam 8 while we
evaluate how well the narrower beam handles real speakers and noisier audio.
These are warm batch times. They cannot predict the delay after releasing the
shortcut. Run-to-run variation also limits comparisons between Auto and fixed.

## Method and data

[Download the per-clip references, transcripts, error counts and four timings](mixed-language.csv).
The CSV uses upstream4, upstream8, tuned4 and tuned8 for the four rows above.
Each s1–s4 column is a separate run in seconds.

- **Source.** We built the [upstream Rust library at 39021c5](https://github.com/dkaraush/tinyasr/blob/39021c5372df3d311c9968583c60331e03ab097b/src/lib.rs)
  and the [Tiny Voice runtime](../vendor/tinyasr/src/lib.rs) with the same
  release flags. We used the same [replay harness](../dictation/Replay.mm),
  four CPU workers on an M1 MacBook Air and identical models from the
  [catalog](../dictation/packs.json). Installed packs were en-es-it-pt, zh and ja.
  For beam 4 builds we changed the beam argument to tinyasr_file_new in
  [Engine.mm](../dictation/Engine.mm). This is a local comparison, separate
  from [TinyASR’s public benchmark](https://dkaraush.github.io/tinyasr/benchmark.html).
- **Audio.** We generated clips 00–11 with macOS say using Tingting for the
  whole prompt. In 12–27 we used Tingting, Samantha, Alice and Kyoko for
  Mandarin, English, Italian and Japanese respectively. We joined the spoken
  parts with 100 ms of silence after conversion to mono 16 kHz 16-bit PCM.
  The written prompts serve as references. Speech synthesis can itself
  mispronounce unfamiliar words. No personal recordings were used.
- **Timing.** We ran the files in numeric order after one discarded warm-up
  of clip 00. Each build ran four times per mode, rotating the order of the
  builds. For each run we summed read-through-final-text times for 04–27,
  including any language selection or model switches, excluding app startup.
  Speed equals audio duration divided by the median of those four totals.
  The text and selected language were stable across repeats.
- **Scoring.** We normalized with Unicode NFKC and case folding, ignored
  punctuation and spaces, and counted each Han character or kana as one unit
  and each Latin word as one unit. The mixed error rate is the sum of
  insertions, deletions and substitutions from per-clip Levenshtein alignments
  divided by total reference units. Controls and repeats do not enter the total.
