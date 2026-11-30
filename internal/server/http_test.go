package server_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"relateverify/internal/agents"
	"relateverify/internal/ingest"
	"relateverify/internal/lmstudio"
	"relateverify/internal/server"
	"relateverify/internal/store"
)

func setupTestServer(t *testing.T) *server.Server {
	db, err := store.Open(":memory:")
	if err != nil {
		t.Fatalf("Open failed: %v", err)
	}

	if err := ingest.GenerateCuratedDataset(db); err != nil {
		t.Fatalf("GenerateCuratedDataset failed: %v", err)
	}

	client := lmstudio.NewClient("http://localhost:1234/v1")
	pipeline := agents.NewPipeline(db, client, "gemma-4-e4b")
	return server.NewServer(db, pipeline, client, 8080, true)
}

func TestServerHealth(t *testing.T) {
	srv := setupTestServer(t)

	req := httptest.NewRequest("GET", "/api/health", nil)
	rec := httptest.NewRecorder()
	srv.Router().ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Errorf("Expected 200 OK, got %d", rec.Code)
	}

	var data map[string]interface{}
	if err := json.NewDecoder(rec.Body).Decode(&data); err != nil {
		t.Fatalf("JSON decode failed: %v", err)
	}

	if data["status"] != "ok" {
		t.Errorf("Expected status ok, got %v", data["status"])
	}
}

func TestServerVerifySync(t *testing.T) {
	srv := setupTestServer(t)

	body, _ := json.Marshal(map[string]string{
		"claim": "En 1784, le navire négrier L'Aurore a débarqué 308 captifs à Cap-Français après être parti de Ouidah",
	})

	req := httptest.NewRequest("POST", "/api/verify", bytes.NewBuffer(body))
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()
	srv.Router().ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Errorf("Expected 200 OK, got %d", rec.Code)
	}

	var verdict store.VerdictResponse
	if err := json.NewDecoder(rec.Body).Decode(&verdict); err != nil {
		t.Fatalf("JSON decode failed: %v", err)
	}

	if verdict.Verdict != "VERIFIED" {
		t.Errorf("Expected VERIFIED, got %s", verdict.Verdict)
	}
}

func TestServerGraphExpand(t *testing.T) {
	srv := setupTestServer(t)

	req := httptest.NewRequest("GET", "/api/graph/expand/v_aurore", nil)
	rec := httptest.NewRecorder()
	srv.Router().ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Errorf("Expected 200 OK, got %d", rec.Code)
	}

	var neigh store.GraphNeighborhood
	if err := json.NewDecoder(rec.Body).Decode(&neigh); err != nil {
		t.Fatalf("JSON decode failed: %v", err)
	}

	if len(neigh.Nodes) == 0 {
		t.Errorf("Expected expanded nodes > 0, got %d", len(neigh.Nodes))
	}
}

func TestServerIndexHTML(t *testing.T) {
	srv := setupTestServer(t)

	req := httptest.NewRequest("GET", "/", nil)
	rec := httptest.NewRecorder()
	srv.Router().ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Errorf("Expected 200 OK, got %d", rec.Code)
	}
}

func TestServerSlaveVoyagesEndpoints(t *testing.T) {
	srv := setupTestServer(t)

	// 1. GET /api/voyages
	reqVoyages := httptest.NewRequest("GET", "/api/voyages?search=Aurore&limit=10", nil)
	recVoyages := httptest.NewRecorder()
	srv.Router().ServeHTTP(recVoyages, reqVoyages)
	if recVoyages.Code != http.StatusOK {
		t.Errorf("Expected 200 OK for /api/voyages, got %d", recVoyages.Code)
	}
	var voyageRes store.VoyageListResult
	if err := json.NewDecoder(recVoyages.Body).Decode(&voyageRes); err != nil {
		t.Fatalf("Failed to decode voyages: %v", err)
	}
	if voyageRes.Total == 0 || len(voyageRes.Voyages) == 0 {
		t.Errorf("Expected voyages > 0, got %d", voyageRes.Total)
	}

	// 2. GET /api/persons
	reqPersons := httptest.NewRequest("GET", "/api/persons?search=Equiano&limit=5", nil)
	recPersons := httptest.NewRecorder()
	srv.Router().ServeHTTP(recPersons, reqPersons)
	if recPersons.Code != http.StatusOK {
		t.Errorf("Expected 200 OK for /api/persons, got %d", recPersons.Code)
	}
	var personRes store.PersonListResult
	if err := json.NewDecoder(recPersons.Body).Decode(&personRes); err != nil {
		t.Fatalf("Failed to decode persons: %v", err)
	}
	if personRes.Total == 0 {
		t.Errorf("Expected persons > 0, got %d", personRes.Total)
	}

	// 3. GET /api/routes
	reqRoutes := httptest.NewRequest("GET", "/api/routes", nil)
	recRoutes := httptest.NewRecorder()
	srv.Router().ServeHTTP(recRoutes, reqRoutes)
	if recRoutes.Code != http.StatusOK {
		t.Errorf("Expected 200 OK for /api/routes, got %d", recRoutes.Code)
	}
	var routes []store.RouteFlow
	if err := json.NewDecoder(recRoutes.Body).Decode(&routes); err != nil {
		t.Fatalf("Failed to decode routes: %v", err)
	}
	if len(routes) == 0 {
		t.Errorf("Expected route flows > 0, got %d", len(routes))
	}

	// 4. GET /api/stats/timeline
	reqTimeline := httptest.NewRequest("GET", "/api/stats/timeline", nil)
	recTimeline := httptest.NewRecorder()
	srv.Router().ServeHTTP(recTimeline, reqTimeline)
	if recTimeline.Code != http.StatusOK {
		t.Errorf("Expected 200 OK for /api/stats/timeline, got %d", recTimeline.Code)
	}
	var timeline []store.TimelineMetric
	if err := json.NewDecoder(recTimeline.Body).Decode(&timeline); err != nil {
		t.Fatalf("Failed to decode timeline: %v", err)
	}
	if len(timeline) == 0 {
		t.Errorf("Expected timeline metrics > 0, got %d", len(timeline))
	}

	// 5. POST /api/graphrag
	body, _ := json.Marshal(store.GraphRAGRequest{
		Question: "Qui était Olaudah Equiano et quel navire a-t-il côtoyé ?",
	})
	reqRAG := httptest.NewRequest("POST", "/api/graphrag", bytes.NewBuffer(body))
	reqRAG.Header.Set("Content-Type", "application/json")
	recRAG := httptest.NewRecorder()
	srv.Router().ServeHTTP(recRAG, reqRAG)
	if recRAG.Code != http.StatusOK {
		t.Errorf("Expected 200 OK for /api/graphrag, got %d", recRAG.Code)
	}
	var ragResp store.GraphRAGResponse
	if err := json.NewDecoder(recRAG.Body).Decode(&ragResp); err != nil {
		t.Fatalf("Failed to decode graphrag: %v", err)
	}
	if ragResp.Answer == "" {
		t.Errorf("Expected non-empty GraphRAG answer")
	}
}
