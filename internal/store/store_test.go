package store_test

import (
	"context"
	"os"
	"path/filepath"
	"testing"

	"relateverify/internal/store"
)

func TestStoreCycle(t *testing.T) {
	tmpDir := t.TempDir()
	dbPath := filepath.Join(tmpDir, "test.rl")

	db, err := store.Open(dbPath)
	if err != nil {
		t.Fatalf("Open failed: %v", err)
	}

	// Add test entities
	vessel := &store.Vessel{
		ID:          "vessel_aurore",
		Name:        "L'Aurore",
		Aliases:     []string{"Aurore", "L'Aurore de Nantes"},
		RigType:     "Brégantin",
		Tonnage:     180,
		Flag:        "France",
		AliasesText: "aurore nantes",
	}
	db.AddVessel(vessel)

	voyage := &store.Voyage{
		ID:               "voyage_101",
		YearStart:        1784,
		YearEnd:          1784,
		EmbarkedCount:    350,
		DisembarkedCount: 308,
		MortalityRate:    0.12,
	}
	db.AddVoyage(voyage)

	place := &store.HistoricalPlace{
		ID:          "place_ouidah",
		Name:        "Ouidah",
		Aliases:     []string{"Whydah", "Juda", "Auda"},
		RegionType:  "embarkation_port",
		AliasesText: "ouidah whydah juda benin",
	}
	db.AddHistoricalPlace(place)

	country := &store.ModernCountry{
		ID:      "country_benin",
		Name:    "Bénin",
		ISOCode: "BJ",
	}
	db.AddModernCountry(country)

	person := &store.Person{
		ID:             "person_equiano",
		CanonicalName:  "Olaudah Equiano",
		Aliases:        []string{"Gustavus Vassa", "Olauda"},
		Role:           "abolitionist",
		OriginEthnonym: "Igbo",
		BirthYearEst:   1745,
		AliasesText:    "gustavus vassa igbo",
	}
	db.AddPerson(person)

	archive := &store.ArchiveRecord{
		ID:          "arc_sv_101",
		SourceDB:    "SlaveVoyages",
		CallNumber:  "ADLA-C104",
		Date:        "1784-06-12",
		Year:        1784,
		Perspective: "colonial_admin",
		Title:       "Registre d'armement de L'Aurore",
		Content:     "Expédition négrière partie de Nantes vers la côte de Juda (Ouidah) avec 350 captifs.",
		AliasesText: "aurore ouidah juda nantes",
		Embedding:   make([]float32, 384),
	}
	db.AddArchiveRecord(archive)

	// Relations
	db.AddRelationship(&store.Relationship{
		ID:       "rel_1",
		SourceID: vessel.ID,
		TargetID: voyage.ID,
		Type:     "OPERATED_VOYAGE",
	})
	db.AddRelationship(&store.Relationship{
		ID:       "rel_2",
		SourceID: voyage.ID,
		TargetID: place.ID,
		Type:     "DISEMBARKED_AT",
	})
	db.AddRelationship(&store.Relationship{
		ID:       "rel_3",
		SourceID: place.ID,
		TargetID: country.ID,
		Type:     "CORRESPONDS_TO",
	})
	db.AddRelationship(&store.Relationship{
		ID:       "rel_4",
		SourceID: voyage.ID,
		TargetID: archive.ID,
		Type:     "DOCUMENTED_IN",
	})
	db.AddRelationship(&store.Relationship{
		ID:       "rel_5",
		SourceID: person.ID,
		TargetID: archive.ID,
		Type:     "DOCUMENTED_IN",
	})

	if err := db.SaveToFile(dbPath); err != nil {
		t.Fatalf("SaveToFile failed: %v", err)
	}

	// Verify stats
	stats := db.Stats()
	if stats.NodeCount != 6 {
		t.Errorf("Expected 6 nodes, got %d", stats.NodeCount)
	}

	// Open read only
	roDB, err := store.OpenReadOnly(dbPath)
	if err != nil {
		t.Fatalf("OpenReadOnly failed: %v", err)
	}
	defer roDB.Close()

	ctx := context.Background()

	// Tool 1: Voyage stats
	vStats, vGraph, err := roDB.VerifyVoyageStatistics(ctx, "Aurore", "Ouidah", 1780, 1790)
	if err != nil {
		t.Fatalf("VerifyVoyageStatistics error: %v", err)
	}
	if vStats.TotalVoyages != 1 || vStats.TotalEmbarked != 350 {
		t.Errorf("Voyage stats mismatch: %+v", vStats)
	}
	if len(vGraph.Nodes) == 0 {
		t.Errorf("Expected graph nodes, got 0")
	}

	// Tool 2: Individual trajectory
	traj, tGraph, err := roDB.VerifyIndividualTrajectory(ctx, "Gustavus Vassa")
	if err != nil {
		t.Fatalf("VerifyIndividualTrajectory error: %v", err)
	}
	if traj == nil || traj.Name != "Olaudah Equiano" {
		t.Errorf("Trajectory mismatch: %+v", traj)
	}
	if len(tGraph.Nodes) == 0 {
		t.Errorf("Expected trajectory graph nodes, got 0")
	}

	// Tool 3: Narrative search
	narrative, _, err := roDB.HybridNarrativeSearch(ctx, "captifs Nantes Ouidah", nil)
	if err != nil {
		t.Fatalf("HybridNarrativeSearch error: %v", err)
	}
	if len(narrative.Matches) == 0 {
		t.Errorf("Expected narrative match, got 0")
	}

	// Tool 4: Neighborhood
	neigh, err := roDB.GetGraphNeighborhood(ctx, vessel.ID, 10)
	if err != nil {
		t.Fatalf("GetGraphNeighborhood error: %v", err)
	}
	if len(neigh.Nodes) < 2 {
		t.Errorf("Expected neighborhood nodes >= 2, got %d", len(neigh.Nodes))
	}

	_ = os.Remove(dbPath)
}
