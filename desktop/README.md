# RelateVerify Desktop (`desktop/`)

Native **macOS, Windows & Linux** Flutter Desktop application embedding **Relate by Neo4j (`.rl`)** via **Go FFI** and an on-device **Google `Gemma 4 E2B` Agent (`flutter_edge_ai` + `flutter_edge_ai_litertlm` / `LiteRT-LM`)** — **100% in-process, zero HTTP server**.

## In-Process Desktop Stack
1. **Storage (`../data/slavery_archives.rl`, 27.03 MB):** Opened directly from disk (or extracted from desktop bundle assets) with `relate.OpenReadOnly` (186,861 nodes, 827,778 relationships, 25 native indexes).
2. **Graph & Audit Engine (`lib/core/ffi/go_engine.dart`):** Calls `cmd/embedded/main.go` directly in memory via `dart:ffi`:
   - **macOS (`arm64`):** `bin/librelateverify.dylib`
   - **Linux (`x64` / `arm64`):** `bin/librelateverify.so` (auto-bundled into `bundle/lib/` by `linux/CMakeLists.txt`)
   - **Windows (`x64`):** `bin/relateverify.dll` (auto-bundled alongside `relateverify.exe` by `windows/CMakeLists.txt`)
3. **On-Device Gemma 4 E2B Agent (`lib/core/ai/relate_agent_service.dart`):** Runs `LiteRtLmModels.gemma4E2bIt.generic` (`gemma-4-E2B-it.litertlm`) through `flutter_edge_ai` + `flutter_edge_ai_litertlm` (`LiteRtLmEngine`, `ActivationDataType.float32` on Metal / D3D12 / Vulkan / CPU for exact date and captive-count fidelity). Supports both pre-staged offline loading (`data/models/gemma-4-E2B-it.litertlm`) and automatic catalog installation, plus native Gemma 4 function calling (`Tool`).

## Build & Run

```bash
# From the repository root:
make run-macos     # macOS
make run-linux     # Linux
make run-windows   # Windows
```
