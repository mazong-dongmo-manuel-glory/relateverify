package agents

import (
	"regexp"
	"relateverify/internal/store"
	"strconv"
	"strings"
	"unicode"
	"unicode/utf8"
)

var (
	reYearRange   = regexp.MustCompile(`(1[5-9]\d\d)\s*(?:-|–|to|à|et|and)\s*(1[5-9]\d\d)`)
	reYear        = regexp.MustCompile(`\b(1[5-9]\d\d)\b`)
	reCaptives    = regexp.MustCompile(`\b(\d{1,5})\s*(?:captifs|captives|esclaves|slaves|enslaved|personnes|people|débarqués|disembarked|embarked)\b`)
	reBareNumber  = regexp.MustCompile(`\b(\d{2,4})\b`)
	reVesselName  = regexp.MustCompile(`(?i)(?:navire|bateau|goélette|brick|brigantine|frigate|vessel|ship|schooner|brig)\s+(?:négrier\s+|slave\s+ship\s+)?(?:l'|la\s+|le\s+|the\s+)?([A-Za-zÀ-ÿ0-9'’\-]{3,28})`)
	reCaptainName = regexp.MustCompile(`(?:\b[Cc]apitaine|\b[Cc]aptain|\b[Cc]apt\.?)\s+([A-ZÀ-Ÿ][A-Za-zÀ-ÿ'’\-]+(?:\s+(?:de\s+|da\s+|do\s+|la\s+|le\s+)?[A-ZÀ-Ÿ][A-Za-zÀ-ÿ'’\-]+){0,2})`)
)

// looksLikeVesselName reports whether the word following "ship"/"navire" can be
// a proper name: it must start with a capital or a digit. A lowercase word is
// the rest of the sentence ("which ship carried …"), not a vessel.
func looksLikeVesselName(candidate string) bool {
	first, _ := utf8.DecodeRuneInString(candidate)
	if !unicode.IsUpper(first) && !unicode.IsDigit(first) {
		return false
	}
	switch strings.ToLower(candidate) {
	case "négrier", "allant", "deported", "transported", "was":
		return false
	}
	return true
}

// ExtractClaim parses a natural-language historical question or claim into structured
// graph query parameters completely in-process (zero network calls).
func ExtractClaim(claim string) *store.ExtractionResult {
	claimClean := strings.TrimSpace(claim)
	res := &store.ExtractionResult{
		QueryType: "NARRATIVE",
		YearMin:   1500,
		YearMax:   1900,
		RawClaim:  claimClean,
		Keywords:  make([]string, 0),
	}
	lower := strings.ToLower(claimClean)

	yearTokens := map[string]bool{}
	if match := reYearRange.FindStringSubmatch(lower); len(match) == 3 {
		y1, _ := strconv.Atoi(match[1])
		y2, _ := strconv.Atoi(match[2])
		res.YearMin = y1
		res.YearMax = y2
		yearTokens[match[1]] = true
		yearTokens[match[2]] = true
	} else {
		years := reYear.FindAllString(claimClean, -1)
		if len(years) > 0 {
			y, _ := strconv.Atoi(years[0])
			res.YearMin = y
			res.YearMax = y
			for _, yt := range years {
				yearTokens[yt] = true
			}
		}
	}

	if m := reCaptives.FindStringSubmatch(lower); len(m) == 2 && !yearTokens[m[1]] {
		res.ClaimedNum, _ = strconv.Atoi(m[1])
	} else {
		for _, num := range reBareNumber.FindAllString(claimClean, -1) {
			if !yearTokens[num] {
				res.ClaimedNum, _ = strconv.Atoi(num)
				break
			}
		}
	}

	knownVessels := []string{
		"marie-séraphique", "marie seraphique", "nuestra señora de regla", "ns de regla",
		"vigilante guerreiro", "vigilante africano", "aurore", "concorde", "brookes", "brooks",
		"amistad", "zong", "clotilda", "vigilante", "fabiana", "reglano", "regla", "diligent",
		"são josé", "sao jose", "hannibal",
	}
	for _, v := range knownVessels {
		if strings.Contains(lower, v) {
			res.Vessel = v
			break
		}
	}
	if res.Vessel == "" {
		for _, m := range reVesselName.FindAllStringSubmatch(claimClean, -1) {
			if cand := strings.TrimSpace(m[1]); looksLikeVesselName(cand) {
				res.Vessel = cand
				break
			}
		}
	}

	embarkCandidates := []string{"ouidah", "whydah", "juda", "malembo", "cabinda", "bonny", "calabar", "elmina", "gold coast", "gorée", "goree", "luanda", "loanda", "sierra leone", "sherbro", "little bassa", "trade town", "mozambique", "quilimane", "cacheu", "bight of benin", "bight of biafra"}
	disembarkCandidates := []string{"cap-français", "cap français", "cap-francais", "saint-domingue", "port-au-prince", "léogane", "martinique", "guadeloupe", "barbade", "barbados", "la havane", "havana", "santiago de cuba", "cuba", "salvador", "bahia", "pernambuco", "recife", "rio de janeiro", "brésil", "brazil", "kingston", "black river", "jamaïque", "jamaica", "charleston", "mobile", "freetown", "suriname", "grenada"}

	for _, ep := range embarkCandidates {
		if strings.Contains(lower, ep) {
			res.EmbarkPlace = ep
			break
		}
	}
	for _, dp := range disembarkCandidates {
		if strings.Contains(lower, dp) {
			res.Place = dp
			break
		}
	}

	if m := reCaptainName.FindStringSubmatch(claimClean); len(m) == 2 {
		res.Captain = strings.TrimSpace(m[1])
	}

	persons := []string{"equiano", "gustavus vassa", "sengbe pieh", "cinqué", "cinque", "kossola", "cudjo lewis", "baquaqua", "mary prince", "bora", "flam"}
	for _, p := range persons {
		if strings.Contains(lower, p) {
			res.Person = p
			break
		}
	}

	if res.Person != "" && (res.Vessel == "" || strings.HasPrefix(lower, "who ") || strings.HasPrefix(lower, "what ship") || strings.HasPrefix(lower, "qui ") || strings.Contains(lower, "quel navire")) {
		res.QueryType = "BIOGRAPHICAL"
	} else if res.Vessel != "" || (res.Place != "" && (res.ClaimedNum > 0 || res.YearMin > 1500)) {
		res.QueryType = "QUANTITATIVE"
	} else {
		res.QueryType = "NARRATIVE"
	}

	return res
}
