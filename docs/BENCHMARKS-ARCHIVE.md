# Earlier Tiny Voice benchmarks

These measurements cover older builds and separate test conditions.
For the latest comparison, see [Tiny Voice 0.9.1 on Apple M1](BENCHMARKS.md).

**16 min 5 s of recorded speech took 12.58 s to process** with automatic
language detection. That's the median of five warm runs on a MacBook Air
M1 with 8 GB of memory. Each test below answers a different question.

| What we measured | Result | Test |
| --- | ---: | --- |
| [File throughput](#file-recognition) | **76.7×** real time | 44 recordings, one at a time |
| [Word error rate](#word-errors) | **5.60%** | 1,875 reference words |
| [Time to final text](#shortcut-release) | **393 ms** | 8 simulated releases at normal speed |
| [Language detection](#detection-and-file-throughput) | **12/12** | 3 synthetic clips in each of 4 languages |
| [App footprint](#memory-and-disk-use) | **106.2 MB** | Installed app open, one snapshot |

## Dictate & Translate beta

These are development checks for 0.9.0. They use synthetic inputs, separate
from the older dictation benchmarks below. They test delivery and preservation
of selected strings. They cannot establish general translation accuracy.

### From simulated release to translated text

On an M1 MacBook Air with 8 GB of memory and macOS 27.2.1, the isolated
Sparkle test app replayed one short Italian clip generated with the Alice
system voice at normal speed. The source language was detected automatically.
We started a new process for each replay and alternated which mode ran first.
The translation model could load while the audio played. The app confirmed
the Italian → English direction was ready before release in all three trials.

| Mode | Three runs from release | Median | Peak memory range |
| --- | --- | ---: | ---: |
| TinyASR Beam 8 | 285, 299, 282 ms | 285 ms | 151–153 MB |
| TinyASR Beam 8 + TinyTranslate Beam 2 | 398, 1,085, 351 ms | 398 ms | 212–217 MB |

The timer includes the audio tail and stops at the completed text. It excludes
microphone startup and pasting. Memory is the process peak reported by
`/usr/bin/time -l`, in decimal MB. Background load varied. Three repeats of
one sentence give a sense of the extra work, with too little data to predict
latency for a different speaker, language, machine or length of dictation.
The slower trial is included. Longer translations generate more tokens.

### Protected terms

We ran 16 synthetic cases in all 20 directed pairs among English, Italian,
Spanish, Mandarin and Japanese. Of the 320 translation attempts, 240 had
specific literal requirements, including email addresses, links, version
numbers, filenames, product names and dictionary phrases. The app returned
237 of these, retaining all 511 expected occurrences in those results.
The other three were withheld because a protected item was missing or joined
to another word. The 80 cases without specified literal requirements returned
text. Correct strings can still appear in a mistranslation.

A separate stress check preserved every identifier in synthetic messages with
31, 32, 33, 40 and 65 distinct codes. Tiny Voice splits longer inputs at
sentence boundaries or spaces between protected spans when necessary.
If a safe split or final validation fails, it keeps the source in the app
and skips automatic delivery.

To run the public integrity and recovery tests offline, use
`bash script/test_translation.sh` after setting up the build toolchain.
Add `--online` to download the English ↔ Italian models into a temporary
directory, run live decoding and test a synthetic English dictation in the
isolated app. That command checks functionality. It does not reproduce the
timing table or the entire multilingual evaluation.

## Private recordings · Tiny Voice 0.6.1

We used the app's BeamEngine through Replay on macOS 27.2.1 with the
four-language starter pack. The 44 private recordings are in Italian
and total 964.9 seconds. We scored against 1,875 words transcribed by ear.
We used this set during development, so it measures repeatability on one
workload. The recordings and transcripts stay private.

### File recognition

We ran `Replay auto batch` in a fresh process for each pass. The runner
read each 16 kHz mono WAV, started a session, detected the language and
decoded the complete file with Rust beam width 8. We summed the per-file
times, excluding app startup, initial model loading, one extra warm-up
clip and JSON output. We divided 964.9 seconds by this sum for each run.

| Run | CPU idle before | Processing | Real-time multiple | CLI peak memory |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 72.0% | 15.986 s | 60.4× | 389.1 MB |
| 2 | 77.7% | 12.435 s | 77.6× | 427.1 MB |
| 3 | 78.7% | 11.487 s | 84.0× | 428.5 MB |
| 4 | 74.4% | 12.581 s | 76.7× | 425.6 MB |
| 5 | 77.5% | 14.599 s | 66.1× | 398.4 MB |

The Mac ran on AC power. We waited for quieter periods and sampled
system-wide idle CPU time over the six seconds before each pass. Background
apps stayed open. The five passes ran separately from MacParakeet. Median
wall time including startup, the extra clip and output was 13.12 s.
The peak column measures the entire Replay process with `/usr/bin/time -l`.
It includes full-file buffers. See [app memory](#memory-and-disk-use) for
short live replays and the installed app.

**Four of five runs exceeded 66×**, the rounded result from the earlier
[four-language test](#detection-and-file-throughput). At exactly 66× the
same duration would take 14.62 s. The median here was 2.04 s shorter.
Clip lengths, languages and system load differed between tests. The gap
does not measure a software update.

[Run chart](benchmarks/0.6.1/throughput.png) · [Chart data](benchmarks/0.6.1/throughput.csv)

### Word errors

Automatic detection selected the correct language on all 44 recordings
in each of the five passes. The word error count stayed at 105.

<p align="center"><img src="benchmarks/0.6.1/word-errors.png" width="560" alt="Tiny Voice made 105 word errors and MacParakeet V3 made 119 on 1,875 reference words. Lower is better."></p>

[Chart data](benchmarks/0.6.1/word-errors.csv)

MacParakeet 0.8.10 used the V3 CLI in raw mode, with history and speaker
detection off. We scored the raw transcript from each file against the
same references. Every pass returned 119 errors. Both engines received
the same warm-up clip followed by the same 44 files in the same order.

| Engine | Passes | Errors per pass | Word error rate |
| --- | ---: | ---: | ---: |
| Tiny Voice, automatic | 5 | 105 | 5.60% |
| MacParakeet V3 | 3 | 119 | 6.35% |

The scorer case-folds text, normalizes Unicode and apostrophes, treats “okay”
and “ok” as equivalent, and ignores punctuation outside words. It sums word
insertions, deletions and substitutions across files and divides by the
reference word count. A change of 14 errors is 0.75 percentage points on
this set. No test of statistical significance was performed.

### MacParakeet V3 timing

We ran these passes after the Tiny Voice tests. For MacParakeet we timed
the interval from the warm-up JSON file's last write to the final JSON
file's last write. That includes conversion and output writes. Tiny Voice
reports internal file times before JSON serialization. Both exclude model
startup from the warm interval.

| Run | CPU idle before | Warm interval | Real-time multiple | Full command |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 77.8% | 17.930 s | 53.8× | 97.829 s |
| 2 | 81.7% | 13.461 s | 71.7× | 14.341 s |
| 3 | 79.6% | 13.202 s | 73.1× | 14.078 s |

The median warm interval was **13.46 s (71.7×)**. Full commands included
startup and one extra warm-up file. Core ML compilation was observed during
the first launch. The timing boundaries, test order and background load
limit comparisons. The observed difference from Tiny Voice's 76.7×
cannot establish a speed advantage or predict shortcut latency.

### Earlier runs under heavier load

Compilation was running during this earlier session. The two engines
also overlapped for part of it. The three timed passes per mode ran in
the order auto, Italian, Italian, auto, Italian, auto.

| Tiny Voice mode | Pass 1 | Pass 2 | Pass 3 | Median | Audio per second |
| --- | ---: | ---: | ---: | ---: | ---: |
| Automatic | 75.18 s | 78.05 s | 68.81 s | 75.18 s | 12.8× |
| Italian selected | 43.77 s | 46.66 s | 73.42 s | 46.66 s | 20.7× |

One warm MacParakeet V3 pass took 101.76 s and returned 119 errors
(6.35% WER). The timing conditions make this a poor baseline for
estimating an optimization's impact.

### Shortcut release

We replayed the same eight recordings at normal speed (134.2 seconds, 248
reference words). We ran the default configuration first and then forced a
full 200 ms tail with preview disabled. The release is simulated 200 ms before
the file ends. The timer includes any remaining audio wait and final decoding.
It stops before app insertion. It excludes real microphone, physical key and
destination app behavior.

| Mode | Median | p90 | Below 250 ms | Word errors |
| --- | ---: | ---: | ---: | ---: |
| Adaptive tail and live preview | 393 ms | 714 ms | 4/8 | 11 |
| Full tail and no preview | 515 ms | 5,284 ms | 0/8 | 11 |

All eight default replays produced a preview before release. Five of eight
pairs improved. The difference between medians was 122 ms (24%). On this
small sample the nearest-rank p90 equals the slowest clip. System load varied.
The combination of fixed test order and two changed settings limits how much
we can attribute to either optimization.

We also replayed all 44 files with a 10× prefix and the final second at
real speed. Language detection chose Italian every time. All clips showed
a preview before release. Median latency was 321 ms, p90 was 596 ms and
14/44 finished below 250 ms. Word errors totaled 105 (5.60% WER).
Accelerated playback changes scheduling. These results are useful for
regression testing and do not predict live latency.

## Multilingual starter pack

We used a MacBook Air M1 with 8 GB of memory and macOS 27.2.1. The tests
below use automatic language detection and only the four-language pack.
Storage and app memory measurements below use Tiny Voice 0.6.1 for Apple Silicon.

### Detection and file throughput

We generated three short sentences for each of four macOS voices with
`say -r 150`. We converted them to 16 kHz mono WAV, interleaved the languages,
and passed all 12 files to the same process. One English warm-up file was
excluded from each pass. The command-line runner used the app's BeamEngine
and decoded each complete file without waiting for playback.

| Voice | Expected language | Distinct clips | Correctly identified in each pass |
| --- | --- | ---: | ---: |
| Samantha | English | 3 | 3/3 |
| Mónica | Spanish | 3 | 3/3 |
| Luciana | Portuguese | 3 | 3/3 |
| Alice | Italian | 3 | 3/3 |

The same 56.344 seconds of audio were processed six times in two sessions.
Elapsed times for the folder were 0.853, 0.873, 0.841, 0.850, 0.838 and
1.076 seconds. The median was about 0.85 s, or **66× real time**.
Timing includes WAV reads, language detection and final decoding. It excludes
model loading, speech synthesis, the warm-up and JSON output.

In the original six passes we counted a match when the selected language
matched the clip and the transcript was nonempty. This checks language
selection on 12 synthetic examples. It gives no estimate of word accuracy
or of detection across the full catalog.

In the follow-up session we regenerated the same 12 examples and ran
three more passes after the private recordings. All 12 language labels
matched in each run. Processing took 1.281, 1.034 and 0.960 s, a median
of **54.5× real time**. CPU idle before these runs ranged from 52.6%
to 73.0%. The shorter workload and changing background activity make
this result sensitive to small timing differences.

### Memory and disk use

All MB and GB values use decimal units. We measured the main app process,
excluding other system processes.

| Measurement | Result | Method |
| --- | ---: | --- |
| Standard ZIP / DMG | 41.4 / 42.4 MB | Published asset sizes |
| Installed app | 45.7 MB | Allocated blocks across regular files, including the compressed starter |
| Expanded starter | 36.9 MB | Allocated blocks in the working models folder |
| Standard installation | 82.6 MB | App plus expanded starter, excluding the downloaded installer |
| Installed app while open | 106.2 MB | Physical footprint snapshot from macOS `footprint` |
| Installed app high-water mark | 140.0 MB | Peak during the observed process lifetime |
| Replay test app peak range | 135.9–147.3 MB | Maximum footprint of each isolated process via `/usr/bin/time -l` |

For each memory session, a separate app process replayed the first sentence
in each language at normal speed (4.4–5.8 seconds per clip). This test bundle
includes Sparkle and the starter pack, uses an isolated bundle identifier,
and reads from a file instead of opening the microphone. The measurements
cover startup, model loading, preview and final decoding.

| Language | Session 1 peak | Session 2 peak |
| --- | ---: | ---: |
| English | 140.0 MB | 140.3 MB |
| Spanish | 141.7 MB | 135.9 MB |
| Portuguese | 146.2 MB | 147.3 MB |
| Italian | 142.7 MB | 141.1 MB |

The observed peaks are not memory limits. Longer clips, other packs and
different macOS versions can change the result. Across the [catalog](../dictation/packs.json),
the 38 expanded model files total 1,557,228,979 bytes. Only installed packs
take up working model space.

### Repeat the starter test

Run from the repository root with the four named macOS voices available
and only the default pack in the local build's models folder. The script
creates temporary speech samples, prints aggregate output and cleans up.

```sh
make replay
python3 scripts/starter_benchmark.py
```

For app memory measurements, first build the isolated test app with
`--test-package` as described in [Signing and updates](SIGNING.md), then run
`python3 scripts/starter_benchmark.py --memory`. This opens the replay app
four times and may show the live overlay. To inspect the installed app,
use `footprint -p PID --noCategories -f bytes` with its process ID and read
`phys_footprint` and `phys_footprint_peak`.

## Run a local benchmark

Build Replay with `make replay`. Put your own 16 kHz mono WAV files outside
the repository. To score accuracy, add a UTF-8 reference file beside each WAV,
for example `clip.txt` for `clip.wav`. Omit `--references` for time-only tests.

```sh
python3 scripts/benchmark.py /path/to/wavs --warmup /path/to/warmup.wav --references
python3 scripts/benchmark.py /path/to/wavs --warmup /path/to/warmup.wav --language it --references
python3 scripts/benchmark.py /path/to/wavs --speed 1 --references
TV_FULL_TAIL=1 TV_NO_LIVE=1 python3 scripts/benchmark.py /path/to/wavs --speed 1 --references
```

The Python wrapper reads the runner's output in memory and prints aggregate
results. Replay by itself prints transcripts and basenames. Avoid posting raw
output in issues. For measurable comparisons, match the machine, language
pack, audio, warm-up, playback rate and background load across runs.

---

## Earlier development measurements

These are historical development measurements on a MacBook Air with an Apple
M1 and 8 GB of memory. They predate the public 0.6 source snapshot. The
private Italian development set contained 44 recordings, 964.9 seconds of
audio and 1,875 reference words. We used the same recordings while developing
the engine. Results may change on new speakers, languages, hardware or workloads.
Recordings, file names and transcripts remain private.

### Accuracy and recorded-file throughput

Each time below is the median folder processing time across four warm runs.
Speed is audio duration divided by processing time. A higher multiple means
faster processing. Setup and the warm-up recording were excluded.

The CLI timing boundaries differed. The baseline Rust and first tuned serial
run summed internal file timings. Other Rust runs included JSON serialization.
MacParakeet V3 ran in raw mode with history and diarization disabled, including
conversion and output writes. Treat small time differences as approximate.

| Engine and workload | Time | Speed | Word errors | WER |
| --- | ---: | ---: | ---: | ---: |
| TinyASR Rust beam 8, initial serial implementation | 17.16 s | 56.2× | 105 | 5.60% |
| TinyASR Rust beam 8, tuned serial implementation | 19.72 s | 48.9× | 105 | 5.60% |
| MacParakeet V3 CLI, serial | 18.88 s | 51.1× | 119 | 6.35% |
| TinyASR Rust beam 8, four concurrent files | 12.22 s | 78.9× | 105 | 5.60% |

Word error rate counts substitutions, insertions and deletions relative to the
reference, ignoring case and punctuation around words. The Rust variants
produced identical transcripts on all 44 recordings. The tuned serial version
was slower on the folder despite changes to scratch memory reuse and beam
scoring. Timing varied substantially between runs. Four concurrent files
improved throughput in a separate batch experiment. The app handles one
dictation at a time.

In the 0.3 replay test, automatic language selection identified Italian on all
44 clips. The streaming engine also made 105 errors. Its normalized text matched
the fixed-language, full-file Rust output on 43 of 44 clips. These counts
cannot establish a general accuracy advantage over Parakeet.

### How long after releasing the shortcut?

We simulated release 200 ms before the end of each recording. The clock stops
when the final transcript is ready. This includes any captured tail and final
decoding. Keyboard delivery, live microphone overhead, rendering and insertion
in the destination app are outside this measurement.

| Replay on eight clips | Median | Under 250 ms |
| --- | ---: | ---: |
| 0.2, fixed tail, preview off, 6× prefix | 348 ms | 0/8 |
| 0.3, adaptive tail, preview on, 6× prefix | 214 ms | 5/8 |
| 0.3, adaptive tail, preview on, fully real time | 344 ms | 2/8 |

The paired experiment alternated version order in groups of two and played the
last second at real speed. The median fell by 134 ms (39%). Only five of the
eight pairs improved. The experiment changed both tail handling and preview.
It cannot isolate the effect of either change.

At real speed, all eight clips showed a preview before release. The nearest-rank
90th percentile was 1,889 ms, the maximum for eight samples. System load varied
and included other builds. Sub-250 ms delivery is not guaranteed. We did not
measure equivalent end-to-end shortcut latency for MacParakeet V3.

### Inspect individual results

Use a private 16 kHz mono WAV with approximately 200 ms of trailing silence.
The following commands run the current engine with the default starter pack.

```sh
make replay
.build/Replay auto 1 /path/to/clip.wav
TV_FULL_TAIL=1 TV_NO_LIVE=1 .build/Replay auto 1 /path/to/clip.wav
```

The first argument selects automatic detection or a language code such as
`it`. The second controls the playback speed of the prefix. Use 1 for a
real-time run. The two environment variables force a full tail and turn off
preview in the current implementation. They do not reconstruct older releases.

Each JSON line includes `key_ms` from simulated release, `tail_ms` waiting
for audio, `after_ms` for remaining processing, and the number of draft
updates in `partials`. It also includes the filename and text. Share only
aggregated measurements. Record the machine, build, input language, pack,
sample count and playback speed when comparing runs.
