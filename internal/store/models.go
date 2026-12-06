package store

import "time"

// Domain models backed by the embedded Relate (.rl) property graph engine.

type Person struct {
	ID             string   `json:"id"`
	CanonicalName  string   `json:"canonical_name"`
	AfricanName    string   `json:"african_name,omitempty"`
	Aliases        []string `json:"aliases"`
	Role           string   `json:"role"`
	Gender         string   `json:"gender,omitempty"`
	Age            int      `json:"age,omitempty"`
	HeightInches   float64  `json:"height_inches,omitempty"`
	OriginEthnonym string   `json:"origin_ethnonym"`
	BirthYearEst   int      `json:"birth_year_est"`
	ArrivalYear    int      `json:"arrival_year,omitempty"`
	ShipName       string   `json:"ship_name,omitempty"`
	VoyageID       string   `json:"voyage_id,omitempty"`
	IsCurated      bool     `json:"is_curated,omitempty"`
	AliasesText    string   `json:"aliases_text,omitempty"`
	// VoyageCount is set for captains and vessel owners, which the store keeps
	// as their own node labels rather than as Person nodes.
	VoyageCount int `json:"voyage_count,omitempty"`
}

type Vessel struct {
	ID          string   `json:"id"`
	Name        string   `json:"name"`
	Aliases     []string `json:"aliases"`
	RigType     string   `json:"rig_type"`
	Tonnage     int      `json:"tonnage"`
	Flag        string   `json:"flag"`
	Captain     string   `json:"captain,omitempty"`
	VoyageCount int      `json:"voyage_count,omitempty"`
}

type Voyage struct {
	ID                     string   `json:"id"`
	VoyageID               int      `json:"voyage_id,omitempty"`
	YearStart              int      `json:"year_start"`
	YearEnd                int      `json:"year_end"`
	EmbarkedCount          int      `json:"embarked_count"`
	EmbarkedRecorded       int      `json:"embarked_recorded,omitempty"`
	EmbarkedImputedOnly    bool     `json:"embarked_imputed_only,omitempty"`
	DisembarkedCount       int      `json:"disembarked_count"`
	DisembarkedRecorded    int      `json:"disembarked_recorded,omitempty"`
	DisembarkedImputedOnly bool     `json:"disembarked_imputed_only,omitempty"`
	MortalityRate          float64  `json:"mortality_rate"`
	Captain                string   `json:"captain,omitempty"`
	Owners                 []string `json:"owners,omitempty"`
	Flag                   string   `json:"flag,omitempty"`
	VesselName             string   `json:"vessel_name,omitempty"`
	EmbarkPort             string   `json:"embark_port,omitempty"`
	DisembarkPort          string   `json:"disembark_port,omitempty"`
	Outcome                string   `json:"outcome,omitempty"`
	Resistance             string   `json:"resistance,omitempty"`
	Sources                []string `json:"sources,omitempty"`
	SlaveVoyagesURL        string   `json:"slavevoyages_url,omitempty"`
	DurationDays           int      `json:"duration_days,omitempty"`
}

type HistoricalPlace struct {
	ID          string   `json:"id"`
	Name        string   `json:"name"`
	Aliases     []string `json:"aliases"`
	RegionType  string   `json:"region_type"`
	Latitude    float64  `json:"latitude"`
	Longitude   float64  `json:"longitude"`
	AliasesText string   `json:"aliases_text,omitempty"`
}

type ArchiveRecord struct {
	ID          string `json:"id"`
	SourceDB    string `json:"source_db"`
	CallNumber  string `json:"call_number"`
	Date        string `json:"date"`
	Year        int    `json:"year"`
	Perspective string `json:"perspective"`
	Title       string `json:"title"`
	Content     string `json:"content"`
	IsCurated   bool   `json:"is_curated,omitempty"`
}

// Cytoscape.js & GraphRAG structures

