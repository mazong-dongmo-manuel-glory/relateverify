package store

import (
	"context"
	"fmt"
	"sort"
	"strings"
)

// Cytoscape node colors as specified in section 7.2 of the blueprint
const (
	ColorPerson          = "#F59E0B" // Ambre
	ColorVessel          = "#06B6D4" // Cyan
	ColorVoyage          = "#3B82F6" // Bleu
	ColorHistoricalPlace = "#6366F1" // Indigo
	ColorModernCountry   = "#8B5CF6" // Violet
	ColorArchiveRecord   = "#10B981" // Émeraude
)

// VerifyVoyageStatistics exécute l'Outil 1 (Voie Quantitative)
func (s *RelateStore) VerifyVoyageStatistics(ctx context.Context, vessel, place string, yearMin, yearMax int) (*VoyageStatsResult, *GraphNeighborhood, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	vesselLower := strings.ToLower(strings.TrimSpace(vessel))
	placeLower := strings.ToLower(strings.TrimSpace(place))

	// Première tentative : filtrer avec la plage d'années
	matchedVoyages, matchedVessels, matchedPlaces, matchedRecords := s.findVoyages(vesselLower, placeLower, yearMin, yearMax)

	// Deuxième tentative : si un navire précis est cherché mais non trouvé sur cette année,
	// rechercher sur toutes les années pour détecter les contradictions de date (ex: 1792 vs 1717)
	if len(matchedVoyages) == 0 && vesselLower != "" {
		matchedVoyages, matchedVessels, matchedPlaces, matchedRecords = s.findVoyages(vesselLower, "", 1500, 1900)
	}

	result := &VoyageStatsResult{
		SampleRecordIDs: make([]string, 0),
		Examples:        make([]VoyageExample, 0),
	}
	neighborhood := &GraphNeighborhood{
		Nodes: make([]GraphNode, 0),
		Edges: make([]GraphEdge, 0),
	}
	seenNodes := make(map[string]bool)
	seenEdges := make(map[string]bool)

	result.TotalVoyages = len(matchedVoyages)
	mortalitySum := 0.0

	for i, vy := range matchedVoyages {
		result.TotalEmbarked += vy.EmbarkedCount
		result.TotalDisembarked += vy.DisembarkedCount
		mortalitySum += vy.MortalityRate

		vName := "Inconnu"
		if i < len(matchedVessels) && matchedVessels[i] != nil {
			vName = matchedVessels[i].Name
		}
		pName := "Non spécifié"
		if i < len(matchedPlaces) && matchedPlaces[i] != nil {
			pName = matchedPlaces[i].Name
		}
		rID := ""
		if i < len(matchedRecords) && matchedRecords[i] != nil {
			rID = matchedRecords[i].ID
		}

		if len(result.Examples) < 5 {
			result.Examples = append(result.Examples, VoyageExample{
				Vessel:      vName,
				Year:        vy.YearStart,
				Place:       pName,
				Disembarked: vy.DisembarkedCount,
				Mortality:   vy.MortalityRate,
				RecordID:    rID,
			})
		}
		if rID != "" && len(result.SampleRecordIDs) < 5 {
			result.SampleRecordIDs = append(result.SampleRecordIDs, rID)
		}

		// Construire le sous-graphe visuel (limité aux 8 premiers voyages)
		if i < 8 {
			s.addVoyageToNeighborhood(vy, neighborhood, seenNodes, seenEdges)
		}
	}

	if result.TotalVoyages > 0 {
		result.AvgMortality = mortalitySum / float64(result.TotalVoyages)
	}

	return result, neighborhood, nil
}

