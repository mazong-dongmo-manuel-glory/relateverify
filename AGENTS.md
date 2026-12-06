# RelateVerify — Architecture & Developer Guardrails (`AGENTS.md`)

> **Read this file first before modifying the repository.**

## 1. Core Architectural Rule: Native Desktop App (macOS, Windows, Linux), 100% In-Process FFI, Zero HTTP Server
- **RelateVerify is a native cross-platform Flutter Desktop application** (`desktop/` targeting **macOS, Windows, and Linux**), **NOT** a web server, HTTP client-server app, or mobile app.
- **Never introduce an HTTP server (`net/http`), localhost REST bridge, or external LLM server (`LM Studio`, cloud API)** into the runtime path.
- Every database query and agent tool call executes **in-process** inside the desktop application's memory space:
  ```text
  Flutter Desktop UI (`desktop/` — macOS • Windows • Linux)
          └── `dart:ffi` (`desktop/lib/core/ffi/go_engine.dart`)
          └── Go C-Shared Library (`cmd/embedded/main.go` -> `librelateverify.{dylib,dll,so}`)
                      ├── Google ADK Go (`google.golang.org/adk/v2`)
                      │     ├── Gemma 4 E2B Lite via in-process LiteRT-LM C API (no HTTP)
                      │     └── Agent tools and grounded historical synthesis
                      └── Official Relate Go Client (`github.com/relatedb/relate/clients/go` v1.5.0)
                            └── Native Relate Rust C-ABI v2 (`librelate_ffi`)
                                  └── `slavery_archives.rl` (read-only Relate bundle)
  ```

## 2. Repository Layout
- `data/slavery_archives.rl` — Canonical single-file Relate v1.5 database (**186,861 nodes • 827,778 relationships • 25 native indexes**). Must always pass `relate info -d data/slavery_archives.rl`.
- `cmd/embedded/main.go` — C-ABI FFI entrypoints exported to Dart (`InitEmbeddedDB`, `InitializeAgentFFI`, `AskAgentFFI`, `RetrieveAgentContextFFI`, `VerifyClaimFFI`, `QueryVoyagesFFI`, `QueryPersonsFFI`, `GetRouteFlowsFFI`, `GetTimelineMetricsFFI`, `SemanticSearchFFI`, `ExecuteCypherFFI`, `ShortestPathFFI`, `ExpandGraphFFI`, `SearchGraphFFI`, `GetStatsFFI`).
- `internal/store/` — Official `relate.OpenReadOnly` connection pool (`relate.go`), parameterized Cypher 25 queries (`queries.go`), and native `FULLTEXT SEARCH` (`semantic.go`).
- `internal/agents/` — In-process ADK agent and Relate tool router (`pipeline.go`), Gemma ADK model adapter (`local_llm.go`), LiteRT-LM dynamic C-API bridge (`litert_bridge.c`), claim parser and graph verifier.
- `cmd/eval/` + `eval/claims.jsonl` — Reproducible 60-claim benchmark (`make eval`: **60/60 = 100%** vs **30/60 = 50%** flat FTS baseline).
- `scripts/build_relate_store.py` — Rebuilds `data/slavery_archives.rl` via `relate import` + `relate clone`.
- `desktop/` — Native macOS, Windows & Linux Flutter Desktop app:
  - `lib/core/ffi/go_engine.dart` — Pure `dart:ffi` bindings to `librelateverify.dylib` (macOS), `librelateverify.so` (Linux), and `relateverify.dll` (Windows).
  - `lib/core/ai/relate_agent_service.dart` — Local Gemma installation and progress display; questions and grounded generation run through Go ADK + RelateDB FFI.
  - `lib/ui/features/` — Wide desktop sidebar navigation + 5 workspaces: Transatlantic Voyages Explorer, Animated Routes Timelapse (1514–1866), African Names Memorial, On-Device Gemma 4 Agent & Audit Diff, Interactive Cypher Graph Explorer.

## 3. Native Desktop Build & Run Commands
- Tour the committed store with the `relate` CLI (no build): `make demo`
- Run Go tests on the real `.rl` store: `make test`
- Run 60-claim benchmark: `make eval`
- Build & run on macOS: `make run-macos` (or `make build-macos && cd desktop && flutter run -d macos`)
- Build & run on Linux: `make run-linux` (or `make build-linux && cd desktop && flutter run -d linux`)
- Build & run on Windows: `make run-windows` (or `make build-windows && cd desktop && flutter run -d windows`)

## 4. Rules That Are Easy to Break
- **Interface text is bilingual.** Every string shown to the user goes through `tr(en, fr)` from `desktop/lib/ui/presentation/app_language.dart`. English is the default; do not add a French-only label. Text written by the Go engine (summaries, citations) follows the language of the question (`agents.IsFrenchQuestion`).
- **LiteRT-LM message format.** A message sent to Gemma is `{"role":"user","content":[{"type":"text","text":…}]}`; the system instruction is the content list alone. A message without `content` reaches the model empty and it answers "please provide the text". `internal/agents/local_llm_internal_test.go` checks this against the real model when `RELATEVERIFY_GEMMA_MODEL` and `RELATEVERIFY_LITERT_LIB` are set.
- **Unverified statements are not rephrased by the model.** When the verifier finds nothing, the engine's own sentence is the answer.
- **`data/slavery_archives_enriched.rl` is the application store**; `make build-enriched` rebuilds it from `data/slavery_archives.rl` and `data/source_archive/`. Rebuilding the base store needs TASTDB conversions that are not in the repository.
