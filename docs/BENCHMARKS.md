# Tiny Voice 0.9.1 on Apple M1

**Tiny Voice finished sooner after simulated key release on all 44 recordings.**
With whole files, Tiny Voice and Parakeet V3 took almost the same time.
The tests measure recognition up to final text, before insertion into another app.

| What we measured | Tiny Voice | Parakeet V3 |
| --- | ---: | ---: |
| [Median wait after release](#shortcut-release) | **124 ms** | 490 ms |
| [Median with the same 200 ms wait](#how-much-does-silence-matter) | **313 ms** | 490 ms |
| [Time to transcribe 16 min 5 s of files](#file-recognition) | **11.57 s** | 11.64 s |
| [Warm file speed](#file-recognition) | **83.4×** | 82.9× |
| [Word error rate on whole files](#word-errors) | **5.44%** | 6.35% |

[Beam widths](#why-beam-8) · [Translation](#dictate--translate-beta) ·
[Memory](#memory-and-disk-use) · [Method](#test-conditions) ·
[Aggregate data](benchmarks/tiny-voice-0.9.1-m1.csv) · [Earlier tests](BENCHMARKS-ARCHIVE.md)

We ran one engine at a time on an **8 GB MacBook Air M1**. The private development
set contains 44 Italian recordings and 1,875 reference words. We left automatic
language detection on. Tiny Voice picked Italian for all 44. This test covers one
language, and macOS often reported memory pressure. See the [earlier multilingual
checks](BENCHMARKS-ARCHIVE.md#multilingual-starter-pack) for separate synthetic tests.

## Shortcut release

We replayed audio at normal speed and simulated letting go 200 ms before the
end of each recording. The clock stopped when the recognizer returned final
text. It excludes the physical keyboard, microphone, interface, personal
dictionary, history, clipboard and paste. P90 is the time by which at least
90% of replays finished.

| Recognition path | Median | P90 | Under 250 ms | Word errors | WER |
| --- | ---: | ---: | ---: | ---: | ---: |
| Tiny Voice, Beam 8 with captions | **124 ms** | 312 ms | 32/44 | 104 | 5.55% |
| Tiny Voice, fixed 200 ms wait | 313 ms | 353 ms | 2/44 | 102 | 5.44% |
| Parakeet V3 via FluidAudio | 490 ms | 1,888 ms | 0/44 | 117 | 6.24% |

Tiny Voice’s default median was **74.6% lower** than V3’s. Subtracting the
two times for each recording first gives a median saving of **354 ms**
(95% bootstrap interval 327–416 ms). These calculations answer different
questions. The median of paired differences need not equal the difference
between two medians.

| Recording length | Clips | Tiny Voice median | V3 median | Median paired saving |
| --- | ---: | ---: | ---: | ---: |
| Up to 10 s | 10 | 73 ms | 402 ms | 323 ms |
| Over 10 s through 30 s | 26 | 139 ms | 494 ms | 354 ms |
| Over 30 s | 8 | 130 ms | 1,163 ms | 1,049 ms |

The groups are small. Longer recordings leave more audio for V3 to process at
the end and more idle time between requests. Trailing silence also varies.

[Release chart](benchmarks/release-latency.png) · [Chart values in ms](benchmarks/release-latency.csv)

### How much does silence matter?

Tiny Voice processes 40 ms chunks as you speak. On 31 recordings it detected
enough silence to finish without waiting for more audio. On the other 13 it
collected the final 200 ms. V3 waited the full 200 ms and processed the whole
recording, with live transcription off as configured in MacParakeet.

We repeated Tiny Voice with the same fixed wait as V3 and compared it with
the original 44 isolated V3 results. Tiny Voice still finished first on **44/44**
clips. The median paired saving fell to **154 ms**. Two normalized transcripts
changed. The fixed wait removed two errors, both in one recording. All 44
fixed-wait transcripts matched the whole-file results.

### Why Beam 8?

Beam width controls how many candidate transcriptions the decoder keeps.
We replayed each recording twice per configuration, reversing the order on
the second pass. These are **separate runs** from the isolated comparison.
Both passes produced the same normalized text for each configuration, so we
score each recording once.

| Tiny Voice | Median | P90 | Under 250 ms | Word errors | WER |
| --- | ---: | ---: | ---: | ---: | ---: |
| Beam 4 | 113 ms | 305 ms | 64/88 | 113 | 6.03% |
| Beam 6 | 124 ms | 307 ms | 64/88 | 106 | 5.65% |
| **Beam 8** | **122 ms** | **320 ms** | **64/88** | **104** | **5.55%** |
| Beam 8 without captions | 133 ms | 323 ms | 64/88 | 104 | 5.55% |

**All four configurations finished under 250 ms on the same 32 recordings**
in both passes. Beam 4 saved 11.1 ms per recording at the median and added
nine errors relative to Beam 8. Beam 6 saved 6.3 ms and added two. We averaged
each recording’s two times before computing paired savings. This explains why
Beam 6 can save time on individual pairs despite a higher overall median.

With Beam 8, captions appeared before release in 88/88 replays. Turning them
off produced identical final text. Beam 8 with captions remains the default.

### Why use isolated runs?

| Protocol | Trials per engine | Tiny Voice Beam 8 median | V3 median |
| --- | ---: | ---: | ---: |
| One engine loaded at a time, normal playback | 44 | 124 ms | 490 ms |
| Five configurations in rotation, normal playback | 88 | 122 ms | 2,437 ms |
| Consecutive V3 requests without the idle prefix | 88 | — | 425 ms |

The rotation left long gaps between V3 requests. Two took over 45 seconds.
We retained both in that series. We then isolated the engines to reduce the
gap between requests. We ran 22 recordings with Tiny Voice, all 44 with V3
and the other 22 with Tiny Voice, keeping the same clip order for each engine.

The last control removed idle time before release but kept V3’s 200 ms wait.
The V3 P90 was 716 ms in that control and 3,340 ms in rotation. V3 produced
the same normalized transcripts across all three protocols.

## File recognition

Each engine read the 44 WAV files in sequence, with the models already loaded.
We rotated configurations over four passes each. Times include reading files
and recognition. They exclude process startup, model loading, warm-up and
writing results. We divided **964.9 seconds** of audio by the median pass time.

| Engine | Median | Real time | Range | Word errors | WER |
| --- | ---: | ---: | ---: | ---: | ---: |
| Tiny Voice Beam 4 | 10.22 s | 94.5× | 9.67–10.91 s | 113 | 6.03% |
| Tiny Voice Beam 6 | 11.01 s | 87.7× | 10.94–11.22 s | 105 | 5.60% |
| **Tiny Voice Beam 8** | **11.57 s** | **83.4×** | **11.37–11.60 s** | **102** | **5.44%** |
| Parakeet V3 | 11.64 s | 82.9× | 11.41–12.31 s | 119 | 6.35% |

**Only 65 ms separated the two main medians** across the entire set, using
unrounded times. Restricting the comparison to runs without a memory warning
reverses the order. Beam 8 reached 83.4× in four runs and V3 reached 83.9× in
two. We treat file speed as a tie.

[File speed chart](benchmarks/throughput.png) · [Chart values in multiples of real time](benchmarks/throughput.csv)

### Separate check with the public Replay tool

We also tested Tiny Voice alone using the unmodified 0.9.1 Replay tool.
Each pass started a fresh process with one warm-up clip. The five passes
reached 86.83×, 85.35×, 84.82×, 85.54× and 84.68× real time. The median was
**11.31 s (85.35×)**, or 11.63 s including startup, warm-up and output.
All 220 normalized transcripts matched the Beam 8 file comparison.
macOS reported memory pressure on all five passes.

The [previous 0.6.1 test](BENCHMARKS-ARCHIVE.md#file-recognition) measured
76.7×. Background load differed, so the change cannot be attributed to the
version alone. The comparison with V3 uses only the four rotated passes.

### Word errors

We compared each transcript to a human reference. Word error rate (WER)
counts substitutions, deletions and insertions divided by the total number
of reference words. Lower is better. The [scoring script](../scripts/benchmark.py)
normalizes Unicode, case, punctuation, apostrophes and “ok” versus “okay”.

On whole files, Tiny Voice made **102 errors** and V3 made **119** across
1,875 words. In the simulated dictation test, the counts were **104 and 117**.
Tiny Voice can stop early during silence. The V3 dictation path also adds
500 ms of zero samples to 20 short recordings without a half-second pause.
Both changes can affect the words that come out.

On the 44 dictations, Tiny Voice made fewer errors on 16, more on 9 and the
same number on 19. The WER difference was −0.69 percentage points. The
95% bootstrap interval of −1.78 to +0.58 points includes zero. This small
development set cannot establish a general accuracy advantage.

[Word error chart](benchmarks/word-errors.png) · [Chart values in errors](benchmarks/word-errors.csv)

## Dictate & Translate beta

We replayed the same 44 recordings with automatic detection, captions and
TinyASR Beam 8. The Italian-to-English translation model was installed and
warm. TinyTranslate used Beam 2. All 44 source transcripts matched dictation.

**43 of 44 recordings returned an English translation.** The app withheld
one result because a protected term failed validation even after a retry.
We had no English reference, so this measures delivery and timing only.

| Interval for the 43 returned translations | Median | P90 |
| --- | ---: | ---: |
| From final Italian text to English text | 54 ms | 133 ms |
| From simulated release to English text | **215 ms** | 386 ms |

In 28 of 43 successful trials, the translation was ready within 250 ms of
release. Each interval was timed separately. Adding stage medians would
give a misleading total.

## Memory and disk use

The installed 0.9.1 app occupied **45.8 MB** with a compressed starter model.
It expanded a **36.9 MB** copy for offline use, bringing the measured total to
**82.8 MB** before additional packs. Sizes use decimal MB, rounded separately.

We took six readings of the running menu bar app with `proc_pid_rusage`.
Its median physical footprint was **148.4 MB**. We left its existing state
and loaded packs intact.

| Separate test process | Median peak | Observed range |
| --- | ---: | ---: |
| Beam 8 with captions, 16 s replay | **167.0 MB** | 162.2–169.4 MB |
| Same replay with TinyTranslate Beam 2 | **232.5 MB** | 223.5–237.9 MB |
| Beam 8, 44 whole files and warm-up | **381.8 MB** | 361.5–389.9 MB |

We rotated three fresh processes per condition and measured peak physical
footprint with `/usr/bin/time -l`. The two dictation tests used the same
16-second clip at normal speed. The file test includes full-file buffers.
These process peaks and the running app measurements are separate. Do not
add them together.

## Test conditions

- **Hardware.** MacBook Air M1, 8 GB, macOS 27.2.1, AC power, 30 December 2026.
- **Recordings.** 44 distinct mono 16 kHz WAVs, 5.2–103.8 seconds each. The
  same material was used during development. The recordings, transcripts
  and individual filenames stay private.
- **Engines.** Tiny Voice 0.9.1 used the Rust TinyASR decoder and the English,
  Spanish, Italian and Portuguese starter pack. The comparison used the
  installed Parakeet V3 Core ML model through FluidAudio 0.17.7 following
  MacParakeet 0.8.10’s recognition path. Neither engine had a forced language.
  Normalized file transcripts matched the stock Tiny Voice Replay tool and
  the MacParakeet command line respectively on all 44 files. We used raw
  output with history and speaker separation disabled for the latter.
- **Load.** One inference at a time, at least 60 seconds without user input,
  nominal thermal state, at least 80% CPU idle before trials and no new swap
  writes. Median CPU idle before the 440 alternating trials was 85.5% and
  before the 88 isolated trials it was 85.9%. We required at least 70% idle
  during playback and 65% in the final two seconds. For whole files we
  estimated 70% idle after accounting for the measured process.
- **Memory pressure.** We allowed normal and warning levels because warnings
  persisted with the CPU idle. Warnings occurred in 398/440 alternating,
  88/88 isolated, 44/44 fixed-wait and 44/44 translation trials. Swap reads
  were limited to 64 pages per second on average and 128 pages in the final
  dictation window. Only five isolated pairs had no swap reads at all.
- **Retries.** Release scheduling had to be within 20 ms. We repeated 49
  alternating trials, eight isolated trials, five file passes and two
  translation trials for load or execution conditions. We kept slow valid
  trials. After an interruption at 40 fixed-wait replays, we ran the four
  remaining recordings once.
- **Statistics.** P90 uses nearest rank rounded up. The exploratory 95%
  intervals use 20,000 paired bootstrap resamples by recording, keeping
  repeated runs of a recording together.

## Run a local benchmark

Use the [build prerequisites](GUIDE.md#build-from-source). Prepare mono 16 kHz
WAV files outside the repository. For scoring, place a matching UTF-8 text
file beside each WAV, such as `clip.txt` for `clip.wav`. Omit `--references` for
timing alone. Keep the warm-up file outside the scored folder.

```sh
make replay

# Whole files with automatic language detection and one warm-up
python3 scripts/benchmark.py /path/to/wavs --warmup /path/to/warmup.wav --references

# Simulated shortcut releases at normal speed
python3 scripts/benchmark.py /path/to/wavs --speed 1 --references

# Same test with a fixed 200 ms wait and captions still on
TV_FULL_TAIL=1 python3 scripts/benchmark.py /path/to/wavs --speed 1 --references
```

The wrapper prints aggregate metrics. Running Replay directly prints names
and transcripts. Keep those private. The commands exercise Tiny Voice’s
default Beam 8 on your own audio. The private comparison harness, V3 model
and development recordings are outside this repository.

[Download the aggregate CSV](benchmarks/tiny-voice-0.9.1-m1.csv) ·
[Return to Tiny Voice](../README.md)