func (s *RelateStore) findVoyages(vesselLower, placeLower string, yearMin, yearMax int) ([]*Voyage, []*Vessel, []*HistoricalPlace, []*ArchiveRecord) {
	if yearMin <= 0 {
		yearMin = 1500
	}
	if yearMax <= 0 {
		yearMax = 1900
	}

	var matchedVoyages []*Voyage
	var matchedVessels []*Vessel
	var matchedPlaces []*HistoricalPlace
	var matchedRecords []*ArchiveRecord

	for _, vy := range s.Voyages {
		if vy.YearStart < yearMin || vy.YearStart > yearMax {
			continue
		}

		// Trouver le navire lié
		var v *Vessel
		for _, rel := range s.InEdges[vy.ID] {
			if rel.Type == "OPERATED_VOYAGE" {
				if ves, ok := s.Vessels[rel.SourceID]; ok {
					v = ves
					break
				}
			}
		}

		if vesselLower != "" {
			if v == nil {
				continue
			}
			matchVessel := strings.Contains(strings.ToLower(v.Name), vesselLower) || strings.Contains(vesselLower, strings.ToLower(v.Name))
			for _, al := range v.Aliases {
				if strings.Contains(strings.ToLower(al), vesselLower) || strings.Contains(vesselLower, strings.ToLower(al)) {
					matchVessel = true
					break
				}
			}
			if !matchVessel {
				continue
			}
		}

		// Trouver les lieux liés (débarquement ou embarquement)
		var disembarkedPlace *HistoricalPlace
		var embarkedPlace *HistoricalPlace
		var modernC *ModernCountry

		for _, rel := range s.OutEdges[vy.ID] {
			if rel.Type == "DISEMBARKED_AT" {
				if pl, ok := s.HistoricalPlaces[rel.TargetID]; ok {
					disembarkedPlace = pl
					for _, relP := range s.OutEdges[pl.ID] {
						if relP.Type == "CORRESPONDS_TO" {
							if mc, ok := s.ModernCountries[relP.TargetID]; ok {
								modernC = mc
								break
							}
						}
					}
				}
			} else if rel.Type == "EMBARKED_AT" {
				if pl, ok := s.HistoricalPlaces[rel.TargetID]; ok {
					embarkedPlace = pl
				}
			}
		}

		if placeLower != "" {
			matchPlace := false
			// Vérification sur le lieu de débarquement
			if disembarkedPlace != nil {
				if strings.Contains(strings.ToLower(disembarkedPlace.Name), placeLower) || strings.Contains(placeLower, strings.ToLower(disembarkedPlace.Name)) {
					matchPlace = true
				}
				for _, al := range disembarkedPlace.Aliases {
					if strings.Contains(strings.ToLower(al), placeLower) || strings.Contains(placeLower, strings.ToLower(al)) {
						matchPlace = true
						break
					}
				}
			}
			// Vérification sur le lieu d'embarquement
			if !matchPlace && embarkedPlace != nil {
				if strings.Contains(strings.ToLower(embarkedPlace.Name), placeLower) || strings.Contains(placeLower, strings.ToLower(embarkedPlace.Name)) {
					matchPlace = true
				}
				for _, al := range embarkedPlace.Aliases {
					if strings.Contains(strings.ToLower(al), placeLower) || strings.Contains(placeLower, strings.ToLower(al)) {
						matchPlace = true
						break
					}
				}
			}
			// Vérification sur le pays moderne
			if !matchPlace && modernC != nil && (strings.Contains(strings.ToLower(modernC.Name), placeLower) || strings.Contains(placeLower, strings.ToLower(modernC.Name))) {
				matchPlace = true
			}
			if !matchPlace {
				continue
			}
		}

		// Trouver l'archive associée
		var rec *ArchiveRecord
		for _, rel := range s.OutEdges[vy.ID] {
			if rel.Type == "DOCUMENTED_IN" {
				if ar, ok := s.ArchiveRecords[rel.TargetID]; ok {
					rec = ar
					break
				}
			}
		}

		matchedVoyages = append(matchedVoyages, vy)
		if v != nil {
			matchedVessels = append(matchedVessels, v)
		}
		if disembarkedPlace != nil {
			matchedPlaces = append(matchedPlaces, disembarkedPlace)
		} else if embarkedPlace != nil {
			matchedPlaces = append(matchedPlaces, embarkedPlace)
		}
		if rec != nil {
			matchedRecords = append(matchedRecords, rec)
		}
	}

	return matchedVoyages, matchedVessels, matchedPlaces, matchedRecords
}

