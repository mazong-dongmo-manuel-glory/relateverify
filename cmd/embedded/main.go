package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"strings"
	"sync"
	"unsafe"

	"relateverify/internal/agents"
	"relateverify/internal/store"
)

var (
	globalMu       sync.Mutex
	globalStore    *store.RelateStore
	globalPipeline *agents.Pipeline
	isInitialized  bool
)

//export InitEmbeddedDB
func InitEmbeddedDB(cDbPath *C.char) C.int {
	globalMu.Lock()
	defer globalMu.Unlock()

	if isInitialized && globalStore != nil {
		return 0
	}

	dbPath := "data/slavery_archives.rl"
	if cDbPath != nil {
		if p := C.GoString(cDbPath); p != "" {
			dbPath = p
		}
	}

	st, err := store.OpenReadOnly(dbPath)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Error opening embedded Relate (.rl) at %s: %v\n", dbPath, err)
		return 1
	}
	globalStore = st
	globalPipeline = agents.NewPipeline(globalStore)
	isInitialized = true
	return 0
}

//export InitializeAgentFFI
func InitializeAgentFFI(cModelPath, cLibraryPath *C.char) (out *C.char) {
	defer recoverToC(&out)
	pl := getPipeline()
	if pl == nil {
		return errorToC(errPipelineNotReady)
	}
	modelPath := ""
	if cModelPath != nil {
		modelPath = C.GoString(cModelPath)
	}
	libraryPath := ""
	if cLibraryPath != nil {
		libraryPath = C.GoString(cLibraryPath)
	}
	if err := pl.InitializeLocalModel(modelPath, libraryPath); err != nil {
		return errorToC(err)
	}
	return C.CString(`{"ready":true}`)
}

var (
	errStoreNotReady    = errors.New("Relate store not initialized")
	errPipelineNotReady = errors.New("Relate pipeline not initialized")
)

func marshalJSONToC(v interface{}) *C.char {
	data, err := json.Marshal(v)
	if err != nil {
		return errorToC(err)
	}
	return C.CString(string(data))
}

// errorToC encodes err as {"error": "..."}; json.Marshal keeps the payload
// valid JSON whatever the message contains (quotes, newlines, non-UTF-8 bytes).
func errorToC(err error) *C.char {
	data, marshalErr := json.Marshal(map[string]string{"error": err.Error()})
	if marshalErr != nil {
		return C.CString(`{"error":"internal error"}`)
	}
	return C.CString(string(data))
}

// recoverToC turns a panic in an exported call into an error payload. An
// unrecovered Go panic would terminate the whole desktop process.
func recoverToC(out **C.char) {
	if r := recover(); r != nil {
		*out = errorToC(fmt.Errorf("internal engine error: %v", r))
	}
}

// decodeRequest parses an optional JSON request; a nil or empty payload keeps
// the zero value (default filters).
func decodeRequest(payload *C.char, into any) error {
	if payload == nil {
		return nil
	}
	raw := C.GoString(payload)
	if strings.TrimSpace(raw) == "" {
		return nil
	}
	if err := json.Unmarshal([]byte(raw), into); err != nil {
		return fmt.Errorf("invalid request payload: %w", err)
	}
	return nil
}

func getStore() *store.RelateStore {
	globalMu.Lock()
	defer globalMu.Unlock()
	return globalStore
}

func getPipeline() *agents.Pipeline {
	globalMu.Lock()
	defer globalMu.Unlock()
	return globalPipeline
}

//export QueryVoyagesFFI
func QueryVoyagesFFI(cFilterJSON *C.char) (out *C.char) {
	defer recoverToC(&out)
	st := getStore()
	if st == nil {
		return errorToC(errStoreNotReady)
	}
	var filter store.VoyageFilter
	if err := decodeRequest(cFilterJSON, &filter); err != nil {
		return errorToC(err)
	}
	res, err := st.QueryVoyages(filter)
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(res)
}

//export QueryPersonsFFI
func QueryPersonsFFI(cFilterJSON *C.char) (out *C.char) {
	defer recoverToC(&out)
	st := getStore()
	if st == nil {
		return errorToC(errStoreNotReady)
	}
	var filter store.PersonFilter
	if err := decodeRequest(cFilterJSON, &filter); err != nil {
		return errorToC(err)
	}
	res, err := st.QueryPersons(filter)
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(res)
}

//export GetRouteFlowsFFI
func GetRouteFlowsFFI(yearMin C.int, yearMax C.int) (out *C.char) {
	defer recoverToC(&out)
	st := getStore()
	if st == nil {
		return errorToC(errStoreNotReady)
	}
	flows, err := st.GetRouteFlows(int(yearMin), int(yearMax))
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(flows)
}

//export GetTimelineMetricsFFI
func GetTimelineMetricsFFI() (out *C.char) {
	defer recoverToC(&out)
	st := getStore()
	if st == nil {
		return errorToC(errStoreNotReady)
	}
	metrics, err := st.GetTimelineMetrics()
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(metrics)
}

