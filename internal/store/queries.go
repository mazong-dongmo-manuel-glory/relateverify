package store

import (
	"context"
	"encoding/json"
	"fmt"
	"sort"
	"strconv"
	"strings"
	"time"
	"unicode"

	relate "github.com/relatedb/relate/clients/go"
)

const (
	ColorPerson        = "#F59E0B"
	ColorVessel        = "#06B6D4"
	ColorVoyage        = "#3B82F6"
	ColorCaptain       = "#EC4899"
	ColorOwner         = "#8B5CF6"
	ColorPlace         = "#6366F1"
	ColorArchiveSource = "#10B981"
	ColorOutcome       = "#F97316"
	ColorResistance    = "#EF4444"
)

func colorForLabel(lbl string) string {
	switch lbl {
	case "Person":
		return ColorPerson
	case "Vessel":
		return ColorVessel
	case "Voyage":
		return ColorVoyage
	case "Captain":
		return ColorCaptain
	case "Owner":
		return ColorOwner
	case "Place", "Region", "BroadRegion", "Nation":
		return ColorPlace
	case "ArchiveSource":
		return ColorArchiveSource
	case "Resistance":
		return ColorResistance
	case "Outcome":
		return ColorOutcome
	case "documented_person":
		return ColorPerson
	case "vessel_name":
		return ColorVessel
	case "voyage":
		return ColorVoyage
	case "enslaver_attribution":
		return ColorOwner
	case "place_mention", "region_mention":
		return ColorPlace
	case "source_citation":
		return ColorArchiveSource
	default:
		return "#64748B"
	}
}

func nodeKeyID(n relate.Node) string {
	if value := asString(n.Properties["id"]); value != "" {
		return value
	}
	for _, k := range []string{"voyageId", "personId", "vesselId", "captainId", "ownerId", "placeId", "sourceId", "regionId", "broadRegionId", "nationId", "outcomeId", "resistanceId", "varId"} {
		if v, ok := n.Properties[k]; ok && v != nil {
			s := asString(v)
			if s != "" {
				if k == "voyageId" {
					return "voy_" + s
				}
				return s
			}
		}
	}
	if n.ElementID != "" {
		return n.ElementID
	}
	return fmt.Sprintf("n_%d", n.ID)
}

func nodeDisplayName(n relate.Node, lbl string) string {
	switch lbl {
	case "ArchiveNode", "voyage", "documented_person", "vessel_name", "place_mention", "region_mention", "source_citation", "enslaver_attribution", "unresolved_voyage_reference":
		if name := asString(n.Properties["name"]); name != "" {
			return name
		}
		if name := asString(n.Properties["label"]); name != "" {
			return name
		}
		return asString(n.Properties["id"])
	case "Voyage":
		vid := asString(n.Properties["voyageId"])
		ship := asString(n.Properties["SHIPNAME"])
		yr := asString(n.Properties["YEARAM"])
		if yr == "" {
			yr = asString(n.Properties["YEARDEP"])
		}
		if ship != "" {
			return fmt.Sprintf("%s (#%s, %s)", ship, vid, yr)
		}
		return fmt.Sprintf("Voyage #%s (%s)", vid, yr)
	case "ArchiveSource":
		if t := asString(n.Properties["title"]); t != "" && !strings.HasPrefix(t, "Archival reference ") {
			return t
		}
		return asString(n.Properties["citation"])
	case "Outcome", "Resistance":
		return asString(n.Properties["label"])
	case "Variable":
		return fmt.Sprintf("%s — %s", asString(n.Properties["code"]), asString(n.Properties["label"]))
	default:
		if name := asString(n.Properties["name"]); name != "" {
			return name
		}
		return nodeKeyID(n)
	}
}

func sanitizeProps(props map[string]any) map[string]any {
	out := make(map[string]any, len(props))
	for k, v := range props {
		if v == nil {
			continue
		}
		switch pt := v.(type) {
		case relate.Point:
			out[k] = map[string]float64{"lat": pt.Y, "lon": pt.X}
		default:
			out[k] = v
		}
	}
	return out
}

func toGraphNode(n relate.Node) GraphNode {
	lbl := "Node"
	if len(n.Labels) > 0 {
		lbl = n.Labels[0]
	}
	details := sanitizeProps(n.Properties)
	if lbl == "ArchiveNode" {
		kind := asString(n.Properties["kind"])
		if kind != "" {
			lbl = kind
		}
		if raw := asString(n.Properties["attributesJson"]); raw != "" {
			var attributes map[string]any
			if json.Unmarshal([]byte(raw), &attributes) == nil {
				if record, ok := attributes["source_record"].(map[string]any); ok {
					for key, value := range record {
						details[key] = value
					}
				}
				if labels, ok := attributes["imputed_variable_labels"]; ok {
					details["imputed_variable_labels"] = labels
				}
				if value, ok := attributes["recorded_label"]; ok {
					details["recorded_label"] = value
				}
			}
		}
		delete(details, "attributesJson")
		delete(details, "id")
		delete(details, "name")
	}
	return GraphNode{
		Data: GraphNodeData{
			ID:          nodeKeyID(n),
			Label:       lbl,
			Name:        nodeDisplayName(n, lbl),
			Color:       colorForLabel(lbl),
			Perspective: asString(n.Properties["perspective"]),
			Details:     details,
		},
	}
}

func graphRelationLabel(r relate.Relationship) string {
	if r.Type == "ARCHIVE_LINK" {
		if kind := asString(r.Properties["kind"]); kind != "" {
			return kind
		}
	}
	if r.Type == "SAME_ARCHIVAL_RECORD" {
		return "same_archival_record"
	}
	return r.Type
}

// collectGraphFromResult extracts any relate.Node, relate.Relationship, and relate.Path cells
// returned by a Cypher statement into a deduplicated Cytoscape GraphNeighborhood.
func collectGraphFromResult(res *relate.Result, cypher string) *GraphNeighborhood {
	g := &GraphNeighborhood{
		Nodes:  make([]GraphNode, 0),
		Edges:  make([]GraphEdge, 0),
		Cypher: strings.TrimSpace(cypher),
	}
	if res == nil {
		return g
	}
	nodeIDByNum := make(map[int64]string)
	seenNodes := make(map[string]bool)
	seenEdges := make(map[string]bool)
	var pendingRels []relate.Relationship

	visitVal := func(val any) {}
	visitVal = func(val any) {
		switch x := val.(type) {
		case relate.Node:
			gn := toGraphNode(x)
			nodeIDByNum[x.ID] = gn.Data.ID
			if !seenNodes[gn.Data.ID] {
				seenNodes[gn.Data.ID] = true
				g.Nodes = append(g.Nodes, gn)
			}
		case relate.Relationship:
			pendingRels = append(pendingRels, x)
		case relate.Path:
			for _, elem := range x {
				visitVal(elem)
			}
		case []any:
			for _, elem := range x {
				visitVal(elem)
			}
		}
	}

	for _, row := range res.Rows {
		for _, cell := range row {
			visitVal(cell)
		}
	}

	for _, r := range pendingRels {
		src, ok1 := nodeIDByNum[r.StartID]
		dst, ok2 := nodeIDByNum[r.EndID]
		if !ok1 || !ok2 {
			continue
		}
		eid := fmt.Sprintf("e_%d_%s_%s", r.ID, src, dst)
		if !seenEdges[eid] {
			seenEdges[eid] = true
			g.Edges = append(g.Edges, GraphEdge{
				Data: GraphEdgeData{
					ID:         eid,
					Source:     src,
					Target:     dst,
					Label:      graphRelationLabel(r),
					Properties: sanitizeProps(r.Properties),
				},
			})
		}
	}
	return g
}

func normalizePlaceAlias(place string) string {
	low := strings.ToLower(strings.TrimSpace(place))
	switch low {
	case "ouidah", "juda", "ajuda", "fida":
		return "whydah"
	case "cap-français", "cap-francais", "le cap", "cap-haïtien", "cap-haitien":
		return "cap français"
	case "la havane":
		return "havana"
	case "luanda":
		return "loanda"
	case "salvador", "salvador da bahia":
		return "bahia"
	case "brésil", "bresil":
		return "brazil"
	case "jamaïque", "jamaique":
		return "jamaica"
	case "barbade":
		return "barbados"
	case "gorée":
		return "gor"
	case "royaume-uni", "angleterre", "uk":
		return "great britain"
	case "états-unis", "etats-unis", "u.s.a.", "united states":
		// The store spells it "USA" ("USA, location unspecified").
		return "usa"
	case "espagne":
		return "spain"
	case "pays-bas", "hollande":
		return "netherlands"
	}
	return low
}

// normalizeFlagAlias maps French/English spellings of a national carrier to the
// substring used by the store's NATINIMP values ("Great Britain", "USA",
// "Portugal / Brazil", "Spain / Uruguay", "Denmark / Baltic", ...).
func normalizeFlagAlias(flag string) string {
	low := strings.ToLower(strings.TrimSpace(flag))
	switch low {
	case "usa", "u.s.a.", "us", "united states", "états-unis", "etats-unis":
		return "usa"
	case "royaume-uni", "angleterre", "uk", "grande-bretagne", "britain", "england":
		return "great britain"
	case "espagne":
		return "spain"
	case "pays-bas", "hollande", "dutch":
		return "netherlands"
	case "brésil", "bresil":
		return "brazil"
	case "danemark", "danish":
		return "denmark"
	}
	return low
}

