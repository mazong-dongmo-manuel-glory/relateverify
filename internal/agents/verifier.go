package agents

import (
	"fmt"
	"math"
	"relateverify/internal/store"
	"strconv"
	"strings"
	"time"
)

func samePlace(claimed, archival string) bool {
	c := strings.ToLower(strings.TrimSpace(claimed))
	a := strings.ToLower(strings.TrimSpace(archival))
	if c == "" || a == "" {
		return false
	}
	synonyms := map[string][]string{
		"ouidah":       {"whydah", "ouidah", "juda", "ajuda", "fida"},
		"whydah":       {"whydah", "ouidah", "juda"},
		"cap-français": {"cap français", "cap-français", "cap-francais", "le cap"},
		"cap français": {"cap français", "cap-français", "cap-francais"},
		"la havane":    {"havana", "la havane"},
		"luanda":       {"loanda", "luanda"},
		"salvador":     {"bahia", "salvador"},
		"barbade":      {"barbados", "barbade"},
		"jamaïque":     {"jamaica", "kingston", "black river"},
		"brésil":       {"brazil", "bahia", "pernambuco", "rio"},
	}
	if list, ok := synonyms[c]; ok {
		for _, tok := range list {
			if strings.Contains(a, tok) {
				return true
			}
		}
	}
	return strings.Contains(a, c) || strings.Contains(c, a)
}

// placeMatches compares a claimed place with the archival port and, when the
// claim names a wider area than a port ("Cuba", "Jamaica", "Brazil"), with the
// region and broad region SlaveVoyages assigns to that port. The region test
// is one-way: a claimed port is never confirmed by its region alone.
func placeMatches(claimed, port string, regions ...string) bool {
	if samePlace(claimed, port) {
		return true
	}
	c := strings.ToLower(strings.TrimSpace(claimed))
	switch c {
	case "":
		return false
	case "jamaïque", "jamaique":
		c = "jamaica"
	case "brésil", "bresil":
		c = "brazil"
	case "barbade":
		c = "barbados"
	}
	for _, region := range regions {
		if r := strings.ToLower(strings.TrimSpace(region)); r != "" && strings.Contains(r, c) {
			return true
		}
	}
	return false
}

