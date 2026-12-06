package agents

import (
	"context"
	"encoding/json"
	"fmt"
	"iter"
	"regexp"
	"relateverify/internal/store"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"
	"unicode"

	"google.golang.org/adk/v2/agent"
	"google.golang.org/adk/v2/model"
	"google.golang.org/adk/v2/runner"
	"google.golang.org/adk/v2/session"
	"google.golang.org/genai"
)

type StepNotification struct {
	Stage   string `json:"stage"`
	Status  string `json:"status"`
	Message string `json:"message"`
	Cypher  string `json:"cypher,omitempty"`
	Ms      int64  `json:"ms"`
}

type Pipeline struct {
	Store       *store.RelateStore
	ADKRunner   *runner.Runner
	ADKSessions session.Service
	ADKSequence atomic.Uint64
	localModel  *localLiteRTModel

	regionsOnce      sync.Once
	embarkRegions    []string
	disembarkRegions []string
}

func NewPipeline(s *store.RelateStore) *Pipeline {
	p := &Pipeline{Store: s, ADKSessions: session.InMemoryService(), localModel: newLocalLiteRTModel()}
	root, err := agent.New(agent.Config{
		Name:        "relate_archive_retriever",
		Description: "Retrieves cited historical evidence and connected entities from the embedded Relate graph.",
		Run: func(ic agent.InvocationContext) iter.Seq2[*session.Event, error] {
			return func(yield func(*session.Event, error) bool) {
				question := ""
				if content := ic.UserContent(); content != nil {
					for _, part := range content.Parts {
						if part != nil {
							question += part.Text
						}
					}
				}
				pack, retrieveErr := p.retrieveForAgentCore(ic, question)
				if retrieveErr != nil {
					yield(nil, retrieveErr)
					return
				}
				// A statement nothing corroborates is answered by the engine
				// itself: a model asked to rephrase it tends to restate the
				// statement as if it were established.
				unverified := pack.Verdict == "UNVERIFIED"
				if unverified && IsFrenchQuestion(question) {
					pack.FallbackSummary = "Non vérifié : aucun registre ni aucun chemin de la base Relate embarquée ne corrobore cette affirmation."
				}
				answer := pack.FallbackSummary
				if p.localModel.isReady() && !unverified {
					prompt := groundedPrompt(question, pack)
					responses := p.localModel.GenerateContent(ic, &model.LLMRequest{
						Model:    p.localModel.Name(),
						Contents: []*genai.Content{{Role: genai.RoleUser, Parts: []*genai.Part{{Text: prompt}}}},
					}, false)
					for response, responseErr := range responses {
						if responseErr != nil {
							break
						}
						if response != nil && response.Content != nil {
							var generated strings.Builder
							for _, part := range response.Content.Parts {
								if part != nil {
									generated.WriteString(part.Text)
								}
							}
							if text := plainText(generated.String()); text != "" {
								answer = text
							}
						}
					}
				}
				pack.Answer = answer
				payload, marshalErr := json.Marshal(pack)
				if marshalErr != nil {
					yield(nil, marshalErr)
					return
				}
				event := session.NewEvent(ic, ic.InvocationID())
				event.Author = ic.Agent().Name()
				event.Content = &genai.Content{Role: genai.RoleModel, Parts: []*genai.Part{{Text: string(payload)}}}
				yield(event, nil)
			}
		},
	})
	if err != nil {
		return p
	}
	p.ADKRunner, err = runner.New(runner.Config{
		AppName:           "relateverify-desktop",
		Agent:             root,
		SessionService:    p.ADKSessions,
		AutoCreateSession: true,
	})
	if err != nil {
		p.ADKRunner = nil
	}
	return p
}

type StreamCallbacks struct {
	OnStep    func(StepNotification)
	OnGraph   func(*store.GraphNeighborhood)
	OnVerdict func(*store.VerdictResponse)
}

