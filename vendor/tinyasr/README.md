# TinyASR runtime for Tiny Voice

This directory contains a modified copy of the Rust runtime and C headers from
[TinyASR](https://github.com/dkaraush/tinyasr/tree/39021c5372df3d311c9968583c60331e03ab097b).
See [the change list and credits](../../THIRD_PARTY.md) and [the GPL](LICENSE).

The root Makefile compiles the library with the standard library and C API enabled.
Run `make runtime` from the repository root. The app supplies its own scheduler
and sets `ASR_BATCH=1` for push-to-talk sessions. Releasing the key determines
the end of speech. Language packs are fetched separately by the build and app.
