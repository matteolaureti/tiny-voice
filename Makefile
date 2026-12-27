SHELL := /bin/bash
.PHONY: app runtime models test check replay
app:
	./script/build_and_run.sh --build

runtime: .build/libtinyasr.a

.build/libtinyasr.a: $(wildcard vendor/tinyasr/src/*.rs vendor/tinyasr/src/lid/*.rs) Makefile
	mkdir -p .build
	MACOSX_DEPLOYMENT_TARGET=15.0 rustc --edition 2024 --crate-name tinyasr --crate-type staticlib \
	  --cfg 'feature="std"' --cfg 'feature="c-api"' -C opt-level=3 -C panic=abort \
	  -C codegen-units=1 --remap-path-prefix "$(CURDIR)=." vendor/tinyasr/src/lib.rs -o $@

models:
	python3 scripts/models.py

check: models
	bash script/compile.sh Check
	.build/Check

replay: models
	bash script/compile.sh Replay

test: check
	bash script/test_ui.sh
	./script/build_and_run.sh --test