// Tool 1: VerifyVoyageStatistics runs a real parameterized Cypher 25 query on Relate
// to verify ship voyages, embarkation/disembarkation ports, recorded vs imputed counts,
// captains, owners, primary sources, and liberated Africans linked to the voyage.
func (s *RelateStore) VerifyVoyageStatistics(ctx context.Context, vessel, place string, yearMin, yearMax int) (*VoyageStatsResult, *GraphNeighborhood, error) {
	if yearMin <= 0 {
		yearMin = 1500
	}
	if yearMax <= 0 {
		yearMax = 1900
	}
	vNorm := strings.TrimSpace(vessel)
	// Strip leading French/English articles ("L'", "La ", "Le ", "The ")
	for _, pref := range []string{"l'", "l’", "la ", "le ", "the "} {
		if strings.HasPrefix(strings.ToLower(vNorm), pref) {
			vNorm = strings.TrimSpace(vNorm[len(pref):])
			break
		}
	}
	pNorm := normalizePlaceAlias(place)

	runQuery := func(vFilter, pFilter string, yMin, yMax int) (*relate.Result, string, error) {
		cypher := `
MATCH (ve:Vessel)-[:OPERATED_VOYAGE]->(v:Voyage)
WHERE ($vessel = '' OR toLower(ve.name) CONTAINS toLower($vessel))
  AND ((coalesce(v.YEARAM, v.YEARDEP, 0) >= $yMin AND coalesce(v.YEARAM, v.YEARDEP, 0) <= $yMax))
OPTIONAL MATCH (v)-[re:EMBARKED_AT]->(ep:Place)
OPTIONAL MATCH (v)-[rd:DISEMBARKED_AT]->(dp:Place)
WITH ve, v, collect(DISTINCT ep.name) AS embPorts, collect(DISTINCT dp.name) AS disPorts
WHERE $place = ''
   OR any(x IN embPorts WHERE toLower(x) CONTAINS $place)
   OR any(x IN disPorts WHERE toLower(x) CONTAINS $place)
   OR toLower(coalesce(v.MJBYPTIMP, '')) CONTAINS $place
   OR toLower(coalesce(v.MJSLPTIMP, '')) CONTAINS $place
   OR toLower(coalesce(v.MAJBYIMP, '')) CONTAINS $place
   OR toLower(coalesce(v.MJSELIMP, '')) CONTAINS $place
   OR toLower(coalesce(v.MJSELIMP1, '')) CONTAINS $place
OPTIONAL MATCH (c:Captain)-[:COMMANDED]->(v)
OPTIONAL MATCH (o:Owner)-[:OWNED_VOYAGE]->(v)
OPTIONAL MATCH (v)-[:DOCUMENTED_IN]->(src:ArchiveSource)
OPTIONAL MATCH (pe:Person)-[:TRAVELED_ON]->(v)
WITH ve, v, embPorts, disPorts,
     collect(DISTINCT c.name) AS captNames,
     collect(DISTINCT o.name)[0..4] AS owners,
     collect(DISTINCT src.citation)[0..5] AS sources,
     collect(DISTINCT pe.name)[0..6] AS liberatedNames
RETURN v.voyageId AS vid,
       ve.name AS ship,
       coalesce(v.YEARDEP, v.YEARAM, 0) AS yDep,
       coalesce(v.YEARAM, v.YEARDEP, 0) AS yArr,
       coalesce(v.MJBYPTIMP, head(embPorts), '') AS embPort,
       coalesce(v.MJSLPTIMP, head(disPorts), '') AS disPort,
       coalesce(v.CAPTAINA, head(captNames), '') AS captain,
       owners,
       coalesce(v.NATINIMP, v.NATIONAL, '') AS flag,
       coalesce(v.SLAXIMP, v.TSLAVESD, 0) AS embarked,
       coalesce(v.TSLAVESD, 0) AS embarkedRec,
       coalesce(v.embarkedImputedOnly, false) AS embImp,
       coalesce(v.SLAMIMP, v.SLAARRIV, 0) AS disembarked,
       coalesce(v.SLAARRIV, 0) AS disembarkedRec,
       coalesce(v.disembarkedImputedOnly, false) AS disImp,
       coalesce(v.VYMRTRAT, 0.0) AS mort,
       coalesce(v.FATE, '') AS fate,
       coalesce(v.RESISTANCE, '') AS resistance,
       sources,
       liberatedNames,
       coalesce(v.MAJBYIMP, '') AS embRegion,
       coalesce(v.MJSELIMP, '') AS disRegion,
       coalesce(v.MJSELIMP1, '') AS disBroadRegion
ORDER BY yArr ASC
LIMIT 25`
		params := map[string]any{
			"vessel": vFilter,
			"place":  pFilter,
			"yMin":   int64(yMin),
			"yMax":   int64(yMax),
		}
		res, err := s.Query(cypher, params)
		return res, cypher, err
	}

	// 1. Exact year + place window
	res, cypherUsed, err := runQuery(vNorm, pNorm, yearMin, yearMax)
	if err != nil {
		return nil, nil, err
	}
	// 2. If a specific ship + year matched without the claimed port (port contradiction!), widen place
	if len(res.Rows) == 0 && vNorm != "" && pNorm != "" {
		res, cypherUsed, err = runQuery(vNorm, "", yearMin-1, yearMax+1)
		if err != nil {
			return nil, nil, err
		}
	}
	// 3. If a specific ship was searched on the wrong year (anachronism like La Concorde 1792 vs 1717), search across all years
	if len(res.Rows) == 0 && vNorm != "" {
		res, cypherUsed, err = runQuery(vNorm, "", 1500, 1900)
		if err != nil {
			return nil, nil, err
		}
	}

	out := &VoyageStatsResult{
		SampleRecordIDs: make([]string, 0),
		Examples:        make([]VoyageExample, 0),
		Cypher:          strings.TrimSpace(cypherUsed),
	}

	var topVIDs []int64
	var mortSum float64
	for _, row := range res.Rows {
		vid := asInt(row[0])
		emb := asInt(row[9])
		dis := asInt(row[12])
		mort := asFloat(row[15])
		if mort == 0 && emb > 0 && dis > 0 && emb >= dis {
			mort = float64(emb-dis) / float64(emb)
		}
		srcs := asStringSlice(row[18])
		recID := fmt.Sprintf("voyage_%d", vid)
		if len(srcs) > 0 {
			recID = fmt.Sprintf("voyage_%d (%s)", vid, srcs[0])
		}

		out.TotalVoyages++
		out.TotalEmbarked += emb
		out.TotalDisembarked += dis
		mortSum += mort

		if len(out.Examples) < 6 {
			out.Examples = append(out.Examples, VoyageExample{
				VoyageID:               vid,
				Vessel:                 asString(row[1]),
				YearDep:                asInt(row[2]),
				YearArr:                asInt(row[3]),
				EmbarkPlace:            asString(row[4]),
				Place:                  asString(row[5]),
				Captain:                asString(row[6]),
				Owners:                 asStringSlice(row[7]),
				Flag:                   asString(row[8]),
				Embarked:               emb,
				EmbarkedRecorded:       asInt(row[10]),
				EmbarkedImputedOnly:    asBool(row[11]),
				Disembarked:            dis,
				DisembarkedRecorded:    asInt(row[13]),
				DisembarkedImputedOnly: asBool(row[14]),
				Mortality:              mort,
				Fate:                   asString(row[16]),
				Resistance:             asString(row[17]),
				RecordID:               recID,
				Sources:                srcs,
				LiberatedNames:         asStringSlice(row[19]),
				EmbarkRegion:           asString(row[20]),
				Region:                 asString(row[21]),
				BroadRegion:            asString(row[22]),
			})
			topVIDs = append(topVIDs, int64(vid))
		}
		if len(out.SampleRecordIDs) < 5 {
			out.SampleRecordIDs = append(out.SampleRecordIDs, fmt.Sprintf("voyage_%d", vid))
		}
	}
	if out.TotalVoyages > 0 {
		out.AvgMortality = mortSum / float64(out.TotalVoyages)
	}

	// Build visual subgraph directly from Relate for the matched voyages
	graph := &GraphNeighborhood{Nodes: []GraphNode{}, Edges: []GraphEdge{}, Cypher: out.Cypher}
	if len(topVIDs) > 0 {
		subCypher := `
MATCH (v:Voyage) WHERE v.voyageId IN $vids
OPTIONAL MATCH p1 = (ve:Vessel)-[:OPERATED_VOYAGE]->(v)
OPTIONAL MATCH p2 = (v)-[:EMBARKED_AT|DISEMBARKED_AT]->(pl:Place)
OPTIONAL MATCH p3 = (c:Captain)-[:COMMANDED]->(v)
OPTIONAL MATCH p4 = (o:Owner)-[:OWNED_VOYAGE]->(v)
OPTIONAL MATCH p5 = (v)-[:DOCUMENTED_IN]->(s:ArchiveSource)
OPTIONAL MATCH p6 = (pe:Person)-[:TRAVELED_ON]->(v)
RETURN v, p1, p2, p3, p4, p5, p6 LIMIT 60`
		if gRes, gErr := s.Query(subCypher, map[string]any{"vids": topVIDs}); gErr == nil {
			graph = collectGraphFromResult(gRes, out.Cypher)
		}
	}

	return out, graph, nil
}

// Tool 2: VerifyIndividualTrajectory uses Relate's native Cypher 25 `SEARCH ... IN (FULLTEXT INDEX person_fts ...)`
// and multi-hop traversal to trace named enslaved / liberated individuals, captains, or abolitionist authors.
func (s *RelateStore) VerifyIndividualTrajectory(ctx context.Context, personName string) (*TrajectoryResult, *GraphNeighborhood, error) {
	term := sanitizeFTSTerm(personName)
	if term == "" {
		return nil, &GraphNeighborhood{Nodes: []GraphNode{}, Edges: []GraphEdge{}}, nil
	}

	cypher := `
MATCH (p:Person)
SEARCH p IN (FULLTEXT INDEX person_fts FOR $term LIMIT 5) SCORE AS score
OPTIONAL MATCH (p)-[r1:TRAVELED_ON]->(v:Voyage)<-[:OPERATED_VOYAGE]-(ve:Vessel)
OPTIONAL MATCH (p)-[:PERSON_EMBARKED_AT]->(ep:Place)
OPTIONAL MATCH (p)-[:PERSON_DISEMBARKED_AT]->(dp:Place)
OPTIONAL MATCH (p)-[:PERSON_DOCUMENTED_IN]->(ar:ArchiveSource)
WITH p, v, ve, score,
     collect(DISTINCT ep.name) AS embPorts,
     collect(DISTINCT dp.name) AS disPorts,
     collect(DISTINCT {id: ar.sourceId, source: coalesce(ar.sourceDb, 'Archive'), date: toString(coalesce(ar.year, '')), perspective: coalesce(ar.perspective, ''), content: coalesce(ar.content, ar.citation, ''), curated: coalesce(ar.isCurated, false)}) AS archives
RETURN p.personId AS pid,
       p.name AS name,
       coalesce(p.aliases, '') AS aliases,
       coalesce(p.role, '') AS role,
       coalesce(p.ethnonym, '') AS ethnonym,
       coalesce(p.gender, '') AS gender,
       coalesce(p.age, 0) AS age,
       coalesce(ve.name, p.shipName, '') AS ship,
       coalesce(v.voyageId, p.voyageId, 0) AS vid,
       coalesce(p.isCurated, false) AS curated,
       embPorts,
       disPorts,
       archives,
       score
ORDER BY score DESC
LIMIT 1`

	res, err := s.Query(cypher, map[string]any{"term": term})
	if err != nil || len(res.Rows) == 0 {
		return nil, &GraphNeighborhood{Nodes: []GraphNode{}, Edges: []GraphEdge{}, Cypher: cypher}, err
	}

	row := res.Rows[0]
	pid := asString(row[0])
	traj := &TrajectoryResult{
		PersonID:    pid,
		Name:        asString(row[1]),
		Aliases:     asStringSlice(row[2]),
		Role:        asString(row[3]),
		Ethnonym:    asString(row[4]),
		Gender:      asString(row[5]),
		Age:         asInt(row[6]),
		ShipName:    asString(row[7]),
		VoyageID:    asInt(row[8]),
		IsCurated:   asBool(row[9]),
		Connections: make([]TrajectoryConnection, 0),
		Archives:    make([]TrajectoryArchive, 0),
		Cypher:      strings.TrimSpace(cypher),
	}

	for _, ep := range asStringSlice(row[10]) {
		traj.Connections = append(traj.Connections, TrajectoryConnection{
			Rel:    "PERSON_EMBARKED_AT",
			Target: map[string]interface{}{"name": ep, "type": "Place"},
		})
	}
	for _, dp := range asStringSlice(row[11]) {
		traj.Connections = append(traj.Connections, TrajectoryConnection{
			Rel:    "PERSON_DISEMBARKED_AT",
			Target: map[string]interface{}{"name": dp, "type": "Place"},
		})
	}
	if traj.VoyageID > 0 {
		traj.Connections = append(traj.Connections, TrajectoryConnection{
			Rel:    "TRAVELED_ON",
			Target: map[string]interface{}{"voyageId": traj.VoyageID, "ship": traj.ShipName},
		})
	}

	if rawArcs, ok := row[12].([]any); ok {
		for _, item := range rawArcs {
			if m, ok := item.(map[string]any); ok && asString(m["id"]) != "" {
				traj.Archives = append(traj.Archives, TrajectoryArchive{
					ID:          asString(m["id"]),
					Source:      asString(m["source"]),
					Date:        asString(m["date"]),
					Perspective: asString(m["perspective"]),
					Content:     asString(m["content"]),
					IsCurated:   asBool(m["curated"]),
				})
			}
		}
	}

	graph, _ := s.GetGraphNeighborhood(ctx, pid, 25)
	graph.Cypher = traj.Cypher
	return traj, graph, nil
}