// AgentContextPack carries the generated answer together with the evidence graph,
// references, and query metadata returned to the Flutter presentation layer.
type AgentContextPack struct {
	Question        string                   `json:"question"`
	ToolUsed        string                   `json:"tool_used"`
	Cypher          string                   `json:"cypher"`
	FactsContext    string                   `json:"facts_context"`
	FallbackSummary string                   `json:"fallback_summary"`
	Verdict         string                   `json:"verdict,omitempty"`
	Citations       []string                 `json:"citations"`
	GraphPaths      []string                 `json:"graph_paths"`
	Subgraph        *store.GraphNeighborhood `json:"subgraph,omitempty"`
	ExecutionMs     int64                    `json:"execution_ms"`
	Answer          string                   `json:"answer,omitempty"`
}

// groundedPrompt asks the local model to write the answer from the retrieved
// facts only, in the language of the question.
func groundedPrompt(question string, pack *AgentContextPack) string {
	if IsFrenchQuestion(question) {
		return "Tu aides à explorer une archive historique. Réponds en français, en texte simple sans Markdown, en quatre phrases au plus. " +
			"Utilise uniquement les faits ci-dessous ; n'invente aucun nom, chiffre ou date. " +
			"Si les faits signalent une réserve ou une estimation, mentionne-la en une phrase ; sinon ne commente pas la source.\n\n" +
			"QUESTION\n" + question + "\n\nFAITS RELATE DB\n" + pack.FactsContext +
			"\n\nRÉSUMÉ DE SECOURS\n" + pack.FallbackSummary
	}
	return "You help explore a historical archive. Answer in English, in plain text without Markdown, in at most four sentences. " +
		"Use only the facts below; do not invent any name, figure or date. " +
		"If the facts state a caveat or an estimate, mention it in one sentence; otherwise do not comment on the source.\n\n" +
		"QUESTION\n" + question + "\n\nRELATE DB FACTS\n" + pack.FactsContext +
		"\n\nFALLBACK SUMMARY\n" + pack.FallbackSummary
}

var reMarkdownBullet = regexp.MustCompile(`(?m)^(\s*)[*-]\s+`)

// plainText removes the Markdown emphasis and bullets a model may still write,
// since the answer is displayed as plain text.
func plainText(answer string) string {
	answer = reMarkdownBullet.ReplaceAllString(answer, "$1• ")
	for _, mark := range []string{"**", "__", "`"} {
		answer = strings.ReplaceAll(answer, mark, "")
	}
	// What is left of "*" after bullets and bold is emphasis around a word.
	answer = strings.ReplaceAll(answer, "*", "")
	return strings.TrimSpace(answer)
}

var (
	frenchMarkers  = wordSet("qui que quel quels quelle quelles combien est sont ont été des du de une dans entre navire navires et où au aux à en le les sur avec pour a proches près lien")
	englishMarkers = wordSet("who what which how many is are was were the of in at and between ship ships from to did with on by near people")
)

func wordSet(words string) map[string]bool {
	set := map[string]bool{}
	for _, w := range strings.Fields(words) {
		set[w] = true
	}
	return set
}

// IsFrenchQuestion reports whether a question is written in French rather
// than English, by counting common function words of each language. Proper
// names ("La Concorde", "L'Aurore") therefore do not decide the answer.
func IsFrenchQuestion(question string) bool {
	french, english := 0, 0
	for _, word := range strings.FieldsFunc(strings.ToLower(question), func(r rune) bool {
		return !unicode.IsLetter(r)
	}) {
		if frenchMarkers[word] {
			french++
		}
		if englishMarkers[word] {
			english++
		}
	}
	return french > english
}

func (p *Pipeline) InitializeLocalModel(modelPath, libraryPath string) error {
	if p.localModel == nil {
		return fmt.Errorf("local language model unavailable")
	}
	return p.localModel.initialize(modelPath, libraryPath)
}

func (p *Pipeline) AnswerQuestion(ctx context.Context, question string) (*AgentContextPack, error) {
	if p.ADKRunner == nil {
		return nil, fmt.Errorf("Google ADK runner is unavailable")
	}
	if !p.localModel.isReady() {
		return nil, fmt.Errorf("the local Gemma model is not initialized")
	}
	return p.RetrieveForAgent(ctx, question)
}

