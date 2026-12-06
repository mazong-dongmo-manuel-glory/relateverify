package agents_test

import (
	"context"
	"path/filepath"
	"runtime"
	"testing"

	"relateverify/internal/agents"
	"relateverify/internal/store"
)

func rlPath() string {
	_, file, _, _ := runtime.Caller(0)
	return filepath.Join(filepath.Dir(file), "..", "..", "data", "slavery_archives.rl")
}

func TestPipelineVerificationCases(t *testing.T) {
	db, err := store.OpenReadOnly(rlPath())
	if err != nil {
		t.Fatalf("OpenReadOnly failed: %v", err)
	}
	defer db.Close()

	pipeline := agents.NewPipeline(db)
	ctx := context.Background()

	// Case 1: Exact TASTDB fact — Clotilda 1860 (#36990)
	res1, err := pipeline.VerifyClaimStream(ctx, "In 1860, Captain William Foster sailed the Clotilda from Whydah and disembarked 110 captives at Mobile", agents.StreamCallbacks{})
	if err != nil {
		t.Fatalf("Claim 1 error: %v", err)
	}
	if res1.Verdict != "VERIFIED" {
		t.Errorf("Expected VERIFIED for Clotilda 1860, got %s (%s)", res1.Verdict, res1.Summary)
	}

	// Case 2: LLM hallucination trap — L'Aurore 1784 with wrong port (Ouidah vs Malembo), wrong captain (De La Vergnier vs Duchiron), wrong count (308 vs 476)
	res2, err := pipeline.VerifyClaimStream(ctx, "In 1784, the slave ship L'Aurore embarked 350 captives at Ouidah under Captain De La Vergnier and landed 308 at Cap-Français", agents.StreamCallbacks{})
	if err != nil {
		t.Fatalf("Claim 2 error: %v", err)
	}
	if res2.Verdict != "PARTIALLY_VERIFIED" && res2.Verdict != "CONTRADICTED" {
		t.Errorf("Expected PARTIALLY_VERIFIED or CONTRADICTED for hallucinated Aurore details, got %s", res2.Verdict)
	}

	// Case 3: Anachronism & wrong island — La Concorde in 1792 at Barbados (actually 1713-1717 at Martinique/Léogane)
	res3, err := pipeline.VerifyClaimStream(ctx, "In 1792, the ship La Concorde disembarked 450 captives in Barbados", agents.StreamCallbacks{})
	if err != nil {
		t.Fatalf("Claim 3 error: %v", err)
	}
	if res3.Verdict != "CONTRADICTED" && res3.Verdict != "PARTIALLY_VERIFIED" {
		t.Errorf("Expected CONTRADICTED/PARTIALLY_VERIFIED for Concorde 1792 Barbados, got %s", res3.Verdict)
	}

	// Case 4: Biographical — Olaudah Equiano
	res4, err := pipeline.VerifyClaimStream(ctx, "Who was Olaudah Equiano and what abolitionist record documents his life?", agents.StreamCallbacks{})
	if err != nil {
		t.Fatalf("Claim 4 error: %v", err)
	}
	if res4.Verdict != "VERIFIED" {
		t.Errorf("Expected VERIFIED for Equiano, got %s", res4.Verdict)
	}

	// Case 5: Fabricated vessel — refusal to hallucinate
	res5, err := pipeline.VerifyClaimStream(ctx, "In 1650, the spaceship Atlantide-9000 disembarked 1200 captives at Port-Royal", agents.StreamCallbacks{})
	if err != nil {
		t.Fatalf("Claim 5 error: %v", err)
	}
	if res5.Verdict != "UNVERIFIED" {
		t.Errorf("Expected UNVERIFIED for fabricated ship, got %s", res5.Verdict)
	}
}
