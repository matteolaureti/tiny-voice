# Tiny Voice benchmarks on Apple M1

## Multilingual starter pack

We used a MacBook Air M1 with 8 GB of memory and macOS 27.2.1. The tests
below use automatic language detection and only the four-language pack.
The public ZIP contains Tiny Voice 0.6.1 for Apple Silicon.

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

We counted a match when the selected language matched the clip and the
transcript was nonempty. This checks language selection on 12 synthetic
examples. It gives no estimate of word accuracy or of detection across the
full catalog. The [longer recordings](#file-recognition) used for a separate
test under a different system load took more time per second of audio.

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

## Private recordings · 0.6.1 release candidate

We used the app's BeamEngine through Replay on an 8 GB MacBook Air M1
running macOS 27.2.1. The standard pack was installed. Audio came from 44
private Italian recordings totaling 964.9 seconds. We scored against 1,875
words transcribed by ear. This set was used during development. Treat this
as a regression check on one workload.

### File recognition

The Tiny Voice runner reads each 16 kHz mono file, opens one decoding session,
feeds all audio and finalizes the text. Its clock includes WAV loading but
excludes process and initial model setup, JSON serialization and the warm-up
clip. We used one extra warm-up before each pass. The three timed passes per
mode ran in the order auto, Italian, Italian, auto, Italian, auto.

| Tiny Voice mode | Pass 1 | Pass 2 | Pass 3 | Median | Audio per second |
| --- | ---: | ---: | ---: | ---: | ---: |
| Automatic | 75.18 s | 78.05 s | 68.81 s | 75.18 s | 12.8× |
| Italian selected | 43.77 s | 46.66 s | 73.42 s | 46.66 s | 20.7× |

MacParakeet 0.8.10 used the V3 CLI in raw mode with history and speaker
detection disabled. One warm pass returned 119 errors (6.35% WER) in 101.76 s.
The CLI measurement starts at the warm-up JSON write and includes conversion
and output writes. Cold Core ML initialization is excluded. Other work on
this Mac included compilation and the two engines overlapped for part of the
test. We report the observed times separately because of these conditions.
Use the word error counts to compare the outputs.

The scorer case-folds text, normalizes Unicode and apostrophes, treats “okay”
and “ok” as equivalent, and ignores punctuation outside words. It sums word
insertions, deletions and substitutions across files and divides by the
reference word count. A change of 14 errors is 0.75 percentage points on
this set. No test of statistical significance was performed.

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

### Run a local benchmark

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
