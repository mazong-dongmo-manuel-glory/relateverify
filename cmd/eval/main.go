package main

import (
	"bufio"
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"strings"
	"time"

	"relateverify/internal/agents"
	"relateverify/internal/store"
)

type evalCase struct {
	ID            string `json:"id"`
	Category      string `json:"category"`
	ExpectedClass string `json:"expected_class"` // SUPPORTED, REFUTED, UNVERIFIED
	Claim         string `json:"claim"`
	GroundTruth   string `json:"ground_truth"`
}

func mapVerdictToClass(v string) string {
	switch v {
	case "VERIFIED":
		return "SUPPORTED"
	case "PARTIALLY_VERIFIED", "CONTRADICTED":
		return "REFUTED"
	default:
		return "UNVERIFIED"
	}
}

// flatKeywordBaseline simulates a naive flat keyword / table lookup WITHOUT connected graph diffing:
// if any document or voyage matches the ship name in full-text search, a naive RAG pipeline marks it SUPPORTED
// without checking multi-hop port/captain/year/count constraints.
func flatKeywordBaseline(ctx context.Context, db *store.RelateStore, claim string) string {
	res, err := db.SemanticSearch(ctx, store.SemanticSearchRequest{Query: claim, Limit: 3})
	if err != nil || len(res.Results) == 0 || res.Results[0].Score < 6.0 {
		return "UNVERIFIED"
	}
	return "SUPPORTED"
}

func main() {
	dbPath := flag.String("db", "./data/slavery_archives.rl", "Path to Relate (.rl) store")
	casesPath := flag.String("cases", "./eval/claims.jsonl", "Path to benchmark JSONL")
	flag.Parse()

	db, err := store.OpenReadOnly(*dbPath)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Failed to open Relate store: %v\n", err)
		os.Exit(1)
	}
	defer db.Close()

	pipeline := agents.NewPipeline(db)

	f, err := os.Open(*casesPath)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Failed to open %s: %v\n", *casesPath, err)
		os.Exit(1)
	}
	defer f.Close()

	var cases []evalCase
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		line := strings.TrimSpace(sc.Text())
		if line == "" {
			continue
		}
		var c evalCase
		if err := json.Unmarshal([]byte(line), &c); err == nil {
			cases = append(cases, c)
		}
	}

	ctx := context.Background()
	start := time.Now()

	graphCorrect := 0
	flatCorrect := 0
	falseVerifiedGraph := 0
	falseVerifiedFlat := 0
	byCatGraph := map[string][2]int{}
	byCatFlat := map[string][2]int{}

	for _, c := range cases {
		v, err := pipeline.VerifyClaimStream(ctx, c.Claim, agents.StreamCallbacks{})
		if err != nil {
			fmt.Fprintf(os.Stderr, "Error on %s: %v\n", c.ID, err)
			continue
		}
		gotGraph := mapVerdictToClass(v.Verdict)
		gotFlat := flatKeywordBaseline(ctx, db, c.Claim)

		cg := byCatGraph[c.Category]
		cg[1]++
		if gotGraph == c.ExpectedClass {
			graphCorrect++
			cg[0]++
		} else {
			fmt.Printf("  [MISS] %s (%s): expected=%s got=%s (%s)\n", c.ID, c.Category, c.ExpectedClass, gotGraph, v.Verdict)
		}
		if c.ExpectedClass != "SUPPORTED" && gotGraph == "SUPPORTED" {
			falseVerifiedGraph++
		}
		byCatGraph[c.Category] = cg

		cf := byCatFlat[c.Category]
		cf[1]++
		if gotFlat == c.ExpectedClass {
			flatCorrect++
			cf[0]++
		}
		if c.ExpectedClass != "SUPPORTED" && gotFlat == "SUPPORTED" {
			falseVerifiedFlat++
		}
		byCatFlat[c.Category] = cf
	}

	elapsed := time.Since(start)
	n := len(cases)
	fmt.Printf("\n====================================================================\n")
	fmt.Printf(" RelateVerify Benchmark on %s (%d test claims)\n", *dbPath, n)
	fmt.Printf("====================================================================\n")
	fmt.Printf("  Relate Connected-Graph Verifier : %2d / %2d (%.1f%%) • False-VERIFIED on hallucinations: %d\n",
		graphCorrect, n, 100*float64(graphCorrect)/float64(n), falseVerifiedGraph)
	fmt.Printf("  Flat Full-Text RAG Baseline     : %2d / %2d (%.1f%%) • False-VERIFIED on hallucinations: %d\n",
		flatCorrect, n, 100*float64(flatCorrect)/float64(n), falseVerifiedFlat)
	fmt.Printf("  Total wall time                 : %v (avg %.1f ms/claim)\n", elapsed.Round(time.Millisecond), float64(elapsed.Milliseconds())/float64(n))
	fmt.Printf("--------------------------------------------------------------------\n")
	// Categories are listed in the order the claims file introduces them, so
	// the rows always add up to the totals above.
	var categories []string
	listed := map[string]bool{}
	for _, c := range cases {
		if !listed[c.Category] {
			listed[c.Category] = true
			categories = append(categories, c.Category)
		}
	}
	for _, cat := range categories {
		g := byCatGraph[cat]
		fl := byCatFlat[cat]
		fmt.Printf("  %-26s | Relate Graph: %2d/%-2d | Flat FTS: %2d/%-2d\n", cat, g[0], g[1], fl[0], fl[1])
	}
	fmt.Printf("====================================================================\n")
}
