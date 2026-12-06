# RelateVerify Desktop (`desktop/`)

Flutter desktop application for macOS, Windows and Linux. It embeds the Relate store and the Go engine in its own process; there is no server. The project overview, screenshots and setup are in the [root README](../README.md).

## How the pieces fit

1. **Store.** `lib/core/ffi/go_engine.dart` looks for `data/slavery_archives_enriched.rl` next to the working directory or the executable, and otherwise extracts the copy bundled in `assets/data/`. The Go engine opens it with `relate.OpenReadOnly`.
2. **Engine.** Dart calls the Go library built from `../cmd/embedded` through `dart:ffi`, on background isolates:
   - macOS: `bin/librelateverify.dylib`
   - Linux: `bin/librelateverify.so`, copied into `bundle/lib/` by `linux/CMakeLists.txt`
   - Windows: `bin/relateverify.dll`, copied next to the executable by `windows/CMakeLists.txt`
3. **Local model.** `lib/core/ai/relate_agent_service.dart` installs Gemma 4 E2B (`gemma-4-E2B-it.litertlm`) with `flutter_edge_ai`, from `data/models/` when the file was pre-staged or from the model catalog otherwise, then hands its path to the Go engine. Retrieval, the ADK agent and generation through the LiteRT-LM C API all run in Go. Until the model is ready, the assistant shows the engine's factual summaries.
4. **Language.** `lib/ui/presentation/app_language.dart` holds the interface language (English, or French on a French system) and the `tr(en, fr)` helper used by every screen. The sidebar switch changes it at runtime.

## Build and run

From the repository root:

```bash
make run-macos     # macOS
make run-linux     # Linux
make run-windows   # Windows
```

## Tests

```bash
make build-linux            # or build-macos / build-windows: the engine library the tests load
cd desktop && flutter test
```

`test/widget_test.dart` covers the shell, the language switch and the labels. `test/engine_integration_test.dart` runs through the real engine library and the committed store, and is skipped when the library has not been built.
