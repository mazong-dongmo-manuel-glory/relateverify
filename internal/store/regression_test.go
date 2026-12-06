package store_test

import (
	"context"
	"errors"
	"math"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"

	"relateverify/internal/store"
)

func openStore(t *testing.T) *store.RelateStore {
	t.Helper()
	db, err := store.OpenReadOnly(realRLPath(t))
	if err != nil {
		t.Fatalf("OpenReadOnly failed: %v", err)
	}
	t.Cleanup(func() { db.Close() })
	return db
}

// openEnrichedStore opens the bundle shipped with the desktop app, which adds
// the ArchiveNode layer. It is optional in a checkout, so tests skip without it.
func openEnrichedStore(t *testing.T) *store.RelateStore {
	t.Helper()
	_, file, _, _ := runtime.Caller(0)
	path := filepath.Join(filepath.Dir(file), "..", "..", "data", "slavery_archives_enriched.rl")
	if _, err := os.Stat(path); err != nil {
		t.Skipf("enriched store not available: %v", err)
	}
	db, err := store.OpenReadOnly(path)
	if err != nil {
		t.Fatalf("OpenReadOnly(enriched) failed: %v", err)
	}
	t.Cleanup(func() { db.Close() })
	return db
}

func TestReadOnlyCypherGuard(t *testing.T) {
	db := openStore(t)
	ctx := context.Background()

	// Write keywords that only appear as property names, inside longer words,
	// in string literals or in comments must not block a read query.
	allowed := []string{
		"MATCH (v:Voyage) WHERE v.dataset IS NULL OR v.SHIPNAME = 'DELETE me' RETURN count(v) AS created_count",
		"MATCH (v:Voyage) RETURN v.voyageId ORDER BY v.voyageId OFFSET 5 LIMIT 2",
		"// SET in a comment\nMATCH (v:Voyage) RETURN count(v)",
	}
	for _, q := range allowed {
		if _, err := db.ExecuteReadOnlyCypher(ctx, store.CypherQueryRequest{Cypher: q}); err != nil {
			t.Errorf("read query rejected: %q: %v", q, err)
		}
	}

	rejected := []string{
		"CREATE\n(n:Probe) RETURN n",
		"MATCH (n) DETACH DELETE n",
		"match (v:Voyage) set v.x = 1",
		"MATCH (v:Voyage) REMOVE\tv.SHIPNAME",
		"MERGE(n:Probe {id: 1})",
	}
	for _, q := range rejected {
		if _, err := db.ExecuteReadOnlyCypher(ctx, store.CypherQueryRequest{Cypher: q}); err == nil {
			t.Errorf("write query accepted: %q", q)
		}
	}
}

func TestQueryVoyagesFilters(t *testing.T) {
	db := openStore(t)

	usa, err := db.QueryVoyages(store.VoyageFilter{Flag: "USA", Limit: 20})
	if err != nil {
		t.Fatalf("QueryVoyages(flag=USA): %v", err)
	}
	if usa.Total < 2000 || len(usa.Voyages) == 0 {
		t.Fatalf("expected >2000 voyages under the USA flag, got total=%d rows=%d", usa.Total, len(usa.Voyages))
	}
	for _, v := range usa.Voyages {
		if !strings.Contains(v.Flag, "USA") {
			t.Errorf("voyage %s has flag %q, want USA", v.ID, v.Flag)
		}
	}
	fr, err := db.QueryVoyages(store.VoyageFilter{Flag: "États-Unis", Limit: 1})
	if err != nil || fr.Total != usa.Total {
		t.Errorf("French flag spelling: total=%d err=%v, want %d", fr.Total, err, usa.Total)
	}

	// The average mortality must ignore voyages with no recorded rate rather
	// than count them as 0 %.
	all, err := db.QueryVoyages(store.VoyageFilter{Limit: 1})
	if err != nil {
		t.Fatalf("QueryVoyages: %v", err)
	}
	ref, err := db.Query("MATCH (v:Voyage) WHERE v.VYMRTRAT IS NOT NULL RETURN avg(v.VYMRTRAT)", nil)
	if err != nil || len(ref.Rows) != 1 {
		t.Fatalf("reference mortality query: %v", err)
	}
	want, ok := ref.Rows[0][0].(float64)
	if !ok {
		t.Fatalf("reference mortality is %T, want float64", ref.Rows[0][0])
	}
	if math.Abs(all.StatsHeader.AvgMortality-want) > 1e-9 {
		t.Errorf("average mortality = %v, want %v (mean over voyages with a recorded rate)", all.StatsHeader.AvgMortality, want)
	}

	// Paging must not repeat rows.
	seen := map[string]bool{}
	for offset := 0; offset < 60; offset += 20 {
		page, err := db.QueryVoyages(store.VoyageFilter{YearMin: 1800, YearMax: 1800, Limit: 20, Offset: offset})
		if err != nil {
			t.Fatalf("QueryVoyages page %d: %v", offset, err)
		}
		for _, v := range page.Voyages {
			if seen[v.ID] {
				t.Errorf("voyage %s returned on two pages", v.ID)
			}
			seen[v.ID] = true
		}
	}
}