// VerifyIndividualTrajectory exécute l'Outil 2 (Voie Biographique & Généalogique)
func (s *RelateStore) VerifyIndividualTrajectory(ctx context.Context, personName string) (*TrajectoryResult, *GraphNeighborhood, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	search := strings.ToLower(strings.TrimSpace(personName))
	var bestPerson *Person

	// 1. Recherche par index plein texte ou correspondance directe
	for _, p := range s.Persons {
		if strings.Contains(strings.ToLower(p.CanonicalName), search) {
			bestPerson = p
			break
		}
		for _, al := range p.Aliases {
			if strings.Contains(strings.ToLower(al), search) {
				bestPerson = p
				break
			}
		}
		if bestPerson != nil {
			break
		}
	}

	if bestPerson == nil {
		// Recherche par tokens
		tokens := tokenize(search)
		candidateScores := make(map[string]int)
		for _, t := range tokens {
			for _, id := range s.FtsEntity[t] {
				candidateScores[id]++
			}
		}
		var topID string
		maxScore := 0
		for id, score := range candidateScores {
			if score > maxScore {
				maxScore = score
				topID = id
			}
		}
		if topID != "" {
			bestPerson = s.Persons[topID]
		}
	}

	if bestPerson == nil {
		return nil, &GraphNeighborhood{}, nil
	}

	result := &TrajectoryResult{
		PersonID:    bestPerson.ID,
		Name:        bestPerson.CanonicalName,
		Aliases:     bestPerson.Aliases,
		Role:        bestPerson.Role,
		Connections: make([]TrajectoryConnection, 0),
		Archives:    make([]TrajectoryArchive, 0),
	}

	neighborhood := &GraphNeighborhood{
		Nodes: make([]GraphNode, 0),
		Edges: make([]GraphEdge, 0),
	}
	seenNodes := make(map[string]bool)
	seenEdges := make(map[string]bool)

	// Ajouter le nœud central Personne
	s.addNodeToGraph(neighborhood, seenNodes, GraphNode{
		Data: GraphNodeData{
			ID:    bestPerson.ID,
			Label: "Person",
			Name:  bestPerson.CanonicalName,
			Color: ColorPerson,
			Details: map[string]interface{}{
				"role":            bestPerson.Role,
				"origin_ethnonym": bestPerson.OriginEthnonym,
				"birth_year_est":  bestPerson.BirthYearEst,
				"aliases":         bestPerson.Aliases,
			},
		},
	})

	// Parcourir les arêtes sortantes
	for _, rel := range s.OutEdges[bestPerson.ID] {
		targetNode := s.lookupNode(rel.TargetID)
		if targetNode != nil {
			s.addNodeToGraph(neighborhood, seenNodes, *targetNode)
			s.addEdgeToGraph(neighborhood, seenEdges, GraphEdge{
				Data: GraphEdgeData{
					ID:         rel.ID,
					Source:     rel.SourceID,
					Target:     rel.TargetID,
					Label:      rel.Type,
					Properties: rel.Properties,
				},
			})

			result.Connections = append(result.Connections, TrajectoryConnection{
				Rel:    rel.Type,
				Props:  rel.Properties,
				Target: targetNode.Data.Details,
			})
		}

		if rel.Type == "DOCUMENTED_IN" {
			if ar, ok := s.ArchiveRecords[rel.TargetID]; ok {
				result.Archives = append(result.Archives, TrajectoryArchive{
					ID:          ar.ID,
					Source:      ar.SourceDB,
					Date:        ar.Date,
					Perspective: ar.Perspective,
					Content:     ar.Content,
				})
			}
		}
	}

	// Parcourir les arêtes entrantes (ex: ENSLAVED_BY, FREED_BY)
	for _, rel := range s.InEdges[bestPerson.ID] {
		sourceNode := s.lookupNode(rel.SourceID)
		if sourceNode != nil {
			s.addNodeToGraph(neighborhood, seenNodes, *sourceNode)
			s.addEdgeToGraph(neighborhood, seenEdges, GraphEdge{
				Data: GraphEdgeData{
					ID:         rel.ID,
					Source:     rel.SourceID,
					Target:     rel.TargetID,
					Label:      rel.Type,
					Properties: rel.Properties,
				},
			})

			result.Connections = append(result.Connections, TrajectoryConnection{
				Rel:    rel.Type,
				Props:  rel.Properties,
				Target: sourceNode.Data.Details,
			})
		}
	}

	return result, neighborhood, nil
}

