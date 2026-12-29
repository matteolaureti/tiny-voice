Tiny Voice — licensing and third-party notices
=============================================

Tiny Voice is independent software. It is not affiliated with or endorsed
by Telegram, Apple, OpenAI or the maintainers of TinyASR or TinyTranslate.

Copyright (C) 2026 Tiny Voice contributors. Tiny Voice is free software.
You may redistribute and modify it under the GNU General Public License
as published by the Free Software Foundation, either version 3 of the
License or (at your option) any later version. It comes without any
warranty, including the implied warranties of merchantability and fitness
for a particular purpose. See LICENSE for the complete terms.

TinyASR and TinyLID
-------------------

TinyASR contributors, GPL-3.0-or-later. The version used here is
https://github.com/dkaraush/tinyasr/tree/39021c5372df3d311c9968583c60331e03ab097b

The library source and C headers are included in vendor/tinyasr. The
upstream license is preserved. Changes by Tiny Voice on 2026-12-27:

- file.rs adds the batch option to skip speculative turn checks.
- model.rs reuses beam-search scratch memory and skips blocks below the cutoff.
- pool.rs uses bounded thread-local scratch buffers.
- tinypar.rs uses relative paths in optional tests.
- lid/gemm.rs has a whitespace-only cleanup.

The quantized speech recognition packs and TinyLID come from the same
revision, without changes to the weights. The model card, float checkpoints
and training and export recipes are available at
https://huggingface.co/TelegramMessenger/TinyASR
Upstream describes its primary training corpus as ESPnet YODAS v3
(CC BY 3.0). See https://huggingface.co/datasets/espnet/yodas3 for attribution.
The Uzbek model was developed with https://kotib.ai.

TinyTranslate
-------------

TinyTranslate contributors, GPL-3.0-or-later. The Rust source, C header,
license and upstream exception text are included in vendor/tinytranslate.
Tiny Voice uses the GPL terms and does not rely on an exception. Source
and optional, unmodified translation packs come from the same revision:
https://github.com/dkaraush/tinytranslate/tree/f288daba198a8ff34afe7817fe2fa82f6eebfdb7

Silero VAD
----------

The voice activity detector is by the Silero Team, MIT license.
See Silero-LICENSE.txt and https://github.com/snakers4/silero-vad.

Whisper
-------

TinyLID is described upstream as using a quantized Whisper-tiny encoder.
The original Whisper code and weights are available under the MIT license.
See Whisper-LICENSE.txt and https://github.com/openai/whisper.

Redistribution
--------------

Provide these notices, license texts and the complete corresponding source
for the exact version you distribute, including any changes and build scripts.
Keep model provenance and the source offer next to downloadable builds.

Sparkle
-------

The packaged standard edition uses Sparkle 2.11.1 for software updates.
The build fetches the official binary archive, verifies its SHA-256 digest
and embeds Sparkle-LICENSE.txt with the framework and dependency notices.
The framework is signed with the app's identity during packaging.
The source is available at https://github.com/sparkle-project/Sparkle/tree/2.11.1
Local builds made with make app omit the updater.