// VerifyClaimStream runs completely in-process (zero HTTP) against the embedded Relate (.rl) store.
func (p *Pipeline) VerifyClaimStream(ctx context.Context, claim string, cb StreamCallbacks) (*store.VerdictResponse, error) {
	startTime := time.Now()
	t0 := time.Now()
	extraction := ExtractClaim(claim)
	if cb.OnStep != nil {
		cb.OnStep(StepNotification{
			Stage:   "extract",
			Status:  "done",
			Message: fmt.Sprintf("Type=%s • Vessel=%q • Dest=%q • Embark=%q • Years=%d–%d", extraction.QueryType, extraction.Vessel, extraction.Place, extraction.EmbarkPlace, extraction.YearMin, extraction.YearMax),
			Ms:      time.Since(t0).Milliseconds(),
		})
	}

	t1 := time.Now()
	var vStats *store.VoyageStatsResult
	var traj *store.TrajectoryResult
	var narr *store.NarrativeResult
	var neighborhood *store.GraphNeighborhood
	var cypherQueries []string

	switch extraction.QueryType {
	case "BIOGRAPHICAL":
		target := extraction.Person
		if target == "" {
			target = claim
		}
		traj, neighborhood, _ = p.Store.VerifyIndividualTrajectory(ctx, target)
		if traj != nil && traj.Cypher != "" {
			cypherQueries = append(cypherQueries, traj.Cypher)
		}
	case "QUANTITATIVE":
		vStats, neighborhood, _ = p.Store.VerifyVoyageStatistics(ctx, extraction.Vessel, extraction.Place, extraction.YearMin, extraction.YearMax)
		if vStats != nil && vStats.Cypher != "" {
			cypherQueries = append(cypherQueries, vStats.Cypher)
		}
	default:
		narr, neighborhood, _ = p.Store.HybridNarrativeSearch(ctx, claim, nil)
		if narr != nil && narr.Cypher != "" {
			cypherQueries = append(cypherQueries, narr.Cypher)
		}
	}

	if neighborhood == nil {
		neighborhood = &store.GraphNeighborhood{Nodes: []store.GraphNode{}, Edges: []store.GraphEdge{}}
	}
	if cb.OnGraph != nil {
		cb.OnGraph(neighborhood)
	}
	if cb.OnStep != nil {
		firstCypher := ""
		if len(cypherQueries) > 0 {
			firstCypher = cypherQueries[0]
		}
		cb.OnStep(StepNotification{
			Stage:   "retrieve",
			Status:  "done",
			Message: fmt.Sprintf("Relate returned %d nodes and %d edges", len(neighborhood.Nodes), len(neighborhood.Edges)),
			Cypher:  firstCypher,
			Ms:      time.Since(t1).Milliseconds(),
		})
	}

	verdict := AuditGraphEvidence(extraction, vStats, traj, narr, neighborhood, cypherQueries, startTime)
	if cb.OnVerdict != nil {
		cb.OnVerdict(verdict)
	}
	return verdict, nil
}

// RetrieveForAgent routes a user's natural-language question to the best Relate Cypher 25 tool
// (`shortest_path`, `spatial_ports`, `person_trajectory`, `voyage_audit`, or `archive_search`)
// and builds a compact, source-grounded evidence pack for local Gemma synthesis.
func (p *Pipeline) RetrieveForAgent(ctx context.Context, question string) (*AgentContextPack, error) {
	if p.ADKRunner == nil {
		return nil, fmt.Errorf("Google ADK runner is unavailable")
	}
	sessionID := fmt.Sprintf("question-%d", p.ADKSequence.Add(1))
	// Each question is a one-shot session: drop it on every exit path so failed
	// runs do not accumulate in the in-memory session service.
	defer func() {
		_ = p.ADKSessions.Delete(context.WithoutCancel(ctx), &session.DeleteRequest{AppName: "relateverify-desktop", UserID: "desktop-user", SessionID: sessionID})
	}()
	input := &genai.Content{Role: genai.RoleUser, Parts: []*genai.Part{{Text: question}}}
	var pack *AgentContextPack
	for event, err := range p.ADKRunner.Run(ctx, "desktop-user", sessionID, input, agent.RunConfig{}) {
		if err != nil {
			return nil, err
		}
		if event == nil || event.Author != "relate_archive_retriever" || event.Content == nil {
			continue
		}
		for _, part := range event.Content.Parts {
			if part == nil || part.Text == "" {
				continue
			}
			var result AgentContextPack
			if err := json.Unmarshal([]byte(part.Text), &result); err != nil {
				return nil, fmt.Errorf("decode ADK evidence result: %w", err)
			}
			pack = &result
		}
	}
	if pack == nil {
		return nil, fmt.Errorf("Google ADK completed without an evidence result")
	}
	return pack, nil
}

