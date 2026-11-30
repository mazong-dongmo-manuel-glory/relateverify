package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"context"
	"encoding/json"
	"fmt"
	"sync"
	"unsafe"

	"relateverify/internal/agents"
	"relateverify/internal/lmstudio"
	"relateverify/internal/server"
	"relateverify/internal/store"
)

var (
	globalMu       sync.Mutex
	globalStore    *store.RelateStore
	globalServer   *server.Server
	globalPipeline *agents.Pipeline
	isRunning      bool
)

//export StartEmbeddedServer
func StartEmbeddedServer(port C.int, cDbPath *C.char) C.int {
	globalMu.Lock()
	defer globalMu.Unlock()

	if isRunning {
		return 0 // déjà démarré
	}

	dbPath := "data/slavery_archives.rl"
	if cDbPath != nil {
		p := C.GoString(cDbPath)
		if p != "" {
			dbPath = p
		}
	}

	st, err := store.OpenReadOnly(dbPath)
	if err != nil {
		fmt.Printf("Erreur ouverture RelateDB embarquée (%s): %v\n", dbPath, err)
		return 1
	}
	globalStore = st

	lmClient := lmstudio.NewClient("http://127.0.0.1:1234/v1")
	pipeline := agents.NewPipeline(globalStore, lmClient, "gemma-4-e4b")
	globalPipeline = pipeline

	p := int(port)
	if p <= 0 {
		p = 8080
	}

	srv := server.NewServer(globalStore, globalPipeline, lmClient, p, true)
	globalServer = srv

	go func() {
		if err := srv.Start(); err != nil {
			fmt.Printf("Arrêt serveur Go embarqué: %v\n", err)
		}
	}()

	isRunning = true
	return 0
}

//export QueryVoyagesFFI
func QueryVoyagesFFI(cFilterJSON *C.char) *C.char {
	globalMu.Lock()
	st := globalStore
	globalMu.Unlock()

	if st == nil {
		return C.CString(`{"error":"RelateDB non initialisée"}`)
	}

	var filter store.VoyageFilter
	if cFilterJSON != nil {
		_ = json.Unmarshal([]byte(C.GoString(cFilterJSON)), &filter)
	}

	res, err := st.QueryVoyages(filter)
	if err != nil {
		return C.CString(fmt.Sprintf(`{"error":%q}`, err.Error()))
	}

	data, err := json.Marshal(res)
	if err != nil {
		return C.CString(fmt.Sprintf(`{"error":%q}`, err.Error()))
	}

	return C.CString(string(data))
}

//export QueryPersonsFFI
func QueryPersonsFFI(cFilterJSON *C.char) *C.char {
	globalMu.Lock()
	st := globalStore
	globalMu.Unlock()

	if st == nil {
		return C.CString(`{"error":"RelateDB non initialisée"}`)
	}

	var filter store.PersonFilter
	if cFilterJSON != nil {
		_ = json.Unmarshal([]byte(C.GoString(cFilterJSON)), &filter)
	}

	res, err := st.QueryPersons(filter)
	if err != nil {
		return C.CString(fmt.Sprintf(`{"error":%q}`, err.Error()))
	}

	data, err := json.Marshal(res)
	if err != nil {
		return C.CString(fmt.Sprintf(`{"error":%q}`, err.Error()))
	}

	return C.CString(string(data))
}

//export ExecuteGraphRAGFFI
func ExecuteGraphRAGFFI(cReqJSON *C.char) *C.char {
	globalMu.Lock()
	st := globalStore
	globalMu.Unlock()

	if st == nil {
		return C.CString(`{"error":"RelateDB non initialisée"}`)
	}

	var req store.GraphRAGRequest
	if cReqJSON != nil {
		_ = json.Unmarshal([]byte(C.GoString(cReqJSON)), &req)
	}

	res, err := st.ExecuteGraphRAG(context.Background(), req)
	if err != nil {
		return C.CString(fmt.Sprintf(`{"error":%q}`, err.Error()))
	}

	data, err := json.Marshal(res)
	if err != nil {
		return C.CString(fmt.Sprintf(`{"error":%q}`, err.Error()))
	}

	return C.CString(string(data))
}

//export FreeCString
func FreeCString(str *C.char) {
	if str != nil {
		C.free(unsafe.Pointer(str))
	}
}

func main() {}