func TestQueryPersonsRoles(t *testing.T) {
	db := openStore(t)

	for role, minTotal := range map[string]int{"captain": 10000, "owner": 5000} {
		res, err := db.QueryPersons(store.PersonFilter{Role: role, Limit: 10})
		if err != nil {
			t.Fatalf("QueryPersons(role=%s): %v", role, err)
		}
		if res.Total < minTotal || len(res.Persons) != 10 {
			t.Fatalf("role %s: total=%d rows=%d, want total >= %d and 10 rows", role, res.Total, len(res.Persons), minTotal)
		}
		first := res.Persons[0]
		if first.Role != role || first.CanonicalName == "" || first.ID == "" || first.VoyageCount == 0 {
			t.Errorf("role %s: unexpected first row %+v", role, first)
		}
	}

	named, err := db.QueryPersons(store.PersonFilter{Role: "captain", Search: "Foster", Limit: 50})
	if err != nil || named.Total == 0 {
		t.Fatalf("captain search: total=%d err=%v", named.Total, err)
	}
	for _, p := range named.Persons {
		if !strings.Contains(strings.ToLower(p.CanonicalName), "foster") {
			t.Errorf("captain search returned %q", p.CanonicalName)
		}
	}

	authors, err := db.QueryPersons(store.PersonFilter{Role: "abolitionist_author, survivor_narrator", Limit: 50})
	if err != nil {
		t.Fatalf("multi-role filter: %v", err)
	}
	if authors.Total == 0 || authors.Total != len(authors.Persons) {
		t.Fatalf("multi-role filter: total=%d rows=%d", authors.Total, len(authors.Persons))
	}
	for _, p := range authors.Persons {
		if p.Role != "abolitionist_author" && p.Role != "survivor_narrator" {
			t.Errorf("multi-role filter returned role %q", p.Role)
		}
	}
}

func TestAggregateVoyages(t *testing.T) {
	db := openStore(t)
	ctx := context.Background()

	cuba, err := db.AggregateVoyages(ctx, "Cuba", "", 1820, 1820)
	if err != nil {
		t.Fatalf("AggregateVoyages: %v", err)
	}
	if cuba.Voyages == 0 || cuba.Disembarked == 0 || len(cuba.TopPorts) == 0 {
		t.Fatalf("expected documented voyages to Cuba in 1820, got %+v", cuba)
	}
	// Region-level matching: the total must cover every Cuban port, so it is
	// at least the sum of the listed ports and more than any single one.
	portVoyages := 0
	for _, port := range cuba.TopPorts {
		portVoyages += port.Voyages
	}
	if portVoyages > cuba.Voyages || (len(cuba.TopPorts) > 1 && cuba.TopPorts[0].Voyages >= cuba.Voyages) {
		t.Errorf("inconsistent port breakdown: %+v", cuba)
	}

	// French spelling resolves to the same region.
	fr, err := db.AggregateVoyages(ctx, "Jamaïque", "", 1790, 1790)
	en, err2 := db.AggregateVoyages(ctx, "Jamaica", "", 1790, 1790)
	if err != nil || err2 != nil || fr.Voyages == 0 || fr.Voyages != en.Voyages {
		t.Errorf("Jamaïque=%+v Jamaica=%+v (err=%v, %v)", fr, en, err, err2)
	}

	none, err := db.AggregateVoyages(ctx, "Atlantide", "", 1820, 1820)
	if err != nil || none.Voyages != 0 {
		t.Errorf("unknown place: %+v err=%v, want zero voyages", none, err)
	}
}

func TestGraphNeighborhoodAroundHubs(t *testing.T) {
	for name, open := range map[string]func(*testing.T) *store.RelateStore{"base": openStore, "enriched": openEnrichedStore} {
		t.Run(name, func(t *testing.T) {
			db := open(t)
			// A voyage links to hub nodes (flag, outcome, major ports) with tens of
			// thousands of relationships; expanding it must stay bounded.
			for _, id := range []string{"voy_36990", "voy_30090"} {
				g, err := db.GetGraphNeighborhood(context.Background(), id, 24)
				if err != nil {
					t.Fatalf("GetGraphNeighborhood(%s): %v", id, err)
				}
				if len(g.Nodes) < 3 || len(g.Edges) < 2 {
					t.Errorf("%s: %d nodes / %d edges, want a connected neighbourhood", id, len(g.Nodes), len(g.Edges))
				}
				if len(g.Edges) > 48 {
					t.Errorf("%s: %d edges, want at most 2x the requested limit", id, len(g.Edges))
				}
				ids := map[string]bool{}
				for _, n := range g.Nodes {
					ids[n.Data.ID] = true
				}
				for _, e := range g.Edges {
					if !ids[e.Data.Source] || !ids[e.Data.Target] {
						t.Errorf("%s: edge %s references a node missing from the result", id, e.Data.ID)
					}
				}
			}
		})
	}
}

func TestArchiveMapData(t *testing.T) {
	db := openEnrichedStore(t)

	data, err := db.GetArchiveMapData()
	if err != nil {
		t.Fatalf("GetArchiveMapData: %v", err)
	}
	if len(data.Places) == 0 || len(data.Routes) == 0 {
		t.Fatalf("expected places and routes, got %d / %d", len(data.Places), len(data.Routes))
	}
	withExamples := 0
	for _, place := range data.Places {
		for _, example := range append(append([]string{}, place.VoyageExamples...), place.VesselExamples...) {
			withExamples++
			if strings.Contains(example, "%!") || strings.HasSuffix(example, "· 0") {
				t.Fatalf("malformed example for %q: %q", place.Name, example)
			}
		}
	}
	if withExamples == 0 {
		t.Fatal("no voyage or vessel example on any place")
	}

	again, err := db.GetArchiveMapData()
	if err != nil || again != data {
		t.Errorf("second call should return the cached result (err=%v)", err)
	}
}

func TestCloseIsSafe(t *testing.T) {
	db, err := store.OpenReadOnly(realRLPath(t))
	if err != nil {
		t.Fatalf("OpenReadOnly failed: %v", err)
	}
	db.Close()
	db.Close() // idempotent

	if _, err := db.Query("MATCH (v:Voyage) RETURN count(v)", nil); !errors.Is(err, store.ErrStoreClosed) {
		t.Errorf("Query after Close: err=%v, want ErrStoreClosed", err)
	}
}