func (p *Pipeline) retrieveForAgentCore(ctx context.Context, question string) (*AgentContextPack, error) {
	start := time.Now()
	q := strings.TrimSpace(question)
	low := strings.ToLower(q)

	// 1. Shortest path / connection intent ("lien entre X et Y" / "connection between X and Y")
	if from, to, ok := parseConnectionEntities(q); ok {
		if sp, err := p.Store.FindShortestConnection(ctx, from, to); err == nil && sp.Hops > 0 {
			return &AgentContextPack{
				Question:        q,
				ToolUsed:        "find_shortest_connection (Cypher 25 SHORTEST 1)",
				Cypher:          sp.Cypher,
				FactsContext:    fmt.Sprintf("Connected path in Relate (%d hops): %s", sp.Hops, strings.Join(sp.Nodes, " -> ")),
				FallbackSummary: sp.Summary,
				Verdict:         "CONNECTED",
				Citations:       []string{fmt.Sprintf("%d-hop Relate path", sp.Hops)},
				GraphPaths:      []string{strings.Join(sp.Nodes, " → ")},
				Subgraph:        sp.Graph,
				ExecutionMs:     time.Since(start).Milliseconds(),
			}, nil
		}
	}

	// 2. Geospatial nearby ports intent ("ports proches de X" / "ports near X").
	// The place is resolved in the store; a question naming no known place
	// falls through to the other tools instead of answering about a default port.
	if label, lat, lon, ok := p.resolveNearbyPlace(q); ok {
		if ports, cypher, err := p.Store.FindNearbyPorts(lat, lon, 450, 8); err == nil && len(ports) > 0 {
			var lines []string
			for _, pt := range ports {
				lines = append(lines, fmt.Sprintf("- %v (%v km from %s, %v documented voyages)", pt["name"], pt["distance_km"], label, pt["voyages"]))
			}
			return &AgentContextPack{
				Question:        q,
				ToolUsed:        "find_nearby_ports (Relate WGS-84 POINT INDEX)",
				Cypher:          cypher,
				FactsContext:    fmt.Sprintf("The place named in the question is recorded as %s. Ports within 450 km of it:\n%s", label, strings.Join(lines, "\n")),
				FallbackSummary: fmt.Sprintf("Ports within 450 km of %s (Relate POINT INDEX): %s", label, strings.Join(lines, "; ")),
				Verdict:         "SPATIAL_MATCH",
				Citations:       []string{"place_loc_idx (WGS-84)"},
				ExecutionMs:     time.Since(start).Milliseconds(),
			}, nil
		}
	}

	// 3. Counting intent ("combien …" / "how many …"). A question scoped to a
	// place or a period is answered by aggregating the matching voyages; only a
	// question with no scope at all gets the whole-database overview. Questions
	// about a named vessel, person or captain go on to the claim audit below.
	if hasCountIntent(low) {
		ext := ExtractClaim(q)
		if ext.Vessel == "" && ext.Person == "" && ext.Captain == "" {
			place, embark := ext.Place, ext.EmbarkPlace
			if place == "" && embark == "" {
				place, embark = p.resolveRegions(low)
			}
			yearMin, yearMax := 0, 0
			if ext.YearMin > 1500 || ext.YearMax < 1900 {
				yearMin, yearMax = ext.YearMin, ext.YearMax
			}
			if place == "" && embark == "" && yearMin == 0 {
				return p.databaseOverview(q, start), nil
			}
			if agg, err := p.Store.AggregateVoyages(ctx, place, embark, yearMin, yearMax); err == nil && agg.Voyages > 0 {
				french := IsFrenchQuestion(q)
				summary := aggregateSummary(agg, french)
				citation := fmt.Sprintf("SlaveVoyages (TASTDB) — aggregate of %d voyages", agg.Voyages)
				if french {
					citation = fmt.Sprintf("SlaveVoyages (TASTDB) — agrégat de %d voyages", agg.Voyages)
				}
				return &AgentContextPack{
					Question:        q,
					ToolUsed:        "aggregate_voyages (Cypher aggregation)",
					Cypher:          agg.Cypher,
					FactsContext:    summary,
					FallbackSummary: summary,
					Verdict:         "STATS",
					Citations:       []string{citation},
					ExecutionMs:     time.Since(start).Milliseconds(),
				}, nil
			}
		}
	}

	// 4. Claim verification / ship / person / narrative audit. A statement
	// about a named vessel that nothing in the graph corroborates is answered
	// as unverified: a keyword search over the archives would return records
	// that merely share a number or a port with it.
	verdict, err := p.VerifyClaimStream(ctx, q, StreamCallbacks{})
	namesVessel := verdict != nil && verdict.Verdict == "UNVERIFIED" && ExtractClaim(q).Vessel != ""
	if err == nil && verdict != nil && (verdict.Verdict != "UNVERIFIED" || namesVessel) {
		var diffLines []string
		var cits []string
		seenCitation := map[string]bool{}
		for _, d := range verdict.DiffTable {
			diffLines = append(diffLines, fmt.Sprintf("- %s: claimed=%q | archive=%q [%s] (%s)", d.Dimension, d.ClaimedValue, d.ArchivalValue, d.Status, d.CitationID))
			if d.CitationID != "" && d.CitationID != "N/A" && !seenCitation[d.CitationID] {
				seenCitation[d.CitationID] = true
				cits = append(cits, d.CitationID)
			}
		}
		cypher := ""
		if len(verdict.CypherQueries) > 0 {
			cypher = verdict.CypherQueries[0]
		}
		facts := fmt.Sprintf("Verdict: %s\nSummary: %s\nCaveat: %s\nAttributes:\n%s",
			verdict.Verdict, verdict.Summary, verdict.ArchivalCaveat, strings.Join(diffLines, "\n"))
		return &AgentContextPack{
			Question:        q,
			ToolUsed:        "verify_historical_claim (Cypher 25 multi-hop audit)",
			Cypher:          cypher,
			FactsContext:    facts,
			FallbackSummary: verdict.Summary,
			Verdict:         verdict.Verdict,
			Citations:       cits,
			GraphPaths:      verdict.GraphPaths,
			Subgraph:        verdict.Graph,
			ExecutionMs:     time.Since(start).Milliseconds(),
		}, nil
	}

	// 5. Search the enriched archival graph before the legacy voyage-oriented RAG.
	// This keeps archive-first questions connected to the entities and sources
	// explicitly linked to each imported record.
	if archiveGraph, archiveErr := p.Store.SearchArchiveGraph(ctx, q, 6); archiveErr == nil && archiveGraph != nil && len(archiveGraph.Nodes) > 0 {
		var factLines, citations, paths []string
		nameByID := make(map[string]string, len(archiveGraph.Nodes))
		for _, node := range archiveGraph.Nodes {
			nameByID[node.Data.ID] = node.Data.Name
			line := fmt.Sprintf("- %s (%s)", node.Data.Name, node.Data.Label)
			if perspective := strings.TrimSpace(node.Data.Perspective); perspective != "" {
				line += " — perspective: " + perspective
			}
			if recorded, ok := node.Data.Details["recorded_label"]; ok && recorded != nil {
				line += " — label in the source: " + fmt.Sprint(recorded)
			}
			if imputed, ok := node.Data.Details["imputed_variable_labels"]; ok && imputed != nil {
				line += " — some values are imputed: " + fmt.Sprint(imputed)
			}
			if citation, ok := node.Data.Details["citation"]; ok && citation != nil && strings.TrimSpace(fmt.Sprint(citation)) != "" {
				citations = append(citations, strings.TrimSpace(fmt.Sprint(citation)))
			}
			factLines = append(factLines, line)
		}
		for _, edge := range archiveGraph.Edges {
			from, to := nameByID[edge.Data.Source], nameByID[edge.Data.Target]
			if from != "" && to != "" {
				paths = append(paths, fmt.Sprintf("%s —[%s]→ %s", from, edge.Data.Label, to))
			}
		}
		if len(paths) > 0 {
			factLines = append(factLines, "Documented links:\n"+strings.Join(paths, "\n"))
		}
		fallback := fmt.Sprintf("The archives return %d items connected by %d relevant relationships. Imputed values are shown separately from the labels found in the sources.", len(archiveGraph.Nodes), len(archiveGraph.Edges))
		if IsFrenchQuestion(q) {
			fallback = fmt.Sprintf("Les archives renvoient %d éléments reliés par %d relations pertinentes. Les valeurs imputées sont indiquées séparément des libellés de source.", len(archiveGraph.Nodes), len(archiveGraph.Edges))
		}
		return &AgentContextPack{
			Question:        q,
			ToolUsed:        "archive_graph_search (Relate FULLTEXT + neighborhood)",
			Cypher:          archiveGraph.Cypher,
			FactsContext:    strings.Join(factLines, "\n"),
			FallbackSummary: fallback,
			Verdict:         "ARCHIVE_MATCH",
			Citations:       citations,
			GraphPaths:      paths,
			Subgraph:        archiveGraph,
			ExecutionMs:     time.Since(start).Milliseconds(),
		}, nil
	}

	// 6. Fallback to multi-index GraphRAG search
	rag, err := p.Store.ExecuteGraphRAG(ctx, store.GraphRAGRequest{Question: q, MaxHops: 2})
	if err != nil {
		return nil, err
	}
	cypher := ""
	if len(rag.CypherQueries) > 0 {
		cypher = rag.CypherQueries[0]
	}
	var pathStrs []string
	for _, rp := range rag.ReasoningPaths {
		pathStrs = append(pathStrs, rp.Explanation)
	}
	return &AgentContextPack{
		Question:        q,
		ToolUsed:        "graphrag_fulltext_traversal (Cypher 25 SEARCH)",
		Cypher:          cypher,
		FactsContext:    rag.Answer + "\nPaths: " + strings.Join(pathStrs, "; "),
		FallbackSummary: rag.Answer,
		Verdict:         rag.Confidence,
		Citations:       rag.Citations,
		GraphPaths:      pathStrs,
		Subgraph:        rag.Subgraph,
		ExecutionMs:     time.Since(start).Milliseconds(),
	}, nil
}

