package agents_test

import (
	"context"
	"strings"
	"testing"

	"relateverify/internal/agents"
	"relateverify/internal/store"
)

func TestExtractClaimVesselCandidates(t *testing.T) {
	// "carried" follows "ship" but is not a name.
	ext := agents.ExtractClaim("Which ship carried Cudjo Lewis?")
	if ext.Vessel != "" || ext.QueryType != "BIOGRAPHICAL" {
		t.Errorf("got vessel=%q type=%s, want no vessel and BIOGRAPHICAL", ext.Vessel, ext.QueryType)
	}

	for claim, want := range map[string]string{
		"In 1650, the spaceship Atlantide-9000 disembarked 1200 captives at Port-Royal": "Atlantide-9000",
		"Le navire négrier Wanderer a débarqué 400 captifs en 1858":                     "Wanderer",
		"The ship arrived late; the schooner Hope sailed in 1802":                       "Hope",
	} {
		if got := agents.ExtractClaim(claim).Vessel; got != want {
			t.Errorf("ExtractClaim(%q).Vessel = %q, want %q", claim, got, want)
		}
	}
}

func TestAgentRouting(t *testing.T) {
	db, err := store.OpenReadOnly(rlPath())
	if err != nil {
		t.Fatalf("OpenReadOnly failed: %v", err)
	}
	defer db.Close()
	pipeline := agents.NewPipeline(db)
	ctx := context.Background()

	cases := []struct {
		question string
		tool     string
		contains []string
	}{
		// A scoped count is aggregated over the matching voyages…
		{"Combien de captifs ont été débarqués à Cuba en 1820 ?", "aggregate_voyages", []string{"En 1820", "« cuba »"}},
		// The summary is written in the language of the question.
		{"How many captives were disembarked in Virginia between 1700 and 1750?", "aggregate_voyages", []string{"Between 1700 and 1750", "“virginia”", "people disembarked"}},
		{"How many voyages reached Jamaica between 1780 and 1790?", "aggregate_voyages", []string{"Between 1780 and 1790", "“jamaica”"}},
		{"Combien de voyages en 1790 ?", "aggregate_voyages", []string{"En 1790", "tous lieux"}},
		// …and only an unscoped one gets the whole-database overview.
		{"Combien de voyages au total ?", "database_overview", nil},
		// A count about a named vessel is audited against that vessel's voyage.
		{"Combien de personnes ont été débarquées du Clotilda en 1860 ?", "verify_historical_claim", []string{"voyage_36990"}},
		// Nearby ports are centred on the place named in the question.
		{"Quels sont les ports proches de Freetown ?", "find_nearby_ports", []string{"Freetown"}},
		{"Quels sont les ports proches de la Havane ?", "find_nearby_ports", []string{"Havana"}},
		{"Which ports are near Ouidah?", "find_nearby_ports", []string{"Whydah"}},
		{"Which ship carried Cudjo Lewis?", "verify_historical_claim", []string{"Clotilda"}},
		// Both ends of a connection resolve to the entity that carries every
		// word of the name, not to the first index hit on one of its words.
		{"What is the connection between Dosset, Pierre and Royal African Company?", "find_shortest_connection", []string{"Dosset, Pierre", "Royal African Company"}},
		{"Quel est le lien entre Dosset, Pierre et Royal African Company ?", "find_shortest_connection", []string{"Dosset, Pierre", "Royal African Company"}},
		// A statement about a vessel absent from the archives is reported as
		// unverified instead of being answered with loosely matching records.
		{"In 1811, the brig Étoile-du-Matin disembarked 320 captives at Charleston under Captain Jean Morel.", "verify_historical_claim", []string{"Unverified"}},
	}
	for _, tc := range cases {
		pack, err := pipeline.RetrieveForAgent(ctx, tc.question)
		if err != nil {
			t.Errorf("%q: %v", tc.question, err)
			continue
		}
		if !strings.HasPrefix(pack.ToolUsed, tc.tool) {
			t.Errorf("%q routed to %q, want %s\n  %s", tc.question, pack.ToolUsed, tc.tool, pack.FallbackSummary)
			continue
		}
		for _, want := range tc.contains {
			if !strings.Contains(pack.FallbackSummary, want) {
				t.Errorf("%q: summary lacks %q\n  %s", tc.question, want, pack.FallbackSummary)
			}
		}
	}

	// No recognisable place: the question must not be answered about a default port.
	pack, err := pipeline.RetrieveForAgent(ctx, "Quels sont les ports proches de Zzyzx ?")
	if err == nil && strings.HasPrefix(pack.ToolUsed, "find_nearby_ports") {
		t.Errorf("unknown place answered with nearby ports: %s", pack.FallbackSummary)
	}
}

func TestQuestionLanguage(t *testing.T) {
	for question, french := range map[string]bool{
		"Combien de voyages en 1790 ?":                                                   true,
		"Quels sont les ports proches de la Havane ?":                                    true,
		"En 1792, le navire français La Concorde a débarqué 450 personnes à la Barbade.": true,
		"How many voyages reached Jamaica between 1780 and 1790?":                        false,
		"In 1792, the French ship La Concorde disembarked 450 people at Barbados.":       false,
		"In 1784, the ship L'Aurore embarked 350 people at Ouidah.":                      false,
		"Who was Olaudah Equiano?":                                                       false,
	} {
		if got := agents.IsFrenchQuestion(question); got != french {
			t.Errorf("IsFrenchQuestion(%q) = %v, want %v", question, got, french)
		}
	}
}

func TestRegionLevelPlaceClaims(t *testing.T) {
	db, err := store.OpenReadOnly(rlPath())
	if err != nil {
		t.Fatalf("OpenReadOnly failed: %v", err)
	}
	defer db.Close()
	pipeline := agents.NewPipeline(db)
	ctx := context.Background()

	// The Zong (1781) landed its survivors at Black River, Jamaica: a claim
	// naming the island must match the port's region, not contradict it.
	res, err := pipeline.VerifyClaimStream(ctx, "In 1781 the ship Zong disembarked captives in Jamaica", agents.StreamCallbacks{})
	if err != nil {
		t.Fatalf("VerifyClaimStream: %v", err)
	}
	for _, d := range res.DiffTable {
		if d.Dimension == "Disembarkation Port" && d.Status != "MATCH" {
			t.Errorf("Jamaica vs %q: %s, want MATCH", d.ArchivalValue, d.Status)
		}
	}

	// A wrong region is still a mismatch.
	res, err = pipeline.VerifyClaimStream(ctx, "In 1860 the Clotilda disembarked 110 captives in Cuba", agents.StreamCallbacks{})
	if err != nil {
		t.Fatalf("VerifyClaimStream: %v", err)
	}
	found := false
	for _, d := range res.DiffTable {
		if d.Dimension == "Disembarkation Port" {
			found = true
			if d.Status != "MISMATCH" {
				t.Errorf("Cuba vs %q: %s, want MISMATCH", d.ArchivalValue, d.Status)
			}
		}
	}
	if !found {
		t.Errorf("no disembarkation row in the audit: %+v", res.DiffTable)
	}
}
