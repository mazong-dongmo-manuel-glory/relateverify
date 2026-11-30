package server

import (
	"context"
	"encoding/json"
	"fmt"
	"io/fs"
	"net/http"
	"relateverify/internal/agents"
	"relateverify/internal/lmstudio"
	"relateverify/internal/store"
	"relateverify/web"
	"strconv"
	"strings"
	"time"
)

type Server struct {
	Store    *store.RelateStore
	Pipeline *agents.Pipeline
	LMClient *lmstudio.Client
	Port     int
	ReadOnly bool
}

func NewServer(s *store.RelateStore, p *agents.Pipeline, client *lmstudio.Client, port int, readOnly bool) *Server {
	if port <= 0 {
		port = 8080
	}
	return &Server{
		Store:    s,
		Pipeline: p,
		LMClient: client,
		Port:     port,
		ReadOnly: readOnly,
	}
}

func (srv *Server) Router() http.Handler {
	mux := http.NewServeMux()

	// API Endpoints
	mux.HandleFunc("/api/health", srv.handleHealth)
	mux.HandleFunc("/api/verify/stream", srv.handleVerifyStream)
	mux.HandleFunc("/api/verify", srv.handleVerifySync)
	mux.HandleFunc("/api/graph/expand/", srv.handleGraphExpand)

	// SlaveVoyages & GraphRAG Endpoints
	mux.HandleFunc("/api/voyages", srv.handleVoyages)
	mux.HandleFunc("/api/persons", srv.handlePersons)
	mux.HandleFunc("/api/routes", srv.handleRoutes)
	mux.HandleFunc("/api/stats/timeline", srv.handleTimeline)
	mux.HandleFunc("/api/graphrag", srv.handleGraphRAG)

	// Frontend Statique Embarqué
	distFS, err := fs.Sub(web.Files, "dist")
	if err == nil {
		fileServer := http.FileServer(http.FS(distFS))
		mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
			// Rediriger vers l'index pour le SPA
			if r.URL.Path != "/" && !strings.Contains(r.URL.Path, ".") {
				r.URL.Path = "/"
			}
			fileServer.ServeHTTP(w, r)
		})
	}

	// Middleware CORS et Logging
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
		w.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization")

		if r.Method == "OPTIONS" {
			w.WriteHeader(http.StatusOK)
			return
		}

		fileServerWrapper := mux
		fileServerWrapper.ServeHTTP(w, r)
	})
}

func (srv *Server) handleHealth(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
	defer cancel()

	stats := srv.Store.Stats()
	lmAvail, activeModel := srv.LMClient.IsAvailable(ctx)

	resp := map[string]interface{}{
		"status": "ok",
		"db":     stats,
		"lmstudio": map[string]interface{}{
			"available":    lmAvail,
			"active_model": activeModel,
			"base_url":     srv.LMClient.BaseURL,
		},
		"version": "1.0.0",
		"mode":    "Sovereign Embedded RelateDB (.rl)",
	}

	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(resp)
}

func (srv *Server) handleVerifyStream(w http.ResponseWriter, r *http.Request) {
	claim := strings.TrimSpace(r.URL.Query().Get("q"))
	if claim == "" {
		http.Error(w, "paramètre 'q' requis", http.StatusBadRequest)
		return
	}

	flusher, ok := w.(http.Flusher)
	if !ok {
		http.Error(w, "Streaming SSE non supporté", http.StatusInternalServerError)
		return
	}

	w.Header().Set("Content-Type", "text/event-stream")
	w.Header().Set("Cache-Control", "no-cache")
	w.Header().Set("Connection", "keep-alive")

	sendSSE := func(event string, data interface{}) {
		jsonData, err := json.Marshal(data)
		if err != nil {
			return
		}
		fmt.Fprintf(w, "event: %s\ndata: %s\n\n", event, string(jsonData))
		flusher.Flush()
	}

	_, _ = srv.Pipeline.VerifyClaimStream(r.Context(), claim, agents.StreamCallbacks{
		OnStep: func(step agents.StepNotification) {
			sendSSE("step", step)
		},
		OnGraph: func(graph *store.GraphNeighborhood) {
			sendSSE("graph", graph)
		},
		OnVerdict: func(verdict *store.VerdictResponse) {
			sendSSE("verdict", verdict)
		},
	})
}

