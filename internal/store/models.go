package store

import "time"

// Entités du graphe historique RelateDB

type Person struct {
	ID             string   `json:"id"`
	CanonicalName  string   `json:"canonical_name"`
	Aliases        []string `json:"aliases"`
	Role           string   `json:"role"` // e.g. "enslaved", "abolitionist", "trader", "captain"
	OriginEthnonym string   `json:"origin_ethnonym"`
	BirthYearEst   int      `json:"birth_year_est"`
	AliasesText    string   `json:"aliases_text"`
}

type Vessel struct {
	ID          string   `json:"id"`
	Name        string   `json:"name"`
	Aliases     []string `json:"aliases"`
	RigType     string   `json:"rig_type"`
	Tonnage     int      `json:"tonnage"`
	Flag        string   `json:"flag"`
	AliasesText string   `json:"aliases_text"`
}

type Voyage struct {
	ID               string  `json:"id"`
	YearStart        int     `json:"year_start"`
	YearEnd          int     `json:"year_end"`
	EmbarkedCount    int     `json:"embarked_count"`
	DisembarkedCount int     `json:"disembarked_count"`
	MortalityRate    float64 `json:"mortality_rate"`
}

type HistoricalPlace struct {
	ID          string   `json:"id"`
	Name        string   `json:"name"`
	Aliases     []string `json:"aliases"`
	RegionType  string   `json:"region_type"` // e.g. "embarkation_port", "disembarkation_port", "colony"
	AliasesText string   `json:"aliases_text"`
}

type ModernCountry struct {
	ID      string `json:"id"`
	Name    string `json:"name"`
	ISOCode string `json:"iso_code"`
}

type ArchiveRecord struct {
	ID          string    `json:"id"`
	SourceDB    string    `json:"source_db"` // e.g. "SlaveVoyages", "Enslaved.org", "EquianoNarrative", "ArchivesNationales"
	CallNumber  string    `json:"call_number"`
	Date        string    `json:"date"`
	Year        int       `json:"year"`
	Perspective string    `json:"perspective"` // "colonial_admin", "first_person_narrative", "abolitionist_record"
	Title       string    `json:"title"`
	Content     string    `json:"content"`
	AliasesText string    `json:"aliases_text"`
	Embedding   []float32 `json:"embedding,omitempty"`
}

// Relations du graphe

type Relationship struct {
	ID         string                 `json:"id"`
	SourceID   string                 `json:"source_id"`
	TargetID   string                 `json:"target_id"`
	Type       string                 `json:"type"`
	Properties map[string]interface{} `json:"properties,omitempty"`
}

// Structures pour Cytoscape.js

type GraphNodeData struct {
	ID          string                 `json:"id"`
	Label       string                 `json:"label"` // Type (Person, Vessel, etc.)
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
	Nodes []GraphNode `json:"nodes"`
	Edges []GraphEdge `json:"edges"`
}

// Modèles d'extraction et de vérification

type ExtractionResult struct {
	QueryType string   `json:"query_type"` // QUANTITATIVE, BIOGRAPHICAL, EVENT_VOYAGE, NARRATIVE
	Vessel    string   `json:"vessel,omitempty"`
	Place     string   `json:"place,omitempty"`
	Person    string   `json:"person,omitempty"`
	YearMin   int      `json:"year_min"`
	YearMax   int      `json:"year_max"`
	Keywords  []string `json:"keywords,omitempty"`
	RawClaim  string   `json:"raw_claim"`
}

type DiffItem struct {
	Dimension     string `json:"dimension"`
	ClaimedValue  string `json:"claimed_value"`
	ArchivalValue string `json:"archival_value"`
	Status        string `json:"status"` // "MATCH", "MISMATCH", "MISSING"
	CitationID    string `json:"citation_id"`
}

type VerdictResponse struct {
	Verdict        string             `json:"verdict"` // VERIFIED, PARTIALLY_VERIFIED, CONTRADICTED, UNVERIFIED
	ArchivalCaveat string             `json:"archival_caveat"`
	Summary        string             `json:"summary"`
	DiffTable      []DiffItem         `json:"diff_table"`
	Graph          *GraphNeighborhood `json:"graph,omitempty"`
	ExecutionMs    int64              `json:"execution_ms"`
	Timestamp      time.Time          `json:"timestamp"`
}

// Résultats des outils déterministes

type VoyageExample struct {
	Vessel       string  `json:"vessel"`
	Year         int     `json:"year"`
	Place        string  `json:"place"`
	Disembarked  int     `json:"disembarked"`
	Mortality    float64 `json:"mortality_rate"`
	RecordID     string  `json:"record"`
}

type VoyageStatsResult struct {
	TotalVoyages     int             `json:"totalVoyages"`
	TotalEmbarked    int             `json:"totalEmbarked"`
	TotalDisembarked int             `json:"totalDisembarked"`
	AvgMortality     float64         `json:"avgMortality"`
	SampleRecordIDs  []string        `json:"sampleRecordIds"`
	Examples         []VoyageExample `json:"examples"`
}

type TrajectoryArchive struct {
	ID          string `json:"id"`
	Source      string `json:"source"`
	Date        string `json:"date"`
	Perspective string `json:"perspective"`
	Content     string `json:"content"`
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
	Connections []TrajectoryConnection `json:"connections"`
	Archives    []TrajectoryArchive    `json:"archives"`
}

type NarrativeMatch struct {
	ID             string                 `json:"id"`
	Source         string                 `json:"source"`
	Date           string                 `json:"date"`
	Perspective    string                 `json:"perspective"`
	Title          string                 `json:"title"`
	Excerpt        string                 `json:"excerpt"`
	Similarity     float64                `json:"similarity"`
	LinkedEntities []map[string]interface{}`json:"linkedEntities"`
}

type NarrativeResult struct {
	Matches []NarrativeMatch `json:"matches"`
}

type StoreStats struct {
	Path           string `json:"path"`
	ReadOnly       bool   `json:"read_only"`
	FileSizeBytes  int64  `json:"file_size_bytes"`
	FileSizeMB     string `json:"file_size_mb"`
	NodeCount      int    `json:"node_count"`
	RelCount       int    `json:"rel_count"`
	PersonCount    int    `json:"person_count"`
	VesselCount    int    `json:"vessel_count"`
	VoyageCount    int    `json:"voyage_count"`
	PlaceCount     int    `json:"place_count"`
	CountryCount   int    `json:"country_count"`
	ArchiveCount   int    `json:"archive_count"`
	VectorDim      int    `json:"vector_dimensions"`
	VectorIndex    string `json:"vector_index"`
	FulltextIndex  string `json:"fulltext_index"`
}
