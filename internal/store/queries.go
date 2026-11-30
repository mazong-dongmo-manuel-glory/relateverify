package store

import (
	"context"
	"fmt"
	"sort"
	"strings"
	"time"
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

// QueryVoyages permet l'exploration paginée et filtrée façon SlaveVoyages.org
func (s *RelateStore) QueryVoyages(filter VoyageFilter) (*VoyageListResult, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	if filter.Limit <= 0 {
		filter.Limit = 20
	}
	if filter.Limit > 100 {
		filter.Limit = 100
	}
	if filter.Offset < 0 {
		filter.Offset = 0
	}
	if filter.YearMin <= 0 {
		filter.YearMin = 1500
	}
	if filter.YearMax <= 0 {
		filter.YearMax = 1900
	}

	searchLower := strings.ToLower(strings.TrimSpace(filter.Search))
	vesselLower := strings.ToLower(strings.TrimSpace(filter.Vessel))
	captLower := strings.ToLower(strings.TrimSpace(filter.Captain))
	flagLower := strings.ToLower(strings.TrimSpace(filter.Flag))
	embarkLower := strings.ToLower(strings.TrimSpace(filter.EmbarkPort))
	disembarkLower := strings.ToLower(strings.TrimSpace(filter.DisembarkPort))

	var filtered []*Voyage
	totalEmbarked := 0
	totalDisembarked := 0
	mortalitySum := 0.0

	for _, vy := range s.Voyages {
		if vy.YearStart < filter.YearMin || vy.YearStart > filter.YearMax {
			continue
		}
		if searchLower != "" {
			combined := strings.ToLower(fmt.Sprintf("%s %s %s %s %s", vy.VesselName, vy.Captain, vy.Flag, vy.EmbarkPort, vy.DisembarkPort))
			if !strings.Contains(combined, searchLower) {
				continue
			}
		}
		if vesselLower != "" && !strings.Contains(strings.ToLower(vy.VesselName), vesselLower) {
			continue
		}
		if captLower != "" && !strings.Contains(strings.ToLower(vy.Captain), captLower) {
			continue
		}
		if flagLower != "" && !strings.Contains(strings.ToLower(vy.Flag), flagLower) {
			continue
		}
		if embarkLower != "" && !strings.Contains(strings.ToLower(vy.EmbarkPort), embarkLower) {
			continue
		}
		if disembarkLower != "" && !strings.Contains(strings.ToLower(vy.DisembarkPort), disembarkLower) {
			continue
		}

		filtered = append(filtered, vy)
		totalEmbarked += vy.EmbarkedCount
		totalDisembarked += vy.DisembarkedCount
		mortalitySum += vy.MortalityRate
	}

	// Tri par défaut : par année décroissante
	sort.Slice(filtered, func(i, j int) bool {
		if filter.SortOrder == "asc" {
			return filtered[i].YearStart < filtered[j].YearStart
		}
		return filtered[i].YearStart > filtered[j].YearStart
	})

	total := len(filtered)
	start := filter.Offset
	if start > total {
		start = total
	}
	end := start + filter.Limit
	if end > total {
		end = total
	}

	result := &VoyageListResult{
		Total:   total,
		Limit:   filter.Limit,
		Offset:  filter.Offset,
		Voyages: filtered[start:end],
	}
	result.StatsHeader.TotalEmbarked = totalEmbarked
	result.StatsHeader.TotalDisembarked = totalDisembarked
	if total > 0 {
		result.StatsHeader.AvgMortality = mortalitySum / float64(total)
	}

	return result, nil
}

// QueryPersons permet d'interroger le Registre des Noms Africains & Biographies (African Names)
func (s *RelateStore) QueryPersons(filter PersonFilter) (*PersonListResult, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	if filter.Limit <= 0 {
		filter.Limit = 20
	}
	if filter.Limit > 100 {
		filter.Limit = 100
	}
	if filter.Offset < 0 {
		filter.Offset = 0
	}

	searchLower := strings.ToLower(strings.TrimSpace(filter.Search))
	roleLower := strings.ToLower(strings.TrimSpace(filter.Role))
	ethnoLower := strings.ToLower(strings.TrimSpace(filter.Ethnonym))
	genderLower := strings.ToLower(strings.TrimSpace(filter.Gender))

	var filtered []*Person
	for _, p := range s.Persons {
		if searchLower != "" {
			combined := strings.ToLower(fmt.Sprintf("%s %s %s %s", p.CanonicalName, p.AfricanName, strings.Join(p.Aliases, " "), p.OriginEthnonym))
			if !strings.Contains(combined, searchLower) {
				continue
			}
		}
		if roleLower != "" && !strings.Contains(strings.ToLower(p.Role), roleLower) {
			continue
		}
		if ethnoLower != "" && !strings.Contains(strings.ToLower(p.OriginEthnonym), ethnoLower) {
			continue
		}
		if genderLower != "" && strings.ToLower(p.Gender) != genderLower {
			continue
		}
		filtered = append(filtered, p)
	}

	total := len(filtered)
	start := filter.Offset
	if start > total {
		start = total
	}
	end := start + filter.Limit
	if end > total {
		end = total
	}

	return &PersonListResult{
		Total:   total,
		Limit:   filter.Limit,
		Offset:  filter.Offset,
		Persons: filtered[start:end],
	}, nil
}

// GetRouteFlows calcule les flux géographiques maritimes avec coordonnées pour la cartographie
func (s *RelateStore) GetRouteFlows(yearMin, yearMax int) ([]RouteFlow, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	if yearMin <= 0 {
		yearMin = 1500
	}
	if yearMax <= 0 {
		yearMax = 1900
	}

	type routeKey struct {
		from string
		to   string
	}
	flowMap := make(map[routeKey]*RouteFlow)

	for _, vy := range s.Voyages {
		if vy.YearStart < yearMin || vy.YearStart > yearMax {
			continue
		}

		var fromPlace, toPlace *HistoricalPlace
		for _, rel := range s.OutEdges[vy.ID] {
			if rel.Type == "EMBARKED_AT" {
				fromPlace = s.HistoricalPlaces[rel.TargetID]
			} else if rel.Type == "DISEMBARKED_AT" {
				toPlace = s.HistoricalPlaces[rel.TargetID]
			}
		}

		if fromPlace != nil && toPlace != nil {
			key := routeKey{from: fromPlace.Name, to: toPlace.Name}
			if flow, ok := flowMap[key]; ok {
				flow.VoyageCount++
				flow.TotalCaptives += vy.DisembarkedCount
			} else {
				flowMap[key] = &RouteFlow{
					EmbarkPlace:     fromPlace.Name,
					EmbarkCoords:    []float64{fromPlace.Latitude, fromPlace.Longitude},
					DisembarkPlace:  toPlace.Name,
					DisembarkCoords: []float64{toPlace.Latitude, toPlace.Longitude},
					VoyageCount:     1,
					TotalCaptives:   vy.DisembarkedCount,
				}
			}
		}
	}

	var flows []RouteFlow
	for _, f := range flowMap {
		flows = append(flows, *f)
	}
	sort.Slice(flows, func(i, j int) bool {
		return flows[i].TotalCaptives > flows[j].TotalCaptives
	})

	return flows, nil
}

// GetTimelineMetrics agrège les volumes de traite par tranches d'années
func (s *RelateStore) GetTimelineMetrics() ([]TimelineMetric, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	type yearData struct {
		voyages     int
		embarked    int
		disembarked int
		mortSum     float64
	}
	yearly := make(map[int]*yearData)

	for _, vy := range s.Voyages {
		bucket := (vy.YearStart / 10) * 10 // tranches décennales
		if bucket < 1680 {
			bucket = 1680
		}
		if _, ok := yearly[bucket]; !ok {
			yearly[bucket] = &yearData{}
		}
		yd := yearly[bucket]
		yd.voyages++
		yd.embarked += vy.EmbarkedCount
		yd.disembarked += vy.DisembarkedCount
		yd.mortSum += vy.MortalityRate
	}

	var metrics []TimelineMetric
	for y, d := range yearly {
		avgMort := 0.0
		if d.voyages > 0 {
			avgMort = d.mortSum / float64(d.voyages)
		}
		metrics = append(metrics, TimelineMetric{
			Year:        y,
			Voyages:     d.voyages,
			Embarked:    d.embarked,
			Disembarked: d.disembarked,
			Mortality:   avgMort,
		})
	}

	sort.Slice(metrics, func(i, j int) bool {
		return metrics[i].Year < metrics[j].Year
	})

	return metrics, nil
}

// ExecuteGraphRAG exécute un pipeline GraphRAG complet connectant recherche sémantique et raisonnement par graphe
func (s *RelateStore) ExecuteGraphRAG(ctx context.Context, req GraphRAGRequest) (*GraphRAGResponse, error) {
	startTime := time.Now()
	s.mu.RLock()
	defer s.mu.RUnlock()

	questionLower := strings.ToLower(req.Question)
	neighborhood := &GraphNeighborhood{
		Nodes: make([]GraphNode, 0),
		Edges: make([]GraphEdge, 0),
	}
	seenNodes := make(map[string]bool)
	seenEdges := make(map[string]bool)
	reasoningPaths := make([]GraphRAGPath, 0)
	citations := make([]string, 0)

	// 1. Détection des entités pivots de la question
	var matchedPersons []*Person
	var matchedVessels []*Vessel
	var matchedPlaces []*HistoricalPlace
	var matchedArchives []*ArchiveRecord

	for _, p := range s.Persons {
		if strings.Contains(questionLower, strings.ToLower(p.CanonicalName)) || (p.AfricanName != "" && strings.Contains(questionLower, strings.ToLower(p.AfricanName))) {
			matchedPersons = append(matchedPersons, p)
		}
	}
	for _, v := range s.Vessels {
		if strings.Contains(questionLower, strings.ToLower(v.Name)) {
			matchedVessels = append(matchedVessels, v)
		}
	}
	for _, pl := range s.HistoricalPlaces {
		if strings.Contains(questionLower, strings.ToLower(pl.Name)) {
			matchedPlaces = append(matchedPlaces, pl)
		}
	}

	// 2. Recherche lexicale / sémantique sur les archives
	tokens := tokenize(questionLower)
	for _, ar := range s.ArchiveRecords {
		matchCount := 0
		contentLower := strings.ToLower(fmt.Sprintf("%s %s", ar.Title, ar.Content))
		for _, tok := range tokens {
			if strings.Contains(contentLower, tok) {
				matchCount++
			}
		}
		if matchCount >= 2 || (len(tokens) <= 2 && matchCount >= 1) {
			matchedArchives = append(matchedArchives, ar)
			if len(matchedArchives) >= 5 {
				break
			}
		}
	}

	// 3. Construction du sous-graphe et des chemins de raisonnement
	for _, p := range matchedPersons {
		s.addNodeToGraph(neighborhood, seenNodes, GraphNode{
			Data: GraphNodeData{
				ID: p.ID, Label: "Person", Name: p.CanonicalName, Color: ColorPerson,
				Details: map[string]interface{}{"role": p.Role, "origin": p.OriginEthnonym, "african_name": p.AfricanName},
			},
		})

		for _, rel := range s.OutEdges[p.ID] {
			targetNode := s.lookupNode(rel.TargetID)
			if targetNode != nil {
				s.addNodeToGraph(neighborhood, seenNodes, *targetNode)
				s.addEdgeToGraph(neighborhood, seenEdges, GraphEdge{
					Data: GraphEdgeData{ID: rel.ID, Source: rel.SourceID, Target: rel.TargetID, Label: rel.Type},
				})
				reasoningPaths = append(reasoningPaths, GraphRAGPath{
					Source:      p.CanonicalName,
					Relation:    rel.Type,
					Target:      targetNode.Data.Name,
					Explanation: fmt.Sprintf("%s est relié à %s via %s", p.CanonicalName, targetNode.Data.Name, rel.Type),
				})
			}
		}
	}

	for _, v := range matchedVessels {
		s.addNodeToGraph(neighborhood, seenNodes, GraphNode{
			Data: GraphNodeData{
				ID: v.ID, Label: "Vessel", Name: v.Name, Color: ColorVessel,
				Details: map[string]interface{}{"flag": v.Flag, "rig": v.RigType, "tonnage": v.Tonnage},
			},
		})
		for _, rel := range s.OutEdges[v.ID] {
			if rel.Type == "OPERATED_VOYAGE" {
				if vy, ok := s.Voyages[rel.TargetID]; ok {
					s.addVoyageToNeighborhood(vy, neighborhood, seenNodes, seenEdges)
					reasoningPaths = append(reasoningPaths, GraphRAGPath{
						Source:      v.Name,
						Relation:    "OPERATED_VOYAGE",
						Target:      fmt.Sprintf("Voyage %s (%d)", vy.ID, vy.YearStart),
						Explanation: fmt.Sprintf("%s a opéré l'expédition en %d avec %d captifs débarqués", v.Name, vy.YearStart, vy.DisembarkedCount),
					})
				}
			}
		}
	}

	for _, ar := range matchedArchives {
		citations = append(citations, ar.ID)
		s.addNodeToGraph(neighborhood, seenNodes, GraphNode{
			Data: GraphNodeData{
				ID: ar.ID, Label: "ArchiveRecord", Name: ar.Title, Color: ColorArchiveRecord,
				Perspective: ar.Perspective,
				Details:     map[string]interface{}{"source_db": ar.SourceDB, "date": ar.Date, "content": ar.Content},
			},
		})
	}

	// 4. Synthèse de la réponse GraphRAG avec recoupement des perspectives
	var answerBuilder strings.Builder
	perspectiveAnalysis := "Confrontation multilatérale des sources : registres officiels d'amirauté vs récits autobiographiques de première personne."
	confidence := "HIGH"

	if len(matchedPersons) > 0 {
		p := matchedPersons[0]
		answerBuilder.WriteString(fmt.Sprintf("D'après les archives de RelateDB [RelateDB: %s], **%s** ", p.ID, p.CanonicalName))
		if p.AfricanName != "" {
			answerBuilder.WriteString(fmt.Sprintf("(nom africain : *%s*, ethnonyme : %s) ", p.AfricanName, p.OriginEthnonym))
		}
		answerBuilder.WriteString(fmt.Sprintf("est documenté(e) avec le rôle de **%s**.", p.Role))
		if len(reasoningPaths) > 0 {
			answerBuilder.WriteString(fmt.Sprintf(" Le graphe de connaissances relie cet individu à : %s.", reasoningPaths[0].Target))
		}
	} else if len(matchedVessels) > 0 {
		v := matchedVessels[0]
		answerBuilder.WriteString(fmt.Sprintf("Le navire négrier **%s** battant pavillon **%s** est attesté dans la base SlaveVoyages. ", v.Name, v.Flag))
		if len(reasoningPaths) > 0 {
			answerBuilder.WriteString(reasoningPaths[0].Explanation + ". ")
		}
	} else if len(matchedArchives) > 0 {
		ar := matchedArchives[0]
		answerBuilder.WriteString(fmt.Sprintf("L'archive **[RelateDB: %s]** (%s) stipule : « %s »", ar.ID, ar.Title, ar.Content))
	} else {
		confidence = "LOW"
		answerBuilder.WriteString("Aucune trajectoire ou correspondance directe n'a été identifiée pour cette interrogation dans le graphe RelateDB.")
	}

	return &GraphRAGResponse{
		Question:       req.Question,
		Answer:         answerBuilder.String(),
		Confidence:     confidence,
		Perspective:    perspectiveAnalysis,
		ReasoningPaths: reasoningPaths,
		Citations:      citations,
		Subgraph:       neighborhood,
		ExecutionMs:    time.Since(startTime).Milliseconds(),
		Timestamp:      time.Now(),
	}, nil
}
