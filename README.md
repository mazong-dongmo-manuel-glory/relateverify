# 🏛️ RelateVerify
> **Portail Historique Souverain SlaveVoyages & Moteur GraphRAG avec Go Embarqué FFI**  
> *Propulsé par RelateDB (`relatedb.ai`), Go, Google ADK, Flutter Mobile & Local AI*  
> **Hackathon Relate by Neo4j (`relate.devpost.com`)** • Topic GitHub : **`relate`**

[![RelateDB](https://img.shields.io/badge/Database-RelateDB%20(.rl)-06B6D4?style=for-the-badge)](https://relatedb.ai)
[![Neo4j Cypher 25](https://img.shields.io/badge/Query%20Language-Cypher%2025-3B82F6?style=for-the-badge)](https://neo4j.com)
[![Go 1.24+](https://img.shields.io/badge/Language-Go%201.24-00ADD8?style=for-the-badge)](https://golang.org)
[![Flutter Native](https://img.shields.io/badge/Mobile-Flutter%203.47%20(Android%20%2B%20iOS)-02569B?style=for-the-badge&logo=flutter)](https://flutter.dev)
[![Go Embedded FFI](https://img.shields.io/badge/Engine-Go%20Embedded%20C--Shared%20FFI-10B981?style=for-the-badge)](https://golang.org)
[![LM Studio](https://img.shields.io/badge/Local%20Inference-LM%20Studio%20%2F%20LiteLLM-F59E0B?style=for-the-badge)](https://lmstudio.ai)
[![Figma Design](https://img.shields.io/badge/Figma-Design%20Mockup-F24E1E?style=for-the-badge&logo=figma)](https://www.figma.com/design/UzGwpYiaR3ENokgleh2BsE)

---

## 📖 Sommaire
1. [Aperçu & Vision Globale](#-aperçu--vision-globale)
2. [Architecture Mobile Native & Go Embarqué (FFI)](#-architecture-mobile-native--go-embarqué-ffi)
3. [Modules Inspirés de SlaveVoyages.org](#-modules-inspirés-de-slavevoyagesorg)
4. [Moteur GraphRAG & Confrontation Multilatérale des Biais](#-moteur-graphrag--confrontation-multilatérale-des-biais)
5. [Ontologie du Graphe Historique (Cypher 25)](#-ontologie-du-graphe-historique-cypher-25)
6. [Démonstration en 4 Cas Clés](#-démonstration-en-4-cas-clés)
7. [Guide de Lancement Rapide (Mobile Android & Serveur Web)](#-guide-de-lancement-rapide-mobile-android--serveur-web)
8. [Spécifications Techniques & API](#-spécifications-techniques--api)

---

## 🎯 Aperçu & Vision Globale

Les archives sur la traite transatlantique (*SlaveVoyages*, *Enslaved.org*, registres d'amirauté, mémoires de captifs) présentent un défi majeur pour l'IA générative : **l'hallucination historiographique** et l'incapacité à confronter les sources officielles biaisées (sous-déclaration fiscale coloniale) aux récits de première personne (*Olaudah Equiano*, *Mahommah Gardo Baquaqua*, *Cudjo Lewis*).

**RelateVerify** comble ce fossé en fournissant :
1. Une **réplique souveraine et mobile** de **SlaveVoyages.org**, accessible hors-ligne sur smartphone Android et navigateur.
2. Une **base de données unique binaire persistant RelateDB (`slavery_archives.rl`)** de moins de 1 Mo (7 576 nœuds, 10 061 relations) ne nécessitant aucun serveur cloud.
3. Un **moteur Go natif compilé en bibliothèque partagée CGO (`librelateverify.so`)** embarqué directement dans l'application **Flutter**, communicant via `dart:ffi`.
4. Un moteur **GraphRAG multilatéral** restituant les chemins de causalité à travers le graphe Cypher 25.

---

## 📱 Architecture Mobile Native & Go Embarqué (FFI)

Le cœur de RelateVerify s'exécute directement sur l'appareil mobile sans dépendre d'une connexion internet :

```
┌────────────────────────────────────────────────────────────────────────┐
│                   APPLICATION FLUTTER (ANDROID / MOBILE)               │
│                                                                        │
│  ┌──────────────────────────────────────────────────────────────────┐  │
│  │                    UI Layer (Material 3 Dark Luxury)             │  │
│  │  • Explorateur SlaveVoyages (Filtres pavillon, ports, années)    │  │
│  │  • Cartographie des Flux Géospatiaux (Transatlantic canvas)      │  │
│  │  • Noms Africains & Biographies (Mémorial Enslaved.org)          │  │
│  │  • Assistant GraphRAG IA (Chat & Vérification d'assertions)      │  │
│  │  • Visualiseur de Graphe Cypher 25 Interactif                    │  │
│  └─────────────────────────────────┬────────────────────────────────┘  │
│                                    │ dart:ffi / HTTP In-Memory         │
│  ┌─────────────────────────────────▼────────────────────────────────┐  │
│  │             MOTEUR GO EMBARQUÉ (librelateverify.so)              │  │
│  │                                                                  │  │
│  │  • StartEmbeddedServer(port, dbPath)                             │  │
│  │  • QueryVoyagesFFI(filterJSON)                                   │  │
│  │  • QueryPersonsFFI(filterJSON)                                   │  │
│  │  • ExecuteGraphRAGFFI(reqJSON)                                   │  │
│  │                                                                  │  │
│  │  ┌──────────────────────────────┐  ┌──────────────────────────┐  │  │
│  │  │ RelateDB (.rl) In-Memory     │  │ Pipeline Multi-Agents ADK│  │  │
│  │  │ 7 576 Nœuds • 10 061 Rels    │  │ Traçabilité & Diff       │  │  │
│  │  └──────────────────────────────┘  └──────────────────────────┘  │  │
│  └──────────────────────────────────────────────────────────────────┘  │
└────────────────────────────────────────────────────────────────────────┘
```

---

## 🏛️ Modules Inspirés de SlaveVoyages.org

1. **Explorateur de la Base Transatlantique :**
   * Multi-filtres par pavillon (*France, Grande-Bretagne, Portugal, Espagne, Pays-Bas, USA*), ports d'embarquement (*Ouidah, Gorée, Luanda, Bonny*), ports de débarquement (*Cap-Français, Havana, Salvador, Kingston*), et intervalle d'années.
   * Fiches détaillées : captifs embarqués vs débarqués, taux de mortalité en mer, nom du navire, capitaine et durée de traversée.
2. **Cartographie des Flux Géospatiaux :**
   * Projection des trajectoires maritimes d'Afrique occidentale vers les Amériques et les Caraïbes.
   * Calcul des volumes agrégés et mortalité moyenne par couloir maritime.
3. **Mémorial des Noms Africains & Biographies (Enslaved.org) :**
   * Registre des individus libérés ou documentés avec restitution de leur nom d'origine (*Amina, Kwame, Kofi, Fatou*), ethnonyme, âge, et lien direct vers les expéditions associées.
4. **GraphRAG & Audit d'Assertions :**
   * Détection des anachronismes, confrontation stricte avec tableau Diff, et identification du biais des sources coloniales.
5. **Graphe de Connaissances Cypher 25 :**
   * Visualisation interactive des nœuds (`Vessel`, `Voyage`, `HistoricalPlace`, `ModernCountry`, `Person`, `ArchiveRecord`).

---

## 🔬 Démonstration en 4 Cas Clés

| Cas | Affirmation Testée | Verdict | Preuve & Diff |
| :--- | :--- | :---: | :--- |
| **1. Vérifié (SlaveVoyages)** | *"En 1784, le navire négrier L'Aurore a débarqué 308 captifs à Cap-Français après être parti de Ouidah"* | <span style="color:#10B981">**VERIFIED**</span> | 308 captifs, mortalité 12 %, concordance exacte `[RelateDB: ar_30001]`. |
| **2. Contredit (Preuve Négative)** | *"En 1792, le navire La Concorde a débarqué 450 captifs à la Barbade"* | <span style="color:#F43F5E">**CONTRADICTED**</span> | La Concorde a débarqué en 1717 à Cap-Français et non à la Barbade en 1792. |
| **3. Nuancé (Biais Archivistique)** | *"Entre 1820 et 1830, les registres coloniaux sous-estiment les débarquements illégaux de captifs à Cuba et au Brésil"* | <span style="color:#F59E0B">**VERIFIED**</span> | Traite clandestine post-1815 : note historiographique explicite sur la sous-évaluation des douanes. |
| **4. GraphRAG Biographique** | *"Qui était Olaudah Equiano et quel navire a-t-il côtoyé ?"* | <span style="color:#06B6D4">**GRAPHRAG**</span> | Traversée du sous-graphe reliant l'écrivain et abolitionniste affranchi aux navires et récits autobiographiques. |

---

## 🚀 Guide de Lancement Rapide (Mobile Android & Serveur Web)

### 1. Lancement de l'Application Mobile sur Android
Connectez votre appareil Android (ex: Pixel 11 en mode Débogage USB) ou démarrez un émulateur :
```bash
# Vérifier la détection de l'appareil
flutter devices

# Se déplacer dans le dossier mobile et lancer l'application
cd mobile
flutter run
```

### 2. Lancement du Serveur Web Autonome (Optionnel)
```bash
# Compiler le binaire autonome
go build -o bin/relateverify ./cmd/relateverify

# Démarrer le serveur avec frontend web intégré
./bin/relateverify serve
```
Accédez ensuite à **`http://localhost:8080`** dans votre navigateur.

---

## ⚖️ Licence & Éthique de la Recherche
Ce projet est soumis sous licence **Apache 2.0**. Développé pour le Hackathon Relate by Neo4j. Les données proviennent des projets ouverts *SlaveVoyages.org* et *Enslaved.org*.
