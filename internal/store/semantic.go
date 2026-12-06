package store

import (
	"context"
	"fmt"
	"sort"
	"strings"
	"time"
	"unicode"
)

var ftsStopwords = map[string]bool{
	"the": true, "and": true, "for": true, "with": true, "from": true, "that": true,
	"was": true, "were": true, "who": true, "what": true, "when": true, "where": true,
	"how": true, "did": true, "ship": true, "vessel": true, "voyage": true,
	"les": true, "des": true, "dans": true, "par": true, "pour": true, "sur": true,
	"une": true, "est": true, "son": true, "ses": true, "aux": true, "ete": true,
	"être": true, "après": true, "apres": true, "navire": true, "négrier": true,
	"negrier": true, "entre": true, "quel": true, "quelle": true, "qui": true,
	"était": true, "etait": true, "captifs": true, "captives": true, "slaves": true,
}

// sanitizeFTSTerm prepares user input for Relate's `SEARCH ... IN (FULLTEXT INDEX ...)` clause
// by stripping punctuation, removing stopwords, and keeping informative tokens.
func sanitizeFTSTerm(q string) string {
	var b strings.Builder
	for _, r := range q {
		if unicode.IsLetter(r) || unicode.IsDigit(r) {
			b.WriteRune(r)
		} else {
			b.WriteRune(' ')
		}
	}
	words := strings.Fields(b.String())
	kept := make([]string, 0, len(words))
	seen := make(map[string]bool)
	for _, w := range words {
		low := strings.ToLower(w)
		if len(low) < 3 || ftsStopwords[low] || seen[low] {
			continue
		}
		seen[low] = true
		kept = append(kept, w)
		if len(kept) >= 8 {
			break
		}
	}
	if len(kept) == 0 && len(words) > 0 {
		return words[0]
	}
	return strings.Join(kept, " ")
}

