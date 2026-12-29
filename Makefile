SHELL := /bin/bash
.PHONY: app runtime models test check replay
app:
	./script/build_and_run.sh --build

runtime: .build/libtinyvoice.a

.build/libtinyvoice.a: $(wildcard vendor/tinyasr/src/*.rs vendor/tinyasr/src/lid/*.rs vendor/tinytranslate/src/*.rs) dictation/Runtime.rs script/runtime.sh Makefile
	bash script/runtime.sh

models:
	python3 scripts/models.py

check: models
	bash script/compile.sh Check
	.build/Check

replay: models
	bash script/compile.sh Replay

test: check
	bash script/test_ui.sh
	bash script/test_translation.sh
	./script/build_and_run.sh --test