// HybridNarrativeSearch exécute l'Outil 3 (Voie Sémantique + Lexicale)
func (s *RelateStore) HybridNarrativeSearch(ctx context.Context, queryText string, embedding []float32) (*NarrativeResult, *GraphNeighborhood, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	type scoredArchive struct {
		ar         *ArchiveRecord
		similarity float64
	}

	var candidates []scoredArchive
	queryTokens := tokenize(queryText)

	for id, ar := range s.ArchiveRecords {
		var sim float64
		if len(embedding) == VectorDim && len(s.VectorIndex[id]) == VectorDim {
			sim = cosineSimilarity(embedding, s.VectorIndex[id])
		} else {
			// Score de repli lexical BM25
			matches := 0
			contentLower := strings.ToLower(fmt.Sprintf("%s %s", ar.Title, ar.Content))
			for _, t := range queryTokens {
				if strings.Contains(contentLower, t) {
					matches++
				}
			}
			if len(queryTokens) > 0 {
				sim = float64(matches) / float64(len(queryTokens))
			}
		}

		if sim > 0.05 || len(candidates) < 5 {
			candidates = append(candidates, scoredArchive{ar: ar, similarity: sim})
		}
	}

	sort.Slice(candidates, func(i, j int) bool {
		return candidates[i].similarity > candidates[j].similarity
	})

	limit := 5
	if len(candidates) < limit {
		limit = len(candidates)
	}

	result := &NarrativeResult{
		Matches: make([]NarrativeMatch, 0, limit),
	}
	neighborhood := &GraphNeighborhood{
		Nodes: make([]GraphNode, 0),
		Edges: make([]GraphEdge, 0),
	}
	seenNodes := make(map[string]bool)
	seenEdges := make(map[string]bool)

	for i := 0; i < limit; i++ {
		c := candidates[i]
		ar := c.ar

		linkedEntities := make([]map[string]interface{}, 0)

		// Ajouter l'archive au graphe
		s.addNodeToGraph(neighborhood, seenNodes, GraphNode{
			Data: GraphNodeData{
				ID:          ar.ID,
				Label:       "ArchiveRecord",
				Name:        ar.Title,
				Color:       ColorArchiveRecord,
				Perspective: ar.Perspective,
				Details: map[string]interface{}{
					"source_db":    ar.SourceDB,
					"call_number":  ar.CallNumber,
					"date":         ar.Date,
					"year":         ar.Year,
					"perspective":  ar.Perspective,
					"content":      ar.Content,
					"similarity":   fmt.Sprintf("%.3f", c.similarity),
				},
			},
		})

		// Trouver les entités reliées à cette archive
		for _, rel := range s.InEdges[ar.ID] {
			if rel.Type == "DOCUMENTED_IN" {
				entityNode := s.lookupNode(rel.SourceID)
				if entityNode != nil {
					s.addNodeToGraph(neighborhood, seenNodes, *entityNode)
					s.addEdgeToGraph(neighborhood, seenEdges, GraphEdge{
						Data: GraphEdgeData{
							ID:     rel.ID,
							Source: rel.SourceID,
							Target: rel.TargetID,
							Label:  rel.Type,
						},
					})
					linkedEntities = append(linkedEntities, map[string]interface{}{
						"labels": []string{entityNode.Data.Label},
						"props":  entityNode.Data.Details,
					})
				}
			}
		}

		result.Matches = append(result.Matches, NarrativeMatch{
			ID:             ar.ID,
			Source:         ar.SourceDB,
			Date:           ar.Date,
			Perspective:    ar.Perspective,
			Title:          ar.Title,
			Excerpt:        ar.Content,
			Similarity:     c.similarity,
			LinkedEntities: linkedEntities,
		})
	}

	return result, neighborhood, nil
}

