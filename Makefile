# Makefile — RelateVerify Desktop (macOS, Windows, Linux)
# In-process architecture: Flutter UI -> Go ADK + local Gemma LiteRT-LM C API + Relate (.rl)
# Zero HTTP server — Dart calls the Go C-ABI; Go calls LiteRT-LM and Relate native APIs.

UNAME_S := $(shell uname -s)
UNAME_M := $(shell uname -m)

ifeq ($(UNAME_S),Darwin)
  RELATE_TRIPLE := $(if $(filter arm64,$(UNAME_M)),aarch64-apple-darwin,x86_64-apple-darwin)
  HOST_FFI_LDFLAGS := -L$(CURDIR)/third_party/relate-ffi/static -lrelate_ffi -framework CoreFoundation
else ifeq ($(UNAME_S),Linux)
  RELATE_TRIPLE := $(if $(filter aarch64,$(UNAME_M)),aarch64-unknown-linux-gnu,x86_64-unknown-linux-gnu)
  HOST_FFI_LDFLAGS := -L$(CURDIR)/third_party/relate-ffi/static -lrelate_ffi -lm -ldl -lpthread
else
  RELATE_TRIPLE := x86_64-pc-windows-gnu
  HOST_FFI_LDFLAGS := -L$(CURDIR)/third_party/relate-ffi/static -lrelate_ffi -lws2_32 -luserenv -lbcrypt -lntdll
endif

RELATE_VERSION ?= v1.5.0
DB ?= ./data/slavery_archives.rl
APP_DB ?= ./data/slavery_archives_enriched.rl
GEMMA4_COMMIT := b3ca0d2f076785a8f4b2219ddbd2bdb99954eae1
GEMMA4_URL := https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/resolve/$(GEMMA4_COMMIT)/gemma-4-E2B-it.litertlm

TASTDB_DIR ?= ./desktop/assets/data/slavevoyages-2020-converti

.PHONY: demo setup-ffi setup-model sync-assets build-macos build-linux build-windows run-macos run-linux run-windows eval test build-store build-enriched mcp clean

# 0. Tour the committed Relate store with the relate CLI: no build, no model
demo:
	./scripts/demo.sh $(APP_DB)

# 1. Download official Relate v1.5.0 host FFI static library if missing
setup-ffi:
	@if [ ! -f third_party/relate-ffi/static/librelate_ffi.a ]; then \
		mkdir -p third_party/relate-ffi/static; \
		curl -sSfL -o /tmp/relate-ffi.tar.gz "https://github.com/relatedb/relate/releases/download/$(RELATE_VERSION)/relate-ffi-$(RELATE_TRIPLE).tar.gz"; \
		tar xzf /tmp/relate-ffi.tar.gz -C third_party/relate-ffi; \
		mv third_party/relate-ffi/librelate_ffi.a third_party/relate-ffi/static/librelate_ffi.a; \
		rm -f /tmp/relate-ffi.tar.gz; \
	fi

# 2. Optional offline pre-stage of Gemma 4 E2B (.litertlm) — otherwise flutter_edge_ai downloads it automatically with progress bar
setup-model:
	@if [ ! -f data/models/gemma-4-E2B-it.litertlm ]; then \
		mkdir -p data/models; \
		curl -L --fail -o data/models/gemma-4-E2B-it.litertlm.part "$(GEMMA4_URL)"; \
		mv data/models/gemma-4-E2B-it.litertlm.part data/models/gemma-4-E2B-it.litertlm; \
	fi

# 3. Sync the official Relate (.rl) store into Flutter Desktop assets
sync-assets:
	mkdir -p desktop/assets/data
	cp -f $(APP_DB) desktop/assets/data/slavery_archives_enriched.rl

# 4. Compile Go + RelateFFI shared libraries for Desktop targets (macOS, Linux, Windows)
build-macos: setup-ffi sync-assets
	@mkdir -p bin
	CGO_ENABLED=1 CGO_LDFLAGS="$(HOST_FFI_LDFLAGS)" go build -buildmode=c-shared -o bin/librelateverify.dylib ./cmd/embedded

build-linux: setup-ffi sync-assets
	@mkdir -p bin
	CGO_ENABLED=1 CGO_LDFLAGS="$(HOST_FFI_LDFLAGS)" go build -ldflags="-s -w" -buildmode=c-shared -o bin/librelateverify.so ./cmd/embedded

build-windows: setup-ffi sync-assets
	@mkdir -p bin
	CGO_ENABLED=1 CGO_LDFLAGS="$(HOST_FFI_LDFLAGS)" go build -ldflags="-s -w" -buildmode=c-shared -o bin/relateverify.dll ./cmd/embedded

# 5. Launch the native Desktop application on macOS, Linux, or Windows
run-macos: build-macos
	cd desktop && flutter pub get && flutter run -d macos

run-linux: build-linux
	cd desktop && flutter pub get && flutter run -d linux

run-windows: build-windows
	cd desktop && flutter pub get && flutter run -d windows

# 6. Run the 60-claim historical verification benchmark (Relate Graph vs Flat FTS baseline)
eval: setup-ffi
	CGO_ENABLED=1 CGO_LDFLAGS="$(HOST_FFI_LDFLAGS)" go run ./cmd/eval --db $(DB) --cases ./eval/claims.jsonl

# 7. Run Go integration tests directly against data/slavery_archives.rl
test: setup-ffi
	CGO_ENABLED=1 CGO_LDFLAGS="$(HOST_FFI_LDFLAGS)" go test -v ./...

# 8. Rebuild data/slavery_archives.rl via 'relate import'. Needs the CSV
#    conversions of the TASTDB SPSS release in TASTDB_DIR (not kept in this
#    repository; the script lists the files it expects).
build-store:
	python3 scripts/build_relate_store.py $(TASTDB_DIR) $(DB)

# 8b. Rebuild data/slavery_archives_enriched.rl from data/slavery_archives.rl
#     and the SlaveVoyages exports archived under data/source_archive/
build-enriched:
	python3 scripts/archive_slavevoyages_exports.py
	python3 scripts/enrich_slavevoyages_store.py --source $(DB) --output $(APP_DB)

# 9. Optional: expose data/slavery_archives.rl via Relate's native MCP stdio for external coding agents
mcp:
	relate serve --database $(DB) --read-only --mcp stdio

clean:
	rm -rf bin/
