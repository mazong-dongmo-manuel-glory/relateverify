# RelateVerify

**An offline-first macOS, Windows & Linux desktop application that connects archival people, ships, voyages, ports, and citations in an embedded Relate (`.rl`) graph. Google ADK Go orchestrates evidence retrieval and local Gemma 4 E2B answers inside the Go process. No cloud model or HTTP server is used.**

[![Relate by Neo4j](https://img.shields.io/badge/Relate%20by%20Neo4j-v1.5%20(.rl%20Single%20File%20%E2%80%A2%2027.03%20MB)-06B6D4?style=for-the-badge)](https://relatedb.ai)
[![Cypher 25](https://img.shields.io/badge/Dialect-Cypher%2025%20(SEARCH%20%E2%80%A2%20SHORTEST%20%E2%80%A2%20POINT)-3B82F6?style=for-the-badge)](https://neo4j.com)
[![Desktop](https://img.shields.io/badge/Desktop-Flutter%20macOS%20%E2%80%A2%20Windows%20%E2%80%A2%20Linux%20(100%25%20dart%3Affi)-02569B?style=for-the-badge&logo=flutter)](./desktop)
[![Edge AI](https://img.shields.io/badge/On--Device%20Agent-Gemma%204%20E2B%20(flutter__edge__ai%20%E2%80%A2%20LiteRT--LM)-9E2A2B?style=for-the-badge)](./desktop/lib/core/ai/relate_agent_service.dart)
[![License](https://img.shields.io/badge/License-Apache%202.0-10B981?style=for-the-badge)](./LICENSE)

> Built for the **[Relate by Neo4j Hackathon (`relate.devpost.com`)](https://relate.devpost.com/)** — *"Context, connected"*.
> GitHub topics: `relate`, `relate-neo4j-hackathon`.

| Transatlantic Timelapse (1514–1866) | Ship Inspector at Sea | Voyages Explorer | On-Device Agent & Audit |
| :---: | :---: | :---: | :---: |
| ![Timelapse](assets/android_slavevoyages_timelapse.png) | ![Ship](assets/android_ship_inspected.png) | ![Voyages](assets/android_voyages_screenshot.png) | ![GraphRAG](assets/android_graphrag_screenshot.png) |

---

## Use case

### Problem & who benefits
Students, educators, museum visitors, journalists, and descendants researching ancestry frequently ask AI assistants questions about the transatlantic slave trade. Standard LLMs and flat keyword RAG fail in three ways:
1. **Multi-attribute hallucinations & anachronisms:** Models confuse identically named ships across centuries (e.g., *L'Aurore* in 1784 vs. 1727, or *La Concorde* in 1792 vs. 1717), swap captains, or fabricate captive counts.
2. **Colonial customs under-reporting vs. demographic imputation:** Post-1815 illegal slave voyages hid captives from port registers. Separating raw colonial counts (`TSLAVESD` / `SLAARRIV`) from historian-imputed totals (`SLAXIMP` / `SLAMIMP`) requires structured graph provenance.
3. **Cloud & connectivity barriers:** Museums, classrooms, and archival researchers need an **offline, sovereign desktop workstation** that runs directly on macOS, Windows, or Linux without sending queries to external servers.

### Which relationships matter
The desktop application opens the enriched, persistent single-file Relate store [`data/slavery_archives_enriched.rl`](./data/slavery_archives_enriched.rl). It combines SlaveVoyages records with source-preserving archive records: **209,304 `ArchiveNode` records**, **999,918 `ARCHIVE_LINK` relationships**, and **66,846 explicit named-person-to-voyage links**. Original labels and imputed values stay distinguishable so an archival mention is not silently treated as a confirmed identity or event. Questions return connected subgraphs across people, vessels, voyages, ports, and citations:

```text
(:Owner)-[:OWNED_VOYAGE]->(:Voyage)<-[:COMMANDED]-(:Captain)
(:Vessel)-[:OPERATED_VOYAGE]->(:Voyage)-[:UNDER_FLAG {imputed}]->(:Nation)
(:Voyage)-[:EMBARKED_AT {captives, principal}]->(:Place)      // WGS-84 point + R-tree POINT INDEX
(:Voyage)-[:DISEMBARKED_AT {captives, principal}]->(:Place)-[:IN_REGION]->(:Region)
(:Voyage)-[:HAD_OUTCOME]->(:Outcome)
(:Voyage)-[:EXPERIENCED_RESISTANCE]->(:Resistance)
(:Voyage)-[:DOCUMENTED_IN]->(:ArchiveSource)
(:Person)-[:TRAVELED_ON]->(:Voyage)                           // 66,846 direct links to TASTDB voyages
(:Person)-[:PERSON_DOCUMENTED_IN]->(:ArchiveSource)
```

---

## How it uses Relate

- **Mode:** `single file` ([`data/slavery_archives_enriched.rl`](./data/slavery_archives_enriched.rl), **75 MB** persistent `.rl` bundle used by the desktop app; the original [`data/slavery_archives.rl`](./data/slavery_archives.rl) baseline is retained for reproducible source imports).
- **Why this mode:**
  - **Embedded database:** The `.rl` file opens **in-process** in read-only mode via `dart:ffi` → Go (`cmd/embedded`) → official Relate Go client → native Relate engine.
- **Agent orchestration and local answers:** Google ADK Go runs in-process over the Relate connection. The Go agent retrieves evidence, connects source records and graph paths, and calls Gemma through the native LiteRT-LM C API. Flutter handles model installation and presents the answer; it does not query or generate the answer itself. No remote model is configured.
  - **Inspectable by judges:** The enriched bundle is committed at `data/slavery_archives_enriched.rl`; judges can inspect it with `relate info` or query it without starting a server.
- **What the graph models (`relate info -d data/slavery_archives.rl`):**
  - **186,861 nodes:** `Person` (67,463), `Voyage` (36,108 — 100% of TASTDB 2020), `ArchiveSource` (35,083), `Captain` (18,871), `Vessel` (17,078), `Owner` (10,872), `Place` (802 geocoded ports), `Variable` (274 SPSS codebook definitions), `Outcome` (194), `Region` (93), `Nation` (10), `BroadRegion` (7), `Resistance` (6).
  - **827,778 relationships** & **25 native indexes** (8 `FULLTEXT` BM25 indexes, 1 WGS-84 `POINT` index `place_loc_idx`, 14 `RANGE` indexes, 2 `LOOKUP` indexes).

### Architecture (Go ADK, Relate and local Gemma in-process)

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│           FLUTTER DESKTOP APP (macOS arm64 • Windows x64 • Linux)            │
│                                                                              │
│  ┌────────────────────────────────────┐   ┌────────────────────────────────┐ │
│  │ 5 Desktop Workspaces + Sidebar     │   │ Model setup + answer display   │ │
│  │ • Voyages Explorer (36,108)        │   │ • gemma-4-E2B-it.litertlm      │ │
│  │ • Atlantic Timelapse (1514–1866)   │   │ • flutter_edge_ai + LiteRT-LM  │ │
│  │ • African Names Memorial (67,463)  │   │   (Metal / D3D12 / Vulkan/CPU) │ │
│  │ • Gemma 4 Agent, Audit & BM25      │   │ • Local Gemma model files      │ │
│  │ • Interactive Cypher Graph         │   └───────────────┬────────────────┘ │
│  └─────────────────┬──────────────────┘                   │                  │
│                    └──────────────────┬───────────────────┘                  │
│                                       │ dart:ffi (in-memory C-ABI calls)     │
│  ┌────────────────────────────────────▼────────────────────────────────────┐ │
│  │     EMBEDDED GO ENGINE (cmd/embedded -> librelateverify.{dylib,dll,so}) │ │
│  │  • Google ADK Go retrieval agent + Relate graph tools                   │ │
│  │  • Local Gemma through LiteRT-LM C API, called by Go                    │ │
│  │  • Connected archive search, claim checks, paths, and nearby ports      │ │
│  │  • Official Go Client: github.com/relatedb/relate/clients/go v1.5.0     │ │
│  ├─────────────────────────────────────────────────────────────────────────┤ │
│  │      NATIVE RELATE ENGINE (librelate_ffi • Read-Only .rl Bundle)        │ │
│  │  • slavery_archives.rl (186,861 nodes • 827,778 rels • Cypher 25)       │ │
│  └─────────────────────────────────────────────────────────────────────────┘ │
└──────────────────────────────────────────────────────────────────────────────┘
```

---

## Setup and run

### A. Inspect & query the Relate `.rl` store in 30 seconds (CLI, zero build)
```bash
# 1. Install Relate CLI (macOS / Linux)
curl -sSfL https://relatedb.ai/install.sh | bash

# 2. Inspect store metadata (186,861 nodes • 827,778 relationships • 25 indexes)
relate info -d data/slavery_archives.rl

# 3. Run a Cypher 25 SHORTEST path query connecting La Concorde's captain (1717) to the Royal African Company
relate --read-only -d data/slavery_archives.rl "
MATCH p = SHORTEST 1 (a:Captain {name:'Dosset, Pierre'})
          -[:COMMANDED|OWNED_VOYAGE|OPERATED_VOYAGE]-+
          (b:Owner {name:'Royal African Company'})
RETURN length(p) AS hops, [n IN nodes(p) | coalesce(n.name, toString(n.voyageId))] AS path"
```

### B. Launch the Native Desktop App (macOS, Linux, or Windows)
**Prerequisites:** Go `>=1.26.10`, Flutter SDK `>=3.44.0` (with desktop target enabled), and standard C/C++ toolchain (Xcode 16+ on macOS `14.0+`, `clang cmake ninja-build libgtk-3-dev lld` on Linux, or Visual Studio C++ Desktop workload on Windows). **No API keys or Hugging Face tokens needed** (`litert-community/gemma-4-E2B-it-litert-lm` is Apache 2.0 ungated and auto-installs via `flutter_edge_ai` if not pre-staged).

```bash
# Optional: pre-stage Gemma 4 E2B (.litertlm) offline into data/models/
make setup-model

# Build Go+RelateFFI desktop library & launch Flutter Desktop:
make run-macos     # on macOS (Apple Silicon)
# or: make run-linux
# or: make run-windows
```

### C. Run the Go Integration Tests & 60-Claim Benchmark
```bash
make test   # Runs Cypher 25, FULLTEXT, SHORTEST, and WGS-84 POINT tests on data/slavery_archives.rl
make eval   # Runs the 60-claim verification benchmark
```

---

## Where the data lives

- **Persistent Relate stores:** [`data/slavery_archives_enriched.rl`](./data/slavery_archives_enriched.rl) (75 MB desktop graph) and [`data/slavery_archives.rl`](./data/slavery_archives.rl) (baseline source graph).
- **Reproducible store builder:** [`scripts/build_relate_store.py`](./scripts/build_relate_store.py) (`make build-store`).
- **Held-out benchmark:** [`eval/claims.jsonl`](./eval/claims.jsonl) + [`cmd/eval/main.go`](./cmd/eval/main.go).
- **MCP config for external coding agents:** [`.mcp.json`](./.mcp.json) (`relate serve --database ./data/slavery_archives.rl --read-only --mcp stdio`).

---

## Quantitative Benchmark (`make eval`)

Evaluated on **60 held-out claims** in [`eval/claims.jsonl`](./eval/claims.jsonl) comparing **RelateVerify's Connected-Graph Verifier** against a **Flat Full-Text RAG Baseline** (BM25 keyword retrieval without multi-hop edge verification):

| Category | Cases | Relate Connected-Graph Verifier | Flat Full-Text Baseline |
| :--- | :---: | :---: | :---: |
| **Exact TASTDB Voyages** (`SUPPORTED`) | 20 | **20 / 20** | 20 / 20 |
| **Perturbed Multi-Attribute Hallucinations** (`REFUTED`) | 20 | **20 / 20** | 0 / 20 |
| **Biographical & Methodological Claims** (`SUPPORTED`) | 10 | **10 / 10** | 10 / 10 |
| **Fabricated Non-Existent Ships** (`UNVERIFIED`) | 10 | **10 / 10** | 0 / 10 |
| **Overall Accuracy** | **60** | **60 / 60 (100.0%)** | **30 / 60 (50.0%)** |
| **False-`VERIFIED` Rate on Hallucinations** | — | **0 / 30 (0.0%)** | **30 / 30 (100.0%)** |

---

## Project Structure

```text
.
├── AGENTS.md                  # Architecture rules & developer reference
├── LICENSE                    # Apache 2.0 License
├── Makefile                   # Desktop FFI build, model setup, test & benchmark targets
├── .mcp.json                  # Read-only Relate MCP server config for AI coding agents
├── data/
│   ├── slavery_archives.rl    # Persistent Relate v1.5 single-file graph (27.03 MB)
│   ├── slave-voyages-ports.csv
│   └── codebook_2019_sections.json
├── cmd/
│   ├── embedded/main.go       # Go C-ABI FFI library linked into macOS, Windows & Linux
│   └── eval/main.go           # 60-claim verification benchmark runner
├── internal/
│   ├── store/                 # Official Relate Go client pool + Cypher 25 queries
│   └── agents/                # In-process claim parser, multi-hop verifier & agent router
├── eval/claims.jsonl          # 60 held-out historical test claims
├── scripts/
│   ├── build_relate_store.py  # Streaming CSV -> `relate import` store builder
│   └── generate_eval.py       # Benchmark generator
└── desktop/                   # Native macOS, Windows & Linux Flutter Desktop app (0 HTTP)
    ├── lib/core/ffi/          # Pure `dart:ffi` bindings to Go + RelateFFI (.dylib/.dll/.so)
    ├── lib/core/ai/           # Local model installation + Go agent answer flow
    └── lib/ui/features/       # Desktop sidebar + Voyages, Routes, Names, Agent/Audit, Graph
```

---

## Limitations, Data Licenses & AI Disclosure

- **Limitations:** TASTDB covers 36,108 documented voyages; unintercepted clandestine voyages whose manifests were destroyed remain unrecorded. First-person biographical syntheses (8 landmark records such as *Equiano*, *Amistad*, *Zong*, *Brookes*, *Clotilda / Kossola*, *Mary Prince*, *Baquaqua*) are explicitly tagged `isCurated = true` to distinguish them from raw TASTDB and Mixed Commission rows (`isCurated = false`).
- **Data attribution & licenses:** Underlying historical records come from [SlaveVoyages.org](https://www.slavevoyages.org) (TASTDB 2020 & African Names Database, **CC BY-NC 4.0** for scholarly/educational non-commercial use) and public-domain autobiographies. Source code in this repository is licensed under **Apache 2.0** ([`LICENSE`](./LICENSE)).
- **Third-party & AI tools disclosure (Official Rules §§ 3–4):** Uses Google ADK Go v2.9.0 for in-process retrieval orchestration, Relate v1.5.0, Flutter Desktop, and `flutter_edge_ai` + `flutter_edge_ai_litertlm` with Google Gemma 4 E2B (`gemma-4-E2B-it.litertlm`, Apache 2.0). The response model runs locally; ADK does not call a hosted model in this application. Coding assistants were used during development; they do not run in the end-user application.
