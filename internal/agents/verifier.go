package agents

import (
	"context"
	"encoding/json"
	"fmt"
	"regexp"
	"relateverify/internal/lmstudio"
	"relateverify/internal/store"
	"strconv"
	"strings"
	"time"
)

const verifierSystemPrompt = `Tu es un auditeur archivistique rigoureux spécialisé dans l'histoire de l'esclavage.
Vérifie l'assertion utilisateur UNIQUEMENT à partir du bloc [PREUVES_RELATEDB] fourni.

RÈGLES IMPÉRATIVES :
1. Interdiction absolue d'utiliser tes connaissances générales. Si une information n'est pas dans [PREUVES_RELATEDB], indique "NON DOCUMENTÉ".
2. Cite l'identifiant exact à chaque affirmation sous la forme [RelateDB: ID].
3. Mentionne la nature de la source (ex: registre colonial vs récit personnel) si un biais ou une sous-estimation est possible.
4. Remplis le tableau "diff_table" en comparant chaque élément affirmé par l'utilisateur face à la valeur trouvée dans RelateDB.
5. Valeurs autorisées pour "verdict" : "VERIFIED", "PARTIALLY_VERIFIED", "CONTRADICTED", "UNVERIFIED".
6. Réponds UNIQUEMENT avec le JSON valide demandé.`

// VerifyWithLLM exécute l'Agent 3 (Audit strict via LM Studio ou repli déterministe)
func VerifyWithLLM(ctx context.Context, client *lmstudio.Client, model string, claim string, evidenceText string, vStats *store.VoyageStatsResult, traj *store.TrajectoryResult, narr *store.NarrativeResult, neighborhood *store.GraphNeighborhood, startTime time.Time) (*store.VerdictResponse, error) {
	available, _ := client.IsAvailable(ctx)
	if available {
		userMessage := fmt.Sprintf("Assertion utilisateur : \"%s\"\n\n[PREUVES_RELATEDB]\n%s", claim, evidenceText)
		messages := []lmstudio.ChatMessage{
			{Role: "system", Content: verifierSystemPrompt},
			{Role: "user", Content: userMessage},
		}

		response, err := client.CreateChatCompletion(ctx, model, messages, 0.0)
		if err == nil {
			var verdict store.VerdictResponse
			cleaned := cleanJSONOutput(response)
			if err := json.Unmarshal([]byte(cleaned), &verdict); err == nil && verdict.Verdict != "" {
				verdict.Graph = neighborhood
				verdict.ExecutionMs = time.Since(startTime).Milliseconds()
				verdict.Timestamp = time.Now()
				return &verdict, nil
			}
		}
	}

	// Repli déterministe d'audit archivistique
	return deterministicAudit(claim, vStats, traj, narr, neighborhood, startTime), nil
}

