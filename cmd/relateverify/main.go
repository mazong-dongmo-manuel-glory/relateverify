package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"relateverify/internal/agents"
	"relateverify/internal/ingest"
	"relateverify/internal/lmstudio"
	"relateverify/internal/server"
	"relateverify/internal/store"
)

func main() {
	if len(os.Args) < 2 {
		printUsage()
		runServeDefault()
		return
	}

	subcommand := os.Args[1]
	switch subcommand {
	case "serve":
		cmdServe(os.Args[2:])
	case "ingest":
		cmdIngest(os.Args[2:])
	case "stats":
		cmdStats(os.Args[2:])
	case "help", "--help", "-h":
		printUsage()
	default:
		// Si l'utilisateur passe directement des drapeaux (ex: -port 8080)
		cmdServe(os.Args[1:])
	}
}

func printUsage() {
	fmt.Println(`🏛️  RelateVerify — Moteur Souverain de Vérification Historique (RelateDB)
Usage:
  relateverify <commande> [options]

Commandes:
  serve     Lance le serveur HTTP embarqué avec l'interface Cytoscape.js & SSE
  ingest    Génère ou met à jour le fichier persistant .rl depuis les archives
  stats     Affiche les statistiques détaillées du graphe RelateDB (.rl)

Exemples:
  relateverify serve --db ./data/slavery_archives.rl --readonly --port 8080
  relateverify ingest --output ./data/slavery_archives.rl
  relateverify stats --db ./data/slavery_archives.rl`)
}

func runServeDefault() {
	cmdServe([]string{})
}

func cmdServe(args []string) {
	fs := flag.NewFlagSet("serve", flag.ExitOnError)
	dbPath := fs.String("db", "./data/slavery_archives.rl", "Chemin vers le fichier de base de données RelateDB (.rl)")
	readOnly := fs.Bool("readonly", true, "Ouvrir la base en lecture seule (recommandé pour la démo)")
	port := fs.Int("port", 8080, "Port d'écoute du serveur HTTP")
	lmstudioURL := fs.String("lmstudio", "http://localhost:1234/v1", "URL du serveur local LM Studio")
	model := fs.String("model", "gemma-4-e4b", "Nom du modèle LLM local dans LM Studio")

	_ = fs.Parse(args)

	// Vérifier l'existence du fichier .rl ; s'il n'existe pas, générer le dataset curaté automatiquement
	if _, err := os.Stat(*dbPath); os.IsNotExist(err) {
		fmt.Printf("📦 Base de données absente (%s). Génération automatique du dataset curaté...\n", *dbPath)
		if err := ensureDatabaseExists(*dbPath); err != nil {
			fmt.Fprintf(os.Stderr, "Erreur génération base: %v\n", err)
			os.Exit(1)
		}
	}

	var db *store.RelateStore
	var err error
	if *readOnly {
		db, err = store.OpenReadOnly(*dbPath)
	} else {
		db, err = store.Open(*dbPath)
	}
	if err != nil {
		fmt.Fprintf(os.Stderr, "Erreur ouverture RelateDB: %v\n", err)
		os.Exit(1)
	}
	defer db.Close()

	client := lmstudio.NewClient(*lmstudioURL)
	pipeline := agents.NewPipeline(db, client, *model)
	srv := server.NewServer(db, pipeline, client, *port, *readOnly)

	if err := srv.Start(); err != nil {
		fmt.Fprintf(os.Stderr, "Erreur serveur: %v\n", err)
		os.Exit(1)
	}
}