func (p *Pipeline) databaseOverview(question string, start time.Time) *AgentContextPack {
	st := p.Store.Stats()
	facts := fmt.Sprintf("Relate (.rl) store totals: %d total nodes, %d relationships, %d TASTDB voyages (1514-1866), %d named Africans (African Names Database), %d vessels, %d captains, %d owners, %d geocoded ports, %d primary archive sources.",
		st.NodeCount, st.RelCount, st.VoyageCount, st.PersonCount, st.VesselCount, st.CaptainCount, st.OwnerCount, st.PlaceCount, st.ArchiveCount)
	return &AgentContextPack{
		Question:        question,
		ToolUsed:        "database_overview (Cypher aggregation)",
		Cypher:          "MATCH (n) RETURN labels(n)[0] AS label, count(*) AS count",
		FactsContext:    facts,
		FallbackSummary: facts,
		Verdict:         "STATS",
		Citations:       []string{"slavery_archives.rl"},
		ExecutionMs:     time.Since(start).Milliseconds(),
	}
}

func hasCountIntent(low string) bool {
	for _, marker := range []string{"combien", "how many", "statistique", "total", "nombre de", "number of"} {
		if strings.Contains(low, marker) {
			return true
		}
	}
	return false
}

// resolveRegions looks in a lower-cased question for a region name exactly as
// SlaveVoyages records it on voyages ("Virginia", "Gold Coast", …), returning
// it as a disembarkation and/or embarkation place.
func (p *Pipeline) resolveRegions(low string) (place, embark string) {
	p.regionsOnce.Do(func() {
		p.embarkRegions, p.disembarkRegions, _ = p.Store.VoyageRegions()
	})
	find := func(regions []string) string {
		best := ""
		for _, region := range regions {
			name := strings.ToLower(region)
			// Catch-all buckets ("Other Africa", "Other Caribbean") are not places.
			if len(name) < 4 || strings.HasPrefix(name, "other") || len(name) <= len(best) {
				continue
			}
			if containsWord(low, name) {
				best = name
			}
		}
		return best
	}
	return find(p.disembarkRegions), find(p.embarkRegions)
}

