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
		return fmt.Errorf("LiteRT-LM library not found in the application")
	}
	cLibrary := C.CString(libraryPath)
	cModel := C.CString(modelPath)
	defer C.free(unsafe.Pointer(cLibrary))
	defer C.free(unsafe.Pointer(cModel))
	var engine C.uintptr_t
	if code := C.rv_litert_open(cLibrary, cModel, &engine); code != 0 {
		return fmt.Errorf("Gemma initialization: %s", C.GoString(C.rv_litert_error()))
	}
	m.engine = uintptr(engine)
	m.path = modelPath
	return nil
}

// systemInstruction frames every answer of the local model.
const systemInstruction = "You are a guide to historical archives. Answer in the language of the question, with precision and nuance. Base every statement only on the facts provided, and mention uncertainties only when the facts state them. Do not invent any fact."

// textContent encodes text as the list of typed content parts used by
// LiteRT-LM's conversation API.
func textContent(text string) []map[string]string {
	return []map[string]string{{"type": "text", "text": text}}
}

// userMessage encodes a user turn: a role and its content parts. A message
// without a "content" list reaches the model empty.
func userMessage(text string) (string, error) {
	message, err := json.Marshal(map[string]any{"role": "user", "content": textContent(text)})
	return string(message), err
}

// systemMessage encodes the system instruction. The conversation config takes
// the content parts alone, not a whole message with a role.
func systemMessage(text string) (string, error) {
	content, err := json.Marshal(textContent(text))
	return string(content), err
}

func (m *localLiteRTModel) generateNative(prompt string) (string, error) {
	system, err := systemMessage(systemInstruction)
	if err != nil {
		return "", err
	}
	message, err := userMessage(prompt)
	if err != nil {
		return "", err
	}
	return m.sendNative(system, message)
}

// sendNative sends already encoded messages and returns the text of the reply.
func (m *localLiteRTModel) sendNative(systemJSON, messageJSON string) (string, error) {
	var cSystem *C.char
	if systemJSON != "" {
		cSystem = C.CString(systemJSON)
		defer C.free(unsafe.Pointer(cSystem))
	}
	cMessage := C.CString(messageJSON)
	defer C.free(unsafe.Pointer(cMessage))
	var output *C.char
	if code := C.rv_litert_answer(C.uintptr_t(m.engine), cSystem, cMessage, &output); code != 0 {
		return "", fmt.Errorf("Gemma generation: %s", C.GoString(C.rv_litert_error()))
	}
	defer C.rv_litert_free_string(output)
	var response any
	if err := json.Unmarshal([]byte(C.GoString(output)), &response); err != nil {
		return C.GoString(output), nil
	}
	if text := responseText(response); text != "" {
		return text, nil
	}
	return "", fmt.Errorf("Gemma returned no text")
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