//export ExecuteGraphRAGFFI
func ExecuteGraphRAGFFI(cReqJSON *C.char) (out *C.char) {
	defer recoverToC(&out)
	st := getStore()
	if st == nil {
		return errorToC(errStoreNotReady)
	}
	var req store.GraphRAGRequest
	if err := decodeRequest(cReqJSON, &req); err != nil {
		return errorToC(err)
	}
	res, err := st.ExecuteGraphRAG(context.Background(), req)
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(res)
}

//export SemanticSearchFFI
func SemanticSearchFFI(cReqJSON *C.char) (out *C.char) {
	defer recoverToC(&out)
	st := getStore()
	if st == nil {
		return errorToC(errStoreNotReady)
	}
	var req store.SemanticSearchRequest
	if err := decodeRequest(cReqJSON, &req); err != nil {
		return errorToC(err)
	}
	res, err := st.SemanticSearch(context.Background(), req)
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(res)
}

//export VerifyClaimFFI
func VerifyClaimFFI(cClaim *C.char) (out *C.char) {
	defer recoverToC(&out)
	pl := getPipeline()
	if pl == nil {
		return errorToC(errPipelineNotReady)
	}
	claim := ""
	if cClaim != nil {
		claim = C.GoString(cClaim)
	}
	verdict, err := pl.VerifyClaimStream(context.Background(), claim, agents.StreamCallbacks{})
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(verdict)
}

//export RetrieveAgentContextFFI
func RetrieveAgentContextFFI(cQuestion *C.char) (out *C.char) {
	defer recoverToC(&out)
	pl := getPipeline()
	if pl == nil {
		return errorToC(errPipelineNotReady)
	}
	question := ""
	if cQuestion != nil {
		question = C.GoString(cQuestion)
	}
	pack, err := pl.RetrieveForAgent(context.Background(), question)
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(pack)
}

//export AskAgentFFI
func AskAgentFFI(cQuestion *C.char) (out *C.char) {
	defer recoverToC(&out)
	pl := getPipeline()
	if pl == nil {
		return errorToC(errPipelineNotReady)
	}
	question := ""
	if cQuestion != nil {
		question = C.GoString(cQuestion)
	}
	answer, err := pl.AnswerQuestion(context.Background(), question)
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(answer)
}

//export ExecuteCypherFFI
func ExecuteCypherFFI(cCypher *C.char) (out *C.char) {
	defer recoverToC(&out)
	st := getStore()
	if st == nil {
		return errorToC(errStoreNotReady)
	}
	q := ""
	if cCypher != nil {
		q = C.GoString(cCypher)
	}
	res, err := st.ExecuteReadOnlyCypher(context.Background(), store.CypherQueryRequest{Cypher: q})
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(res)
}

//export ShortestPathFFI
func ShortestPathFFI(cReqJSON *C.char) (out *C.char) {
	defer recoverToC(&out)
	st := getStore()
	if st == nil {
		return errorToC(errStoreNotReady)
	}
	var req struct {
		From string `json:"from"`
		To   string `json:"to"`
	}
	if err := decodeRequest(cReqJSON, &req); err != nil {
		return errorToC(err)
	}
	res, err := st.FindShortestConnection(context.Background(), req.From, req.To)
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(res)
}

//export ExpandGraphFFI
func ExpandGraphFFI(cNodeID *C.char) (out *C.char) {
	defer recoverToC(&out)
	st := getStore()
	if st == nil {
		return errorToC(errStoreNotReady)
	}
	nodeID := ""
	if cNodeID != nil {
		nodeID = C.GoString(cNodeID)
	}
	res, err := st.GetGraphNeighborhood(context.Background(), nodeID, 24)
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(res)
}

//export SearchGraphFFI
func SearchGraphFFI(cQuery *C.char, limit C.int) (out *C.char) {
	defer recoverToC(&out)
	st := getStore()
	if st == nil {
		return errorToC(errStoreNotReady)
	}
	query := ""
	if cQuery != nil {
		query = C.GoString(cQuery)
	}
	lim := int(limit)
	if lim <= 0 {
		lim = 20
	}
	res, err := st.SearchGraph(context.Background(), query, lim)
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(res)
}

//export GetStatsFFI
func GetStatsFFI() (out *C.char) {
	defer recoverToC(&out)
	st := getStore()
	if st == nil {
		return errorToC(errStoreNotReady)
	}
	return marshalJSONToC(st.Stats())
}

//export GetArchiveMapDataFFI
func GetArchiveMapDataFFI() (out *C.char) {
	defer recoverToC(&out)
	st := getStore()
	if st == nil {
		return errorToC(errStoreNotReady)
	}
	data, err := st.GetArchiveMapData()
	if err != nil {
		return errorToC(err)
	}
	return marshalJSONToC(data)
}

//export FreeCString
func FreeCString(str *C.char) {
	if str != nil {
		C.free(unsafe.Pointer(str))
	}
}

func main() {}