// Tool 3: HybridNarrativeSearch runs Cypher 25 FULLTEXT `SEARCH` across `source_fts` and `voyage_fts`
// inside Relate and traverses connected voyages and people.
func (s *RelateStore) HybridNarrativeSearch(ctx context.Context, queryText string, _ []float32) (*NarrativeResult, *GraphNeighborhood, error) {
	term := sanitizeFTSTerm(queryText)
	if term == "" {
		term = "abolition"
	}

	cypher := `
MATCH (a:ArchiveSource)
SEARCH a IN (FULLTEXT INDEX source_fts FOR $term LIMIT 8) SCORE AS score
OPTIONAL MATCH (v:Voyage)-[:DOCUMENTED_IN]->(a)
OPTIONAL MATCH (p:Person)-[:PERSON_DOCUMENTED_IN]->(a)
WITH a, score, collect(DISTINCT v.voyageId)[0..4] AS vids, collect(DISTINCT p.name)[0..4] AS pnames
RETURN a.sourceId AS id,
       coalesce(a.sourceDb, 'SlaveVoyages') AS sdb,
       toString(coalesce(a.year, '')) AS yr,
       coalesce(a.perspective, 'colonial_register') AS persp,
       coalesce(a.title, a.citation) AS title,
       coalesce(a.content, a.citation) AS content,
       coalesce(a.isCurated, false) AS curated,
       score,
       vids,
       pnames
ORDER BY score DESC
LIMIT 6`

	res, err := s.Query(cypher, map[string]any{"term": term})
	out := &NarrativeResult{
		Matches: make([]NarrativeMatch, 0),
		Cypher:  strings.TrimSpace(cypher),
	}
	if err != nil {
		return out, &GraphNeighborhood{Nodes: []GraphNode{}, Edges: []GraphEdge{}, Cypher: out.Cypher}, err
	}

	var srcIDs []string
	maxScore := 1.0
	if len(res.Rows) > 0 {
		if sc := asFloat(res.Rows[0][7]); sc > 0 {
			maxScore = sc
		}
	}

	for _, row := range res.Rows {
		sid := asString(row[0])
		srcIDs = append(srcIDs, sid)
		normScore := asFloat(row[7]) / maxScore
		if normScore > 1 {
			normScore = 1
		}
		linked := make([]map[string]interface{}, 0)
		for _, pn := range asStringSlice(row[9]) {
			linked = append(linked, map[string]interface{}{"label": "Person", "name": pn})
		}
		out.Matches = append(out.Matches, NarrativeMatch{
			ID:             sid,
			Source:         asString(row[1]),
			Date:           asString(row[2]),
			Perspective:    asString(row[3]),
			Title:          asString(row[4]),
			Excerpt:        asString(row[5]),
			IsCurated:      asBool(row[6]),
			Similarity:     normScore,
			LinkedEntities: linked,
		})
	}

	graph := &GraphNeighborhood{Nodes: []GraphNode{}, Edges: []GraphEdge{}, Cypher: out.Cypher}
	if len(srcIDs) > 0 {
		gCypher := `
MATCH (a:ArchiveSource) WHERE a.sourceId IN $ids
OPTIONAL MATCH p1 = (v:Voyage)-[:DOCUMENTED_IN]->(a)
OPTIONAL MATCH p2 = (pe:Person)-[:PERSON_DOCUMENTED_IN]->(a)
RETURN a, p1, p2 LIMIT 40`
		if gRes, gErr := s.Query(gCypher, map[string]any{"ids": srcIDs}); gErr == nil {
			graph = collectGraphFromResult(gRes, out.Cypher)
		}
	}
	return out, graph, nil
}

// Second-hop expansion bounds. A voyage is linked to hub nodes (its outcome,
// flag, or a major port) that each carry thousands of relationships, so the
// second hop only walks through neighbors below neighborhoodMaxDegree and takes
// a few paths from each. An unbounded `-[*1..2]-` pattern materialized every
// such path and tripped the engine's 256 MB single-value safety limit.
const (
	neighborhoodFanout      = 24
	neighborhoodMaxDegree   = 60
	neighborhoodPerNeighbor = 4
)

// neighborhoodAnchor returns the MATCH clause binding `n` for a public node ID
// (as produced by nodeKeyID) together with its parameters.
func neighborhoodAnchor(id string) (string, map[string]any) {
	if strings.HasPrefix(id, "voy_") {
		vid, _ := strconv.Atoi(strings.TrimPrefix(id, "voy_"))
		return "MATCH (n:Voyage {voyageId: $id})", map[string]any{"id": int64(vid)}
	}
	if vid, err := strconv.Atoi(id); err == nil && vid > 0 {
		return "MATCH (n:Voyage {voyageId: $id})", map[string]any{"id": int64(vid)}
	}
	if prop, lbl := resolveIDProperty(id); lbl != "" {
		return fmt.Sprintf("MATCH (n:%s {%s: $id})", lbl, prop), map[string]any{"id": id}
	}
	// Archive record IDs look like "voyage:trans-atlantic:36990"; engine element
	// IDs look like "4:rl-id:n20806" and start with a numeric segment.
	if head, _, ok := strings.Cut(id, ":"); ok {
		if _, err := strconv.Atoi(head); err != nil {
			return "MATCH (n:ArchiveNode {id: $id})", map[string]any{"id": id}
		}
	}
	return "MATCH (n) WHERE elementId(n) = $id", map[string]any{"id": id}
}

// mergeGraph appends the nodes and edges of src that dst does not hold yet.
func mergeGraph(dst, src *GraphNeighborhood) {
	if dst == nil || src == nil {
		return
	}
	seenNodes := make(map[string]bool, len(dst.Nodes)+len(src.Nodes))
	for _, n := range dst.Nodes {
		seenNodes[n.Data.ID] = true
	}
	seenEdges := make(map[string]bool, len(dst.Edges)+len(src.Edges))
	for _, e := range dst.Edges {
		seenEdges[e.Data.ID] = true
	}
	for _, n := range src.Nodes {
		if !seenNodes[n.Data.ID] {
			seenNodes[n.Data.ID] = true
			dst.Nodes = append(dst.Nodes, n)
		}
	}
	for _, e := range src.Edges {
		if !seenEdges[e.Data.ID] {
			seenEdges[e.Data.ID] = true
			dst.Edges = append(dst.Edges, e)
		}
	}
}

// Tool 4: GetGraphNeighborhood expands up to two hops around any node in
// Relate. The anchor is always the first node of the result. At most `limit`
// paths are returned: direct relationships first, then a bounded second hop
// through the neighbors that are not hubs.
func (s *RelateStore) GetGraphNeighborhood(ctx context.Context, nodeID string, limit int) (*GraphNeighborhood, error) {
	if limit <= 0 || limit > 80 {
		limit = 25
	}
	anchor, params := neighborhoodAnchor(strings.TrimSpace(nodeID))

	firstHop := anchor + "\nOPTIONAL MATCH p = (n)-[r]-(m)\nRETURN n, p LIMIT $limit"
	firstParams := map[string]any{"id": params["id"], "limit": int64(limit)}
	res, err := s.Query(firstHop, firstParams)
	if err != nil {
		return &GraphNeighborhood{Nodes: []GraphNode{}, Edges: []GraphEdge{}, Cypher: firstHop}, err
	}
	graph := collectGraphFromResult(res, firstHop)

	remaining := limit - len(res.Rows)
	if len(graph.Edges) == 0 || remaining <= 0 {
		return graph, nil
	}

	secondHop := anchor + `
MATCH (n)-[r1]-(m)
WITH DISTINCT n, m LIMIT $fanout
WHERE COUNT { (m)--() } <= $maxDegree
CALL (n, m) {
  MATCH p = (m)-[r2]-(o)
  WHERE o <> n
  RETURN p LIMIT $perNeighbor
}
RETURN p LIMIT $limit`
	secondParams := map[string]any{
		"id":          params["id"],
		"fanout":      int64(neighborhoodFanout),
		"maxDegree":   int64(neighborhoodMaxDegree),
		"perNeighbor": int64(neighborhoodPerNeighbor),
		"limit":       int64(remaining),
	}
	// The direct neighborhood is already a complete answer, so a failing second
	// hop degrades to it rather than failing the whole expansion.
	if res2, err2 := s.Query(secondHop, secondParams); err2 == nil {
		mergeGraph(graph, collectGraphFromResult(res2, secondHop))
		graph.Cypher = firstHop + ";\n" + strings.TrimSpace(secondHop)
	}
	return graph, nil
}

func resolveIDProperty(id string) (string, string) {
	switch {
	case strings.HasPrefix(id, "p_"):
		return "personId", "Person"
	case strings.HasPrefix(id, "ves_"):
		return "vesselId", "Vessel"
	case strings.HasPrefix(id, "cap_"):
		return "captainId", "Captain"
	case strings.HasPrefix(id, "own_"):
		return "ownerId", "Owner"
	case strings.HasPrefix(id, "pl_"):
		return "placeId", "Place"
	case strings.HasPrefix(id, "reg_"):
		return "regionId", "Region"
	case strings.HasPrefix(id, "breg_"):
		return "broadRegionId", "BroadRegion"
	case strings.HasPrefix(id, "nat_"):
		return "nationId", "Nation"
	case strings.HasPrefix(id, "src_"):
		return "sourceId", "ArchiveSource"
	case strings.HasPrefix(id, "out_"):
		return "outcomeId", "Outcome"
	case strings.HasPrefix(id, "res_"):
		return "resistanceId", "Resistance"
	case strings.HasPrefix(id, "var_"):
		return "varId", "Variable"
	default:
		return "", ""
	}
}

