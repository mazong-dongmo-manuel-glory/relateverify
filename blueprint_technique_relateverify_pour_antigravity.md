# RelateVerify — Blueprint Technique & Spécifications Complètes
**Moteur local de vérification factuelle historique sur l'esclavage propulsé par RelateDB (`relatedb.ai`), Go, Google ADK et LM Studio**

> **Note d'usage pour Antigravity :** Ce document sert de contexte architectural et de spécification directe pour générer, structurer et implémenter le projet en Go. Toutes les décisions techniques tiennent compte des API exactes de `github.com/relatedb/relate/clients/go`, de l'API locale d'**LM Studio** (`http://localhost:1234/v1`), des limites des Tiny LLMs (3B–4B) et des règles du hackathon **Relate by Neo4j** (`relate.devpost.com`).

---

## Table des matières
1. [Objectif & Exigences du Hackathon Relate](#1-objectif--exigences-du-hackathon-relate)
2. [Architecture Globale (100 % Locale & Single-Binary)](#2-architecture-globale-100--locale--single-binary)
3. [Modèle de Données RelateDB (`.rl`) & Résolution des Angles Morts Historiques](#3-modèle-de-données-relatedb-rl--résolution-des-angles-morts-historiques)
4. [Pipeline Multi-Agents Google ADK (Go) + LM Studio](#4-pipeline-multi-agents-google-adk-go--lm-studio)
5. [Les 4 Outils Déterministes Go (Anti-Hallucination Cypher)](#5-les-4-outils-déterministes-go-anti-hallucination-cypher)
6. [Prompts Système & Schémas JSON Stricts pour Tiny LLM](#6-prompts-système--schémas-json-stricts-pour-tiny-llm)
7. [Interface Visuelle Embarquée & API Temps Réel (SSE)](#7-interface-visuelle-embarquée--api-temps-réel-sse)
8. [Arborescence du Projet, `go.mod` & Commandes Antigravity](#8-arborescence-du-projet-gomod--commandes-antigravity)

---

## 1. Objectif & Exigences du Hackathon Relate

### 1.1 Le Problème
Les archives sur l'esclavage (registres négriers, recensements coloniaux, actes d'affranchissement, récits autobiographiques) sont fragmentées, sujettes aux biais des administrateurs coloniaux et remplies de variantes orthographiques. Les LLMs classiques hallucinent sur ces faits ou nécessitent une connexion cloud incompatible avec la préservation souveraine des archives.

### 1.2 La Solution : **RelateVerify**
Un binaire unique en **Go** intégrant :
* **Relate (`relatedb.ai`)** en mode embarqué (`Single File .rl`) combinant graphe Cypher 25, index vectoriel natif (`VECTOR INDEX`) et index plein texte (`FULLTEXT INDEX` BM25).
* **LM Studio** en serveur d'inférence local (`http://localhost:1234/v1`) hébergeant un Tiny LLM (`Gemma 4 E4B` ou `Qwen 3.5 4B`) et un modèle d'embedding compact (`bge-small-en-v1.5`, 384 dimensions).
* **Google ADK Go** (`google.golang.org/adk`) pour orchestrer le routage entre requêtes quantitatives, traversées de graphe et vérification documentaire.
* **Une interface web d'investigation** embarquée via `//go:embed` avec graphe interactif **Cytoscape.js**, comparaison **Assertion vs Archive** et suivi temps réel via **SSE**.

### 1.3 Checklist Obligatoire Devpost (`relate.devpost.com`)
* [ ] Dépôt GitHub public avec le topic **`relate`** ajouté.
* [ ] Fichier de base de données persistant **`.rl`** (ex. `data/slavery_archives.rl`) commité dans le dépôt (calibré entre **15 Mo et 40 Mo** pour rester sous la limite GitHub de 100 Mo sans Git LFS).
* [ ] Ouverture en lecture seule lors de la démo/évaluation (`relate.OpenReadOnly("./data/slavery_archives.rl")`).
* [ ] Section dans le `README.md` justifiant l'usage du mode embarqué `.rl` et détaillant l'ontologie du graphe.

---

## 2. Architecture Globale (100 % Locale & Single-Binary)

```
┌──────────────────────────────────────────────────────────────────────────┐
│                     BINAIRE UNIQUE GO (Port :8080)                       │
│                                                                          │
│  ┌───────────────────────┐        ┌───────────────────────────────────┐  │
│  │  Frontend Web         │◄─SSE──►│  Orchestrateur Google ADK (Go)    │  │
│  │  (//go:embed)         │        │                                   │  │
│  │  • Barre d'assertion  │        │  [1. ClaimRouter & Extractor]     │  │
│  │  • Diff Assertion/Arch│        │               │                   │  │
│  │  • Graphe Cytoscape.js│        │  [2. 4 Outils Go Déterministes]   │  │
│  │  • Expand Node API    │        │               │                   │  │
│  └───────────────────────┘        │  [3. StrictArchivalVerifier]      │  │
│                                   └───────────┬───────────────┬───────┘  │
└───────────────────────────────────────────────┼───────────────┼──────────┘
                                                │               │
                 ┌──────────────────────────────▼─┐           ┌─▼──────────────────────────┐
                 │  Relate Embedded (.rl)         │           │  LM Studio (Port :1234)    │
                 │  github.com/relatedb/relate    │           │  API OpenAI-Compatible     │
                 │                                │           │                            │
                 │  • Cypher 25 Engine            │           │  • Tiny LLM (4B Q4_K_M)    │
                 │  • VECTOR INDEX (384D Cosine)  │           │    (Température = 0.0)     │
                 │  • FULLTEXT INDEX (BM25)       │           │  • bge-small-en-v1.5 (384D) │
                 └────────────────────────────────┘           └────────────────────────────┘
```

---

## 3. Modèle de Données RelateDB (`.rl`) & Résolution des Angles Morts Historiques

Pour éviter les faux négatifs et les biais historiques, l'ontologie Cypher 25 intègre **trois mécanismes de sécurité archivistique** :
1. **Perspectives des sources (`perspective`) :** Distingue les registres coloniaux/négriers (`"colonial_admin"`, sujets aux sous-déclarations) des témoignages directs (`"first_person_narrative"`) et archives abolitionnistes (`"abolitionist_record"`).
2. **Résolution d'alias (`aliases`) :** Chaque entité stocke ses variantes orthographiques historiques (ex. `["Ouidah", "Whydah", "Juda"]`, `["Saint-Domingue", "St. Domingo"]`).
3. **Ontologie spatio-temporelle (`:CORRESPONDS_TO`) :** Relie les toponymes coloniaux aux pays modernes pour éviter les anachronismes lors des recherches.

### 3.1 Schéma & Index Natifs Relate (Cypher 25)
> **Important :** RelateDB utilise la syntaxe `SEARCH n IN (VECTOR INDEX ...)` et `vector(val, dim, FLOAT32)`. Ne pas utiliser les procédures Neo4j `db.index.vector.queryNodes` ni `apoc.*`.

```cypher
-- Contraintes d'unicité
CREATE CONSTRAINT archive_id IF NOT EXISTS FOR (a:ArchiveRecord) REQUIRE a.id IS UNIQUE;
CREATE CONSTRAINT person_id IF NOT EXISTS FOR (p:Person) REQUIRE p.id IS UNIQUE;
CREATE CONSTRAINT vessel_id IF NOT EXISTS FOR (v:Vessel) REQUIRE v.id IS UNIQUE;
CREATE CONSTRAINT voyage_id IF NOT EXISTS FOR (vy:Voyage) REQUIRE vy.id IS UNIQUE;
CREATE CONSTRAINT place_id IF NOT EXISTS FOR (pl:HistoricalPlace) REQUIRE pl.id IS UNIQUE;
CREATE CONSTRAINT modern_id IF NOT EXISTS FOR (mc:ModernCountry) REQUIRE mc.id IS UNIQUE;

-- Index Plein Texte natif (BM25) pour noms propres, navires et toponymes
CREATE FULLTEXT INDEX archive_fts IF NOT EXISTS 
FOR (a:ArchiveRecord) ON EACH [a.title, a.content, a.aliases_text];

CREATE FULLTEXT INDEX entity_fts IF NOT EXISTS 
FOR (p:Person) ON EACH [p.canonical_name, p.aliases_text];

-- Index Vectoriel natif (384 dimensions pour bge-small-en-v1.5 dans LM Studio)
CREATE VECTOR INDEX archive_vec IF NOT EXISTS 
FOR (a:ArchiveRecord) ON (a.embedding) 
OPTIONS {indexConfig: {`vector.dimensions`: 384, `vector.similarity_function`: 'cosine'}};
```

### 3.2 Nœuds et Relations du Graphe
* **Nœuds :**
  * `(:Person {id, canonical_name, aliases, role, origin_ethnonym, birth_year_est})`
  * `(:Vessel {id, name, aliases, rig_type, tonnage, flag})`
  * `(:Voyage {id, year_start, year_end, embarked_count, disembarked_count, mortality_rate})`
  * `(:HistoricalPlace {id, name, aliases, region_type})`
  * `(:ModernCountry {id, name, iso_code})`
  * `(:ArchiveRecord {id, source_db, call_number, date, year, perspective, title, content, aliases_text, embedding})`
* **Relations :**
  * `(:Vessel)-[:OPERATED_VOYAGE]->(:Voyage)`
  * `(:Voyage)-[:EMBARKED_AT {date, count}]->(:HistoricalPlace)`
  * `(:Voyage)-[:DISEMBARKED_AT {date, count}]->(:HistoricalPlace)`
  * `(:Person)-[:TRAVELED_ON {status}]->(:Voyage)`
  * `(:Person)-[:ENSLAVED_BY {year, location}]->(:Person)`
  * `(:Person)-[:FREED_BY {year, legal_act}]->(:Person)`
  * `(:HistoricalPlace)-[:CORRESPONDS_TO {period_start, period_end}]->(:ModernCountry)`
  * `(:Voyage|Person|Vessel)-[:DOCUMENTED_IN]->(:ArchiveRecord)`

---

## 4. Pipeline Multi-Agents Google ADK (Go) + LM Studio

### 4.1 Configuration LM Studio
* **Serveur local :** `http://localhost:1234/v1`
* **Modèle de génération :** `google/gemma-4-e4b` ou `qwen/qwen3.5-4b` (Quantification `Q4_K_M`, Contexte `4096` tokens, Température `0.0`).
* **Modèle d'embedding :** `BAAI/bge-small-en-v1.5` (384 dimensions, chargé en parallèle dans LM Studio).

### 4.2 Flux d'exécution ADK
Un Tiny LLM échoue s'il doit écrire du Cypher ou gérer des prompts complexes. L'orchestrateur ADK sépare strictement le travail en **3 étapes** :

1. **Étape 1 : `ClaimExtractorAgent` (LLM via LM Studio)**
   * Extrait de l'assertion utilisateur : le type d'assertion (`QUANTITATIVE`, `BIOGRAPHICAL`, `EVENT_VOYAGE`, `GENERAL_CONTEXT`), les entités normalisées, les dates (`year_min`, `year_max`) et les mots-clés.
   * Produit uniquement un JSON valide selon un schéma strict.
2. **Étape 2 : `DeterministicArchiveRetriever` (Code Go + RelateDB `.rl`)**
   * Exécute l'un des **4 outils Go pré-compilés** (sans génération Cypher par le LLM) :
     * Agrégation statistique Cypher (`COUNT`, `SUM`, `AVG`) si l'assertion est quantitative.
     * Recherche hybride (`FULLTEXT INDEX` BM25 + `VECTOR INDEX` 384D + traversée de graphe à 2 sauts) sinon.
   * Tronque et formate les preuves en un paquet compact de **< 1 500 tokens** avec identifiants explicites `[RelateDB: ID]`.
3. **Étape 3 : `StrictVerifierAgent` (LLM via LM Studio, Température `0.0`)**
   * Compare chaque sous-affirmation aux faits extraits de RelateDB.
   * Génère un verdict structuré, un tableau **Diff (Assertion vs Archive)** et une synthèse où chaque phrase cite son `[RelateDB: ID]` et mentionne la perspective de la source.

---

## 5. Les 4 Outils Déterministes Go (Anti-Hallucination Cypher)

Ces 4 fonctions Go sont enregistrées comme `FunctionTools` dans Google ADK Go et exécutent des requêtes Cypher 25 paramétrées et testées :

### Outil 1 : `VerifyVoyageStatistics` (Voie Quantitative)
* **Usage :** Vérifier les chiffres, volumes, ports d'embarquement/débarquement et taux de mortalité.
* **Requête Cypher 25 exécutée en Go :**
  ```cypher
  MATCH (v:Vessel)-[:OPERATED_VOYAGE]->(vy:Voyage)-[:DISEMBARKED_AT]->(pl:HistoricalPlace)
  OPTIONAL MATCH (pl)-[:CORRESPONDS_TO]->(mc:ModernCountry)
  WHERE (toLower(v.name) CONTAINS toLower($vessel) OR $vessel = '')
    AND (toLower(pl.name) CONTAINS toLower($place) OR toLower(mc.name) CONTAINS toLower($place) OR $place = '')
    AND (vy.year_start >= $yearMin AND vy.year_start <= $yearMax)
  OPTIONAL MATCH (vy)-[:DOCUMENTED_IN]->(ar:ArchiveRecord)
  RETURN count(vy) AS totalVoyages,
         sum(vy.embarked_count) AS totalEmbarked,
         sum(vy.disembarked_count) AS totalDisembarked,
         avg(vy.mortality_rate) AS avgMortality,
         collect(DISTINCT ar.id)[0..5] AS sampleRecordIds,
         collect(DISTINCT {vessel: v.name, year: vy.year_start, place: pl.name, disembarked: vy.disembarked_count, record: ar.id})[0..5] AS examples
  ```

### Outil 2 : `VerifyIndividualTrajectory` (Voie Biographique & Généalogique)
* **Usage :** Vérifier l'existence, le statut, les déplacements ou l'affranchissement d'une personne.
* **Requête Cypher 25 exécutée en Go :**
  ```cypher
  MATCH (p:Person)
  SEARCH p IN (FULLTEXT INDEX entity_fts FOR $personName LIMIT 5) SCORE AS score
  OPTIONAL MATCH (p)-[r]-(related)
  OPTIONAL MATCH (p)-[:DOCUMENTED_IN]->(ar:ArchiveRecord)
  RETURN p.id AS personId,
         p.canonical_name AS name,
         p.aliases AS aliases,
         p.role AS role,
         collect(DISTINCT {rel: type(r), props: properties(r), target: properties(related)}) AS connections,
         collect(DISTINCT {id: ar.id, source: ar.source_db, date: ar.date, perspective: ar.perspective, content: ar.content}) AS archives
  ```

### Outil 3 : `HybridNarrativeSearch` (Voie Sémantique + Lexicale)
* **Usage :** Vérifier un fait historique général, une condition de vie, une révolte ou un acte juridique.
* **Requête Cypher 25 exécutée en Go :**
  ```cypher
  MATCH (a:ArchiveRecord)
  SEARCH a IN (VECTOR INDEX archive_vec FOR vector($embedding, 384, FLOAT32) LIMIT 5) SCORE AS vecScore
  OPTIONAL MATCH (entity)-[:DOCUMENTED_IN]->(a)
  RETURN a.id AS id,
         a.source_db AS source,
         a.date AS date,
         a.perspective AS perspective,
         a.title AS title,
         a.content AS excerpt,
         vecScore AS similarity,
         collect(DISTINCT {labels: labels(entity), props: properties(entity)}) AS linkedEntities
  ORDER BY vecScore DESC
  ```

### Outil 4 : `GetGraphNeighborhood` (Expansion Visuelle Interactive)
* **Usage :** Appelé par l'API `/api/graph/expand/{id}` lorsque l'utilisateur clique sur un nœud dans Cytoscape.js pour explorer le graphe RelateDB en direct.
* **Requête Cypher 25 exécutée en Go :**
  ```cypher
  MATCH (n {id: $nodeId})-[r]-(m)
  RETURN n, r, m LIMIT 25
  ```

---

## 6. Prompts Système & Schémas JSON Stricts pour Tiny LLM

### 6.1 Prompt Système — `ClaimExtractorAgent`
```text
Tu es un analyseur d'assertions historiques. Extrais les paramètres de recherche de l'affirmation utilisateur au format JSON strict.
Règles :
- Détermine "query_type" : "QUANTITATIVE" (si chiffres, volumes, comparaisons), "BIOGRAPHICAL" (si nom d'individu), ou "NARRATIVE" (événement ou contexte).
- Extrais les noms de navires, lieux (historiques ou modernes), noms de personnes et plage d'années (défaut : 1500 à 1900).
- N'invente aucune donnée absente de la phrase.
```

### 6.2 Prompt Système — `StrictVerifierAgent`
```text
Tu es un auditeur archivistique rigoureux spécialisé dans l'histoire de l'esclavage.
Vérifie l'assertion utilisateur UNIQUEMENT à partir du bloc [PREUVES_RELATEDB] fourni.

RÈGLES IMPÉRATIVES :
1. Interdiction absolue d'utiliser tes connaissances générales. Si une information n'est pas dans [PREUVES_RELATEDB], indique "NON DOCUMENTÉ".
2. Cite l'identifiant exact à chaque affirmation sous la forme [RelateDB: ID].
3. Mentionne la nature de la source (ex: registre colonial vs récit personnel) si un biais ou une sous-estimation est possible.
4. Remplis le tableau "diff_table" en comparant chaque élément affirmé par l'utilisateur face à la valeur trouvée dans RelateDB.
5. Réponds UNIQUEMENT avec le JSON valide demandé.
```

### 6.3 Schéma JSON de Sortie (`VerdictResponse`)
```json
{
  "type": "object",
  "properties": {
    "verdict": {
      "type": "string",
      "enum": ["VERIFIED", "PARTIALLY_VERIFIED", "CONTRADICTED", "UNVERIFIED"]
    },
    "archival_caveat": {
      "type": "string",
      "description": "Note méthodologique sur la perspective de la source (ex: registre colonial)."
    },
    "summary": {
      "type": "string",
      "description": "Synthèse factuelle de 2 à 3 phrases maximum avec citations [RelateDB: ID]."
    },
    "diff_table": {
      "type": "array",
      "items": {
        "type": "object",
        "properties": {
          "dimension": { "type": "string", "description": "Ex: Date, Port de débarquement, Nombre de captifs" },
          "claimed_value": { "type": "string" },
          "archival_value": { "type": "string" },
          "status": { "type": "string", "enum": ["MATCH", "MISMATCH", "MISSING"] },
          "citation_id": { "type": "string" }
        },
        "required": ["dimension", "claimed_value", "archival_value", "status", "citation_id"]
      }
    }
  },
  "required": ["verdict", "archival_caveat", "summary", "diff_table"]
}
```

---

## 7. Interface Visuelle Embarquée & API Temps Réel (SSE)

### 7.1 Endpoints HTTP du Serveur Go
* `GET /` : Sert l'application web statique embarquée (`//go:embed web/dist/*`).
* `GET /api/health` : Retourne l'état hors-ligne, la taille du fichier `.rl`, le nombre de nœuds et le modèle actif sur LM Studio.
* `GET /api/verify/stream?q={assertion}` : Flux **Server-Sent Events (SSE)** émettant :
  * `event: step` (`{"stage": "extract"|"retrieve"|"verify", "status": "running"|"done", "ms": 120}`)
  * `event: graph` (`{"nodes": [...], "edges": [...]}` pour rendu immédiat dans **Cytoscape.js**)
  * `event: verdict` (`{VerdictResponse JSON}`)
* `GET /api/graph/expand/{id}` : Étend dynamiquement un nœud du graphe Cytoscape.js en interrogeant RelateDB.

### 7.2 Fonctionnalités Visuelles Clés
1. **Bandeau de Souveraineté Hors-Ligne :** Badge temps réel `OFFLINE SOVEREIGN MODE • RelateDB (.rl ReadOnly) • LM Studio (localhost:1234)` + chronomètre de latence.
2. **Presets de Démonstration (4 boutons en 1 clic) :**
   * *Cas 1 (Vérifié) :* Assertion exacte issue de *SlaveVoyages*.
   * *Cas 2 (Contredit — Preuve Négative) :* Assertion avec date ou port erroné mettant en évidence le tableau **Diff (Assertion vs Archive)** en rouge.
   * *Cas 3 (Nuancé — Biais Archivistique) :* Assertion sur un volume de traite illégale où la note historiographique explique la sous-estimation des registres officiels.
   * *Cas 4 (Non Documenté) :* Assertion inventée montrant le refus d'halluciner du Tiny LLM.
3. **Explorateur de Graphe Cytoscape.js :**
   * Nœuds colorés : `Person` (Ambre `#F59E0B`), `Vessel` (Cyan `#06B6D4`), `HistoricalPlace` (Indigo `#6366F1`), `ModernCountry` (Violet `#8B5CF6`), `ArchiveRecord` (Émeraude `#10B981`).
   * Double-clic sur un nœud -> appel à `/api/graph/expand/{id}` pour explorer ses voisins dans RelateDB.

---

## 8. Arborescence du Projet, `go.mod` & Commandes Antigravity

### 8.1 Structure des Fichiers à Générer
```text
relateverify/
├── cmd/
│   └── relateverify/
│       └── main.go                   # CLI : serve, ingest, stats
├── internal/
│   ├── store/
│   │   ├── relate.go                 # Wrapper RelateDB (.rl), schéma Cypher 25 & index
│   │   ├── queries.go                # Les 4 requêtes Cypher déterministes
│   │   └── models.go                 # Structs Go (Node, Edge, ArchiveRecord, Verdict)
│   ├── lmstudio/
│   │   └── embeddings.go             # Client HTTP /v1/embeddings vers LM Studio (384D)
│   ├── agents/
│   │   ├── pipeline.go               # Orchestrateur Google ADK Go + émission SSE
│   │   ├── extractor.go              # Agent 1 : Extraction JSON
│   │   └── verifier.go               # Agent 3 : Audit strict (Temp 0.0)
│   ├── ingest/
│   │   ├── csv_importer.go           # Ingestion SlaveVoyages / Enslaved.org / Narratives
│   │   └── seed_curated.go           # Générateur du dataset curaté (15-40 Mo .rl)
│   └── server/
│       └── http.go                   # Serveur HTTP, SSE & //go:embed frontend
├── web/
│   └── dist/
│       └── index.html                # Interface complète (Tailwind + Cytoscape.js + SSE)
├── data/
│   └── slavery_archives.rl           # Fichier RelateDB persistant commité sur GitHub
├── go.mod
├── Makefile
└── README.md
```

### 8.2 Fichier `go.mod` de Référence
```go
module github.com/votre-user/relateverify

go 1.24.0

require (
	github.com/relatedb/relate/clients/go v0.1.0
	google.golang.org/adk/v2 v2.0.0
)
```

### 8.3 `Makefile` pour Antigravity & Démo
```makefile
# Variables d'environnement CGO pour RelateDB (adapter le chemin selon l'OS)
export CGO_ENABLED=1
export LD_LIBRARY_PATH=/usr/local/lib:./lib
export DYLD_LIBRARY_PATH=/usr/local/lib:./lib

# 1. Génère le fichier persistant .rl depuis les archives CSV/JSON + embeddings LM Studio
ingest:
	go run ./cmd/relateverify ingest \
		--input ./raw_archives \
		--output ./data/slavery_archives.rl \
		--lmstudio http://localhost:1234/v1

# 2. Compile le binaire autonome avec l'interface web embarquée
build:
	go build -o bin/relateverify ./cmd/relateverify

# 3. Lance le serveur en mode ReadOnly (protection du graphe pour la démo jury)
serve: build
	./bin/relateverify serve \
		--db ./data/slavery_archives.rl \
		--readonly \
		--port 8080 \
		--lmstudio http://localhost:1234/v1 \
		--model gemma-4-e4b
```

### 8.4 Séquence de génération recommandée dans Antigravity
1. **Étape 1 :** Créer `internal/store/models.go` et `internal/store/relate.go` (initialisation de `relate.Open` / `relate.OpenReadOnly` et création des index `FULLTEXT` et `VECTOR` 384D).
2. **Étape 2 :** Créer `internal/lmstudio/embeddings.go` et `internal/ingest/csv_importer.go` pour peupler `data/slavery_archives.rl` avec un jeu de données riche et curaté (navires, individus, récits, correspondances géographiques historiques/modernes).
3. **Étape 3 :** Implémenter `internal/store/queries.go` (les 4 requêtes Cypher 25 déterministes) et `internal/agents/pipeline.go` (Google ADK Go connecté à LM Studio).
4. **Étape 4 :** Créer `web/dist/index.html` (interface sombre archivistique avec Cytoscape.js, tableau Diff et flux SSE) et `internal/server/http.go`.
5. **Étape 5 :** Tester en mode avion, vérifier que `data/slavery_archives.rl` pèse moins de 45 Mo, et rédiger le `README.md` avec le tag GitHub `relate`.