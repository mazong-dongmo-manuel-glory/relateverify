package agents

import (
	"context"
	"encoding/json"
	"regexp"
	"relateverify/internal/lmstudio"
	"relateverify/internal/store"
	"strconv"
	"strings"
)

const extractorSystemPrompt = `Tu es un analyseur d'assertions historiques. Extrais les paramètres de recherche de l'affirmation utilisateur au format JSON strict.
Règles :
- Détermine "query_type" : "QUANTITATIVE" (si chiffres, volumes, comparaisons, ports de débarquement), "BIOGRAPHICAL" (si nom d'individu), ou "NARRATIVE" (événement, révolte, législation ou contexte général).
- Extrais "vessel" (nom de navire), "place" (lieu historique ou moderne), "person" (nom d'individu), "year_min" et "year_max" (entiers, défaut 1500 et 1900), et "keywords" (liste de mots-clés).
- N'invente aucune donnée absente de la phrase.
- Réponds UNIQUEMENT avec le bloc JSON sans balises markdown.`

// ExtractClaim parameters using LM Studio or heuristic fallback
func ExtractClaim(ctx context.Context, client *lmstudio.Client, model, claim string) (*store.ExtractionResult, error) {
	claimClean := strings.TrimSpace(claim)

	available, _ := client.IsAvailable(ctx)
	if available {
		messages := []lmstudio.ChatMessage{
			{Role: "system", Content: extractorSystemPrompt},
			{Role: "user", Content: "Assertion: " + claimClean},
		}

		response, err := client.CreateChatCompletion(ctx, model, messages, 0.0)
		if err == nil {
			var parsed store.ExtractionResult
			cleaned := cleanJSONOutput(response)
			if err := json.Unmarshal([]byte(cleaned), &parsed); err == nil {
				parsed.RawClaim = claimClean
				if parsed.YearMin == 0 {
					parsed.YearMin = 1500
				}
				if parsed.YearMax == 0 {
					parsed.YearMax = 1900
				}
				return &parsed, nil
			}
		}
	}

	// Repli heuristique déterministe
	return extractHeuristic(claimClean), nil
}

func extractHeuristic(claim string) *store.ExtractionResult {
	res := &store.ExtractionResult{
		QueryType: "NARRATIVE",
		YearMin:   1500,
		YearMax:   1900,
		RawClaim:  claim,
		Keywords:  make([]string, 0),
	}

	lower := strings.ToLower(claim)

	// Détection d'années (ex: 1784, 1820-1830)
	reYearRange := regexp.MustCompile(`(1[5-9]\d\d)\s*(?:-|à|et)\s*(1[5-9]\d\d)`)
	if match := reYearRange.FindStringSubmatch(claim); len(match) == 3 {
		y1, _ := strconv.Atoi(match[1])
		y2, _ := strconv.Atoi(match[2])
		res.YearMin = y1
		res.YearMax = y2
	} else {
		reYear := regexp.MustCompile(`\b(1[5-9]\d\d)\b`)
		years := reYear.FindAllString(claim, -1)
		if len(years) > 0 {
			y, _ := strconv.Atoi(years[0])
			res.YearMin = y
			res.YearMax = y
		}
	}

	// Détection navires connus
	vessels := []string{"aurore", "concorde", "brookes", "amistad", "zong", "clotilda", "marie-séraphique", "vigilante"}
	for _, v := range vessels {
		if strings.Contains(lower, v) {
			res.Vessel = v
			break
		}
	}
	if res.Vessel == "" {
		reVessel := regexp.MustCompile(`(?:navire|bateau|vessel|ship)\s+(?:négrier\s+)?([A-Za-zÀ-ÿ0-9'’\-]+)`)
		if m := reVessel.FindStringSubmatch(claim); len(m) == 2 {
			res.Vessel = strings.ToLower(m[1])
		}
	}

	// Détection lieux
	places := []string{"ouidah", "whydah", "juda", "cap-français", "le cap", "saint-domingue", "gorée", "bonny", "luanda", "elmina", "la havane", "havana", "cuba", "salvador", "bahia", "brésil", "kingston", "jamaïque", "charleston", "nantes", "barbade"}
	for _, p := range places {
		if strings.Contains(lower, p) {
			res.Place = p
			break
		}
	}

	// Détection personnes
	persons := []string{"equiano", "vassa", "cinqué", "cinque", "sengbe pieh", "tubman", "douglass", "baquaqua", "louverture", "mary prince"}
	for _, p := range persons {
		if strings.Contains(lower, p) {
			res.Person = p
			break
		}
	}

	// Classification de type de requête
	hasNumbers := regexp.MustCompile(`\b\d+\b`).MatchString(claim)
	if res.Person != "" {
		res.QueryType = "BIOGRAPHICAL"
	} else if (res.Vessel != "" || res.Place != "") && (hasNumbers || strings.Contains(lower, "débarqu") || strings.Contains(lower, "captif") || strings.Contains(lower, "voyage")) {
		res.QueryType = "QUANTITATIVE"
	} else {
		res.QueryType = "NARRATIVE"
	}

	return res
}

func cleanJSONOutput(raw string) string {
	raw = strings.TrimSpace(raw)
	if strings.HasPrefix(raw, "```") {
		lines := strings.Split(raw, "\n")
		if len(lines) >= 2 {
			end := len(lines) - 1
			if strings.HasPrefix(lines[end], "```") {
				raw = strings.Join(lines[1:end], "\n")
			} else {
				raw = strings.Join(lines[1:], "\n")
			}
		}
	}
	return strings.TrimSpace(raw)
}