type GraphNodeData struct {
	ID          string                 `json:"id"`
	Label       string                 `json:"label"`
	Name        string                 `json:"name"`
	Color       string                 `json:"color"`
	Perspective string                 `json:"perspective,omitempty"`
	Details     map[string]interface{} `json:"details,omitempty"`
}

type GraphNode struct {
	Data GraphNodeData `json:"data"`
}

type GraphEdgeData struct {
	ID         string                 `json:"id"`
	Source     string                 `json:"source"`
	Target     string                 `json:"target"`
	Label      string                 `json:"label"`
	Properties map[string]interface{} `json:"properties,omitempty"`
}

type GraphEdge struct {
	Data GraphEdgeData `json:"data"`
}

type GraphNeighborhood struct {
	Nodes  []GraphNode `json:"nodes"`
	Edges  []GraphEdge `json:"edges"`
	Cypher string      `json:"cypher,omitempty"`
}

// SlaveVoyages Explorer filters & pagination

type VoyageFilter struct {
	Search        string `json:"search"`
	Vessel        string `json:"vessel"`
	Captain       string `json:"captain"`
	Flag          string `json:"flag"`
	EmbarkPort    string `json:"embark_port"`
	DisembarkPort string `json:"disembark_port"`
	YearMin       int    `json:"year_min"`
	YearMax       int    `json:"year_max"`
	Limit         int    `json:"limit"`
	Offset        int    `json:"offset"`
	SortBy        string `json:"sort_by"`
	SortOrder     string `json:"sort_order"`
}

type VoyageListResult struct {
	Total       int       `json:"total"`
	Limit       int       `json:"limit"`
	Offset      int       `json:"offset"`
	Cypher      string    `json:"cypher,omitempty"`
	Voyages     []*Voyage `json:"voyages"`
	StatsHeader struct {
		TotalEmbarked    int     `json:"total_embarked"`
		TotalDisembarked int     `json:"total_disembarked"`
		AvgMortality     float64 `json:"avg_mortality"`
	} `json:"stats_header"`
}

type PersonFilter struct {
	Search   string `json:"search"`
	Role     string `json:"role"`
	Ethnonym string `json:"ethnonym"`
	Gender   string `json:"gender"`
	YearMin  int    `json:"year_min"`
	YearMax  int    `json:"year_max"`
	Limit    int    `json:"limit"`
	Offset   int    `json:"offset"`
}

type PersonListResult struct {
	Total   int       `json:"total"`
	Limit   int       `json:"limit"`
	Offset  int       `json:"offset"`
	Cypher  string    `json:"cypher,omitempty"`
	Persons []*Person `json:"persons"`
}

type RouteFlow struct {
	EmbarkPlace     string    `json:"embark_place"`
	EmbarkCoords    []float64 `json:"embark_coords"`
	DisembarkPlace  string    `json:"disembark_place"`
	DisembarkCoords []float64 `json:"disembark_coords"`
	VoyageCount     int       `json:"voyage_count"`
	TotalCaptives   int       `json:"total_captives"`
}

// ArchiveMapData keeps map locations at the precision supported by each source.
// Records without a matched catalog coordinate remain in Places with no position.
type ArchiveMapData struct {
	Places []ArchiveMapPlace `json:"places"`
	Routes []ArchiveMapRoute `json:"routes"`
}

type ArchiveMapPlace struct {
	ID              string   `json:"id"`
	Name            string   `json:"name"`
	Dataset         string   `json:"dataset"`
	SourceField     string   `json:"source_field"`
	CoordinateBasis string   `json:"coordinate_basis,omitempty"`
	Latitude        *float64 `json:"latitude,omitempty"`
	Longitude       *float64 `json:"longitude,omitempty"`
	VoyageCount     int      `json:"voyage_count"`
	PersonCount     int      `json:"person_count"`
	VesselMentions  int      `json:"vessel_mentions"`
	VoyageExamples  []string `json:"voyage_examples,omitempty"`
	PersonExamples  []string `json:"person_examples,omitempty"`
	VesselExamples  []string `json:"vessel_examples,omitempty"`
	YearMin         int      `json:"year_min,omitempty"`
	YearMax         int      `json:"year_max,omitempty"`
}