func (srv *Server) handleVerifySync(w http.ResponseWriter, r *http.Request) {
	if r.Method != "POST" {
		http.Error(w, "méthode POST requise", http.StatusMethodNotAllowed)
		return
	}

	var req struct {
		Claim string `json:"claim"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || strings.TrimSpace(req.Claim) == "" {
		http.Error(w, "corps JSON invalide ou 'claim' vide", http.StatusBadRequest)
		return
	}

	verdict, err := srv.Pipeline.VerifyClaimStream(r.Context(), req.Claim, agents.StreamCallbacks{})
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}

	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(verdict)
}

func (srv *Server) handleGraphExpand(w http.ResponseWriter, r *http.Request) {
	nodeID := strings.TrimPrefix(r.URL.Path, "/api/graph/expand/")
	nodeID = strings.TrimSpace(nodeID)
	if nodeID == "" {
		http.Error(w, "identifiant de nœud requis", http.StatusBadRequest)
		return
	}

	neighborhood, err := srv.Store.GetGraphNeighborhood(r.Context(), nodeID, 25)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}

	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(neighborhood)
}

func (srv *Server) handleVoyages(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	yearMin, _ := strconv.Atoi(q.Get("year_min"))
	yearMax, _ := strconv.Atoi(q.Get("year_max"))
	limit, _ := strconv.Atoi(q.Get("limit"))
	offset, _ := strconv.Atoi(q.Get("offset"))
	if limit <= 0 {
		limit = 50
	}

	filter := store.VoyageFilter{
		Search:        strings.TrimSpace(q.Get("search")),
		Vessel:        strings.TrimSpace(q.Get("vessel")),
		Captain:       strings.TrimSpace(q.Get("captain")),
		Flag:          strings.TrimSpace(q.Get("flag")),
		EmbarkPort:    strings.TrimSpace(q.Get("embark_port")),
		DisembarkPort: strings.TrimSpace(q.Get("disembark_port")),
		YearMin:       yearMin,
		YearMax:       yearMax,
		Limit:         limit,
		Offset:        offset,
		SortBy:        strings.TrimSpace(q.Get("sort_by")),
		SortOrder:     strings.TrimSpace(q.Get("sort_order")),
	}

	res, err := srv.Store.QueryVoyages(filter)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}

	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(res)
}

func (srv *Server) handlePersons(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	limit, _ := strconv.Atoi(q.Get("limit"))
	offset, _ := strconv.Atoi(q.Get("offset"))
	if limit <= 0 {
		limit = 50
	}

	filter := store.PersonFilter{
		Search:   strings.TrimSpace(q.Get("search")),
		Role:     strings.TrimSpace(q.Get("role")),
		Ethnonym: strings.TrimSpace(q.Get("ethnonym")),
		Gender:   strings.TrimSpace(q.Get("gender")),
		Limit:    limit,
		Offset:   offset,
	}

	res, err := srv.Store.QueryPersons(filter)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}

	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(res)
}

func (srv *Server) handleRoutes(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	yearMin, _ := strconv.Atoi(q.Get("year_min"))
	yearMax, _ := strconv.Atoi(q.Get("year_max"))

	routes, err := srv.Store.GetRouteFlows(yearMin, yearMax)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}

	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(routes)
}

func (srv *Server) handleTimeline(w http.ResponseWriter, r *http.Request) {
	timeline, err := srv.Store.GetTimelineMetrics()
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}

	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(timeline)
}

func (srv *Server) handleGraphRAG(w http.ResponseWriter, r *http.Request) {
	if r.Method != "POST" {
		http.Error(w, "méthode POST requise", http.StatusMethodNotAllowed)
		return
	}

	var req store.GraphRAGRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || strings.TrimSpace(req.Question) == "" {
		http.Error(w, "requête JSON invalide ou 'question' vide", http.StatusBadRequest)
		return
	}

	resp, err := srv.Store.ExecuteGraphRAG(r.Context(), req)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}

	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(resp)
}

func (srv *Server) Start() error {
	addr := fmt.Sprintf(":%d", srv.Port)
	fmt.Printf("\n🏛️  RelateVerify Server démarré avec succès sur http://localhost%s\n", addr)
	fmt.Printf("   • Stockage : RelateDB (.rl) en mode %s\n", map[bool]string{true: "ReadOnly (Sécurisé Démo)", false: "ReadWrite"}[srv.ReadOnly])
	fmt.Printf("   • LM Studio: %s\n", srv.LMClient.BaseURL)
	fmt.Printf("   • Interface: http://localhost%s (Visualisation Cytoscape.js & SSE)\n\n", addr)
	return http.ListenAndServe(addr, srv.Router())
}
