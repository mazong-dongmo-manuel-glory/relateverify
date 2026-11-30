# 🏛️ RelateVerify
> **Moteur Souverain de Vérification Factuelle Historique sur l'Esclavage**  
> *Propulsé par RelateDB (`relatedb.ai`), Go, Google ADK et LM Studio (Local)*  
> **Hackathon Relate by Neo4j (`relate.devpost.com`)** • Topic GitHub : **`relate`**

[![RelateDB](https://img.shields.io/badge/Database-RelateDB%20(.rl)-06B6D4?style=for-the-badge)](https://relatedb.ai)
[![Neo4j Cypher 25](https://img.shields.io/badge/Query%20Language-Cypher%2025-3B82F6?style=for-the-badge)](https://neo4j.com)
[![Go 1.24+](https://img.shields.io/badge/Language-Go%201.24-00ADD8?style=for-the-badge)](https://golang.org)
[![Google ADK](https://img.shields.io/badge/Agentic%20Engine-Google%20ADK-F59E0B?style=for-the-badge)](https://google.golang.org)
[![LM Studio](https://img.shields.io/badge/Local%20Inference-LM%20Studio%20(Offline)-10B981?style=for-the-badge)](https://lmstudio.ai)
[![Figma Design](https://img.shields.io/badge/Figma-Design%20Mockup-F24E1E?style=for-the-badge&logo=figma)](https://www.figma.com/design/UzGwpYiaR3ENokgleh2BsE)

---

## 📖 Sommaire
1. [Aperçu & Problématique Historique](#-aperçu--problématique-historique)
2. [Pourquoi RelateDB en Mode Embarqué (.rl) ?](#-pourquoi-relatedb-en-mode-embarqué-rl-)
3. [Ontologie du Graphe Historique (Cypher 25)](#-ontologie-du-graphe-historique-cypher-25)
4. [Architecture Multi-Agents Déterministe](#-architecture-multi-agents-déterministe)
5. [Les 4 Outils Déterministes Go (Anti-Hallucination)](#-les-4-outils-déterministes-go-anti-hallucination)
6. [Démonstration en 4 Cas Clés](#-démonstration-en-4-cas-clés)
7. [Guide de Démarrage Rapide (1 Clic)](#-guide-de-démarrage-rapide-1-clic)
8. [Spécifications Techniques & API](#-spécifications-techniques--api)

---

## 🎯 Aperçu & Problématique Historique

Les archives sur la traite transatlantique et l'esclavage (*SlaveVoyages*, *Enslaved.org*, registres d'amirauté, récits autobiographiques) présentent des défis majeurs pour les modèles de langage :
1. **Hallucinations fréquentes :** Les LLMs confondent dates d'armement, ports de débarquement et volumes de captifs.
2. **Angles morts & Biais des sources :** Les registres coloniaux officiels sous-estiment délibérément les chiffres (fraude fiscale, traite clandestine illégale post-1815) comparés aux récits d'anciens esclaves (*Olaudah Equiano*, *Sengbe Pieh*) ou aux rapports abolitionnistes.
3. **Variantes orthographiques & Anachronismes :** Variations toponymiques (*Ouidah/Whydah/Juda*, *Cap-Français/Cap-Haïtien*) et correspondances géographiques avec les pays modernes.
4. **Souveraineté des archives :** Nécessité d'un traitement **100 % local et hors-ligne**, sans fuite de données vers des clouds tiers.

**RelateVerify** résout ce défi en combinant un **fichier de base de données persistant `.rl`**, une **chaîne d'agents déterministe Google ADK**, et un **serveur web embarqué Cytoscape.js** en un **binaire unique autonome**.

---

## ⚡ Pourquoi RelateDB en Mode Embarqué (`.rl`) ?

Conformément aux exigences du hackathon **Relate by Neo4j**, RelateVerify tire parti des atouts uniques de **RelateDB (`relatedb.ai`)** :

* **Single-File Zero-Config (`slavery_archives.rl`) :** Pas de serveur à installer, pas de conteneur Docker, pas d'authentification réseau. La base réside dans un fichier unique commité directement dans le dépôt GitHub (< 100 Mo).
* **Mode ReadOnly pour l'Évaluation :** Pendant la démo et l'évaluation jury, la base est ouverte avec `relate.OpenReadOnly("./data/slavery_archives.rl")`, garantissant l'immuabilité absolue des archives documentaires.
* **Moteur Tripartite Unifié (Cypher 25 + Vectoriel + BM25) :**
  * **Traversée de graphe Cypher 25** pour naviguer entre navires, expéditions, personnes et lieux.
  * **Index Vectoriel natif (`archive_vec`, 384 dimensions, similarité cosinus)** pour la recherche sémantique de récits d'époque.
  * **Index Plein Texte natif (`archive_fts`, BM25)** pour la résolution phonétique des alias et noms propres.

---

## 🕸️ Ontologie du Graphe Historique (Cypher 25)

```
(:Vessel)-[:OPERATED_VOYAGE]->(:Voyage)
(:Voyage)-[:EMBARKED_AT]->(:HistoricalPlace)
(:Voyage)-[:DISEMBARKED_AT]->(:HistoricalPlace)
(:HistoricalPlace)-[:CORRESPONDS_TO]->(:ModernCountry)
(:Person)-[:TRAVELED_ON]->(:Voyage)
(:Person|:Voyage|:Vessel)-[:DOCUMENTED_IN]->(:ArchiveRecord)
```

### Schéma Cypher 25 & Contraintes
```cypher
-- Contraintes d'unicité
CREATE CONSTRAINT archive_id IF NOT EXISTS FOR (a:ArchiveRecord) REQUIRE a.id IS UNIQUE;
CREATE CONSTRAINT person_id IF NOT EXISTS FOR (p:Person) REQUIRE p.id IS UNIQUE;
CREATE CONSTRAINT vessel_id IF NOT EXISTS FOR (v:Vessel) REQUIRE v.id IS UNIQUE;
CREATE CONSTRAINT voyage_id IF NOT EXISTS FOR (vy:Voyage) REQUIRE vy.id IS UNIQUE;
CREATE CONSTRAINT place_id IF NOT EXISTS FOR (pl:HistoricalPlace) REQUIRE pl.id IS UNIQUE;
CREATE CONSTRAINT modern_id IF NOT EXISTS FOR (mc:ModernCountry) REQUIRE mc.id IS UNIQUE;

-- Index Plein Texte (BM25)
CREATE FULLTEXT INDEX archive_fts IF NOT EXISTS 
FOR (a:ArchiveRecord) ON EACH [a.title, a.content, a.aliases_text];

CREATE FULLTEXT INDEX entity_fts IF NOT EXISTS 
FOR (p:Person) ON EACH [p.canonical_name, p.aliases_text];

-- Index Vectoriel (384D Cosine)
CREATE VECTOR INDEX archive_vec IF NOT EXISTS 
FOR (a:ArchiveRecord) ON (a.embedding) 
OPTIONS {indexConfig: {`vector.dimensions`: 384, `vector.similarity_function`: 'cosine'}};
```

### Perspectives Historiographiques
Chaque `ArchiveRecord` porte un attribut `perspective` :
* `colonial_admin` : Registres officiels d'amirauté (sujets aux fraudes et sous-déclarations).
* `first_person_narrative` : Récits vécus et autobiographies de captifs affranchis.
* `abolitionist_record` : Enquêtes et diagrammes de sociétés abolitionnistes (ex: *Thomas Clarkson*).

---

## 🤖 Architecture Multi-Agents Déterministe

```
┌──────────────────────────────────────────────────────────────────────────┐
│                     BINAIRE UNIQUE GO (Port :8080)                       │
│                                                                          │
│  ┌───────────────────────┐        ┌───────────────────────────────────┐  │
│  │  Frontend Web         │◄─SSE──►│  Orchestrateur Google ADK (Go)    │  │
│  │  (//go:embed)         │        │                                   │  │
│  │  • Barre d'assertion  │        │  [1. ClaimExtractorAgent]         │  │
│  │  • Diff Assertion/Arch│        │               │                   │  │
│  │  • Graphe Cytoscape.js│        │  [2. 4 Outils Go Déterministes]   │  │
│  │  • Expand Node API    │        │               │                   │  │
│  │  └───────────────────────┘        │  [3. StrictArchivalVerifier]      │  │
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

1. **Agent 1 : `ClaimExtractorAgent`** : Analyse l'affirmation et extrait en JSON strict le type (`QUANTITATIVE`, `BIOGRAPHICAL`, `NARRATIVE`), les entités et la période.
2. **Agent 2 : `DeterministicArchiveRetriever`** : Exécute l'un des 4 outils Cypher 25 pré-compilés sur RelateDB (évitant les hallucinations de génération Cypher par un Tiny LLM).
3. **Agent 3 : `StrictArchivalVerifier` (Température = 0.0)** : Confronte l'assertion uniquement aux faits prouvés par `[PREUVES_RELATEDB]` et produit la table Diff comparative.

---

## 🛠️ Les 4 Outils Déterministes Go (Anti-Hallucination)

* **Outil 1 : `VerifyVoyageStatistics`** : Agrégation statistique Cypher (`COUNT`, `SUM`, `AVG(mortality_rate)`) pour valider les nombres de captifs, ports et dates.
* **Outil 2 : `VerifyIndividualTrajectory`** : Traversée biographique et généalogique à 2 sauts identifiant affranchissements, rôles et récits.
* **Outil 3 : `HybridNarrativeSearch`** : Recherche combinée sémantique (`VECTOR INDEX` 384D) et lexicale (`FULLTEXT INDEX` BM25).
* **Outil 4 : `GetGraphNeighborhood`** : Endpoint dynamique `/api/graph/expand/{id}` alimentant les doubles-clics sur Cytoscape.js.

---

## 🔬 Démonstration en 4 Cas Clés

| Cas | Affirmation Testée | Verdict | Preuve & Diff |
| :--- | :--- | :---: | :--- |
| **1. Vérifié (SlaveVoyages)** | *"En 1784, le navire négrier L'Aurore a débarqué 308 captifs à Cap-Français après être parti de Ouidah"* | <span style="color:#10B981">**VERIFIED**</span> | 308 captifs, mortalité 12 %, concordance exacte `[RelateDB: arc_sv_aurore_1784]`. |
| **2. Contredit (Preuve Négative)** | *"En 1792, le navire La Concorde a débarqué 450 captifs à la Barbade"* | <span style="color:#F43F5E">**CONTRADICTED**</span> | La Concorde a débarqué en 1717 à Cap-Français/Martinique et non à la Barbade en 1792. |
| **3. Nuancé (Biais Archivistique)** | *"Entre 1820 et 1830, les registres coloniaux sous-estiment les débarquements illégaux de captifs à Cuba et au Brésil"* | <span style="color:#F59E0B">**VERIFIED**</span> | Traite clandestine post-1815 : note historiographique explicite sur la sous-évaluation des douanes. |
| **4. Non Documenté (Anti-Hallucination)** | *"Le navire L'Atlantide a débarqué 1200 personnes à Port-Royal en 1650"* | <span style="color:#94A3B8">**UNVERIFIED**</span> | Refus strict d'inventer des faits : aucune trace dans le corpus RelateDB. |

---

## 🎨 Maquette Professionnelle Figma

La maquette d'interface complète, interactive et pixel-perfect est consultable directement sur Figma :
* 🔗 **Lien de la Maquette Figma :** [https://www.figma.com/design/UzGwpYiaR3ENokgleh2BsE](https://www.figma.com/design/UzGwpYiaR3ENokgleh2BsE)
* **Éléments représentés sur le canvas Figma :**
  * **Bandeau supérieur de souveraineté :** Statuts `OFFLINE SOVEREIGN MODE`, fichier `slavery_archives.rl` en `ReadOnly`, compteur de nœuds (7 568), relations (10 056) et latence (42 ms).
  * **Barre d'investigation & 4 Présélections :** Saisie des assertions historiques et 4 boutons de démonstration en 1 clic.
  * **Pipeline Multi-Agents Google ADK :** Cartes dynamiques des 3 étapes (Extraction sémantique, Traversée RelateDB, Audit strict LLM).
  * **Carte de Verdict Archivistique :** Badge `VERIFIED`, synthèse factuelle et note historiographique sur le biais des sources coloniales.
  * **Tableau Comparatif Diff :** Recoupement un-à-un (Navire, Départ, Débarquement, Volume, Année) avec statut `CONFORME` et citations `[RelateDB: ID]`.
  * **Canvas Graphe Cypher 25 :** Visualisation connectée avec nœuds colorés (`Vessel`, `Voyage`, `HistoricalPlace`, `ModernCountry`, `ArchiveRecord`).

---

## 🚀 Guide de Démarrage Rapide (1 Clic)

### Prérequis
* **Go 1.22+**
* *(Optionnel pour inférence LLM locale)* : **LM Studio** lancé sur `http://localhost:1234` avec `gemma-4-e4b` ou `qwen3.5-4b`. *(Si LM Studio n'est pas lancé, RelateVerify active automatiquement son moteur d'audit déterministe hors-ligne sans planter).*

### 1. Cloner le Dépôt
```bash
git clone https://github.com/mazong-dongmo-manuel-glory/relateverify.git
cd relateverify
```

### 2. Compiler & Lancer le Serveur (Mode ReadOnly Démo)
```bash
make serve
```
Le serveur démarre immédiatement :
```text
🏛️  RelateVerify Server démarré avec succès sur http://localhost:8080
   • Stockage : RelateDB (.rl) en mode ReadOnly (Sécurisé Démo)
   • LM Studio: http://localhost:1234/v1
   • Interface: http://localhost:8080 (Visualisation Cytoscape.js & SSE)
```

### 3. Ouvrir l'Interface Web
Rendez-vous sur **`http://localhost:8080`** dans votre navigateur.  
Cliquez sur l'un des **4 boutons de présélection** pour tester immédiatement les cas de démonstration !

---

## 📊 Statistiques de la Base RelateDB Persistante

```bash
make stats
```
```text
📊 Métriques de la base RelateDB (./data/slavery_archives.rl) :
   • Taille sur disque : 0.94 Mo
   • Mode d'accès     : ReadOnly (Evaluation)
   • Total Nœuds      : 7 568
     - Voyages        : 2 512
     - Navires        : 2 512
     - Personnes      : 7
     - Archives       : 2 512
     - Lieux Hist.    : 13
     - Pays Modernes  : 12
   • Total Relations  : 10 056
   • Index Plein Texte: archive_fts, entity_fts (BM25)
   • Index Vectoriel  : archive_vec (384D, Cosine)
```

---

## 🌐 Endpoints HTTP de l'API

* `GET /` : Interface web complète embarquée (`//go:embed`).
* `GET /api/health` : Métriques du graphe, taille `.rl`, statut LM Studio et latence.
* `GET /api/verify/stream?q={assertion}` : Flux temps réel **Server-Sent Events (SSE)** émettant les événements `step`, `graph` (Cytoscape.js) et `verdict`.
* `GET /api/graph/expand/{id}` : Expansion dynamique des relations d'un nœud cliqué dans Cytoscape.js.
* `POST /api/verify` : Vérification synchrone retournant le payload `VerdictResponse` JSON.

---

## ⚖️ Licence & Éthique de la Recherche
Ce projet est soumis sous licence **Apache 2.0**. Les données utilisées proviennent de programmes de recherche ouverts (*Trans-Atlantic Slave Trade Database - SlaveVoyages*, *Enslaved: Peoples of the Historical Slave Trade*, *The Interesting Narrative of the Life of Olaudah Equiano*). Ce projet vise à lutter contre l'effacement mémoriel et les hallucinations génératives grâce à la rigueur des bases de données orientées graphes.