// containsWord reports whether term occurs in text delimited by non-letters.
func containsWord(text, term string) bool {
	for from := 0; ; {
		idx := strings.Index(text[from:], term)
		if idx < 0 {
			return false
		}
		start, end := from+idx, from+idx+len(term)
		before, _ := lastRune(text[:start])
		after, _ := firstRune(text[end:])
		if !unicode.IsLetter(before) && !unicode.IsLetter(after) {
			return true
		}
		from = end
	}
}

func firstRune(s string) (rune, bool) {
	for _, r := range s {
		return r, true
	}
	return 0, false
}

func lastRune(s string) (rune, bool) {
	rs := []rune(s)
	if len(rs) == 0 {
		return 0, false
	}
	return rs[len(rs)-1], true
}

var reNearbyPlace = regexp.MustCompile(`(?i)(?:proches?\s+d[eu]s?\s+|proches?\s+d['’]|près\s+d[eu]s?\s+|près\s+d['’]|autour\s+d[eu]s?\s+|autour\s+d['’]|\bnear\s+(?:to\s+)?|\baround\s+)([^?.!,;:()]+)`)

// resolveNearbyPlace finds the place a "ports near X" question is centred on
// and returns its name and coordinates as recorded in the store.
func (p *Pipeline) resolveNearbyPlace(question string) (label string, lat, lon float64, ok bool) {
	m := reNearbyPlace.FindStringSubmatch(question)
	if len(m) != 2 {
		return "", 0, 0, false
	}
	words := strings.Fields(m[1])
	if len(words) > 4 {
		words = words[:4]
	}
	// Try the longest phrase first ("Santiago de Cuba"), then shorter prefixes,
	// each with and without a leading article ("la Havane" / "Havane").
	for n := len(words); n >= 1; n-- {
		phrase := strings.Join(words[:n], " ")
		candidates := []string{phrase}
		if n > 1 {
			switch strings.ToLower(words[0]) {
			case "la", "le", "les", "the":
				candidates = append(candidates, strings.Join(words[1:n], " "))
			}
		}
		for _, candidate := range candidates {
			if name, la, lo, found, err := p.Store.FindPlaceByName(candidate); err == nil && found {
				return name, la, lo, true
			}
		}
	}
	return "", 0, 0, false
}