func deterministicAudit(claim string, vStats *store.VoyageStatsResult, traj *store.TrajectoryResult, narr *store.NarrativeResult, neighborhood *store.GraphNeighborhood, startTime time.Time) *store.VerdictResponse {
	claimLower := strings.ToLower(claim)
	diffTable := make([]store.DiffItem, 0)

	// Cas 1 : Trajectoire biographique trouvée
	if traj != nil && traj.PersonID != "" {
		citation := traj.PersonID
		if len(traj.Archives) > 0 {
			citation = traj.Archives[0].ID
		}

		diffTable = append(diffTable, store.DiffItem{
			Dimension:     "Identité & Statut",
			ClaimedValue:  traj.Name,
			ArchivalValue: fmt.Sprintf("%s (%s, ethnonyme: %s)", traj.Name, traj.Role, strings.Join(traj.Aliases, ", ")),
			Status:        "MATCH",
			CitationID:    citation,
		})

		verdict := "VERIFIED"
		summary := fmt.Sprintf("La trajectoire historique de %s est attestée dans les archives [RelateDB: %s]. Les sources documentent son rôle comme %s.", traj.Name, citation, traj.Role)
		caveat := "Récit archivé avec recoupement de correspondances historiques et témoignages d'époque."

		return &store.VerdictResponse{
			Verdict:        verdict,
			ArchivalCaveat: caveat,
			Summary:        summary,
			DiffTable:      diffTable,
			Graph:          neighborhood,
			ExecutionMs:    time.Since(startTime).Milliseconds(),
			Timestamp:      time.Now(),
		}
	}

	// Cas 2 : Données statistiques de voyages
	if vStats != nil && vStats.TotalVoyages > 0 {
		ex := vStats.Examples[0]
		citation := ex.RecordID
		if citation == "" {
			citation = "SlaveVoyages_Database"
		}

		// Vérification du port de débarquement
		claimedPlace := "Non spécifié"
		for _, p := range []string{"barbade", "cap-français", "la havane", "salvador", "kingston", "charleston", "martinique"} {
			if strings.Contains(claimLower, p) {
				claimedPlace = strings.Title(p)
				break
			}
		}

		placeStatus := "MATCH"
		if claimedPlace != "Non spécifié" && !strings.Contains(strings.ToLower(ex.Place), strings.ToLower(claimedPlace)) {
			placeStatus = "MISMATCH"
		}

		diffTable = append(diffTable, store.DiffItem{
			Dimension:     "Port de débarquement",
			ClaimedValue:  claimedPlace,
			ArchivalValue: ex.Place,
			Status:        placeStatus,
			CitationID:    citation,
		})

		// Vérification de la date
		reYear := regexp.MustCompile(`\b(1[5-9]\d\d)\b`)
		claimedYear := ""
		if match := reYear.FindStringSubmatch(claim); len(match) == 2 {
			claimedYear = match[1]
		}
		yearStatus := "MATCH"
		if claimedYear != "" {
			yInt, _ := strconv.Atoi(claimedYear)
			if yInt != ex.Year {
				yearStatus = "MISMATCH"
			}
		}

		diffTable = append(diffTable, store.DiffItem{
			Dimension:     "Année de l'expédition",
			ClaimedValue:  claimedYear,
			ArchivalValue: strconv.Itoa(ex.Year),
			Status:        yearStatus,
			CitationID:    citation,
		})

		// Vérification du nombre de captifs
		reCountKeyword := regexp.MustCompile(`\b(\d{1,4})\s*(?:captifs|esclaves|personnes|débarqués)\b`)
		claimedCount := ""
		if match := reCountKeyword.FindStringSubmatch(claim); len(match) == 2 {
			claimedCount = match[1]
		} else {
			// Recherche d'un nombre différent de l'année
			reAllNumbers := regexp.MustCompile(`\b(\d{1,4})\b`)
			for _, num := range reAllNumbers.FindAllString(claim, -1) {
				if num != claimedYear {
					claimedCount = num
					break
				}
			}
		}

		countStatus := "MATCH"
		if claimedCount != "" {
			cInt, _ := strconv.Atoi(claimedCount)
			if cInt != ex.Disembarked && cInt != vStats.TotalDisembarked {
				countStatus = "MISMATCH"
			}
		} else {
			claimedCount = "Non précisé"
		}

		diffTable = append(diffTable, store.DiffItem{
			Dimension:     "Nombre de captifs débarqués",
			ClaimedValue:  claimedCount,
			ArchivalValue: fmt.Sprintf("%d captifs", ex.Disembarked),
			Status:        countStatus,
			CitationID:    citation,
		})

		// Calcul du verdict
		verdict := "VERIFIED"
		hasMismatch := false
		for _, d := range diffTable {
			if d.Status == "MISMATCH" {
				hasMismatch = true
			}
		}

		if hasMismatch {
			verdict = "CONTRADICTED"
		}

		// Caveat archivistique
		caveat := "Source administrative coloniale : les registres officiels d'armement peuvent comporter des sous-déclarations fiscales ou de contrebande."
		summary := fmt.Sprintf("Selon le registre [RelateDB: %s], le navire %s en %d a débarqué %d captifs à %s avec un taux de mortalité en mer de %.1f%%.", citation, ex.Vessel, ex.Year, ex.Disembarked, ex.Place, ex.Mortality*100)

		if verdict == "CONTRADICTED" {
			summary = fmt.Sprintf("Preuve contradictoire identifiée dans l'archive [RelateDB: %s] : le navire %s a débarqué à %s (%d captifs) et non pas selon les affirmations de la requête.", citation, ex.Vessel, ex.Place, ex.Disembarked)
		}

		return &store.VerdictResponse{
			Verdict:        verdict,
			ArchivalCaveat: caveat,
			Summary:        summary,
			DiffTable:      diffTable,
			Graph:          neighborhood,
			ExecutionMs:    time.Since(startTime).Milliseconds(),
			Timestamp:      time.Now(),
		}
	}

	// Cas 3 : Recherche narrative / thématique
	if narr != nil && len(narr.Matches) > 0 && narr.Matches[0].Similarity > 0.15 {
		best := narr.Matches[0]
		verdict := "PARTIALLY_VERIFIED"
		if best.Similarity > 0.4 {
			verdict = "VERIFIED"
		}

		diffTable = append(diffTable, store.DiffItem{
			Dimension:     "Contexte documentaire",
			ClaimedValue:  claim,
			ArchivalValue: best.Title,
			Status:        "MATCH",
			CitationID:    best.ID,
		})

		caveat := fmt.Sprintf("Perspective : %s. Document issu du fonds %s.", best.Perspective, best.Source)
		summary := fmt.Sprintf("Archive correspondante identifiée [RelateDB: %s] (%s) : %s", best.ID, best.Date, best.Excerpt)

		return &store.VerdictResponse{
			Verdict:        verdict,
			ArchivalCaveat: caveat,
			Summary:        summary,
			DiffTable:      diffTable,
			Graph:          neighborhood,
			ExecutionMs:    time.Since(startTime).Milliseconds(),
			Timestamp:      time.Now(),
		}
	}

	// Cas 4 : Non documenté dans RelateDB (refus d'hallucination)
	diffTable = append(diffTable, store.DiffItem{
		Dimension:     "Attestation archivistique",
		ClaimedValue:  claim,
		ArchivalValue: "AUCUNE MENTION DANS LE CORPUS RELATEDB",
		Status:        "MISSING",
		CitationID:    "N/A",
	})

	return &store.VerdictResponse{
		Verdict:        "UNVERIFIED",
		ArchivalCaveat: "Absence de corroboration dans les fonds SlaveVoyages, Enslaved.org et récits d'époque intégrés.",
		Summary:        "Aucune trace archivistique ou registre de voyage ne confirme cette assertion dans la base de données souveraine RelateDB.",
		DiffTable:      diffTable,
		Graph:          neighborhood,
		ExecutionMs:    time.Since(startTime).Milliseconds(),
		Timestamp:      time.Now(),
	}
}
