# Dictation on an Apple M1

These are historical development measurements on a MacBook Air with an Apple
M1 and 8 GB of memory. They predate the public 0.6 source snapshot. The
private Italian development set contained 44 recordings, 964.9 seconds of
audio and 1,875 reference words. We used the same recordings while developing
the engine. Results may change on new speakers, languages, hardware or workloads.
Recordings, file names and transcripts remain private.

## Accuracy and recorded-file throughput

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

## How long after releasing the shortcut?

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

## Measure your own recordings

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
