package store_test

import (
	"context"
	"path/filepath"
	"runtime"
	"testing"

	"relateverify/internal/store"
)

func realRLPath(t *testing.T) string {
	_, file, _, _ := runtime.Caller(0)
	p := filepath.Join(filepath.Dir(file), "..", "..", "data", "slavery_archives.rl")
	return p
}

func TestRealRelateStoreIntegration(t *testing.T) {
	db, err := store.OpenReadOnly(realRLPath(t))
	if err != nil {
		t.Fatalf("OpenReadOnly failed: %v", err)
	}
	defer db.Close()

	stats := db.Stats()
	if stats.VoyageCount < 36000 {
		t.Fatalf("expected >= 36000 real TASTDB voyages, got %d", stats.VoyageCount)
	}
	if stats.PersonCount < 67000 {
		t.Fatalf("expected >= 67000 African Names individuals, got %d", stats.PersonCount)
	}
	if stats.RelCount < 800000 {
		t.Fatalf("expected >= 800000 graph relationships, got %d", stats.RelCount)
	}

	ctx := context.Background()

	// Tool 1: Real Clotilda 1860 voyage (#36990)
	vStats, vGraph, err := db.VerifyVoyageStatistics(ctx, "Clotilda", "Mobile", 1860, 1860)
	if err != nil {
		t.Fatalf("VerifyVoyageStatistics error: %v", err)
	}
	if vStats.TotalVoyages == 0 || vStats.Examples[0].VoyageID != 36990 || vStats.Examples[0].Disembarked != 110 {
		t.Fatalf("unexpected Clotilda stats: %+v", vStats)
	}
	if len(vGraph.Nodes) < 3 {
		t.Fatalf("expected subgraph nodes >= 3, got %d", len(vGraph.Nodes))
	}

	// Tool 2: Individual trajectory via person_fts (Bora on Voyage #2314 + Olaudah Equiano)
	bora, _, err := db.VerifyIndividualTrajectory(ctx, "Bora")
	if err != nil || bora == nil || bora.PersonID == "" {
		t.Fatalf("expected Bora from African Names Database, got %+v (err=%v)", bora, err)
	}
	eq, _, err := db.VerifyIndividualTrajectory(ctx, "Olaudah Equiano")
	if err != nil || eq == nil || eq.Name != "Olaudah Equiano" {
		t.Fatalf("expected Olaudah Equiano, got %+v (err=%v)", eq, err)
	}

	// Tool 3: Fulltext source search
	narr, _, err := db.HybridNarrativeSearch(ctx, "Clandestine Cuba Brazil customs", nil)
	if err != nil || len(narr.Matches) == 0 {
		t.Fatalf("expected narrative matches, got %+v (err=%v)", narr, err)
	}

	// Tool 4: Neighborhood expansion on Voyage #30090 (La Concorde, 1717)
	neigh, err := db.GetGraphNeighborhood(ctx, "voy_30090", 25)
	if err != nil || len(neigh.Nodes) < 3 {
		t.Fatalf("expected neighborhood around voy_30090, got %d nodes (err=%v)", len(neigh.Nodes), err)
	}

	// Cypher 25 SHORTEST path
	sp, err := db.FindShortestConnection(ctx, "Dosset, Pierre", "Royal African Company")
	if err != nil || sp.Hops <= 0 {
		t.Fatalf("expected positive SHORTEST path hops, got %+v (err=%v)", sp, err)
	}

	// WGS-84 spatial query around Ouidah/Whydah
	ports, _, err := db.FindNearbyPorts(6.36, 2.08, 400, 10)
	if err != nil || len(ports) == 0 {
		t.Fatalf("expected nearby ports from POINT index, got %d (err=%v)", len(ports), err)
	}
}
