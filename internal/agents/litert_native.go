package agents

/*
#include <stdlib.h>
#include "litert_bridge.h"
*/
import "C"

import (
	"encoding/json"
	"fmt"
	"strings"
	"unsafe"
)

func (m *localLiteRTModel) isReady() bool {
	m.mu.Lock()
	defer m.mu.Unlock()
	return m.engine != 0
}

func (m *localLiteRTModel) initializeNative(modelPath, libraryPath string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.engine != 0 {
		return nil
	}
	if libraryPath == "" {
		return fmt.Errorf("bibliothèque LiteRT-LM introuvable dans l'application")
	}
	cLibrary := C.CString(libraryPath)
	cModel := C.CString(modelPath)
	defer C.free(unsafe.Pointer(cLibrary))
	defer C.free(unsafe.Pointer(cModel))
	var engine C.uintptr_t
	if code := C.rv_litert_open(cLibrary, cModel, &engine); code != 0 {
		return fmt.Errorf("initialisation Gemma : %s", C.GoString(C.rv_litert_error()))
	}
	m.engine = uintptr(engine)
	m.path = modelPath
	return nil
}

func (m *localLiteRTModel) generateNative(prompt string) (string, error) {
	message, err := json.Marshal(map[string]any{
		"role":  "user",
		"parts": []map[string]string{{"text": prompt}},
	})
	if err != nil {
		return "", err
	}
	cPrompt := C.CString(string(message))
	defer C.free(unsafe.Pointer(cPrompt))
	var output *C.char
	if code := C.rv_litert_answer(C.uintptr_t(m.engine), cPrompt, &output); code != 0 {
		return "", fmt.Errorf("génération Gemma : %s", C.GoString(C.rv_litert_error()))
	}
	defer C.rv_litert_free_string(output)
	var response any
	if err := json.Unmarshal([]byte(C.GoString(output)), &response); err != nil {
		return C.GoString(output), nil
	}
	if text := responseText(response); text != "" {
		return text, nil
	}
	return "", fmt.Errorf("Gemma n'a pas renvoyé de texte")
}

func responseText(value any) string {
	switch item := value.(type) {
	case map[string]any:
		if text, ok := item["text"].(string); ok {
			return text
		}
		for _, key := range []string{"candidates", "content", "parts", "response", "output"} {
			if child, exists := item[key]; exists {
				if text := responseText(child); text != "" {
					return text
				}
			}
		}
	case []any:
		var parts []string
		for _, child := range item {
			if text := responseText(child); text != "" {
				parts = append(parts, text)
			}
		}
		return strings.Join(parts, "")
	}
	return ""
}