type ArchiveMapRoute struct {
	ID                 string   `json:"id"`
	Dataset            string   `json:"dataset"`
	Year               int      `json:"year"`
	OriginID           string   `json:"origin_id"`
	Origin             string   `json:"origin"`
	OriginLat          float64  `json:"origin_lat"`
	OriginLon          float64  `json:"origin_lon"`
	DestinationID      string   `json:"destination_id"`
	Destination        string   `json:"destination"`
	DestinationLat     float64  `json:"destination_lat"`
	DestinationLon     float64  `json:"destination_lon"`
	VoyageCount        int      `json:"voyage_count"`
	Embarked           int      `json:"embarked"`
	Disembarked        int      `json:"disembarked"`
	VesselExamples     []string `json:"vessel_examples,omitempty"`
	HasImputedEndpoint bool     `json:"has_imputed_endpoint"`
}

type TimelineMetric struct {
	Year        int     `json:"year"`
	Voyages     int     `json:"voyages"`
	Embarked    int     `json:"embarked"`
	Disembarked int     `json:"disembarked"`
	Mortality   float64 `json:"mortality"`
}

// GraphRAG models

type GraphRAGRequest struct {
	Question       string  `json:"question"`
	MaxHops        int     `json:"max_hops,omitempty"`
	IncludeSources bool    `json:"include_sources,omitempty"`
	HybridAlpha    float64 `json:"hybrid_alpha,omitempty"`
}

type GraphRAGPath struct {
	Source      string `json:"source"`
	Relation    string `json:"relation"`
	Target      string `json:"target"`
	Explanation string `json:"explanation"`
}

type GraphRAGResponse struct {
	Question       string             `json:"question"`
	Answer         string             `json:"answer"`
	Confidence     string             `json:"confidence"`
	Perspective    string             `json:"perspective_analysis"`
	ReasoningPaths []GraphRAGPath     `json:"reasoning_paths"`
	Citations      []string           `json:"citations"`
	CypherQueries  []string           `json:"cypher_queries,omitempty"`
	Subgraph       *GraphNeighborhood `json:"subgraph,omitempty"`
	ExecutionMs    int64              `json:"execution_ms"`
	Timestamp      time.Time          `json:"timestamp"`
}

// Fact-checking & audit models

type ExtractionResult struct {
	QueryType   string   `json:"query_type"` // QUANTITATIVE, BIOGRAPHICAL, NARRATIVE
	Vessel      string   `json:"vessel,omitempty"`
	Place       string   `json:"place,omitempty"`
	EmbarkPlace string   `json:"embark_place,omitempty"`
	Captain     string   `json:"captain,omitempty"`
	Person      string   `json:"person,omitempty"`
	YearMin     int      `json:"year_min"`
	YearMax     int      `json:"year_max"`
	ClaimedNum  int      `json:"claimed_num,omitempty"`
	Keywords    []string `json:"keywords,omitempty"`
	RawClaim    string   `json:"raw_claim"`
}

type DiffItem struct {
	Dimension     string `json:"dimension"`
	ClaimedValue  string `json:"claimed_value"`
	ArchivalValue string `json:"archival_value"`
	Status        string `json:"status"` // "MATCH", "MISMATCH", "IMPUTED", "MISSING"
	CitationID    string `json:"citation_id"`
}

type VerdictResponse struct {
	Verdict         string             `json:"verdict"` // VERIFIED, PARTIALLY_VERIFIED, CONTRADICTED, UNVERIFIED
	ArchivalCaveat  string             `json:"archival_caveat"`
	Summary         string             `json:"summary"`
	DiffTable       []DiffItem         `json:"diff_table"`
	GraphPaths      []string           `json:"graph_paths,omitempty"`
	CypherQueries   []string           `json:"cypher_queries,omitempty"`
	SlaveVoyagesURL string             `json:"slavevoyages_url,omitempty"`
	Graph           *GraphNeighborhood `json:"graph,omitempty"`
	ExecutionMs     int64              `json:"execution_ms"`
	Timestamp       time.Time          `json:"timestamp"`
}