// aggregateSummary states an aggregate together with its exact scope, so the
// figures cannot be read as answering a narrower or wider question. It is
// written in French or in English, to match the question.
func aggregateSummary(agg *store.VoyageAggregate, french bool) string {
	if french {
		return aggregateSummaryFrench(agg)
	}
	period := fmt.Sprintf("Between %d and %d", agg.YearMin, agg.YearMax)
	switch {
	case agg.YearMin <= 1500 && agg.YearMax >= 1900:
		period = "Over the whole documented period (1514–1866)"
	case agg.YearMin == agg.YearMax:
		period = fmt.Sprintf("In %d", agg.YearMin)
	}
	var scope string
	switch {
	case agg.Place != "" && agg.EmbarkPlace != "":
		scope = fmt.Sprintf("whose place of embarkation matches “%s” and place of disembarkation matches “%s” (port or region)", agg.EmbarkPlace, agg.Place)
	case agg.Place != "":
		scope = fmt.Sprintf("whose principal place of disembarkation matches “%s” (port or region)", agg.Place)
	case agg.EmbarkPlace != "":
		scope = fmt.Sprintf("whose principal place of embarkation matches “%s” (port or region)", agg.EmbarkPlace)
	default:
		scope = "across all places of embarkation and disembarkation (no place recognised in the question)"
	}
	var b strings.Builder
	fmt.Fprintf(&b, "%s, SlaveVoyages documents %s voyages %s: %s people disembarked out of %s embarked (totals retained by SlaveVoyages, estimates included).",
		period, groupedInt(agg.Voyages, ","), scope, groupedInt(agg.Disembarked, ","), groupedInt(agg.Embarked, ","))
	if agg.DisembarkedImputedOnly > 0 {
		fmt.Fprintf(&b, " For %s of these voyages, the number of people disembarked is only an imputed estimate, with no contemporary count.", groupedInt(agg.DisembarkedImputedOnly, ","))
	}
	if len(agg.TopPorts) > 0 {
		ports := make([]string, 0, len(agg.TopPorts))
		for _, port := range agg.TopPorts {
			name := port.Port
			if name == "" {
				name = "port unspecified"
			}
			ports = append(ports, fmt.Sprintf("%s (%s voyages, %s disembarked)", name, groupedInt(port.Voyages, ","), groupedInt(port.Disembarked, ",")))
		}
		b.WriteString(" Main ports of disembarkation: " + strings.Join(ports, "; ") + ".")
	}
	return b.String()
}

