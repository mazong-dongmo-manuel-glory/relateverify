package agents

import (
	"os"
	"strings"
	"testing"
)

func TestConversationMessageFormat(t *testing.T) {
	user, err := userMessage(`Who was "Equiano"?`)
	if err != nil {
		t.Fatal(err)
	}
	if want := `{"content":[{"text":"Who was \"Equiano\"?","type":"text"}],"role":"user"}`; user != want {
		t.Errorf("user message = %s, want %s", user, want)
	}
	system, err := systemMessage("Be brief.")
	if err != nil {
		t.Fatal(err)
	}
	if want := `[{"text":"Be brief.","type":"text"}]`; system != want {
		t.Errorf("system message = %s, want %s", system, want)
	}
}

// TestLocalModelReadsPromptAndSystemInstruction runs the real Gemma model. It
// needs the model file and the LiteRT-LM library, so it only runs when both
// are given:
//
//	RELATEVERIFY_GEMMA_MODEL=…/gemma-4-E2B-it.litertlm \
//	RELATEVERIFY_LITERT_LIB=…/libLiteRtLm.so make test
func TestLocalModelReadsPromptAndSystemInstruction(t *testing.T) {
	modelPath, library := os.Getenv("RELATEVERIFY_GEMMA_MODEL"), os.Getenv("RELATEVERIFY_LITERT_LIB")
	if modelPath == "" || library == "" {
		t.Skip("set RELATEVERIFY_GEMMA_MODEL and RELATEVERIFY_LITERT_LIB to run the local model")
	}
	m := newLocalLiteRTModel()
	if err := m.initialize(modelPath, library); err != nil {
		t.Fatalf("initialize: %v", err)
	}
	system, _ := systemMessage("Always end your answer with the word BANANA.")
	user, _ := userMessage("What is 2+2? Answer with the number only.")
	answer, err := m.sendNative(system, user)
	if err != nil {
		t.Fatalf("generate: %v", err)
	}
	if !strings.Contains(answer, "4") {
		t.Errorf("the model did not read the question: %q", answer)
	}
	if !strings.Contains(strings.ToUpper(answer), "BANANA") {
		t.Errorf("the model did not read the system instruction: %q", answer)
	}
}
