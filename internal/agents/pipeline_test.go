package agents_test

import (
	"context"
	"testing"

	"relateverify/internal/agents"
	"relateverify/internal/ingest"
	"relateverify/internal/lmstudio"
	"relateverify/internal/store"
)

func TestPipelineVerificationCases(t *testing.T) {
	db, err := store.Open(":memory:")
	if err != nil {
		t.Fatalf("Open failed: %v", err)
	}

	if err := ingest.GenerateCuratedDataset(db); err != nil {
		t.Fatalf("GenerateCuratedDataset failed: %v", err)
	}

	client := lmstudio.NewClient("http://localhost:1234/v1")
	pipeline := agents.NewPipeline(db, client, "gemma-4-e4b")

	ctx := context.Background()

	// Test Case 1: Exact fact (L'Aurore 1784 Cap-Français)
	claim1 := "En 1784, le navire négrier L'Aurore a débarqué 308 captifs à Cap-Français après être parti de Ouidah"
	var graphReceived bool
	var stepCount int
	res1, err := pipeline.VerifyClaimStream(ctx, claim1, agents.StreamCallbacks{
		OnStep: func(s agents.StepNotification) {
			stepCount++
		},
		OnGraph: func(g *store.GraphNeighborhood) {
			if len(g.Nodes) > 0 {
				graphReceived = true
			}
		},
	})
	if err != nil {
		t.Fatalf("Claim 1 failed: %v", err)
	}
	if res1.Verdict != "VERIFIED" {
		t.Errorf("Expected VERIFIED for claim 1, got %s", res1.Verdict)
	}
	if !graphReceived {
		t.Errorf("Expected graph neighborhood received for claim 1")
	}
	if stepCount < 3 {
		t.Errorf("Expected at least 3 steps, got %d", stepCount)
	}

	// Test Case 2: Contradicted (La Concorde à la Barbade)
	claim2 := "En 1792, le navire La Concorde a débarqué 450 captifs à la Barbade"
	res2, err := pipeline.VerifyClaimStream(ctx, claim2, agents.StreamCallbacks{})
	if err != nil {
		t.Fatalf("Claim 2 failed: %v", err)
	}
	if res2.Verdict != "CONTRADICTED" {
		t.Errorf("Expected CONTRADICTED for claim 2, got %s", res2.Verdict)
	}

	// Test Case 3: Biographical (Olaudah Equiano)
	claim3 := "Olaudah Equiano a été affranchi en 1766 et a écrit son autobiographie"
	res3, err := pipeline.VerifyClaimStream(ctx, claim3, agents.StreamCallbacks{})
	if err != nil {
		t.Fatalf("Claim 3 failed: %v", err)
	}
	if res3.Verdict != "VERIFIED" {
		t.Errorf("Expected VERIFIED for claim 3, got %s", res3.Verdict)
	}

	// Test Case 4: Unverified / Non-existent (L'Atlantide à Port-Royal en 1650)
	claim4 := "Le navire L'Atlantide a débarqué 1200 personnes à Port-Royal en 1650"
	res4, err := pipeline.VerifyClaimStream(ctx, claim4, agents.StreamCallbacks{})
	if err != nil {
		t.Fatalf("Claim 4 failed: %v", err)
	}
	if res4.Verdict != "UNVERIFIED" {
		t.Errorf("Expected UNVERIFIED for claim 4, got %s", res4.Verdict)
	}
}