// GetGraphNeighborhood exécute l'Outil 4 (Expansion Visuelle Interactive pour Cytoscape.js)
func (s *RelateStore) GetGraphNeighborhood(ctx context.Context, nodeID string, limit int) (*GraphNeighborhood, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	if limit <= 0 {
		limit = 25
	}

	neighborhood := &GraphNeighborhood{
		Nodes: make([]GraphNode, 0),
		Edges: make([]GraphEdge, 0),
	}
	seenNodes := make(map[string]bool)
	seenEdges := make(map[string]bool)

	centerNode := s.lookupNode(nodeID)
	if centerNode == nil {
		return neighborhood, nil
	}
	s.addNodeToGraph(neighborhood, seenNodes, *centerNode)

	edgeCount := 0

	// Arêtes sortantes
	for _, rel := range s.OutEdges[nodeID] {
		if edgeCount >= limit {
			break
		}
		target := s.lookupNode(rel.TargetID)
		if target != nil {
			s.addNodeToGraph(neighborhood, seenNodes, *target)
			s.addEdgeToGraph(neighborhood, seenEdges, GraphEdge{
				Data: GraphEdgeData{
					ID:         rel.ID,
					Source:     rel.SourceID,
					Target:     rel.TargetID,
					Label:      rel.Type,
					Properties: rel.Properties,
				},
			})
			edgeCount++
		}
	}

	// Arêtes entrantes
	for _, rel := range s.InEdges[nodeID] {
		if edgeCount >= limit {
			break
		}
		source := s.lookupNode(rel.SourceID)
		if source != nil {
			s.addNodeToGraph(neighborhood, seenNodes, *source)
			s.addEdgeToGraph(neighborhood, seenEdges, GraphEdge{
				Data: GraphEdgeData{
					ID:         rel.ID,
					Source:     rel.SourceID,
					Target:     rel.TargetID,
					Label:      rel.Type,
					Properties: rel.Properties,
				},
			})
			edgeCount++
		}
	}

	return neighborhood, nil
}

// Helpers internes pour graphes

func (s *RelateStore) lookupNode(id string) *GraphNode {
	if p, ok := s.Persons[id]; ok {
		return &GraphNode{
			Data: GraphNodeData{
				ID:    p.ID,
				Label: "Person",
				Name:  p.CanonicalName,
				Color: ColorPerson,
				Details: map[string]interface{}{
					"role":            p.Role,
					"origin_ethnonym": p.OriginEthnonym,
					"birth_year_est":  p.BirthYearEst,
					"aliases":         p.Aliases,
				},
			},
		}
	}
	if v, ok := s.Vessels[id]; ok {
		return &GraphNode{
			Data: GraphNodeData{
				ID:    v.ID,
				Label: "Vessel",
				Name:  v.Name,
				Color: ColorVessel,
				Details: map[string]interface{}{
					"rig_type": v.RigType,
					"tonnage":  v.Tonnage,
					"flag":     v.Flag,
					"aliases":  v.Aliases,
				},
			},
		}
	}
	if vy, ok := s.Voyages[id]; ok {
		return &GraphNode{
			Data: GraphNodeData{
				ID:    vy.ID,
				Label: "Voyage",
				Name:  fmt.Sprintf("Voyage %s (%d)", vy.ID, vy.YearStart),
				Color: ColorVoyage,
				Details: map[string]interface{}{
					"year_start":        vy.YearStart,
					"year_end":          vy.YearEnd,
					"embarked_count":    vy.EmbarkedCount,
					"disembarked_count": vy.DisembarkedCount,
					"mortality_rate":    vy.MortalityRate,
				},
			},
		}
	}
	if pl, ok := s.HistoricalPlaces[id]; ok {
		return &GraphNode{
			Data: GraphNodeData{
				ID:    pl.ID,
				Label: "HistoricalPlace",
				Name:  pl.Name,
				Color: ColorHistoricalPlace,
				Details: map[string]interface{}{
					"region_type": pl.RegionType,
					"aliases":     pl.Aliases,
				},
			},
		}
	}
	if mc, ok := s.ModernCountries[id]; ok {
		return &GraphNode{
			Data: GraphNodeData{
				ID:    mc.ID,
				Label: "ModernCountry",
				Name:  mc.Name,
				Color: ColorModernCountry,
				Details: map[string]interface{}{
					"iso_code": mc.ISOCode,
				},
			},
		}
	}
	if ar, ok := s.ArchiveRecords[id]; ok {
		return &GraphNode{
			Data: GraphNodeData{
				ID:          ar.ID,
				Label:       "ArchiveRecord",
				Name:        ar.Title,
				Color:       ColorArchiveRecord,
				Perspective: ar.Perspective,
				Details: map[string]interface{}{
					"source_db":   ar.SourceDB,
					"call_number": ar.CallNumber,
					"date":        ar.Date,
					"year":        ar.Year,
					"perspective": ar.Perspective,
				},
			},
		}
	}
	return nil
}

