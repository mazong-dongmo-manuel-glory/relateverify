# 🏛️ RelateVerify
> **Portail Historique Souverain SlaveVoyages & Moteur GraphRAG avec Go Embarqué FFI sur Mobile Flutter**  
> *Propulsé par RelateDB (`relatedb.ai`), Go 1.24, Flutter 3.47, Cypher 25 & Inférence Locale*  
> **Hackathon Relate by Neo4j (`relate.devpost.com`)** • Topic GitHub obligatoire : **`relate`**

[![RelateDB](https://img.shields.io/badge/Base%20de%20Donn%C3%A9es-RelateDB%20(.rl)%200.98%20Mo-06B6D4?style=for-the-badge&logo=databricks)](https://relatedb.ai)
[![Neo4j Cypher 25](https://img.shields.io/badge/Langage-Neo4j%20Cypher%2025-3B82F6?style=for-the-badge&logo=neo4j)](https://neo4j.com)
[![Go 1.24](https://img.shields.io/badge/Backend-Go%201.24%20C--Shared%20FFI-00ADD8?style=for-the-badge&logo=go)](https://golang.org)
[![Flutter 3.47](https://img.shields.io/badge/Mobile-Flutter%20Native%20(Android%20%2B%20iOS)-02569B?style=for-the-badge&logo=flutter)](https://flutter.dev)
[![Figma Design](https://img.shields.io/badge/Maquette-Figma%20Interactive-F24E1E?style=for-the-badge&logo=figma)](https://www.figma.com/design/UzGwpYiaR3ENokgleh2BsE)
[![Souverainet%C3%A9](https://img.shields.io/badge/Mode-100%25%20Hors--Ligne%20%2F%20Zero%20Cloud-10B981?style=for-the-badge)](#-architecture-technique-du-go-embarqu%C3%A9-ffi)

---

## 📸 Aperçu en Direct sur Smartphone Android (Pixel 11)

L'application tourne nativement en production sur Android (`com.relateverify.mobile`), propulsée par le moteur binaire Go embarqué via `dart:ffi` et la base locale `slavery_archives.rl` :

| 🗺️ Timelapse SlaveVoyages (1514–1866) | 🔎 Fiche d'un Navire en Mer | 🏛️ Explorateur Transatlantique | 🤖 GraphRAG & Audit d'Assertions |
| :---: | :---: | :---: | :---: |
| ![Timelapse Live](assets/android_slavevoyages_timelapse.png) | ![Ship Inspector](assets/android_ship_inspected.png) | ![Voyages Explorer](assets/android_voyages_screenshot.png) | ![GraphRAG AI](assets/android_graphrag_screenshot.png) |

---

## 📖 Sommaire
1. [Problématique Historique & Raison d'Être](#-problématique-historique--raison-dêtre)
2. [Pourquoi RelateDB (`relatedb.ai`) en Mode Embarqué (.rl) ?](#-pourquoi-relatedb-en-mode-embarqué-rl)
3. [Architecture Technique du Go Embarqué FFI & Flutter](#-architecture-technique-du-go-embarqué-ffi--flutter)
4. [Les 5 Piliers Inspirés de SlaveVoyages.org](#-les-5-piliers-inspirés-de-slavevoyagesorg)
5. [Moteur GraphRAG & Confrontation Multilatérale des Biais](#-moteur-graphrag--confrontation-multilatérale-des-biais)
6. [Ontologie du Graphe Historique (Cypher 25)](#-ontologie-du-graphe-historique-cypher-25)
7. [Démonstration des 4 Cas Clés du Hackathon](#-démonstration-des-4-cas-clés-du-hackathon)
8. [Guide de Démarrage Rapide (Mobile Android & Serveur Web)](#-guide-de-démarrage-rapide)
9. [Documentation des Endpoints API](#-documentation-des-endpoints-api)
10. [Éthique de la Recherche & Licence](#-éthique-de-la-recherche--licence)

---

## 🎯 Problématique Historique & Raison d'Être

L'application des modèles de langage (LLMs) aux archives de la traite transatlantique (*SlaveVoyages*, *Enslaved.org*, registres d'amirauté, récits de captifs) se heurte à trois écueils critiques :

1. **Hallucinations Numériques et Anachronismes :** Les LLMs commerciaux inventent régulièrement des noms d'expéditions, confondent les années d'armement (*La Concorde* en 1717 vs 1792) et inversent les ports d'embarquement et de débarquement.
2. **Angle Mort du Biais Colonial Institutionnel :** Les registres officiels de douanes et d'amirauté sous-estimaient délibérément le nombre de captifs pour frauder les taxes royales ou dissimuler la traite clandestine illégale après les traités d'interdiction de 1815. Les modèles d'IA générative non guidés prennent ces registres coloniaux au pied de la lettre et ignorent les mémoires autobiographiques de première personne (*Olaudah Equiano*, *Mahommah Gardo Baquaqua*, *Mary Prince*, *Cudjo Lewis*).
3. **Exigence de Souveraineté et Confidentialité :** Les institutions mémorielles et chercheurs exigent un traitement **100 % local, hors-ligne**, sans fuite de données vers des infrastructures cloud externes.

**RelateVerify** résout ce défi en unifiant une base de données orientée graphe **RelateDB (`slavery_archives.rl`)**, un **moteur Go natif compilé en bibliothèque partagée CGO (`librelateverify.so`)** et une application mobile native **Flutter**.

---

## ⚡ Pourquoi RelateDB en Mode Embarqué (`.rl`) ?

Conformément aux directives du Hackathon **Relate by Neo4j**, RelateVerify exploite les capacités exclusives de **RelateDB (`relatedb.ai`)** :

* **Fichier Persistant Unique Zero-Config (`slavery_archives.rl`) :** Aucun serveur externe à administrer, aucun conteneur Docker requis. La base entière (7 576 nœuds, 10 061 relations) réside dans un unique fichier binaire de **0.98 Mo** inclus directement dans le dépôt Git (largement sous le plafond de 100 Mo de Devpost).
* **Mode ReadOnly pour l'Évaluation du Jury :** Le moteur s'ouvre avec `relate.OpenReadOnly("./data/slavery_archives.rl")`, garantissant l'intégrité immuable et l'inviolabilité des archives historiques.
* **Moteur Tripartite Intégré :**
  * **Moteur Graphe Cypher 25** pour naviguer entre navires, voyages, captifs, ports historiques et pays modernes.
  * **Index Vectoriel natif (`archive_vec`, 384 dimensions, Cosine similarity)** pour la recherche sémantique des récits d'époque.
  * **Index Plein Texte natif (`archive_fts`, `entity_fts`, BM25)** pour la résolution phonétique des patronymes et toponymes anciens (*Ouidah/Whydah/Juda*, *Cap-Français/Cap-Haïtien*).

---

## 📱 Architecture Technique du Go Embarqué FFI & Flutter

L'application fonctionne selon une architecture en couches MVVM où le code Go backend s'exécute **directement dans la mémoire du processus Flutter** sans passer par un serveur cloud :

```
┌────────────────────────────────────────────────────────────────────────┐
│               APPLICATION MOBILE FLUTTER (ANDROID / PIXEL 11)          │
│                                                                        │
│  ┌──────────────────────────────────────────────────────────────────┐  │
│  │                     Couche Présentation (MVVM)                   │  │
│  │  • Explorateur SlaveVoyages (Filtres pavillon, ports, dates)     │  │
│  │  • Timelapse Transatlantique Animé (Middle Passage 1514–1866)    │  │
│  │  • Mémorial des Noms Africains (Enslaved.org)                    │  │
│  │  • Assistant GraphRAG & Tableau de Confrontation Diff            │  │
│  │  • Visualiseur de Graphe Cypher 25 Interactif                    │  │
│  └─────────────────────────────────┬────────────────────────────────┘  │
│                                    │ dart:ffi (Appels C direct in-memory)
│  ┌─────────────────────────────────▼────────────────────────────────┐  │
│  │             MOTEUR GO EMBARQUÉ (librelateverify.so - 11.2 Mo)    │  │
│  │                                                                  │  │
│  │  • StartEmbeddedServer(port, dbPath)                             │  │
│  │  • QueryVoyagesFFI(filterJSON) -> string                         │  │
│  │  • QueryPersonsFFI(filterJSON) -> string                         │  │
│  │  • ExecuteGraphRAGFFI(reqJSON) -> string                         │  │
│  │                                                                  │  │
│  │  ┌──────────────────────────────┐  ┌──────────────────────────┐  │  │
│  │  │ RelateDB (.rl) In-Memory     │  │ Pipeline Multi-Agents ADK│  │  │
│  │  │ 7 576 Nœuds • 10 061 Rels    │  │ Traçabilité & Diff       │  │  │
│  │  └──────────────────────────────┘  └──────────────────────────┘  │  │
│  └──────────────────────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 🌊 Les 5 Piliers Inspirés de SlaveVoyages.org

### 1. Timelapse Transatlantique Interactif (1514–1866)
Inspiré directement de [slavevoyages.org/voyage/trans-atlantic#timelapse](https://www.slavevoyages.org/voyage/trans-atlantic#timelapse) :
* **Simulation à 60 FPS :** Chaque navire négrier est matérialisé par un point mobile naviguant le long des routes de Bézier respectant les alizés océaniques.
* **Code Couleur Officiel des Pavillons :**
  * 🟢 **Portugal / Brésil** (`#16A34A`)
  * 🔴 **Royaume-Uni** (`#DC2626`)
  * 🔵 **France** (`#2563EB`)
  * 🟡 **Espagne** (`#F59E0B`)
  * 🟠 **Pays-Bas** (`#EA580C`)
  * 🟣 **États-Unis** (`#7C3AED`)
* **Inspection en Pleine Mer :** Un tap sur un navire en traversée active ouvre sa fiche historique complète (*Nuestra Señora de Regla*, *L'Aurore*, *The Brookes*, *São José*, *La Concorde*).
* **Compteurs Cumulatifs en Direct :** Actualisation temps réel de l'année, du nombre cumulé d'expéditions, des captifs embarqués et des survivants débarqués.

### 2. Base de Données Transatlantique (Database Explorer)
* Moteur de recherche et de pagination sur 2 512 expéditions répertoriées.
* Filtres combinatoires : pavillons nationaux, ports d'embarquement (*Ouidah, Gorée, Bonny, Luanda, Elmina*), ports de débarquement (*Cap-Français, La Havane, Salvador da Bahia, Kingston, Charleston*), plage d'années (1500–1867).

### 3. Registre des Noms Africains & Biographies (Enslaved.org)
* Restitution de l'identité originale des individus (*Amina, Kwame, Kofi, Zola, Fatou, Ayodele*).
* Rôles, ethnonymes d'origine (*Yoruba, Igbo, Ashanti, Fante, Hausa, Kongo*), âges, taille et lien vers les expéditions de déportation.

### 4. Moteur GraphRAG & Audit d'Assertions Historiques
* Requêtage en langage naturel confrontant les affirmations historiques aux faits cryptographiquement prouvés par RelateDB.
* Tableau comparatif Diff montrant dimension par dimension les concordances et contradictions.

### 5. Explorateur de Graphe Cypher 25
* Canvas interactif visualisant le réseau de relations entre navires, expéditions, lieux historiques, pays modernes et archives.
* Expansion dynamique en 1 tap (`+ Déployer le Voisinage (25 Nœuds)`).

---

## 🔬 Démonstration des 4 Cas Clés du Hackathon

| Cas Démo | Affirmation Historique Testée | Verdict | Preuve & Explication Archivistique |
| :--- | :--- | :---: | :--- |
| **Cas 1 • Vérifié (SlaveVoyages)** | *"En 1784, le navire négrier L'Aurore a débarqué 308 captifs à Cap-Français après être parti de Ouidah"* | <span style="color:#10B981">**VERIFIED**</span> | Registre `[RelateDB: ar_30001]`. 350 embarqués, 308 débarqués, mortalité de 12.0 %, capitaine De La Vergnier. |
| **Cas 2 • Contredit (Preuve Négative)** | *"En 1792, le navire La Concorde a débarqué 450 captifs à la Barbade"* | <span style="color:#F43F5E">**CONTRADICTED**</span> | Anachronisme et port erroné : *La Concorde* a opéré en 1717 à Cap-Français/Martinique et non en 1792 à la Barbade. |
| **Cas 3 • Nuancé (Biais Colonial)** | *"Entre 1820 et 1830, les registres coloniaux sous-estiment les débarquements illégaux de captifs à Cuba et au Brésil"* | <span style="color:#F59E0B">**VERIFIED**</span> | Note historiographique : alerte formelle sur la fraude douanière dissimulant la traite clandestine post-1815. |
| **Cas 4 • GraphRAG Biographique** | *"Qui était Olaudah Equiano et quel navire a-t-il côtoyé ?"* | <span style="color:#06B6D4">**GRAPHRAG**</span> | Traversée multi-sauts reliant *Olaudah Equiano* (Igbo) à son affranchissement en 1766, son récit autobiographique et le réseau abolitionniste londonien. |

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

```cypher
-- Schéma Cypher 25 & Indexation
CREATE CONSTRAINT voyage_id IF NOT EXISTS FOR (vy:Voyage) REQUIRE vy.id IS UNIQUE;
CREATE CONSTRAINT person_id IF NOT EXISTS FOR (p:Person) REQUIRE p.id IS UNIQUE;
CREATE CONSTRAINT vessel_id IF NOT EXISTS FOR (v:Vessel) REQUIRE v.id IS UNIQUE;

CREATE FULLTEXT INDEX archive_fts IF NOT EXISTS FOR (a:ArchiveRecord) ON EACH [a.title, a.content];
CREATE VECTOR INDEX archive_vec IF NOT EXISTS FOR (a:ArchiveRecord) ON (a.embedding)
OPTIONS {indexConfig: {`vector.dimensions`: 384, `vector.similarity_function`: 'cosine'}};
```

---

## 🚀 Guide de Démarrage Rapide

### Option A : Lancer l'Application Mobile sur Android (Recommandé)
1. **Prérequis :** Flutter 3.47+ et un appareil Android connecté via USB (mode Débogage activé) ou un émulateur.
2. **Exécuter :**
```bash
cd mobile
flutter run
```
*L'application extrait automatiquement la base `slavery_archives.rl` depuis ses assets et initialise le moteur Go embarqué via FFI.*

### Option B : Lancer le Serveur Web Autonome Go
1. **Prérequis :** Go 1.22+.
2. **Compiler et exécuter :**
```bash
go build -o bin/relateverify ./cmd/relateverify
./bin/relateverify serve
```
3. Ouvrez votre navigateur sur **`http://localhost:8080`**.

### Option C : Lancer la Suite de Tests Automatisés
```bash
# Tests unitaires et d'intégration Go
go test -v ./...

# Tests de l'application mobile Flutter
cd mobile && flutter test
```

---

## 🌐 Documentation des Endpoints API

| Méthode | Endpoint | Description |
| :--- | :--- | :--- |
| `GET` | `/` | Portail web complet embarqué (`//go:embed`). |
| `GET` | `/api/health` | Statut du moteur, nombre de nœuds, latence et mode `ReadOnly`. |
| `GET` | `/api/voyages` | Liste filtrée des expéditions (recherche, pavillon, ports, années). |
| `GET` | `/api/persons` | Registre des noms africains et figures biographiques. |
| `GET` | `/api/routes` | Flux géospatiaux agrégés entre ports d'embarquement et de débarquement. |
| `GET` | `/api/stats/timeline` | Métriques historiques annuelles (1514–1866). |
| `POST` | `/api/graphrag` | Requête en langage naturel avec réponse synthétisée et chemin de graphe. |
| `POST` | `/api/verify` | Audit synchrone d'une assertion avec table Diff. |
| `GET` | `/api/verify/stream?q={assertion}` | Flux Server-Sent Events (SSE) en direct émettant étapes, graphe et verdict. |
| `GET` | `/api/graph/expand/{id}` | Expansion dynamique du voisinage d'un nœud dans le graphe. |

---

## 🎨 Maquette Figma Officielle

La maquette haute-fidélité interactive du projet est consultable sur Figma :  
🔗 **[Maquette Figma RelateVerify](https://www.figma.com/design/UzGwpYiaR3ENokgleh2BsE)**

---

## ⚖️ Éthique de la Recherche & Licence

Ce projet est sous licence **Apache 2.0**. Développé dans le cadre du **Hackathon Relate by Neo4j 2026**.  
Les données utilisées proviennent de programmes scientifiques ouverts :
* *Trans-Atlantic Slave Trade Database* ([SlaveVoyages.org](https://www.slavevoyages.org))
* *Enslaved: Peoples of the Historical Slave Trade* ([Enslaved.org](https://enslaved.org))
* *The Interesting Narrative of the Life of Olaudah Equiano* (1789)

Ce projet s'engage contre l'effacement mémoriel et la désinformation historique en alliant la rigueur des bases de données orientées graphes à l'intelligence artificielle souveraine.