type VoyageExample struct {
	VoyageID               int      `json:"voyage_id"`
	Vessel                 string   `json:"vessel"`
	YearDep                int      `json:"year_dep"`
	YearArr                int      `json:"year_arr"`
	EmbarkPlace            string   `json:"embark_place"`
	Place                  string   `json:"place"`
	Captain                string   `json:"captain"`
	Owners                 []string `json:"owners,omitempty"`
	Flag                   string   `json:"flag"`
	Embarked               int      `json:"embarked"`
	EmbarkedRecorded       int      `json:"embarked_recorded"`
	EmbarkedImputedOnly    bool     `json:"embarked_imputed_only"`
	Disembarked            int      `json:"disembarked"`
	DisembarkedRecorded    int      `json:"disembarked_recorded"`
	DisembarkedImputedOnly bool     `json:"disembarked_imputed_only"`
	Mortality              float64  `json:"mortality_rate"`
	Fate                   string   `json:"fate"`
	Resistance             string   `json:"resistance"`
	RecordID               string   `json:"record"`
	Sources                []string `json:"sources"`
	LiberatedNames         []string `json:"liberated_names,omitempty"`
	// Region-level labels recorded by SlaveVoyages for the same voyage. A claim
	// naming "Cuba" or "Jamaica" is a region claim, not a port claim.
	EmbarkRegion string `json:"embark_region,omitempty"`
	Region       string `json:"region,omitempty"`
	BroadRegion  string `json:"broad_region,omitempty"`
}

// VoyagePortTotal is one row of a per-port breakdown inside a VoyageAggregate.
type VoyagePortTotal struct {
	Port        string `json:"port"`
	Voyages     int    `json:"voyages"`
	Disembarked int    `json:"disembarked"`
}

// VoyageAggregate answers "how many voyages / captives" questions for a place
// and period. Totals follow SlaveVoyages' own estimates (SLAXIMP / SLAMIMP),
// and ImputedOnly counts the voyages whose landed total has no period count.
type VoyageAggregate struct {
	Place                  string            `json:"place,omitempty"`
	EmbarkPlace            string            `json:"embark_place,omitempty"`
	YearMin                int               `json:"year_min"`
	YearMax                int               `json:"year_max"`
	Voyages                int               `json:"voyages"`
	Embarked               int               `json:"embarked"`
	Disembarked            int               `json:"disembarked"`
	DisembarkedImputedOnly int               `json:"disembarked_imputed_only"`
	TopPorts               []VoyagePortTotal `json:"top_ports"`
	Cypher                 string            `json:"cypher,omitempty"`
}

type VoyageStatsResult struct {
	TotalVoyages     int             `json:"totalVoyages"`
	TotalEmbarked    int             `json:"totalEmbarked"`
	TotalDisembarked int             `json:"totalDisembarked"`
	AvgMortality     float64         `json:"avgMortality"`
	SampleRecordIDs  []string        `json:"sampleRecordIds"`
	Examples         []VoyageExample `json:"examples"`
	Cypher           string          `json:"cypher,omitempty"`
}

type TrajectoryArchive struct {
	ID          string `json:"id"`
	Source      string `json:"source"`
	Date        string `json:"date"`
	Perspective string `json:"perspective"`
	Content     string `json:"content"`
	IsCurated   bool   `json:"is_curated"`
}

type TrajectoryConnection struct {
	Rel    string                 `json:"rel"`
	Props  map[string]interface{} `json:"props"`
	Target map[string]interface{} `json:"target"`
}