func cmdIngest(args []string) {
	fs := flag.NewFlagSet("ingest", flag.ExitOnError)
	inputDir := fs.String("input", "./raw_archives", "Dossier contenant des fichiers CSV d'archives")
	outputPath := fs.String("output", "./data/slavery_archives.rl", "Chemin de sortie du fichier persistant RelateDB (.rl)")
	lmstudioURL := fs.String("lmstudio", "http://localhost:1234/v1", "URL LM Studio pour embeddings")

	_ = fs.Parse(args)

	fmt.Printf("🔨 Démarrage de l'ingestion dans %s...\n", *outputPath)
	db, err := store.Open(*outputPath)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Erreur initialisation RelateDB: %v\n", err)
		os.Exit(1)
	}

	fmt.Println("  1. Génération du corpus historique curaté (SlaveVoyages, Enslaved.org, récits)...")
	if err := ingest.GenerateCuratedDataset(db); err != nil {
		fmt.Fprintf(os.Stderr, "Erreur dataset curaté: %v\n", err)
		os.Exit(1)
	}

	if _, err := os.Stat(*inputDir); err == nil {
		fmt.Printf("  2. Ingestion des CSV additionnels depuis %s...\n", *inputDir)
		count, err := ingest.ImportCSVDirectory(db, *inputDir)
		if err != nil {
			fmt.Printf("     Avertissement import CSV: %v\n", err)
		} else {
			fmt.Printf("     %d expéditions CSV importées.\n", count)
		}
	}

	fmt.Printf("  3. Sauvegarde et sérialisation du format persistant .rl...\n")
	if err := db.SaveToFile(*outputPath); err != nil {
		fmt.Fprintf(os.Stderr, "Erreur sauvegarde .rl: %v\n", err)
		os.Exit(1)
	}

	stats := db.Stats()
	fmt.Printf("\n✅ Ingestion RelateDB réussie !\n")
	fmt.Printf("   • Fichier généré : %s (%s)\n", stats.Path, stats.FileSizeMB)
	fmt.Printf("   • Nœuds totaux   : %d (Voyages: %d, Navires: %d, Archives: %d, Personnes: %d)\n",
		stats.NodeCount, stats.VoyageCount, stats.VesselCount, stats.ArchiveCount, stats.PersonCount)
	fmt.Printf("   • Relations      : %d\n", stats.RelCount)
	fmt.Printf("   • Index natifs   : %s | %s\n\n", stats.FulltextIndex, stats.VectorIndex)
	_ = lmstudioURL
}

func cmdStats(args []string) {
	fs := flag.NewFlagSet("stats", flag.ExitOnError)
	dbPath := fs.String("db", "./data/slavery_archives.rl", "Chemin vers le fichier RelateDB (.rl)")
	_ = fs.Parse(args)

	db, err := store.OpenReadOnly(*dbPath)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Erreur lecture RelateDB: %v\n", err)
		os.Exit(1)
	}
	defer db.Close()

	stats := db.Stats()
	fmt.Printf("\n📊 Métriques de la base RelateDB (%s) :\n", stats.Path)
	fmt.Printf("   • Taille sur disque : %s (%d octets)\n", stats.FileSizeMB, stats.FileSizeBytes)
	fmt.Printf("   • Mode d'accès     : %s\n", map[bool]string{true: "ReadOnly (Evaluation)", false: "ReadWrite"}[stats.ReadOnly])
	fmt.Printf("   • Total Nœuds      : %d\n", stats.NodeCount)
	fmt.Printf("     - Voyages        : %d\n", stats.VoyageCount)
	fmt.Printf("     - Navires        : %d\n", stats.VesselCount)
	fmt.Printf("     - Personnes      : %d\n", stats.PersonCount)
	fmt.Printf("     - Archives       : %d\n", stats.ArchiveCount)
	fmt.Printf("     - Lieux Hist.    : %d\n", stats.PlaceCount)
	fmt.Printf("     - Pays Modernes  : %d\n", stats.CountryCount)
	fmt.Printf("   • Total Relations  : %d\n", stats.RelCount)
	fmt.Printf("   • Index Plein Texte: %s\n", stats.FulltextIndex)
	fmt.Printf("   • Index Vectoriel  : %s\n\n", stats.VectorIndex)
}

func ensureDatabaseExists(destPath string) error {
	_ = os.MkdirAll(filepath.Dir(destPath), 0755)
	db, err := store.Open(destPath)
	if err != nil {
		return err
	}
	if err := ingest.GenerateCuratedDataset(db); err != nil {
		return err
	}
	return db.SaveToFile(destPath)
}