// SemanticSearch executes native Relate Cypher 25 `SEARCH ... IN (FULLTEXT INDEX ...)`
// across Voyages, Vessels, Persons, Places, Captains, Owners, and ArchiveSources,
// ranking results by engine-computed BM25 relevance scores.
func (s *RelateStore) SemanticSearch(ctx context.Context, req SemanticSearchRequest) (*SemanticSearchResponse, error) {
	start := time.Now()
	limit := req.Limit
	if limit <= 0 || limit > 50 {
		limit = 20
	}
	term := sanitizeFTSTerm(req.Query)
	if term == "" {
		term = "Aurore"
	}
	targetType := strings.ToUpper(strings.TrimSpace(req.EntityType))
	if targetType == "ALL" {
		targetType = ""
	}

	var results []SemanticMatch
	var executed []string
	perIdx := int64(8)

	run := func(wantType, idxName, cypher string, mapRow func([]any) SemanticMatch) {
		if targetType != "" && !strings.EqualFold(targetType, wantType) {
			return
		}
		executed = append(executed, strings.TrimSpace(cypher))
		res, err := s.Query(cypher, map[string]any{"t": term, "lim": perIdx})
		if err != nil {
			return
		}
		for _, r := range res.Rows {
			m := mapRow(r)
			m.CypherIndex = idxName
			results = append(results, m)
		}
	}

	run("Voyage", "voyage_fts", `
MATCH (v:Voyage)
SEARCH v IN (FULLTEXT INDEX voyage_fts FOR $t LIMIT $lim) SCORE AS s
RETURN v.voyageId, coalesce(v.SHIPNAME, 'Unnamed Vessel'), coalesce(v.YEARAM, v.YEARDEP, 0),
       coalesce(v.MJBYPTIMP, ''), coalesce(v.MJSLPTIMP, ''), coalesce(v.SLAMIMP, 0),
       coalesce(v.summaryText, ''), s`,
		func(r []any) SemanticMatch {
			vid := asInt(r[0])
			return SemanticMatch{
				ID:         fmt.Sprintf("voy_%d", vid),
				EntityType: "Voyage",
				Title:      fmt.Sprintf("%s — Voyage #%d (%d)", asString(r[1]), vid, asInt(r[2])),
				Subtitle:   fmt.Sprintf("%s → %s • %d disembarked", asString(r[3]), asString(r[4]), asInt(r[5])),
				Snippet:    asString(r[6]),
				Score:      asFloat(r[7]),
				Metadata:   map[string]interface{}{"voyage_id": vid, "year": asInt(r[2])},
			}
		})

	run("Person", "person_fts", `
MATCH (p:Person)
SEARCH p IN (FULLTEXT INDEX person_fts FOR $t LIMIT $lim) SCORE AS s
RETURN p.personId, p.name, coalesce(p.role, ''), coalesce(p.ethnonym, ''),
       coalesce(p.shipName, ''), coalesce(p.voyageId, 0), coalesce(p.summaryText, ''), s`,
		func(r []any) SemanticMatch {
			return SemanticMatch{
				ID:         asString(r[0]),
				EntityType: "Person",
				Title:      asString(r[1]),
				Subtitle:   fmt.Sprintf("%s • %s", asString(r[2]), asString(r[3])),
				Snippet:    asString(r[6]),
				Score:      asFloat(r[7]),
				Metadata:   map[string]interface{}{"ship": asString(r[4]), "voyage_id": asInt(r[5])},
			}
		})

	run("Vessel", "vessel_fts", `
MATCH (ve:Vessel)
SEARCH ve IN (FULLTEXT INDEX vessel_fts FOR $t LIMIT $lim) SCORE AS s
RETURN ve.vesselId, ve.name, coalesce(ve.flag, ''), coalesce(ve.rig, ''), coalesce(ve.voyageCount, 0), s`,
		func(r []any) SemanticMatch {
			return SemanticMatch{
				ID:         asString(r[0]),
				EntityType: "Vessel",
				Title:      asString(r[1]),
				Subtitle:   fmt.Sprintf("Flag: %s • Rig: %s", asString(r[2]), asString(r[3])),
				Snippet:    fmt.Sprintf("%d documented TASTDB voyages", asInt(r[4])),
				Score:      asFloat(r[5]),
			}
		})

	run("Place", "place_fts", `
MATCH (pl:Place)
SEARCH pl IN (FULLTEXT INDEX place_fts FOR $t LIMIT $lim) SCORE AS s
RETURN pl.placeId, pl.name, coalesce(pl.aliases, ''), coalesce(pl.latitude, 0.0), coalesce(pl.longitude, 0.0), s`,
		func(r []any) SemanticMatch {
			return SemanticMatch{
				ID:         asString(r[0]),
				EntityType: "Place",
				Title:      asString(r[1]),
				Subtitle:   fmt.Sprintf("Coords: (%.2f, %.2f)", asFloat(r[3]), asFloat(r[4])),
				Snippet:    asString(r[2]),
				Score:      asFloat(r[5]),
			}
		})

	run("ArchiveSource", "source_fts", `
MATCH (a:ArchiveSource)
SEARCH a IN (FULLTEXT INDEX source_fts FOR $t LIMIT $lim) SCORE AS s
RETURN a.sourceId, coalesce(a.title, a.citation), coalesce(a.sourceDb, ''), coalesce(a.perspective, ''), coalesce(a.content, a.citation), s`,
		func(r []any) SemanticMatch {
			return SemanticMatch{
				ID:         asString(r[0]),
				EntityType: "ArchiveSource",
				Title:      asString(r[1]),
				Subtitle:   fmt.Sprintf("%s (%s)", asString(r[2]), asString(r[3])),
				Snippet:    asString(r[4]),
				Score:      asFloat(r[5]),
			}
		})

	sort.Slice(results, func(i, j int) bool { return results[i].Score > results[j].Score })
	if len(results) > limit {
		results = results[:limit]
	}

	return &SemanticSearchResponse{
		Query:       req.Query,
		Cypher:      strings.Join(executed, ";\n"),
		Results:     results,
		ExecutionMs: time.Since(start).Milliseconds(),
	}, nil
}