type TrajectoryResult struct {
	PersonID    string                 `json:"personId"`
	Name        string                 `json:"name"`
	Aliases     []string               `json:"aliases"`
	Role        string                 `json:"role"`
	Ethnonym    string                 `json:"ethnonym"`
	Gender      string                 `json:"gender"`
	Age         int                    `json:"age"`
	ShipName    string                 `json:"shipName"`
	VoyageID    int                    `json:"voyageId"`
	IsCurated   bool                   `json:"isCurated"`
	Connections []TrajectoryConnection `json:"connections"`
	Archives    []TrajectoryArchive    `json:"archives"`
	Cypher      string                 `json:"cypher,omitempty"`
}

type NarrativeMatch struct {
	ID             string                   `json:"id"`
	Source         string                   `json:"source"`
	Date           string                   `json:"date"`
	Perspective    string                   `json:"perspective"`
	Title          string                   `json:"title"`
	Excerpt        string                   `json:"excerpt"`
	Similarity     float64                  `json:"similarity"`
	IsCurated      bool                     `json:"is_curated"`
	LinkedEntities []map[string]interface{} `json:"linkedEntities"`
}

type NarrativeResult struct {
	Matches []NarrativeMatch `json:"matches"`
	Cypher  string           `json:"cypher,omitempty"`
}

// Direct Cypher read query request/response for the interactive Cypher Explorer & Six-Degrees

type CypherQueryRequest struct {
	Cypher string         `json:"cypher"`
	Params map[string]any `json:"params,omitempty"`
}

type CypherQueryResponse struct {
	Cypher      string             `json:"cypher"`
	Columns     []string           `json:"columns"`
	Rows        []map[string]any   `json:"rows"`
	Graph       *GraphNeighborhood `json:"graph,omitempty"`
	ExecutionMs int64              `json:"execution_ms"`
}

type ShortestPathResult struct {
	From        string             `json:"from"`
	To          string             `json:"to"`
	Hops        int                `json:"hops"`
	Nodes       []string           `json:"nodes"`
	Relations   []string           `json:"relations"`
	Summary     string             `json:"summary"`
	Cypher      string             `json:"cypher"`
	Graph       *GraphNeighborhood `json:"graph,omitempty"`
	ExecutionMs int64              `json:"execution_ms"`
}

// Search request/response over Relate FULLTEXT + spatial indexes

type SemanticMatch struct {
	ID          string                 `json:"id"`
	EntityType  string                 `json:"entity_type"`
	Title       string                 `json:"title"`
	Subtitle    string                 `json:"subtitle"`
	Snippet     string                 `json:"snippet"`
	Score       float64                `json:"score"`
	CypherIndex string                 `json:"cypher_index"`
	Metadata    map[string]interface{} `json:"metadata,omitempty"`
}

type SemanticSearchRequest struct {
	Query      string `json:"query"`
	EntityType string `json:"entity_type,omitempty"`
	Limit      int    `json:"limit,omitempty"`
}

type SemanticSearchResponse struct {
	Query       string          `json:"query"`
	Cypher      string          `json:"cypher"`
	Results     []SemanticMatch `json:"results"`
	ExecutionMs int64           `json:"execution_ms"`
}

type StoreStats struct {
	Engine        string         `json:"engine"`
	Path          string         `json:"path"`
	ReadOnly      bool           `json:"read_only"`
	FileSizeBytes int64          `json:"file_size_bytes"`
	FileSizeMB    string         `json:"file_size_mb"`
	NodeCount     int            `json:"node_count"`
	RelCount      int            `json:"rel_count"`
	PersonCount   int            `json:"person_count"`
	VesselCount   int            `json:"vessel_count"`
	VoyageCount   int            `json:"voyage_count"`
	CaptainCount  int            `json:"captain_count"`
	OwnerCount    int            `json:"owner_count"`
	PlaceCount    int            `json:"place_count"`
	ArchiveCount  int            `json:"archive_count"`
	IndexCount    int            `json:"index_count"`
	LabelCounts   map[string]int `json:"label_counts,omitempty"`
	RelTypeCounts map[string]int `json:"rel_type_counts,omitempty"`
	FulltextIndex string         `json:"fulltext_index"`
	PointIndex    string         `json:"point_index"`
}
