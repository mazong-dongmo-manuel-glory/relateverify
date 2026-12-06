# RelateVerify

**Ask a question about the transatlantic slave trade and get an answer you can check: every claim is traced through an embedded Relate graph of people, ships, voyages, ports and archive citations, on your own machine.**

[![Relate by Neo4j](https://img.shields.io/badge/Relate%20by%20Neo4j-v1.5%20(.rl%20single%20file)-06B6D4?style=for-the-badge)](https://relatedb.ai)
[![Cypher 25](https://img.shields.io/badge/Dialect-Cypher%2025%20(SEARCH%20%E2%80%A2%20SHORTEST%20%E2%80%A2%20POINT)-3B82F6?style=for-the-badge)](https://neo4j.com)
[![Desktop](https://img.shields.io/badge/Desktop-Flutter%20macOS%20%E2%80%A2%20Windows%20%E2%80%A2%20Linux-02569B?style=for-the-badge&logo=flutter)](./desktop)
[![Local model](https://img.shields.io/badge/Local%20model-Gemma%204%20E2B%20(LiteRT--LM)-9E2A2B?style=for-the-badge)](./internal/agents)
[![License](https://img.shields.io/badge/License-Apache%202.0-10B981?style=for-the-badge)](./LICENSE)
[![CI](https://github.com/mazong-dongmo-manuel-glory/relateverify/actions/workflows/ci.yml/badge.svg)](https://github.com/mazong-dongmo-manuel-glory/relateverify/actions/workflows/ci.yml)

> Built for the **[Relate by Neo4j Hackathon](https://relate.devpost.com/)** — *"Context, connected"*. GitHub topic: `relate`.

RelateVerify is a desktop application for macOS, Windows and Linux. The graph, the retrieval agent (Google ADK Go) and the language model (Gemma 4 E2B) all run inside the application process: no database server, no cloud model, no API key.

| Sea routes drawn from the graph | An answer, with the path and the Cypher behind it |
| :---: | :---: |
| ![Sea routes](assets/desktop_routes.png) | ![Assistant](assets/desktop_assistant.png) |
| **Fact check: what matches, what differs** | **Read-only Cypher console in the app** |
| ![Fact check](assets/desktop_factcheck.png) | ![Cypher console](assets/desktop_cypher.png) |
| **Links between vessels, voyages and places** | **People named in the registers** |
| ![Historical links](assets/desktop_links.png) | ![People](assets/desktop_people.png) |

---

## Try it in under a minute (no build)

The Relate store is committed to this repository, so the CLI is enough to see the graph:

```bash
curl -sSfL https://relatedb.ai/install.sh | bash   # relate CLI, macOS / Linux
git clone https://github.com/mazong-dongmo-manuel-glory/relateverify && cd relateverify
make demo
```

`make demo` runs [`scripts/demo.sh`](./scripts/demo.sh): `relate info` on the store, then six read-only Cypher statements — a shortest path between a French captain of 1717 and the Royal African Company, a full-text search, a distance query on the point index, and the vessel, captain, ports, named people and sources of one voyage.

---

## Use case

### Problem and who benefits

Students, teachers, museum visitors, journalists and descendants researching their ancestry ask AI assistants about the transatlantic slave trade. Language models and keyword search fail them in three ways:

1. **Mixed-up voyages.** Ships shared names across more than a century: the database records 26 voyages by French vessels named *Aurore* between 1713 and 1821, and 20 by vessels named *Concorde* between 1670 and 1790. A model merges them, swaps captains or invents the number of captives.
2. **Counts with different origins.** After 1815, illegal voyages hid captives from port registers. A count taken from a register (`TSLAVESD`, `SLAARRIV`) and a total imputed by historians (`SLAXIMP`, `SLAMIMP`) are not the same kind of evidence, and the answer must say which one it uses.
3. **No offline option.** Museums, classrooms and archives need a tool that does not send their questions to a remote service.

### Which relationships matter

A statement such as *"In 1784, L'Aurore embarked 350 people at Ouidah under Captain De La Vergnier and disembarked 308 at Cap-Français"* can only be checked by following relationships: which vessel made which voyage, who commanded it, where it embarked and disembarked, and which archive documents it. RelateVerify walks them and reports, attribute by attribute, what matches the archives and what differs.

```text
(:Owner)-[:OWNED_VOYAGE]->(:Voyage)<-[:COMMANDED]-(:Captain)
(:Vessel)-[:OPERATED_VOYAGE]->(:Voyage)-[:UNDER_FLAG {imputed}]->(:Nation)
(:Voyage)-[:EMBARKED_AT {captives, principal}]->(:Place)        // WGS-84 point, point index
(:Voyage)-[:DISEMBARKED_AT {captives, principal}]->(:Place)-[:IN_REGION]->(:Region)
(:Voyage)-[:HAD_OUTCOME]->(:Outcome)
(:Voyage)-[:EXPERIENCED_RESISTANCE]->(:Resistance)
(:Voyage)-[:DOCUMENTED_IN]->(:ArchiveSource)
(:Person)-[:TRAVELED_ON]->(:Voyage)                             // 66,846 links to TASTDB voyages
(:Person)-[:PERSON_DOCUMENTED_IN]->(:ArchiveSource)
(:ArchiveNode)-[:ARCHIVE_LINK]->(:ArchiveNode)                  // source-preserving records
```

---

## How it uses Relate

- **Mode:** `single file`. The application opens [`data/slavery_archives_enriched.rl`](./data/slavery_archives_enriched.rl) (75 MB), read-only.
- **Why this mode:**
  - **One file to ship and to inspect.** The store travels inside the desktop bundle and is committed here, so a judge can run `relate info` on exactly what the application reads.
  - **Embedded, in process.** Flutter calls a Go library through `dart:ffi`; Go opens the store with the official Relate Go client (`github.com/relatedb/relate/clients/go` v1.5.0) over the native engine. There is no server to start.
  - **Read-only archive.** The store is opened with `relate.OpenReadOnly`. Historical records are not edited by the application, and the Cypher console refuses write clauses.
- **What the graph models:**
  - [`data/slavery_archives.rl`](./data/slavery_archives.rl) (27 MB, base graph): **186,861 nodes**, **827,778 relationships**, 25 indexes. `Person` (67,463), `Voyage` (36,108), `ArchiveSource` (35,083), `Captain` (18,871), `Vessel` (17,078), `Owner` (10,872), `Place` (802), `Variable` (274), `Outcome` (194), `Region` (93), `Nation` (10), `BroadRegion` (7), `Resistance` (6).
  - `data/slavery_archives_enriched.rl` (application graph): the base graph plus **209,304 `ArchiveNode` records** and **999,918 `ARCHIVE_LINK` relationships** from the current SlaveVoyages exports, for **396,165 nodes** and **1,931,183 relationships** in total. Labels found in the sources and imputed values stay distinguishable, so an archival mention is not silently treated as a confirmed identity.
- **Which Relate capabilities it uses:**

  | Capability | Where |
  | :--- | :--- |
  | Quantified shortest paths (`SHORTEST 1 … -+`) | "What is the connection between X and Y?" — [`internal/store/queries.go`](./internal/store/queries.go) |
  | Full-text indexes (`SEARCH … IN (FULLTEXT INDEX …)`) | Resolving names of people, vessels, captains, owners and places; archive search — [`internal/store/semantic.go`](./internal/store/semantic.go) |
  | Point index and `point.distance` | "Which ports are near Ouidah?" |
  | Multi-hop pattern matching and aggregation | Fact check of a voyage; counts by place and period |
  | `relate import`, `relate clone` | Building the stores — [`scripts/`](./scripts) |
  | MCP (`relate serve --mcp stdio`) | Read-only access for coding agents — [`.mcp.json`](./.mcp.json) |

- **Relate stays visible in the application.** Under each answer, *How Relate answered* shows the graph tool that ran, the path it walked and the Cypher statement. The *Cypher* tab of the assistant is a read-only console over the same store, with example statements.

### Architecture

```text
┌──────────────────────────────────────────────────────────────────────────────┐
│              FLUTTER DESKTOP APP (macOS • Windows • Linux)                   │
│  Voyages • Sea routes • People • History assistant • Historical links        │
└───────────────────────────────────┬──────────────────────────────────────────┘
                                    │ dart:ffi (in-process C calls)
┌───────────────────────────────────▼──────────────────────────────────────────┐
│  EMBEDDED GO ENGINE (cmd/embedded → librelateverify.{dylib,dll,so})          │
│  • Google ADK Go agent: routes a question to a graph tool                    │
│  • Claim parser and attribute-by-attribute verifier                          │
│  • Gemma 4 E2B through the LiteRT-LM C API: writes the answer from the facts │
│  • Official Relate Go client v1.5.0                                          │
├──────────────────────────────────────────────────────────────────────────────┤
│  NATIVE RELATE ENGINE (librelate_ffi) — slavery_archives_enriched.rl         │
│  396,165 nodes • 1,931,183 relationships • Cypher 25 • read-only             │
└──────────────────────────────────────────────────────────────────────────────┘
```

The model never answers from memory. The engine retrieves the facts from the graph, and Gemma only words them; without the model, the application shows the engine's own factual summary. A statement that nothing in the graph corroborates is reported as unverified by the engine itself.

---

## Setup and run

### A. Inspect and query the store with the CLI (no build)

```bash
curl -sSfL https://relatedb.ai/install.sh | bash
make demo                                    # guided tour, about 45 seconds

relate info -d data/slavery_archives_enriched.rl
relate --read-only -d data/slavery_archives_enriched.rl "
MATCH p = SHORTEST 1 (a:Captain {name: 'Dosset, Pierre'})
          -[:COMMANDED|OWNED_VOYAGE|OPERATED_VOYAGE]-+
          (b:Owner {name: 'Royal African Company'})
RETURN length(p) AS hops, [n IN nodes(p) | coalesce(n.name, toString(n.voyageId))] AS path"
```

This README was checked against Relate **v1.5.0**.

### B. Run the tests and the benchmark (Go only)

**Prerequisites:** Go `>= 1.26.10` and a C compiler. The Makefile downloads the Relate v1.5.0 native library (`librelate_ffi`) for your platform.

```bash
make test   # Go tests against the committed stores: Cypher, full-text, shortest path, point index, routing
make eval   # 60-claim benchmark, about 2 minutes
```

### C. Launch the desktop application

**Prerequisites:** Go `>= 1.26.10`, Flutter `>= 3.44` with the desktop target enabled, and the platform toolchain:

- **macOS:** Xcode 26.1.1 or later. Xcode 16 cannot build a dependency of the model downloader (`connectivity_plus`), which uses the macOS 26 SDK.
- **Linux:** `sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev lld`. On Ubuntu 24.04, add `libstdc++-14-dev` if the linker cannot find `-lstdc++`.
- **Windows:** Visual Studio with the "Desktop development with C++" workload.

```bash
make run-macos     # macOS (Apple Silicon)
make run-linux     # Linux
make run-windows   # Windows
```

[CI](./.github/workflows/ci.yml) builds the engine and the application and runs the tests on Linux and on macOS (Xcode 26.3) for every change. Windows is not covered by CI.

What to expect on first launch:

- **Language.** The interface is in English, or in French on a French system. The switch is at the bottom of the sidebar. Questions can be asked in either language and are answered in the language of the question.
- **Local model.** Gemma 4 E2B (`gemma-4-E2B-it.litertlm`, 2.6 GB, Apache 2.0, no token) downloads once in the background. The whole application is usable meanwhile: answers are the engine's factual summaries until the model is ready. `make setup-model` pre-stages the file in `data/models/` instead.
- **Network.** The graph, the agent and the model work offline. Only the background map of the *Sea routes* screen (OpenStreetMap tiles) and the one-time model download use the network.

Three things to try in *History assistant*:

1. **Questions** → *What is the connection between Dosset, Pierre and Royal African Company?* A four-hop path, then *How Relate answered* for the Cypher.
2. **Fact check** → the *L'Aurore, 1784* preset: the vessel, year and port of arrival match; the port of departure, the captain and the count differ. *Invented ship* shows a statement that nothing corroborates.
3. **Cypher** → run the examples, or your own read-only statement.

---

## Where the data lives

- **Persistent Relate stores:** [`data/slavery_archives_enriched.rl`](./data/slavery_archives_enriched.rl) (application graph) and [`data/slavery_archives.rl`](./data/slavery_archives.rl) (base graph). Both are single `.rl` files readable with `relate info`.
- **Source exports:** [`data/source_archive/slavevoyages/`](./data/source_archive/slavevoyages) holds the SlaveVoyages downloads the enriched layer is built from, with their provenance and SHA-256 in `structured/manifest.json`.
- **Rebuilding the application graph:** `make build-enriched` regenerates `data/slavery_archives_enriched.rl` from the base graph and the archived exports with `relate import` (about two minutes; it yields the same 396,165 nodes and 1,931,183 relationships).
- **Rebuilding the base graph:** `make build-store` runs [`scripts/build_relate_store.py`](./scripts/build_relate_store.py). It needs CSV conversions of the TASTDB release that are not kept in this repository; the script names the files it expects. The committed base graph was built from them.
- **Benchmark:** [`eval/claims.jsonl`](./eval/claims.jsonl) and [`cmd/eval/main.go`](./cmd/eval/main.go).
- **MCP for coding agents:** [`.mcp.json`](./.mcp.json) (`relate serve --database ./data/slavery_archives.rl --read-only --mcp stdio`).

---

## Benchmark (`make eval`)

60 test claims in [`eval/claims.jsonl`](./eval/claims.jsonl), written from records of the database by [`scripts/generate_eval.py`](./scripts/generate_eval.py). The graph verifier follows the relationships of a voyage; the baseline retrieves by full-text search alone, without checking how the matched records are connected.

| Category | Expected | Claims | Graph verifier | Full-text baseline |
| :--- | :---: | :---: | :---: | :---: |
| Exact voyages | supported | 20 | **20 / 20** | 20 / 20 |
| Voyages with altered attributes | refuted | 20 | **20 / 20** | 0 / 20 |
| Biographical narratives | supported | 7 | **7 / 7** | 7 / 7 |
| Methodology | supported | 3 | **3 / 3** | 3 / 3 |
| Invented ships | unverified | 10 | **10 / 10** | 0 / 10 |
| **Total** | | **60** | **60 / 60** | **30 / 60** |

The baseline accepts all 30 altered or invented claims as verified: a keyword match finds the ship, and nothing tells it that the year, the port or the captain belong to another voyage. The verifier accepts none of them.

The benchmark measures the verifier, which is deterministic; it does not involve the language model.

---

## Project structure

```text
.
├── Makefile                   # demo, test, eval, desktop builds, store builders
├── data/
│   ├── slavery_archives_enriched.rl   # Relate store opened by the application
│   ├── slavery_archives.rl            # base Relate store
│   └── source_archive/slavevoyages/   # archived SlaveVoyages exports and their manifest
├── cmd/
│   ├── embedded/main.go       # C-ABI entry points called from Dart
│   └── eval/main.go           # benchmark runner
├── internal/
│   ├── store/                 # Relate Go client, Cypher 25 queries, full-text search
│   └── agents/                # ADK agent, question routing, claim verifier, LiteRT-LM bridge
├── eval/claims.jsonl          # 60 benchmark claims
├── scripts/
│   ├── demo.sh                        # CLI tour of the store (`make demo`)
│   ├── build_relate_store.py          # CSV → `relate import` (base graph)
│   ├── archive_slavevoyages_exports.py
│   ├── enrich_slavevoyages_store.py   # base graph + archived exports (application graph)
│   └── generate_eval.py
├── third_party/relate-go/     # unmodified copy of the official Relate Go client v1.5.0
└── desktop/                   # Flutter desktop application
    ├── lib/core/ffi/          # dart:ffi bindings to the Go engine
    ├── lib/core/ai/           # local model installation and answer flow
    └── lib/ui/features/       # Voyages, Sea routes, People, History assistant, Historical links
```

---

## Limitations, data licences and disclosures

- **Limits of the sources.** The database documents 36,108 voyages; voyages whose records were destroyed or never kept are absent. People are named, counted and classified by the institutions that traded or controlled them, and their own voices are rare. Eight curated narrative records (Equiano, the *Amistad*, the *Zong*, the *Brookes*, the *Clotilda* and Kossola, Mary Prince, Baquaqua) are tagged `isCurated = true` to keep them apart from database rows.
- **Limits of the application.** Questions are routed by rules, not by the model; a question outside the supported forms falls back to archive search. The small local model can word an answer awkwardly, which is why the facts, the path and the Cypher are shown with it.
- **Data attribution.** Voyages, people and estimates come from [SlaveVoyages](https://www.slavevoyages.org): *The Trans-Atlantic Slave Trade Database* (2020 release, and the table exported on 5 December 2026), the *Intra-American Slave Trade Database* (table exported on 5 December 2026) and the *African Names Database*. Under the [SlaveVoyages conditions of use](https://legacy.slavevoyages.org/blog/legal), data drawn from historical documents is in the public domain, and imputed data and estimates are under the Creative Commons Attribution-NonCommercial 3.0 United States licence. This project is non-commercial and educational. The source code is under Apache 2.0 ([`LICENSE`](./LICENSE)).
- **Relate and third-party tools.** Relate v1.5.0 (CLI, embedded Go client, `relate import`, MCP); Google ADK Go v2.9.0; Flutter with `flutter_map`, `flutter_edge_ai` and `flutter_edge_ai_litertlm`; Google Gemma 4 E2B through LiteRT-LM; OpenStreetMap tiles for the map background. `third_party/relate-go` is an unmodified copy of the official Relate Go client, under its own Apache 2.0 licence.
- **AI use.** AI coding agents wrote much of the code, the data pipeline and this documentation under the author's direction; their configuration is in the repository ([`AGENTS.md`](./AGENTS.md), `.codex/config.toml`, `.mcp.json`). No hosted model runs in the application: answers are worded by the local Gemma model from facts retrieved in the graph.