func (s *RelateStore) addNodeToGraph(g *GraphNeighborhood, seen map[string]bool, node GraphNode) {
	if !seen[node.Data.ID] {
		seen[node.Data.ID] = true
		g.Nodes = append(g.Nodes, node)
	}
}

func (s *RelateStore) addEdgeToGraph(g *GraphNeighborhood, seen map[string]bool, edge GraphEdge) {
	if !seen[edge.Data.ID] {
		seen[edge.Data.ID] = true
		g.Edges = append(g.Edges, edge)
	}
}

func (s *RelateStore) addVoyageToNeighborhood(vy *Voyage, g *GraphNeighborhood, seenNodes, seenEdges map[string]bool) {
	// Nœud Voyage
	s.addNodeToGraph(g, seenNodes, GraphNode{
		Data: GraphNodeData{
			ID:    vy.ID,
			Label: "Voyage",
			Name:  fmt.Sprintf("Voyage %s (%d)", vy.ID, vy.YearStart),
			Color: ColorVoyage,
			Details: map[string]interface{}{
				"year_start":        vy.YearStart,
				"embarked_count":    vy.EmbarkedCount,
				"disembarked_count": vy.DisembarkedCount,
				"mortality_rate":    vy.MortalityRate,
			},
		},
	})

	// Arêtes entrantes (ex: Vessel -[:OPERATED_VOYAGE]-> Voyage)
	for _, rel := range s.InEdges[vy.ID] {
		if node := s.lookupNode(rel.SourceID); node != nil {
			s.addNodeToGraph(g, seenNodes, *node)
			s.addEdgeToGraph(g, seenEdges, GraphEdge{
				Data: GraphEdgeData{
					ID:         rel.ID,
					Source:     rel.SourceID,
					Target:     rel.TargetID,
					Label:      rel.Type,
					Properties: rel.Properties,
				},
			})
		}
	}

	// Arêtes sortantes (ex: Voyage -[:DISEMBARKED_AT]-> HistoricalPlace, Voyage -[:DOCUMENTED_IN]-> ArchiveRecord)
	for _, rel := range s.OutEdges[vy.ID] {
		if node := s.lookupNode(rel.TargetID); node != nil {
			s.addNodeToGraph(g, seenNodes, *node)
			s.addEdgeToGraph(g, seenEdges, GraphEdge{
				Data: GraphEdgeData{
					ID:         rel.ID,
					Source:     rel.SourceID,
					Target:     rel.TargetID,
					Label:      rel.Type,
					Properties: rel.Properties,
				},
			})

			// Si c'est un HistoricalPlace, ajouter son ModernCountry
			if node.Data.Label == "HistoricalPlace" {
				for _, relPl := range s.OutEdges[node.Data.ID] {
					if relPl.Type == "CORRESPONDS_TO" {
						if cNode := s.lookupNode(relPl.TargetID); cNode != nil {
							s.addNodeToGraph(g, seenNodes, *cNode)
							s.addEdgeToGraph(g, seenEdges, GraphEdge{
								Data: GraphEdgeData{
									ID:     relPl.ID,
									Source: relPl.SourceID,
									Target: relPl.TargetID,
									Label:  relPl.Type,
								},
							})
						}
					}
				}
			}
		}
	}
}