func aggregateSummaryFrench(agg *store.VoyageAggregate) string {
	period := fmt.Sprintf("Entre %d et %d", agg.YearMin, agg.YearMax)
	switch {
	case agg.YearMin <= 1500 && agg.YearMax >= 1900:
		period = "Sur toute la période documentée (1514–1866)"
	case agg.YearMin == agg.YearMax:
		period = fmt.Sprintf("En %d", agg.YearMin)
	}
	var scope string
	switch {
	case agg.Place != "" && agg.EmbarkPlace != "":
		scope = fmt.Sprintf("dont le lieu d'embarquement correspond à « %s » et le lieu de débarquement à « %s » (port ou région)", agg.EmbarkPlace, agg.Place)
	case agg.Place != "":
		scope = fmt.Sprintf("dont le lieu principal de débarquement correspond à « %s » (port ou région)", agg.Place)
	case agg.EmbarkPlace != "":
		scope = fmt.Sprintf("dont le lieu principal d'embarquement correspond à « %s » (port ou région)", agg.EmbarkPlace)
	default:
		scope = "tous lieux d'embarquement et de débarquement confondus (aucun lieu reconnu dans la question)"
	}
	var b strings.Builder
	fmt.Fprintf(&b, "%s, SlaveVoyages documente %s voyages %s : %s personnes débarquées pour %s embarquées (totaux retenus par SlaveVoyages, estimations comprises).",
		period, frenchInt(agg.Voyages), scope, frenchInt(agg.Disembarked), frenchInt(agg.Embarked))
	if agg.DisembarkedImputedOnly > 0 {
		fmt.Fprintf(&b, " Pour %s de ces voyages, le nombre de personnes débarquées est seulement une estimation imputée, sans décompte d'époque.", frenchInt(agg.DisembarkedImputedOnly))
	}
	if len(agg.TopPorts) > 0 {
		ports := make([]string, 0, len(agg.TopPorts))
		for _, port := range agg.TopPorts {
			name := port.Port
			if name == "" {
				name = "port non précisé"
			}
			ports = append(ports, fmt.Sprintf("%s (%s voyages, %s débarqués)", name, frenchInt(port.Voyages), frenchInt(port.Disembarked)))
		}
		b.WriteString(" Principaux ports de débarquement : " + strings.Join(ports, " ; ") + ".")
	}
	return b.String()
}

// frenchInt formats n with non-breaking spaces between thousands (26 026).
func frenchInt(n int) string { return groupedInt(n, "\u00a0") }

// groupedInt formats n with sep between groups of three digits.
func groupedInt(n int, sep string) string {
	digits := strconv.Itoa(n)
	sign := ""
	if n < 0 {
		sign, digits = "-", digits[1:]
	}
	var b strings.Builder
	for i, d := range digits {
		if i > 0 && (len(digits)-i)%3 == 0 {
			b.WriteString(sep)
		}
		b.WriteRune(d)
	}
	return sign + b.String()
}

func parseConnectionEntities(q string) (string, string, bool) {
	patterns := []string{"lien entre ", "chemin entre ", "relie ", "connection between ", "path between ", "connect "}
	low := strings.ToLower(q)
	if len(low) != len(q) {
		// Lower-casing changed byte offsets (rare letters such as "İ"); index a
		// single string so the slice below cannot fall outside the question.
		q = low
	}
	for _, pat := range patterns {
		idx := strings.Index(low, pat)
		if idx >= 0 {
			rest := strings.TrimSpace(q[idx+len(pat):])
			rest = strings.TrimRight(rest, "?.! ")
			for _, sep := range []string{" et ", " and ", " to ", " -> "} {
				if parts := strings.SplitN(rest, sep, 2); len(parts) == 2 {
					a := strings.TrimSpace(parts[0])
					b := strings.TrimSpace(parts[1])
					if a != "" && b != "" {
						return a, b, true
					}
				}
			}
		}
	}
	return "", "", false
}
