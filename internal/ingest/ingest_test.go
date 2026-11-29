package ingest_test

import (
	"os"
	"path/filepath"
	"testing"

	"relateverify/internal/ingest"
	"relateverify/internal/store"
)

func TestDatasetGeneration(t *testing.T) {
	tmpDir := t.TempDir()
	dbPath := filepath.Join(tmpDir, "slavery_archives.rl")

	db, err := store.Open(dbPath)
	if err != nil {
		t.Fatalf("Open failed: %v", err)
	}

	if err := ingest.GenerateCuratedDataset(db); err != nil {
		t.Fatalf("GenerateCuratedDataset failed: %v", err)
	}

	if err := db.SaveToFile(dbPath); err != nil {
		t.Fatalf("SaveToFile failed: %v", err)
	}

	fi, err := os.Stat(dbPath)
	if err != nil {
		t.Fatalf("Stat failed: %v", err)
	}

	t.Logf("Generated .rl file size: %d bytes (%.2f MB)", fi.Size(), float64(fi.Size())/(1024*1024))
	stats := db.Stats()
	t.Logf("Stats: %+v", stats)

	if stats.VoyageCount < 2500 {
		t.Errorf("Expected >= 2500 voyages, got %d", stats.VoyageCount)
	}
	if stats.ArchiveCount < 2500 {
		t.Errorf("Expected >= 2500 archives, got %d", stats.ArchiveCount)
	}
}