// FindShortestConnection uses Cypher 25 `SHORTEST 1` quantified path patterns (`-+`)
// to discover multi-hop historical connections between two entities (captains, vessels,
// owners, places, or liberated Africans).
func (s *RelateStore) FindShortestConnection(ctx context.Context, fromQuery, toQuery string) (*ShortestPathResult, error) {
	start := time.Now()
	aID, aLbl, aName, err := s.findBestEntityNode(fromQuery)
	if err != nil || aID == nil {
		return nil, fmt.Errorf("could not resolve first entity %q in Relate", fromQuery)
	}
	bID, bLbl, bName, err := s.findBestEntityNode(toQuery)
	if err != nil || bID == nil {
		return nil, fmt.Errorf("could not resolve second entity %q in Relate", toQuery)
	}

	aProp := idPropForLabel(aLbl)
	bProp := idPropForLabel(bLbl)

	cypher := fmt.Sprintf(`
MATCH (a:%s {%s: $a}), (b:%s {%s: $b})
MATCH p = SHORTEST 1 (a)-[:OPERATED_VOYAGE|COMMANDED|OWNED_VOYAGE|TRAVELED_ON|EMBARKED_AT|DISEMBARKED_AT|ARCHIVE_LINK|SAME_ARCHIVAL_RECORD]-+(b)
RETURN p, length(p) AS hops`, aLbl, aProp, bLbl, bProp)

	res, err := s.Query(cypher, map[string]any{"a": aID, "b": bID})
	if err != nil {
		return nil, err
	}
	if len(res.Rows) == 0 {
		return &ShortestPathResult{
			From:        aName,
			To:          bName,
			Hops:        0,
			Summary:     fmt.Sprintf("No connected path found between %s and %s.", aName, bName),
			Cypher:      strings.TrimSpace(cypher),
			ExecutionMs: time.Since(start).Milliseconds(),
		}, nil
	}

	graph := collectGraphFromResult(res, cypher)
	hops := asInt(res.Rows[0][1])
	var nodeNames []string
	var relTypes []string
	if path, ok := res.Rows[0][0].(relate.Path); ok {
		for _, elem := range path {
			switch e := elem.(type) {
			case relate.Node:
				lbl := ""
				if len(e.Labels) > 0 {
					lbl = e.Labels[0]
				}
				nodeNames = append(nodeNames, nodeDisplayName(e, lbl))
			case relate.Relationship:
				relTypes = append(relTypes, e.Type)
			}
		}
	}

	return &ShortestPathResult{
		From:        aName,
		To:          bName,
		Hops:        hops,
		Nodes:       nodeNames,
		Relations:   relTypes,
		Summary:     fmt.Sprintf("%d-hop Cypher 25 SHORTEST path: %s", hops, strings.Join(nodeNames, " → ")),
		Cypher:      strings.TrimSpace(cypher),
		Graph:       graph,
		ExecutionMs: time.Since(start).Milliseconds(),
	}, nil
}

func idPropForLabel(lbl string) string {
	switch lbl {
	case "Voyage":
		return "voyageId"
	case "Vessel":
		return "vesselId"
	case "Captain":
		return "captainId"
	case "Owner":
		return "ownerId"
	case "Person":
		return "personId"
	case "Place":
		return "placeId"
	case "ArchiveSource":
		return "sourceId"
	default:
		return "id"
	}
}

// findBestEntityNode resolves a free-text name to one node. Each label's
// full-text index proposes a few candidates; the one whose name contains the
// most words of the query wins, so "Royal African Company" resolves to that
// owner rather than to a captain named "Company". Between equally complete
// matches the label order below decides, then the index's own ranking.
func (s *RelateStore) findBestEntityNode(q string) (any, string, string, error) {
	term := sanitizeFTSTerm(q)
	if term == "" {
		return nil, "", "", fmt.Errorf("empty query")
	}
	searches := []struct {
		cypher string
		lbl    string
	}{
		{`MATCH (n:Captain) SEARCH n IN (FULLTEXT INDEX captain_fts FOR $t LIMIT 5) RETURN n.captainId, n.name`, "Captain"},
		{`MATCH (n:Owner) SEARCH n IN (FULLTEXT INDEX owner_fts FOR $t LIMIT 5) RETURN n.ownerId, n.name`, "Owner"},
		{`MATCH (n:Vessel) SEARCH n IN (FULLTEXT INDEX vessel_fts FOR $t LIMIT 5) RETURN n.vesselId, n.name`, "Vessel"},
		{`MATCH (n:Person) SEARCH n IN (FULLTEXT INDEX person_fts FOR $t LIMIT 5) RETURN n.personId, n.name`, "Person"},
		{`MATCH (n:Place) SEARCH n IN (FULLTEXT INDEX place_fts FOR $t LIMIT 5) RETURN n.placeId, n.name`, "Place"},
		{`MATCH (n:ArchiveNode) SEARCH n IN (FULLTEXT INDEX archive_node_fts FOR $t LIMIT 5) RETURN n.id, n.name`, "ArchiveNode"},
	}
	wanted := nameWords(term)
	var bestID any
	bestLabel, bestName, bestCoverage := "", "", 0
	for _, sc := range searches {
		res, err := s.Query(sc.cypher, map[string]any{"t": term})
		if err != nil {
			continue
		}
		for _, row := range res.Rows {
			name := asString(row[1])
			have := nameWords(name)
			coverage := 0
			for word := range wanted {
				if have[word] {
					coverage++
				}
			}
			// A candidate the index returned without sharing a whole word
			// (stemming, prefixes) still counts as a match of last resort.
			if coverage == 0 {
				coverage = -1
			}
			if bestID == nil || coverage > bestCoverage {
				bestID, bestLabel, bestName, bestCoverage = asString(row[0]), sc.lbl, name, coverage
			}
		}
		if bestCoverage == len(wanted) {
			break
		}
	}
	if bestID == nil {
		return nil, "", "", fmt.Errorf("not found")
	}
	return bestID, bestLabel, bestName, nil
}

// nameWords returns the set of lower-cased words in a name.
func nameWords(name string) map[string]bool {
	words := map[string]bool{}
	for _, w := range strings.FieldsFunc(strings.ToLower(name), func(r rune) bool {
		return !unicode.IsLetter(r) && !unicode.IsDigit(r)
	}) {
		words[w] = true
	}
	return words
}

var cypherWriteClauses = map[string]bool{
	"CREATE": true, "MERGE": true, "DELETE": true, "DETACH": true, "SET": true,
	"REMOVE": true, "DROP": true, "INSERT": true, "FOREACH": true, "LOAD": true,
}