// AuditGraphEvidence verifies a parsed claim strictly against Relate (.rl) graph query results.
func AuditGraphEvidence(
	ext *store.ExtractionResult,
	vStats *store.VoyageStatsResult,
	traj *store.TrajectoryResult,
	narr *store.NarrativeResult,
	neighborhood *store.GraphNeighborhood,
	cypherQueries []string,
	startTime time.Time,
) *store.VerdictResponse {
	claim := ext.RawClaim
	diff := make([]store.DiffItem, 0)
	var paths []string

	// Case 1: Biographical trajectory
	if traj != nil && traj.PersonID != "" {
		citation := traj.PersonID
		if len(traj.Archives) > 0 {
			citation = traj.Archives[0].ID
		}
		provLabel := "African Names Database (Mixed Commission Court Register)"
		if traj.IsCurated {
			provLabel = "Curated Primary Narrative Record (isCurated=true)"
		}
		diff = append(diff, store.DiffItem{
			Dimension:     "Person & Ethnonym",
			ClaimedValue:  ext.Person,
			ArchivalValue: fmt.Sprintf("%s (%s, ethnonym: %s)", traj.Name, traj.Role, traj.Ethnonym),
			Status:        "MATCH",
			CitationID:    citation,
		})
		if traj.VoyageID > 0 {
			diff = append(diff, store.DiffItem{
				Dimension:     "Linked TASTDB Voyage",
				ClaimedValue:  "Connected vessel",
				ArchivalValue: fmt.Sprintf("Voyage #%d aboard %s", traj.VoyageID, traj.ShipName),
				Status:        "MATCH",
				CitationID:    fmt.Sprintf("voyage_%d", traj.VoyageID),
			})
			paths = append(paths, fmt.Sprintf("(:Person {name:%q})-[:TRAVELED_ON]->(:Voyage {voyageId:%d})<-[:OPERATED_VOYAGE]-(:Vessel {name:%q})", traj.Name, traj.VoyageID, traj.ShipName))
		}
		for _, arc := range traj.Archives {
			paths = append(paths, fmt.Sprintf("(:Person {name:%q})-[:PERSON_DOCUMENTED_IN]->(:ArchiveSource {sourceId:%q})", traj.Name, arc.ID))
		}
		svURL := ""
		if traj.VoyageID > 0 {
			svURL = fmt.Sprintf("https://www.slavevoyages.org/voyage/%d/variables", traj.VoyageID)
		}
		summary := fmt.Sprintf("Verified in Relate [`%s`]: **%s** is documented as *%s* (origin: %s).", citation, traj.Name, traj.Role, traj.Ethnonym)
		if traj.VoyageID > 0 {
			summary += fmt.Sprintf(" Deported/liberated on TASTDB Voyage #%d (%s).", traj.VoyageID, traj.ShipName)
		}
		if len(traj.Archives) > 0 {
			summary += " " + traj.Archives[0].Content
		}
		return &store.VerdictResponse{
			Verdict:         "VERIFIED",
			ArchivalCaveat:  provLabel,
			Summary:         summary,
			DiffTable:       diff,
			GraphPaths:      paths,
			CypherQueries:   cypherQueries,
			SlaveVoyagesURL: svURL,
			Graph:           neighborhood,
			ExecutionMs:     time.Since(startTime).Milliseconds(),
			Timestamp:       time.Now(),
		}
	}

	// Case 2: Quantitative / Ship voyage verification against real TASTDB graph
	if vStats != nil && vStats.TotalVoyages > 0 && len(vStats.Examples) > 0 {
		ex := vStats.Examples[0]
		if ext.YearMin > 1500 {
			bestDist := math.MaxInt32
			for _, cand := range vStats.Examples {
				d := absInt(cand.YearArr - ext.YearMin)
				if d2 := absInt(cand.YearDep - ext.YearMin); d2 < d {
					d = d2
				}
				if d < bestDist {
					bestDist = d
					ex = cand
				}
			}
		}

		cit := fmt.Sprintf("voyage_%d", ex.VoyageID)
		if len(ex.Sources) > 0 {
			cit = fmt.Sprintf("voyage_%d • %s", ex.VoyageID, ex.Sources[0])
		}
		svURL := fmt.Sprintf("https://www.slavevoyages.org/voyage/%d/variables", ex.VoyageID)

		paths = append(paths, fmt.Sprintf("(:Vessel {name:%q})-[:OPERATED_VOYAGE]->(:Voyage {voyageId:%d})-[:DISEMBARKED_AT]->(:Place {name:%q})", ex.Vessel, ex.VoyageID, ex.Place))
		if ex.Captain != "" {
			paths = append(paths, fmt.Sprintf("(:Captain {name:%q})-[:COMMANDED]->(:Voyage {voyageId:%d})", ex.Captain, ex.VoyageID))
		}
		if len(ex.Sources) > 0 {
			paths = append(paths, fmt.Sprintf("(:Voyage {voyageId:%d})-[:DOCUMENTED_IN]->(:ArchiveSource {citation:%q})", ex.VoyageID, ex.Sources[0]))
		}

		matches := 0
		mismatches := 0

		if ext.Vessel != "" {
			diff = append(diff, store.DiffItem{
				Dimension:     "Vessel",
				ClaimedValue:  ext.Vessel,
				ArchivalValue: fmt.Sprintf("%s (%s)", ex.Vessel, ex.Flag),
				Status:        "MATCH",
				CitationID:    cit,
			})
			matches++
		}

		if ext.YearMin > 1500 && ext.YearMin == ext.YearMax {
			yrArch := fmt.Sprintf("%d (dep) – %d (arr)", ex.YearDep, ex.YearArr)
			if ex.YearDep == ex.YearArr {
				yrArch = strconv.Itoa(ex.YearArr)
			}
			st := "MISMATCH"
			if absInt(ext.YearMin-ex.YearDep) <= 1 || absInt(ext.YearMin-ex.YearArr) <= 1 {
				st = "MATCH"
				matches++
			} else {
				mismatches++
			}
			diff = append(diff, store.DiffItem{
				Dimension:     "Voyage Year",
				ClaimedValue:  strconv.Itoa(ext.YearMin),
				ArchivalValue: yrArch,
				Status:        st,
				CitationID:    cit,
			})
		}

		if ext.EmbarkPlace != "" {
			st := "MISMATCH"
			if placeMatches(ext.EmbarkPlace, ex.EmbarkPlace, ex.EmbarkRegion) {
				st = "MATCH"
				matches++
			} else {
				mismatches++
			}
			diff = append(diff, store.DiffItem{
				Dimension:     "Embarkation Port",
				ClaimedValue:  ext.EmbarkPlace,
				ArchivalValue: ex.EmbarkPlace,
				Status:        st,
				CitationID:    cit,
			})
		}

		if ext.Place != "" {
			st := "MISMATCH"
			if placeMatches(ext.Place, ex.Place, ex.Region, ex.BroadRegion) {
				st = "MATCH"
				matches++
			} else {
				mismatches++
			}
			diff = append(diff, store.DiffItem{
				Dimension:     "Disembarkation Port",
				ClaimedValue:  ext.Place,
				ArchivalValue: ex.Place,
				Status:        st,
				CitationID:    cit,
			})
		}

		if ext.Captain != "" {
			st := "MISMATCH"
			archCapt := strings.ToLower(ex.Captain)
			for _, tok := range strings.Fields(strings.ToLower(ext.Captain)) {
				if len(tok) >= 4 && tok != "de" && tok != "la" && strings.Contains(archCapt, tok) {
					st = "MATCH"
					break
				}
			}
			if st == "MATCH" {
				matches++
			} else {
				mismatches++
			}
			diff = append(diff, store.DiffItem{
				Dimension:     "Captain",
				ClaimedValue:  ext.Captain,
				ArchivalValue: ex.Captain,
				Status:        st,
				CitationID:    cit,
			})
		}

		if ext.ClaimedNum > 0 {
			impTag := "recorded in register"
			if ex.DisembarkedImputedOnly {
				impTag = "historian-imputed SLAMIMP (no raw customs count)"
			}
			archVal := fmt.Sprintf("%d disembarked / %d embarked (%s)", ex.Disembarked, ex.Embarked, impTag)
			st := "MISMATCH"
			if absInt(ext.ClaimedNum-ex.Disembarked) <= 5 || absInt(ext.ClaimedNum-ex.Embarked) <= 5 ||
				(ex.DisembarkedRecorded > 0 && absInt(ext.ClaimedNum-ex.DisembarkedRecorded) <= 5) {
				st = "MATCH"
				matches++
			} else {
				mismatches++
			}
			diff = append(diff, store.DiffItem{
				Dimension:     "Captives Count",
				ClaimedValue:  strconv.Itoa(ext.ClaimedNum),
				ArchivalValue: archVal,
				Status:        st,
				CitationID:    cit,
			})
		}

		verdict := "VERIFIED"
		if mismatches > 0 && matches > 0 {
			if mismatches >= 2 && matches <= 1 {
				verdict = "CONTRADICTED"
			} else {
				verdict = "PARTIALLY_VERIFIED"
			}
		} else if mismatches > 0 {
			verdict = "CONTRADICTED"
		}

		caveat := fmt.Sprintf("Primary sources on TASTDB Voyage #%d: %s.", ex.VoyageID, strings.Join(ex.Sources, "; "))
		if ex.EmbarkedImputedOnly || ex.DisembarkedImputedOnly {
			caveat += " Note: captive totals rely on TASTDB demographic imputation (SLAXIMP/SLAMIMP) because colonial port registers omitted raw counts."
		} else {
			caveat += " Both raw colonial register counts (TSLAVESD/SLAARRIV) and standardized TASTDB totals are present."
		}
		if len(ex.LiberatedNames) > 0 {
			caveat += fmt.Sprintf(" Named liberated Africans linked via [:TRAVELED_ON]: %s.", strings.Join(ex.LiberatedNames, ", "))
		}

		summary := fmt.Sprintf("[Relate: voyage_%d] Vessel %s (%s, Capt. %s, %d–%d): embarked %d captives at %s, disembarked %d at %s (outcome: %s).",
			ex.VoyageID, ex.Vessel, ex.Flag, ex.Captain, ex.YearDep, ex.YearArr, ex.Embarked, ex.EmbarkPlace, ex.Disembarked, ex.Place, ex.Fate)
		if verdict == "PARTIALLY_VERIFIED" {
			summary = "Partially verified — some attributes match TASTDB, others contradict the archival graph. " + summary
		} else if verdict == "CONTRADICTED" {
			summary = "Contradicted by the TASTDB archival graph. " + summary
		}

		return &store.VerdictResponse{
			Verdict:         verdict,
			ArchivalCaveat:  caveat,
			Summary:         summary,
			DiffTable:       diff,
			GraphPaths:      paths,
			CypherQueries:   cypherQueries,
			SlaveVoyagesURL: svURL,
			Graph:           neighborhood,
			ExecutionMs:     time.Since(startTime).Milliseconds(),
			Timestamp:       time.Now(),
		}
	}

	// Case 3: Narrative / methodological match
	if narr != nil && len(narr.Matches) > 0 {
		best := narr.Matches[0]
		diff = append(diff, store.DiffItem{
			Dimension:     "Archival & Methodological Evidence",
			ClaimedValue:  claim,
			ArchivalValue: best.Title,
			Status:        "MATCH",
			CitationID:    best.ID,
		})
		paths = append(paths, fmt.Sprintf("(:ArchiveSource {sourceId:%q, perspective:%q})", best.ID, best.Perspective))
		curTag := ""
		if best.IsCurated {
			curTag = " (curated scholarly synthesis)"
		}
		return &store.VerdictResponse{
			Verdict:        "VERIFIED",
			ArchivalCaveat: fmt.Sprintf("Perspective: %s • Corpus: %s%s", best.Perspective, best.Source, curTag),
			Summary:        fmt.Sprintf("[Relate: %s] %s — %s", best.ID, best.Title, best.Excerpt),
			DiffTable:      diff,
			GraphPaths:     paths,
			CypherQueries:  cypherQueries,
			Graph:          neighborhood,
			ExecutionMs:    time.Since(startTime).Milliseconds(),
			Timestamp:      time.Now(),
		}
	}

	// Case 4: Unverified (refusal to hallucinate)
	diff = append(diff, store.DiffItem{
		Dimension:     "Archival Attestation",
		ClaimedValue:  claim,
		ArchivalValue: "NO MATCH IN RELATE GRAPH (36,108 TASTDB voyages + 67,463 named individuals)",
		Status:        "MISSING",
		CitationID:    "N/A",
	})
	return &store.VerdictResponse{
		Verdict:        "UNVERIFIED",
		ArchivalCaveat: "Zero matching voyages, vessels, persons, or primary sources found in Relate. Refusing to extrapolate.",
		Summary:        "Unverified: no primary register or connected path in the embedded Relate database corroborates this claim.",
		DiffTable:      diff,
		CypherQueries:  cypherQueries,
		Graph:          neighborhood,
		ExecutionMs:    time.Since(startTime).Milliseconds(),
		Timestamp:      time.Now(),
	}
}

func absInt(x int) int {
	if x < 0 {
		return -x
	}
	return x
}
