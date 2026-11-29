package agents

import (
	"context"
	"fmt"
	"relateverify/internal/lmstudio"
	"relateverify/internal/store"
	"strings"
	"time"
)

type StepNotification struct {
	Stage   string `json:"stage"`  // "extract", "retrieve", "verify"
	Status  string `json:"status"` // "running", "done", "error"
	Message string `json:"message"`
	Ms      int64  `json:"ms"`
}

type Pipeline struct {
	Store    *store.RelateStore
	LMClient *lmstudio.Client
	Model    string
}

func NewPipeline(s *store.RelateStore, client *lmstudio.Client, model string) *Pipeline {
	if model == "" {
		model = "gemma-4-e4b"
	}
	return &Pipeline{
		Store:    s,
		LMClient: client,
		Model:    model,
	}
}

type StreamCallbacks struct {
	OnStep    func(StepNotification)
	OnGraph   func(*store.GraphNeighborhood)
	OnVerdict func(*store.VerdictResponse)
}

// VerifyClaimStream exécute le pipeline 3-agents avec émission d'événements temps réel SSE
func (p *Pipeline) VerifyClaimStream(ctx context.Context, claim string, cb StreamCallbacks) (*store.VerdictResponse, error) {
	startTime := time.Now()

	// ÉTAPE 1 : Extraction de l'assertion
	if cb.OnStep != nil {
		cb.OnStep(StepNotification{Stage: "extract", Status: "running", Message: "Analyse sémantique et extraction des paramètres historiques...", Ms: 0})
	}
	t0 := time.Now()
	extraction, err := ExtractClaim(ctx, p.LMClient, p.Model, claim)
	if err != nil {
		extraction = extractHeuristic(claim)
	}
	if cb.OnStep != nil {
		cb.OnStep(StepNotification{Stage: "extract", Status: "done", Message: fmt.Sprintf("Type: %s, Navire: %s, Lieu: %s, Période: %d-%d", extraction.QueryType, extraction.Vessel, extraction.Place, extraction.YearMin, extraction.YearMax), Ms: time.Since(t0).Milliseconds()})
	}

	// ÉTAPE 2 : Récupération déterministe dans RelateDB
	if cb.OnStep != nil {
		cb.OnStep(StepNotification{Stage: "retrieve", Status: "running", Message: "Interrogation des index Cypher 25, BM25 et Vectoriels RelateDB...", Ms: time.Since(startTime).Milliseconds()})
	}
	t1 := time.Now()

	var evidenceText strings.Builder
	var vStats *store.VoyageStatsResult
	var traj *store.TrajectoryResult
	var narr *store.NarrativeResult
	var neighborhood *store.GraphNeighborhood

	switch extraction.QueryType {
	case "BIOGRAPHICAL":
		personTarget := extraction.Person
		if personTarget == "" {
			personTarget = claim
		}
		traj, neighborhood, _ = p.Store.VerifyIndividualTrajectory(ctx, personTarget)
		if traj != nil && traj.PersonID != "" {
			evidenceText.WriteString(fmt.Sprintf("Individu [RelateDB: %s]: %s (Rôle: %s, Aliases: %v)\n", traj.PersonID, traj.Name, traj.Role, traj.Aliases))
			for _, arc := range traj.Archives {
				evidenceText.WriteString(fmt.Sprintf("- Archive [RelateDB: %s] (%s, %s): %s\n", arc.ID, arc.Source, arc.Perspective, arc.Content))
			}
		}

	case "QUANTITATIVE":
		vStats, neighborhood, _ = p.Store.VerifyVoyageStatistics(ctx, extraction.Vessel, extraction.Place, extraction.YearMin, extraction.YearMax)
		if vStats != nil && vStats.TotalVoyages > 0 {
			evidenceText.WriteString(fmt.Sprintf("Agrégation Cypher 25 RelateDB : %d expéditions trouvées. Total embarqués: %d, Total débarqués: %d, Mortalité moyenne: %.1f%%\n",
				vStats.TotalVoyages, vStats.TotalEmbarked, vStats.TotalDisembarked, vStats.AvgMortality*100))
			for _, ex := range vStats.Examples {
				evidenceText.WriteString(fmt.Sprintf("- [RelateDB: %s] Navire: %s (%d) -> Débarqué à %s: %d captifs (mortalité: %.1f%%)\n",
					ex.RecordID, ex.Vessel, ex.Year, ex.Place, ex.Disembarked, ex.Mortality*100))
			}
		}

	default: // NARRATIVE
		var emb []float32
		if p.LMClient != nil {
			if vec, err := p.LMClient.CreateEmbedding(ctx, "bge-small-en-v1.5", claim); err == nil {
				emb = vec
			}
		}
		narr, neighborhood, _ = p.Store.HybridNarrativeSearch(ctx, claim, emb)
		if narr != nil && len(narr.Matches) > 0 {
			for _, m := range narr.Matches {
				evidenceText.WriteString(fmt.Sprintf("- [RelateDB: %s] (%s | Perspective: %s | Sim: %.2f) : %s\n",
					m.ID, m.Date, m.Perspective, m.Similarity, m.Excerpt))
			}
		}
	}

	// Émettre le sous-graphe visuel vers Cytoscape.js dès que disponible
	if neighborhood != nil && cb.OnGraph != nil {
		cb.OnGraph(neighborhood)
	}

	if cb.OnStep != nil {
		cb.OnStep(StepNotification{
			Stage:   "retrieve",
			Status:  "done",
			Message: fmt.Sprintf("Graphe traversé : %d nœuds et %d arêtes extraits", len(neighborhood.Nodes), len(neighborhood.Edges)),
			Ms:      time.Since(t1).Milliseconds(),
		})
	}

	// ÉTAPE 3 : Vérification stricte
	if cb.OnStep != nil {
		cb.OnStep(StepNotification{Stage: "verify", Status: "running", Message: "Audit archivistique strict et confrontation des preuves (Température = 0.0)...", Ms: time.Since(startTime).Milliseconds()})
	}
	t2 := time.Now()

	verdict, err := VerifyWithLLM(ctx, p.LMClient, p.Model, claim, evidenceText.String(), vStats, traj, narr, neighborhood, startTime)
	if err != nil {
		verdict = deterministicAudit(claim, vStats, traj, narr, neighborhood, startTime)
	}

	if cb.OnStep != nil {
		cb.OnStep(StepNotification{
			Stage:   "verify",
			Status:  "done",
			Message: fmt.Sprintf("Verdict final : %s (en %d ms)", verdict.Verdict, time.Since(t2).Milliseconds()),
			Ms:      time.Since(t2).Milliseconds(),
		})
	}

	if cb.OnVerdict != nil {
		cb.OnVerdict(verdict)
	}

	return verdict, nil
}
