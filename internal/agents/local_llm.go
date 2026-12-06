package agents

import (
	"context"
	"fmt"
	"iter"
	"strings"
	"sync"

	"google.golang.org/adk/v2/model"
	"google.golang.org/genai"
)

// localLiteRTModel implements the Google ADK model contract around the
// in-process LiteRT-LM C API. The model never receives ungrounded archive
// questions: AnswerQuestion supplies the Relate evidence pack as context.
type localLiteRTModel struct {
	mu     sync.Mutex
	engine uintptr
	path   string
}

func newLocalLiteRTModel() *localLiteRTModel { return &localLiteRTModel{} }

func (m *localLiteRTModel) Name() string { return "gemma-4-E2B-it.litertlm" }

func (m *localLiteRTModel) Capabilities() model.Capabilities { return model.Capabilities{} }

func (m *localLiteRTModel) initialize(path, libraryPath string) error {
	if strings.TrimSpace(path) == "" {
		return fmt.Errorf("fichier local Gemma introuvable; placez gemma-4-E2B-it.litertlm dans data/models")
	}
	return m.initializeNative(path, libraryPath)
}

func (m *localLiteRTModel) GenerateContent(ctx context.Context, req *model.LLMRequest, stream bool) iter.Seq2[*model.LLMResponse, error] {
	return func(yield func(*model.LLMResponse, error) bool) {
		if stream {
			if !yield(nil, fmt.Errorf("le streaming LiteRT-LM n'est pas encore disponible via ce connecteur ADK")) {
				return
			}
			return
		}
		prompt := ""
		for _, content := range req.Contents {
			if content == nil {
				continue
			}
			for _, part := range content.Parts {
				if part != nil {
					prompt += part.Text
				}
			}
		}
		if strings.TrimSpace(prompt) == "" {
			if !yield(nil, fmt.Errorf("requête de génération vide")) {
				return
			}
			return
		}
		m.mu.Lock()
		answer, err := m.generateNative(prompt)
		m.mu.Unlock()
		if err != nil {
			if !yield(nil, err) {
				return
			}
			return
		}
		response := &model.LLMResponse{Content: &genai.Content{
			Role:  genai.RoleModel,
			Parts: []*genai.Part{{Text: answer}},
		}}
		yield(response, nil)
	}
}