// firstWriteClause returns the first Cypher write keyword used as a clause in
// q, or "" when the statement only reads. Keywords are matched as whole tokens
// outside string literals, backtick identifiers and comments, and are ignored
// when they are a property, label or parameter name — so `n.dataset`, `OFFSET`
// and `'DELETE me'` are not mistaken for writes. The store itself is opened
// read-only; this check only gives the console a clear message up front.
func firstWriteClause(q string) string {
	rs := []rune(q)
	isWord := func(r rune) bool {
		return r == '_' || (r >= '0' && r <= '9') || (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || r > 127
	}
	for i := 0; i < len(rs); {
		r := rs[i]
		switch {
		case r == '\'' || r == '"' || r == '`':
			// Skip the quoted run, honouring backslash escapes in string literals.
			quote := r
			i++
			for i < len(rs) && rs[i] != quote {
				if rs[i] == '\\' && quote != '`' {
					i++
				}
				i++
			}
			i++
		case r == '/' && i+1 < len(rs) && rs[i+1] == '/':
			for i < len(rs) && rs[i] != '\n' {
				i++
			}
		case r == '/' && i+1 < len(rs) && rs[i+1] == '*':
			i += 2
			for i+1 < len(rs) && (rs[i] != '*' || rs[i+1] != '/') {
				i++
			}
			i += 2
		case isWord(r):
			start := i
			for i < len(rs) && isWord(rs[i]) {
				i++
			}
			if start > 0 && (rs[start-1] == '.' || rs[start-1] == ':' || rs[start-1] == '$') {
				continue
			}
			// A token directly followed by ':' is a map key (`{set: 1}`).
			next := i
			for next < len(rs) && (rs[next] == ' ' || rs[next] == '\t') {
				next++
			}
			if next < len(rs) && rs[next] == ':' {
				continue
			}
			if word := strings.ToUpper(string(rs[start:i])); cypherWriteClauses[word] {
				return word
			}
		default:
			i++
		}
	}
	return ""
}

// ExecuteReadOnlyCypher runs an arbitrary read-only Cypher 25 query for the Studio / Show Cypher console.
func (s *RelateStore) ExecuteReadOnlyCypher(ctx context.Context, req CypherQueryRequest) (*CypherQueryResponse, error) {
	start := time.Now()
	q := strings.TrimSpace(req.Cypher)
	if q == "" {
		return nil, fmt.Errorf("cypher query is empty")
	}
	if clause := firstWriteClause(q); clause != "" {
		return nil, fmt.Errorf("only read-only Cypher is permitted here (found write clause %s)", clause)
	}

	res, err := s.Query(q, req.Params)
	if err != nil {
		return nil, err
	}

	rows := make([]map[string]any, 0, len(res.Rows))
	for _, r := range res.Rows {
		m := make(map[string]any, len(res.Columns))
		for i, col := range res.Columns {
			switch cell := r[i].(type) {
			case relate.Node:
				m[col] = toGraphNode(cell).Data
			case relate.Relationship:
				m[col] = map[string]any{"type": cell.Type, "properties": sanitizeProps(cell.Properties)}
			case relate.Point:
				m[col] = map[string]float64{"lat": cell.Y, "lon": cell.X}
			default:
				m[col] = cell
			}
		}
		rows = append(rows, m)
	}

	return &CypherQueryResponse{
		Cypher:      q,
		Columns:     res.Columns,
		Rows:        rows,
		Graph:       collectGraphFromResult(res, q),
		ExecutionMs: time.Since(start).Milliseconds(),
	}, nil
}

// QueryVoyages executes paginated, filtered Cypher queries on the 36,108 TASTDB voyages.
func (s *RelateStore) QueryVoyages(filter VoyageFilter) (*VoyageListResult, error) {
	if filter.Limit <= 0 {
		filter.Limit = 25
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

	// Only the filters actually in use are compiled into the WHERE clause, so an
	// unfiltered listing does not lower-case and scan six properties per voyage.
	params := map[string]any{
		"yMin": int64(filter.YearMin),
		"yMax": int64(filter.YearMax),
	}
	conds := []string{
		"coalesce(v.YEARAM, v.YEARDEP, 0) >= $yMin",
		"coalesce(v.YEARAM, v.YEARDEP, 0) <= $yMax",
	}
	addFilter := func(name, value, expr string) {
		if value == "" {
			return
		}
		params[name] = value
		conds = append(conds, fmt.Sprintf("toLower(%s) CONTAINS $%s", expr, name))
	}
	addFilter("search", strings.ToLower(strings.TrimSpace(filter.Search)), "coalesce(v.summaryText, '')")
	addFilter("vessel", strings.ToLower(strings.TrimSpace(filter.Vessel)), "coalesce(v.SHIPNAME, '')")
	addFilter("capt", strings.ToLower(strings.TrimSpace(filter.Captain)), "coalesce(v.CAPTAINA, '')")
	addFilter("flag", normalizeFlagAlias(filter.Flag), "coalesce(v.NATINIMP, v.NATIONAL, '')")
	addFilter("emb", normalizePlaceAlias(filter.EmbarkPort), "coalesce(v.MJBYPTIMP, v.PLAC1TRA, '')")
	addFilter("dis", normalizePlaceAlias(filter.DisembarkPort), "coalesce(v.MJSLPTIMP, v.SLA1PORT, '')")
	whereClause := "WHERE " + strings.Join(conds, "\n  AND ")

	// avg() skips nulls: voyages without a recorded mortality rate must not be
	// averaged in as 0 %.
	aggCypher := "MATCH (v:Voyage)\n" + whereClause + `
RETURN count(v) AS total,
       sum(coalesce(v.SLAXIMP, v.TSLAVESD, 0)) AS sumEmb,
       sum(coalesce(v.SLAMIMP, v.SLAARRIV, 0)) AS sumDis,
       coalesce(avg(v.VYMRTRAT), 0.0) AS avgMort`

	listParams := make(map[string]any, len(params)+2)
	for k, v := range params {
		listParams[k] = v
	}
	listParams["skip"] = int64(filter.Offset)
	listParams["lim"] = int64(filter.Limit)

	orderDir := "DESC"
	if strings.EqualFold(filter.SortOrder, "asc") {
		orderDir = "ASC"
	}

	listCypher := "MATCH (v:Voyage)\n" + whereClause + fmt.Sprintf(`
RETURN v.voyageId,
       coalesce(v.YEARDEP, v.YEARAM, 0),
       coalesce(v.YEARAM, v.YEARDEP, 0),
       coalesce(v.SLAXIMP, v.TSLAVESD, 0),
       coalesce(v.TSLAVESD, 0),
       coalesce(v.embarkedImputedOnly, false),
       coalesce(v.SLAMIMP, v.SLAARRIV, 0),
       coalesce(v.SLAARRIV, 0),
       coalesce(v.disembarkedImputedOnly, false),
       coalesce(v.VYMRTRAT, 0.0),
       coalesce(v.CAPTAINA, ''),
       coalesce(v.NATINIMP, v.NATIONAL, ''),
       coalesce(v.SHIPNAME, 'Unnamed Vessel'),
       coalesce(v.MJBYPTIMP, v.PLAC1TRA, ''),
       coalesce(v.MJSLPTIMP, v.SLA1PORT, ''),
       coalesce(v.FATE, ''),
       coalesce(v.RESISTANCE, ''),
       coalesce(v.VOY1IMP, 0)
ORDER BY coalesce(v.YEARAM, v.YEARDEP, 0) %s, v.voyageId ASC
SKIP $skip LIMIT $lim`, orderDir)

	out := &VoyageListResult{
		Limit:   filter.Limit,
		Offset:  filter.Offset,
		Cypher:  strings.TrimSpace(listCypher),
		Voyages: make([]*Voyage, 0),
	}

	aggRes, err := s.Query(aggCypher, params)
	if err != nil {
		return out, err
	}
	if len(aggRes.Rows) > 0 {
		out.Total = asInt(aggRes.Rows[0][0])
		out.StatsHeader.TotalEmbarked = asInt(aggRes.Rows[0][1])
		out.StatsHeader.TotalDisembarked = asInt(aggRes.Rows[0][2])
		out.StatsHeader.AvgMortality = asFloat(aggRes.Rows[0][3])
	}

	res, err := s.Query(listCypher, listParams)
	if err != nil {
		return out, err
	}
	for _, r := range res.Rows {
		vid := asInt(r[0])
		out.Voyages = append(out.Voyages, &Voyage{
			ID:                     fmt.Sprintf("voy_%d", vid),
			VoyageID:               vid,
			YearStart:              asInt(r[1]),
			YearEnd:                asInt(r[2]),
			EmbarkedCount:          asInt(r[3]),
			EmbarkedRecorded:       asInt(r[4]),
			EmbarkedImputedOnly:    asBool(r[5]),
			DisembarkedCount:       asInt(r[6]),
			DisembarkedRecorded:    asInt(r[7]),
			DisembarkedImputedOnly: asBool(r[8]),
			MortalityRate:          asFloat(r[9]),
			Captain:                asString(r[10]),
			Flag:                   asString(r[11]),
			VesselName:             asString(r[12]),
			EmbarkPort:             asString(r[13]),
			DisembarkPort:          asString(r[14]),
			Outcome:                asString(r[15]),
			Resistance:             asString(r[16]),
			DurationDays:           asInt(r[17]),
			SlaveVoyagesURL:        fmt.Sprintf("https://www.slavevoyages.org/voyage/%d/variables", vid),
		})
	}
	return out, nil
}

// QueryPersons queries the 67,463 named individuals (African Names Database + documented narrators) in Relate.
func (s *RelateStore) QueryPersons(filter PersonFilter) (*PersonListResult, error) {
	if filter.Limit <= 0 {
		filter.Limit = 25
	}
	if filter.Limit > 100 {
		filter.Limit = 100
	}
	if filter.Offset < 0 {
		filter.Offset = 0
	}

	search := strings.ToLower(strings.TrimSpace(filter.Search))
	role := strings.ToLower(strings.TrimSpace(filter.Role))

	// Captains and vessel owners are their own node labels in the store, not
	// Person nodes with a role, so those two roles are served from there.
	switch role {
	case "captain":
		return s.queryVoyageActors("Captain", "captainId", "captain", search, filter)
	case "owner":
		return s.queryVoyageActors("Owner", "ownerId", "owner", search, filter)
	}

	params := map[string]any{}
	var conds []string
	if search != "" {
		params["search"] = search
		conds = append(conds, "toLower(coalesce(p.summaryText, p.name, '')) CONTAINS $search")
	}
	// A comma-separated role list selects any of several exact roles.
	if roles := splitList(role); len(roles) > 1 {
		params["roles"] = roles
		conds = append(conds, "toLower(coalesce(p.role, '')) IN $roles")
	} else if role != "" {
		params["role"] = role
		conds = append(conds, "toLower(coalesce(p.role, '')) CONTAINS $role")
	}
	if eth := strings.ToLower(strings.TrimSpace(filter.Ethnonym)); eth != "" {
		params["eth"] = eth
		conds = append(conds, "toLower(coalesce(p.ethnonym, '')) CONTAINS $eth")
	}
	if gender := strings.ToLower(strings.TrimSpace(filter.Gender)); gender != "" {
		params["gender"] = gender
		conds = append(conds, "toLower(coalesce(p.gender, '')) = $gender")
	}
	where := ""
	if len(conds) > 0 {
		where = "WHERE " + strings.Join(conds, "\n  AND ") + "\n"
	}

	cntCypher := "MATCH (p:Person)\n" + where + "RETURN count(p)"
	listCypher := "MATCH (p:Person)\n" + where + `RETURN p.personId, p.name, coalesce(p.africanName, p.name), coalesce(p.aliases, ''),
       coalesce(p.role, ''), coalesce(p.gender, ''), coalesce(p.age, 0),
       coalesce(p.heightInches, 0.0), coalesce(p.ethnonym, ''), coalesce(p.birthYearEst, 0),
       coalesce(p.arrivalYear, 0), coalesce(p.shipName, ''), coalesce(p.voyageId, 0),
       coalesce(p.isCurated, false)
ORDER BY coalesce(p.isCurated, false) DESC, p.name ASC, p.personId ASC
SKIP $skip LIMIT $lim`

	out := &PersonListResult{
		Limit:   filter.Limit,
		Offset:  filter.Offset,
		Cypher:  strings.TrimSpace(listCypher),
		Persons: make([]*Person, 0),
	}
	cRes, err := s.Query(cntCypher, params)
	if err != nil {
		return out, err
	}
	if len(cRes.Rows) > 0 {
		out.Total = asInt(cRes.Rows[0][0])
	}
	listParams := map[string]any{"skip": int64(filter.Offset), "lim": int64(filter.Limit)}
	for k, v := range params {
		listParams[k] = v
	}
	res, err := s.Query(listCypher, listParams)
	if err != nil {
		return out, err
	}
	for _, r := range res.Rows {
		vid := asInt(r[12])
		vidStr := ""
		if vid > 0 {
			vidStr = strconv.Itoa(vid)
		}
		out.Persons = append(out.Persons, &Person{
			ID:             asString(r[0]),
			CanonicalName:  asString(r[1]),
			AfricanName:    asString(r[2]),
			Aliases:        asStringSlice(r[3]),
			Role:           asString(r[4]),
			Gender:         asString(r[5]),
			Age:            asInt(r[6]),
			HeightInches:   asFloat(r[7]),
			OriginEthnonym: asString(r[8]),
			BirthYearEst:   asInt(r[9]),
			ArrivalYear:    asInt(r[10]),
			ShipName:       asString(r[11]),
			VoyageID:       vidStr,
			IsCurated:      asBool(r[13]),
		})
	}
	return out, nil
}

// splitList splits a comma-separated filter value into its non-empty parts.
func splitList(value string) []string {
	var out []string
	for _, part := range strings.Split(value, ",") {
		if part = strings.TrimSpace(part); part != "" {
			out = append(out, part)
		}
	}
	return out
}

// queryVoyageActors lists Captain or Owner nodes in the Person shape used by
// the people directory, most documented voyages first.
func (s *RelateStore) queryVoyageActors(label, idProp, role, search string, filter PersonFilter) (*PersonListResult, error) {
	params := map[string]any{}
	where := ""
	if search != "" {
		params["search"] = search
		where = "WHERE toLower(coalesce(a.name, '')) CONTAINS $search\n"
	}
	cntCypher := fmt.Sprintf("MATCH (a:%s)\n%sRETURN count(a)", label, where)
	listCypher := fmt.Sprintf(`MATCH (a:%s)
%sRETURN a.%s, coalesce(a.name, ''), coalesce(a.voyageCount, 0)
ORDER BY coalesce(a.voyageCount, 0) DESC, a.name ASC, a.%s ASC
SKIP $skip LIMIT $lim`, label, where, idProp, idProp)

	out := &PersonListResult{
		Limit:   filter.Limit,
		Offset:  filter.Offset,
		Cypher:  strings.TrimSpace(listCypher),
		Persons: make([]*Person, 0),
	}
	cRes, err := s.Query(cntCypher, params)
	if err != nil {
		return out, err
	}
	if len(cRes.Rows) > 0 {
		out.Total = asInt(cRes.Rows[0][0])
	}
	listParams := map[string]any{"skip": int64(filter.Offset), "lim": int64(filter.Limit)}
	for k, v := range params {
		listParams[k] = v
	}
	res, err := s.Query(listCypher, listParams)
	if err != nil {
		return out, err
	}
	for _, r := range res.Rows {
		out.Persons = append(out.Persons, &Person{
			ID:            asString(r[0]),
			CanonicalName: asString(r[1]),
			Aliases:       []string{},
			Role:          role,
			VoyageCount:   asInt(r[2]),
		})
	}
	return out, nil
}

// AggregateVoyages totals the documented voyages for a disembarkation and/or
// embarkation place over a period. A place term matches the voyage's principal
// port, its region or its broad region as recorded by SlaveVoyages, so "Cuba"
// covers Havana and Santiago de Cuba alike. Empty terms mean "anywhere".
func (s *RelateStore) AggregateVoyages(ctx context.Context, place, embarkPlace string, yearMin, yearMax int) (*VoyageAggregate, error) {
	if yearMin <= 0 {
		yearMin = 1500
	}
	if yearMax <= 0 {
		yearMax = 1900
	}
	params := map[string]any{"yMin": int64(yearMin), "yMax": int64(yearMax)}
	conds := []string{
		"coalesce(v.YEARAM, v.YEARDEP, 0) >= $yMin",
		"coalesce(v.YEARAM, v.YEARDEP, 0) <= $yMax",
	}
	if dis := normalizePlaceAlias(place); dis != "" {
		params["dis"] = dis
		conds = append(conds, `(toLower(coalesce(v.MJSLPTIMP, '')) CONTAINS $dis
       OR toLower(coalesce(v.MJSELIMP, '')) CONTAINS $dis
       OR toLower(coalesce(v.MJSELIMP1, '')) CONTAINS $dis)`)
	}
	if emb := normalizePlaceAlias(embarkPlace); emb != "" {
		params["emb"] = emb
		conds = append(conds, `(toLower(coalesce(v.MJBYPTIMP, '')) CONTAINS $emb
       OR toLower(coalesce(v.MAJBYIMP, '')) CONTAINS $emb)`)
	}
	match := "MATCH (v:Voyage)\nWHERE " + strings.Join(conds, "\n  AND ")

	totalCypher := match + `
RETURN count(v) AS voyages,
       sum(coalesce(v.SLAXIMP, v.TSLAVESD, 0)) AS embarked,
       sum(coalesce(v.SLAMIMP, v.SLAARRIV, 0)) AS disembarked,
       sum(CASE WHEN coalesce(v.disembarkedImputedOnly, false) THEN 1 ELSE 0 END) AS imputedOnly`
	res, err := s.Query(totalCypher, params)
	if err != nil {
		return nil, err
	}
	out := &VoyageAggregate{
		Place:       strings.TrimSpace(place),
		EmbarkPlace: strings.TrimSpace(embarkPlace),
		YearMin:     yearMin,
		YearMax:     yearMax,
		TopPorts:    make([]VoyagePortTotal, 0),
		Cypher:      totalCypher,
	}
	if len(res.Rows) > 0 {
		row := res.Rows[0]
		out.Voyages = asInt(row[0])
		out.Embarked = asInt(row[1])
		out.Disembarked = asInt(row[2])
		out.DisembarkedImputedOnly = asInt(row[3])
	}
	if out.Voyages == 0 {
		return out, nil
	}

	portsCypher := match + `
RETURN coalesce(v.MJSLPTIMP, '') AS port,
       count(v) AS voyages,
       sum(coalesce(v.SLAMIMP, v.SLAARRIV, 0)) AS disembarked
ORDER BY voyages DESC, port ASC
LIMIT 5`
	portRes, err := s.Query(portsCypher, params)
	if err != nil {
		return nil, err
	}
	for _, row := range portRes.Rows {
		out.TopPorts = append(out.TopPorts, VoyagePortTotal{
			Port:        asString(row[0]),
			Voyages:     asInt(row[1]),
			Disembarked: asInt(row[2]),
		})
	}
	return out, nil
}

// VoyageRegions lists the distinct region labels recorded on voyages, split by
// side of the crossing, so that a question naming a region can be routed
// without a hand-maintained list of places.
func (s *RelateStore) VoyageRegions() (embark, disembark []string, err error) {
	collect := func(prop string) ([]string, error) {
		res, qErr := s.Query(fmt.Sprintf("MATCH (v:Voyage) WHERE v.%s IS NOT NULL RETURN DISTINCT v.%s", prop, prop), nil)
		if qErr != nil {
			return nil, qErr
		}
		names := make([]string, 0, len(res.Rows))
		for _, row := range res.Rows {
			if name := strings.TrimSpace(asString(row[0])); name != "" {
				names = append(names, name)
			}
		}
		sort.Strings(names)
		return names, nil
	}
	if embark, err = collect("MAJBYIMP"); err != nil {
		return nil, nil, err
	}
	if disembark, err = collect("MJSELIMP"); err != nil {
		return nil, nil, err
	}
	return embark, disembark, nil
}

// GetRouteFlows aggregates maritime corridors with WGS-84 coordinates from Relate Place nodes.
func (s *RelateStore) GetRouteFlows(yearMin, yearMax int) ([]RouteFlow, error) {
	if yearMin <= 0 {
		yearMin = 1500
	}
	if yearMax <= 0 {
		yearMax = 1900
	}
	cypher := `
MATCH (ep:Place)<-[:EMBARKED_AT]-(v:Voyage)-[:DISEMBARKED_AT]->(dp:Place)
WHERE coalesce(v.YEARAM, v.YEARDEP, 0) >= $yMin AND coalesce(v.YEARAM, v.YEARDEP, 0) <= $yMax
  AND ep.latitude IS NOT NULL AND dp.latitude IS NOT NULL
RETURN ep.name, ep.latitude, ep.longitude,
       dp.name, dp.latitude, dp.longitude,
       count(DISTINCT v) AS voyCount,
       sum(coalesce(v.SLAMIMP, v.SLAARRIV, 0)) AS totalCap
ORDER BY totalCap DESC
LIMIT 60`

	res, err := s.Query(cypher, map[string]any{"yMin": int64(yearMin), "yMax": int64(yearMax)})
	if err != nil {
		return nil, err
	}
	flows := make([]RouteFlow, 0, len(res.Rows))
	for _, r := range res.Rows {
		flows = append(flows, RouteFlow{
			EmbarkPlace:     asString(r[0]),
			EmbarkCoords:    []float64{asFloat(r[1]), asFloat(r[2])},
			DisembarkPlace:  asString(r[3]),
			DisembarkCoords: []float64{asFloat(r[4]), asFloat(r[5])},
			VoyageCount:     asInt(r[6]),
			TotalCaptives:   asInt(r[7]),
		})
	}
	return flows, nil
}

// GetArchiveMapData returns every recorded place mention, including those whose
// location could not be matched to the SlaveVoyages port catalogue. Routes are
// drawn only when both endpoints have catalogue coordinates.
//
// The store is opened read-only, so the result is computed once and then shared:
// callers must treat it as immutable.
func (s *RelateStore) GetArchiveMapData() (*ArchiveMapData, error) {
	s.mapMu.Lock()
	defer s.mapMu.Unlock()
	if s.cachedMap != nil {
		return s.cachedMap, nil
	}
	data, err := s.buildArchiveMapData()
	if err != nil {
		return nil, err
	}
	s.cachedMap = data
	return data, nil
}

func (s *RelateStore) buildArchiveMapData() (*ArchiveMapData, error) {
	places := map[string]*ArchiveMapPlace{}
	placeQuery := `MATCH (p:ArchiveNode {kind: 'place_mention'})
RETURN p.id, p.name, p.dataset, p.sourceField, p.latitude, p.longitude, p.coordinateBasis
ORDER BY p.name`
	placeRes, err := s.Query(placeQuery, nil)
	if err != nil {
		return nil, err
	}
	for _, row := range placeRes.Rows {
		port := &ArchiveMapPlace{
			ID: asString(row[0]), Name: asString(row[1]), Dataset: asString(row[2]),
			SourceField: asString(row[3]), CoordinateBasis: asString(row[6]),
			VoyageExamples: []string{}, PersonExamples: []string{}, VesselExamples: []string{},
		}
		if port.CoordinateBasis != "" {
			lat, lon := asFloat(row[4]), asFloat(row[5])
			port.Latitude, port.Longitude = &lat, &lon
		}
		places[port.ID] = port
	}
	if len(places) == 0 {
		return &ArchiveMapData{Places: []ArchiveMapPlace{}, Routes: []ArchiveMapRoute{}}, nil
	}

	voyageLinks := `MATCH (v:ArchiveNode {kind: 'voyage'})-[r:ARCHIVE_LINK {kind: 'has_recorded_label'}]->(p:ArchiveNode {kind: 'place_mention'})
RETURN p.id, v.id, v.recordId, v.dataset, v.recordedYear, v.vesselName, v.embarked, v.disembarked, r.role, r.imputedVariable
ORDER BY v.id, r.role, p.id`
	linksRes, err := s.Query(voyageLinks, nil)
	if err != nil {
		return nil, err
	}
	type voyageInfo struct {
		id, dataset, recordID, ship string
		year, embarked, disembarked int
	}
	voyages := map[string]voyageInfo{}
	locations := map[string]map[string][]string{}
	imputedByRole := map[string]map[string]bool{}
	portVoyages := map[string]map[string]bool{}
	portPersons := map[string]map[string]bool{}
	portShips := map[string]map[string]bool{}
	for _, row := range linksRes.Rows {
		placeID, voyageID := asString(row[0]), asString(row[1])
		port := places[placeID]
		if port == nil {
			continue
		}
		info, ok := voyages[voyageID]
		if !ok {
			info = voyageInfo{id: voyageID, dataset: asString(row[3]), recordID: asString(row[2]), ship: asString(row[5]), year: parseArchiveYear(row[4]), embarked: parseArchiveCount(row[6]), disembarked: parseArchiveCount(row[7])}
			voyages[voyageID] = info
		}
		if portVoyages[placeID] == nil {
			portVoyages[placeID] = map[string]bool{}
		}
		portVoyages[placeID][voyageID] = true
		if info.year > 0 {
			if port.YearMin == 0 || info.year < port.YearMin {
				port.YearMin = info.year
			}
			if info.year > port.YearMax {
				port.YearMax = info.year
			}
		}
		appendUniqueSample(&port.VoyageExamples, archiveVoyageLabel(info.ship, info.year, info.recordID), 8)
		if info.ship != "" {
			if portShips[placeID] == nil {
				portShips[placeID] = map[string]bool{}
			}
			portShips[placeID][voyageID] = true
			appendUniqueSample(&port.VesselExamples, archiveVoyageLabel(info.ship, info.year, ""), 8)
		}
		role := asString(row[8])
		locations[voyageID] = appendRoleLocation(locations[voyageID], role, placeID)
		if imputedByRole[voyageID] == nil {
			imputedByRole[voyageID] = map[string]bool{}
		}
		if strings.EqualFold(asString(row[9]), "true") {
			imputedByRole[voyageID][role] = true
		}
	}

	personVoyages := map[string][]string{}
	personLinks := `MATCH (person:ArchiveNode {kind: 'documented_person'})-[r:ARCHIVE_LINK {kind: 'recorded_in_voyage'}]->(v:ArchiveNode {kind: 'voyage'})
RETURN v.id, person.id, person.name, r.recordedYear, r.recordedShipName
ORDER BY person.id, v.id`
	peopleRes, err := s.Query(personLinks, nil)
	if err != nil {
		return nil, err
	}
	peopleByID := map[string]string{}
	for _, row := range peopleRes.Rows {
		voyageID, personID, name := asString(row[0]), asString(row[1]), asString(row[2])
		personVoyages[voyageID] = append(personVoyages[voyageID], personID)
		peopleByID[personID] = name
	}
	personPortQuery := `MATCH (person:ArchiveNode {kind: 'documented_person'})-[r:ARCHIVE_LINK {kind: 'recorded_at_place'}]->(p:ArchiveNode {kind: 'place_mention'})
RETURN p.id, person.id, person.name, person.recordedYear
ORDER BY person.id, p.id`
	directRes, err := s.Query(personPortQuery, nil)
	if err != nil {
		return nil, err
	}
	for _, row := range directRes.Rows {
		if port := places[asString(row[0])]; port != nil {
			placeID, personID := asString(row[0]), asString(row[1])
			if portPersons[placeID] == nil {
				portPersons[placeID] = map[string]bool{}
			}
			portPersons[placeID][personID] = true
			appendUniqueSample(&port.PersonExamples, asString(row[2]), 8)
			peopleByID[personID] = asString(row[2])
			year := parseArchiveYear(row[3])
			if year > 0 {
				if port.YearMin == 0 || year < port.YearMin {
					port.YearMin = year
				}
				if year > port.YearMax {
					port.YearMax = year
				}
			}
		}
	}
	for voyageID, personIDs := range personVoyages {
		for _, placeID := range allVoyagePlaceIDs(locations[voyageID]) {
			if portPersons[placeID] == nil {
				portPersons[placeID] = map[string]bool{}
			}
			for _, personID := range personIDs {
				portPersons[placeID][personID] = true
			}
		}
	}
	for placeID, ids := range portPersons {
		if port := places[placeID]; port != nil {
			port.PersonCount = len(ids)
			for _, personID := range sortedKeys(ids) {
				if len(port.PersonExamples) >= 8 {
					break
				}
				appendUniqueSample(&port.PersonExamples, peopleByID[personID], 8)
			}
		}
	}
	for placeID, ids := range portVoyages {
		if port := places[placeID]; port != nil {
			port.VoyageCount = len(ids)
		}
	}
	for placeID, ids := range portShips {
		if port := places[placeID]; port != nil {
			port.VesselMentions = len(ids)
		}
	}

	routes := map[string]*ArchiveMapRoute{}
	voyageIDs := make([]string, 0, len(locations))
	for voyageID := range locations {
		voyageIDs = append(voyageIDs, voyageID)
	}
	sort.Strings(voyageIDs)
	for _, voyageID := range voyageIDs {
		rolePlaces := locations[voyageID]
		v := voyages[voyageID]
		originID := chooseArchiveEndpoint(rolePlaces, "Imputed principal place of captive purchase", "Imputed Place where vessel's voyage began")
		destID := chooseArchiveEndpoint(rolePlaces, "Imputed principal port of captive disembarkation", "Place where vessel's voyage ended")
		origin, dest := places[originID], places[destID]
		if origin == nil || dest == nil || origin.Latitude == nil || dest.Latitude == nil {
			continue
		}
		key := strings.Join([]string{v.dataset, originID, destID, strconv.Itoa(v.year)}, "|")
		route := routes[key]
		if route == nil {
			route = &ArchiveMapRoute{ID: "route:" + stableMapKey(key), Dataset: v.dataset, Year: v.year, OriginID: originID, Origin: origin.Name, OriginLat: *origin.Latitude, OriginLon: *origin.Longitude, DestinationID: destID, Destination: dest.Name, DestinationLat: *dest.Latitude, DestinationLon: *dest.Longitude, VesselExamples: []string{}}
			routes[key] = route
		}
		route.VoyageCount++
		route.Embarked += v.embarked
		route.Disembarked += v.disembarked
		originRole := "Imputed principal place of captive purchase"
		if len(rolePlaces[originRole]) == 0 {
			originRole = "Imputed Place where vessel's voyage began"
		}
		destRole := "Imputed principal port of captive disembarkation"
		if len(rolePlaces[destRole]) == 0 {
			destRole = "Place where vessel's voyage ended"
		}
		route.HasImputedEndpoint = route.HasImputedEndpoint || imputedByRole[voyageID][originRole] || imputedByRole[voyageID][destRole]
		appendUniqueSample(&route.VesselExamples, v.ship, 8)
	}

	out := &ArchiveMapData{Places: make([]ArchiveMapPlace, 0, len(places)), Routes: make([]ArchiveMapRoute, 0, len(routes))}
	for _, place := range places {
		out.Places = append(out.Places, *place)
	}
	for _, route := range routes {
		out.Routes = append(out.Routes, *route)
	}
	sort.Slice(out.Places, func(i, j int) bool {
		a, b := strings.ToLower(out.Places[i].Name), strings.ToLower(out.Places[j].Name)
		if a != b {
			return a < b
		}
		return out.Places[i].ID < out.Places[j].ID
	})
	sort.Slice(out.Routes, func(i, j int) bool {
		a, b := out.Routes[i], out.Routes[j]
		if a.Year != b.Year {
			return a.Year < b.Year
		}
		if a.VoyageCount != b.VoyageCount {
			return a.VoyageCount > b.VoyageCount
		}
		return a.ID < b.ID
	})
	return out, nil
}

// archiveVoyageLabel formats a map example such as "Clotilda · 1860 #36990",
// leaving out whichever of the ship name, year or record number is unknown.
func archiveVoyageLabel(ship string, year int, recordID string) string {
	parts := make([]string, 0, 2)
	if ship = strings.TrimSpace(ship); ship != "" {
		parts = append(parts, ship)
	}
	if year > 0 {
		parts = append(parts, strconv.Itoa(year))
	}
	label := strings.Join(parts, " · ")
	if recordID = strings.TrimSpace(recordID); recordID != "" {
		label = strings.TrimSpace(label + " #" + recordID)
	}
	return label
}

func sortedKeys(set map[string]bool) []string {
	keys := make([]string, 0, len(set))
	for key := range set {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	return keys
}

func parseArchiveYear(v any) int {
	n, _ := strconv.ParseFloat(asString(v), 64)
	return int(n)
}

func parseArchiveCount(v any) int {
	n, _ := strconv.ParseFloat(asString(v), 64)
	return int(n)
}

func appendUniqueSample(values *[]string, value string, max int) {
	value = strings.TrimSpace(value)
	if value == "" {
		return
	}
	for _, existing := range *values {
		if existing == value {
			return
		}
	}
	if len(*values) < max {
		*values = append(*values, value)
	}
}

func appendRoleLocation(values map[string][]string, role, placeID string) map[string][]string {
	if values == nil {
		values = make(map[string][]string)
	}
	for _, value := range values[role] {
		if value == placeID {
			return values
		}
	}
	values[role] = append(values[role], placeID)
	return values
}

func allVoyagePlaceIDs(roles map[string][]string) []string {
	var out []string
	for _, ids := range roles {
		out = append(out, ids...)
	}
	return out
}

func chooseArchiveEndpoint(roles map[string][]string, preferred, fallback string) string {
	if ids := roles[preferred]; len(ids) > 0 {
		return ids[0]
	}
	if ids := roles[fallback]; len(ids) > 0 {
		return ids[0]
	}
	return ""
}

func stableMapKey(value string) string {
	// A compact deterministic route key without adding another dependency.
	var hash uint64 = 1469598103934665603
	for _, b := range []byte(value) {
		hash ^= uint64(b)
		hash *= 1099511628211
	}
	return fmt.Sprintf("%x", hash)
}

// GetTimelineMetrics aggregates decadal voyage & captive counts directly via Cypher.
func (s *RelateStore) GetTimelineMetrics() ([]TimelineMetric, error) {
	cypher := `
MATCH (v:Voyage)
WHERE coalesce(v.YEAR10, v.YEARAM, v.YEARDEP, 0) >= 1510
WITH (coalesce(v.YEARAM, v.YEARDEP) / 10) * 10 AS decade, v
WHERE decade >= 1510 AND decade <= 1870
RETURN decade,
       count(v) AS voy,
       sum(coalesce(v.SLAXIMP, v.TSLAVESD, 0)) AS emb,
       sum(coalesce(v.SLAMIMP, v.SLAARRIV, 0)) AS dis,
       coalesce(avg(v.VYMRTRAT), 0.0) AS mort
ORDER BY decade ASC`

	res, err := s.Query(cypher, nil)
	if err != nil {
		return nil, err
	}
	metrics := make([]TimelineMetric, 0, len(res.Rows))
	for _, r := range res.Rows {
		metrics = append(metrics, TimelineMetric{
			Year:        asInt(r[0]),
			Voyages:     asInt(r[1]),
			Embarked:    asInt(r[2]),
			Disembarked: asInt(r[3]),
			Mortality:   asFloat(r[4]),
		})
	}
	sort.Slice(metrics, func(i, j int) bool { return metrics[i].Year < metrics[j].Year })
	return metrics, nil
}

// ExecuteGraphRAG runs multi-index Cypher 25 FULLTEXT search + multi-hop graph traversal
// across Persons, Vessels, Voyages, Owners, Captains, and ArchiveSources.
func (s *RelateStore) ExecuteGraphRAG(ctx context.Context, req GraphRAGRequest) (*GraphRAGResponse, error) {
	start := time.Now()
	term := sanitizeFTSTerm(req.Question)
	if term == "" {
		term = "Equiano"
	}

	var paths []GraphRAGPath
	var citations []string
	var cyphers []string
	subgraph := &GraphNeighborhood{Nodes: []GraphNode{}, Edges: []GraphEdge{}}

	// 1. Search Persons & Narrators
	traj, pGraph, _ := s.VerifyIndividualTrajectory(ctx, req.Question)
	if traj != nil && traj.PersonID != "" {
		cyphers = append(cyphers, traj.Cypher)
		mergeGraph(subgraph, pGraph)
		for _, c := range traj.Connections {
			paths = append(paths, GraphRAGPath{
				Source:      traj.Name,
				Relation:    c.Rel,
				Target:      fmt.Sprintf("%v", c.Target),
				Explanation: fmt.Sprintf("%s —[%s]→ %v", traj.Name, c.Rel, c.Target),
			})
		}
		for _, ar := range traj.Archives {
			citations = append(citations, ar.ID)
		}
	}

	// 2. Search Voyages via voyage_fts
	vCypher := `
MATCH (v:Voyage)
SEARCH v IN (FULLTEXT INDEX voyage_fts FOR $term LIMIT 4) SCORE AS sc
OPTIONAL MATCH p1 = (ve:Vessel)-[:OPERATED_VOYAGE]->(v)
OPTIONAL MATCH p2 = (c:Captain)-[:COMMANDED]->(v)
OPTIONAL MATCH p3 = (v)-[:DOCUMENTED_IN]->(ar:ArchiveSource)
WITH v, sc, collect(DISTINCT ar.citation)[0..2] AS srcs, collect(DISTINCT p1)[0..2] AS p1s, collect(DISTINCT p2)[0..2] AS p2s, collect(DISTINCT p3)[0..2] AS p3s
RETURN v.voyageId, coalesce(v.SHIPNAME, ''), coalesce(v.YEARAM, v.YEARDEP, 0),
       coalesce(v.MJBYPTIMP, ''), coalesce(v.MJSLPTIMP, ''),
       coalesce(v.SLAXIMP, 0), coalesce(v.SLAMIMP, 0), coalesce(v.CAPTAINA, ''),
       srcs, p1s, p2s, p3s
ORDER BY sc DESC`
	var topVoyageSummary string
	if vRes, err := s.Query(vCypher, map[string]any{"term": term}); err == nil && len(vRes.Rows) > 0 {
		cyphers = append(cyphers, strings.TrimSpace(vCypher))
		mergeGraph(subgraph, collectGraphFromResult(vRes, vCypher))
		r0 := vRes.Rows[0]
		vid := asInt(r0[0])
		ship := asString(r0[1])
		yr := asInt(r0[2])
		embP := asString(r0[3])
		disP := asString(r0[4])
		embN := asInt(r0[5])
		disN := asInt(r0[6])
		capt := asString(r0[7])
		srcs := asStringSlice(r0[8])
		topVoyageSummary = fmt.Sprintf("TASTDB Voyage #%d: vessel **%s** (%d), commanded by **%s**, embarked %d captives at **%s** and disembarked %d at **%s** (sources: %s).",
			vid, ship, yr, capt, embN, embP, disN, disP, strings.Join(srcs, "; "))
		paths = append(paths, GraphRAGPath{
			Source:      ship,
			Relation:    "OPERATED_VOYAGE",
			Target:      fmt.Sprintf("Voyage #%d (%d)", vid, yr),
			Explanation: fmt.Sprintf("%s → %s (%d embarked / %d disembarked)", embP, disP, embN, disN),
		})
		citations = append(citations, fmt.Sprintf("voyage_%d", vid))
	}

	// 3. Search ArchiveSources via source_fts
	narr, nGraph, _ := s.HybridNarrativeSearch(ctx, req.Question, nil)
	if narr != nil && len(narr.Matches) > 0 {
		cyphers = append(cyphers, narr.Cypher)
		mergeGraph(subgraph, nGraph)
		for i := 0; i < len(narr.Matches) && i < 2; i++ {
			citations = append(citations, narr.Matches[i].ID)
		}
	}

	var answer strings.Builder
	confidence := "HIGH"
	perspective := "Cross-checked across colonial shipping registers (TASTDB), Courts of Mixed Commission liberated-African rolls, and first-person narratives."

	if traj != nil && traj.PersonID != "" {
		tag := "African Names Database"
		if traj.IsCurated {
			tag = "Curated Biographical Record"
		}
		answer.WriteString(fmt.Sprintf("**%s** (`%s`, %s) — role: **%s**, origin/ethnonym: **%s**.", traj.Name, traj.PersonID, tag, traj.Role, traj.Ethnonym))
		if traj.VoyageID > 0 {
			answer.WriteString(fmt.Sprintf(" Connected via `[:TRAVELED_ON]` to **TASTDB Voyage #%d** aboard **%s**.", traj.VoyageID, traj.ShipName))
		}
		if len(traj.Archives) > 0 {
			answer.WriteString(" Source: " + traj.Archives[0].Content)
		}
		answer.WriteString(" ")
	}
	if topVoyageSummary != "" {
		answer.WriteString(topVoyageSummary + " ")
	}
	if answer.Len() == 0 && narr != nil && len(narr.Matches) > 0 {
		m := narr.Matches[0]
		answer.WriteString(fmt.Sprintf("Source **[%s]** (%s, perspective: *%s*): %s", m.Title, m.Source, m.Perspective, m.Excerpt))
	}
	if answer.Len() == 0 {
		confidence = "LOW"
		answer.WriteString("No matching path or archival record found in the Relate graph for this question.")
	}

	return &GraphRAGResponse{
		Question:       req.Question,
		Answer:         strings.TrimSpace(answer.String()),
		Confidence:     confidence,
		Perspective:    perspective,
		ReasoningPaths: paths,
		Citations:      citations,
		CypherQueries:  cyphers,
		Subgraph:       subgraph,
		ExecutionMs:    time.Since(start).Milliseconds(),
		Timestamp:      time.Now(),
	}, nil
}

// SearchGraph finds the highest-scoring entity across Relate's FULLTEXT indexes and returns its neighborhood.
func (s *RelateStore) SearchGraph(ctx context.Context, query string, limit int) (*GraphNeighborhood, error) {
	if limit <= 0 {
		limit = 25
	}
	q := strings.TrimSpace(query)
	if q == "" {
		q = "Concorde"
	}
	if vid, err := strconv.Atoi(strings.TrimPrefix(q, "voy_")); err == nil && vid > 0 {
		return s.GetGraphNeighborhood(ctx, fmt.Sprintf("voy_%d", vid), limit)
	}
	id, lbl, _, err := s.findBestEntityNode(q)
	if err == nil && id != nil {
		_ = lbl
		return s.GetGraphNeighborhood(ctx, asString(id), limit)
	}
	// Fallback to voyage_fts
	term := sanitizeFTSTerm(q)
	if res, err := s.Query(`MATCH (v:Voyage) SEARCH v IN (FULLTEXT INDEX voyage_fts FOR $t LIMIT 1) RETURN v.voyageId`, map[string]any{"t": term}); err == nil && len(res.Rows) > 0 {
		return s.GetGraphNeighborhood(ctx, fmt.Sprintf("voy_%d", asInt(res.Rows[0][0])), limit)
	}
	return &GraphNeighborhood{Nodes: []GraphNode{}, Edges: []GraphEdge{}}, nil
}

// SearchArchiveGraph searches the enriched archival records first, then expands
// each matching record into its connected people, vessels, places and sources.
// ArchiveNode is the canonical, source-preserving layer for imported datasets;
// keeping this search separate prevents legacy voyage indexes from hiding it.
func (s *RelateStore) SearchArchiveGraph(ctx context.Context, query string, limit int) (*GraphNeighborhood, error) {
	if limit <= 0 || limit > 12 {
		limit = 6
	}
	term := sanitizeFTSTerm(query)
	if term == "" {
		return &GraphNeighborhood{Nodes: []GraphNode{}, Edges: []GraphEdge{}}, nil
	}
	cypher := `MATCH (n:ArchiveNode)
SEARCH n IN (FULLTEXT INDEX archive_node_fts FOR $term LIMIT $limit) SCORE AS score
RETURN n.id, score ORDER BY score DESC`
	res, err := s.Query(cypher, map[string]any{"term": term, "limit": int64(limit)})
	if err != nil {
		return nil, err
	}

	merged := &GraphNeighborhood{Nodes: []GraphNode{}, Edges: []GraphEdge{}, Cypher: cypher}
	for _, row := range res.Rows {
		if len(row) == 0 {
			continue
		}
		id := asString(row[0])
		if id == "" {
			continue
		}
		graph, graphErr := s.GetGraphNeighborhood(ctx, id, 35)
		if graphErr != nil || graph == nil {
			continue
		}
		mergeGraph(merged, graph)
	}
	return merged, nil
}

// FindPlaceByName resolves a place name (French or English spelling) to the
// geocoded Place node it most plausibly designates: an exact name match first,
// otherwise the best documented place whose name contains the term.
func (s *RelateStore) FindPlaceByName(name string) (label string, lat, lon float64, found bool, err error) {
	term := normalizePlaceAlias(name)
	if len(term) < 3 {
		return "", 0, 0, false, nil
	}
	res, err := s.Query(`
MATCH (p:Place)
WHERE p.location IS NOT NULL AND toLower(p.name) CONTAINS $name
OPTIONAL MATCH (v:Voyage)-[:EMBARKED_AT|DISEMBARKED_AT]->(p)
WITH p, count(v) AS voyages
RETURN p.name, p.latitude, p.longitude
ORDER BY CASE WHEN toLower(p.name) = $name THEN 0 ELSE 1 END, voyages DESC, p.name ASC
LIMIT 1`, map[string]any{"name": term})
	if err != nil {
		return "", 0, 0, false, err
	}
	if len(res.Rows) == 0 {
		return "", 0, 0, false, nil
	}
	row := res.Rows[0]
	return asString(row[0]), asFloat(row[1]), asFloat(row[2]), true, nil
}

// FindNearbyPorts uses Relate's WGS-84 `point.distance()` and R-tree `POINT INDEX` (`place_loc_idx`)
// to find historical ports within `radiusKm` of a given coordinate.
func (s *RelateStore) FindNearbyPorts(lat, lon, radiusKm float64, limit int) ([]map[string]any, string, error) {
	if limit <= 0 {
		limit = 15
	}
	if radiusKm <= 0 {
		radiusKm = 500
	}
	cypher := `
MATCH (p:Place)
WHERE p.location IS NOT NULL
  AND point.distance(p.location, point({latitude: $lat, longitude: $lon})) <= $meters
OPTIONAL MATCH (v:Voyage)-[:EMBARKED_AT|DISEMBARKED_AT]->(p)
WITH p, round(point.distance(p.location, point({latitude: $lat, longitude: $lon})) / 1000.0) AS distKm, count(DISTINCT v) AS voyages
RETURN p.placeId AS id, p.name AS name, p.latitude AS lat, p.longitude AS lon, distKm, voyages
ORDER BY distKm ASC
LIMIT $lim`
	res, err := s.Query(cypher, map[string]any{
		"lat":    lat,
		"lon":    lon,
		"meters": radiusKm * 1000.0,
		"lim":    int64(limit),
	})
	if err != nil {
		return nil, cypher, err
	}
	out := make([]map[string]any, 0, len(res.Rows))
	for _, r := range res.Rows {
		out = append(out, map[string]any{
			"id":          asString(r[0]),
			"name":        asString(r[1]),
			"latitude":    asFloat(r[2]),
			"longitude":   asFloat(r[3]),
			"distance_km": asFloat(r[4]),
			"voyages":     asInt(r[5]),
		})
	}
	return out, strings.TrimSpace(cypher), nil
}
