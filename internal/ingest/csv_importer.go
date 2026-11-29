package ingest

import (
	"encoding/csv"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"relateverify/internal/store"
	"strconv"
	"strings"
)

// ImportCSVDirectory scanne un dossier d'archives CSV et les intègre dans RelateDB
func ImportCSVDirectory(s *store.RelateStore, dirPath string) (int, error) {
	if _, err := os.Stat(dirPath); os.IsNotExist(err) {
		return 0, nil
	}

	importedTotal := 0
	files, err := os.ReadDir(dirPath)
	if err != nil {
		return 0, fmt.Errorf("lecture dossier archives CSV échouée: %w", err)
	}

	for _, fi := range files {
		if strings.HasSuffix(strings.ToLower(fi.Name()), ".csv") {
			fullPath := filepath.Join(dirPath, fi.Name())
			count, err := importSingleCSV(s, fullPath)
			if err != nil {
				return importedTotal, fmt.Errorf("erreur import %s: %w", fi.Name(), err)
			}
			importedTotal += count
		}
	}

	return importedTotal, nil
}

func importSingleCSV(s *store.RelateStore, csvPath string) (int, error) {
	f, err := os.Open(csvPath)
	if err != nil {
		return 0, err
	}
	defer f.Close()

	r := csv.NewReader(f)
	r.FieldsPerRecord = -1

	headers, err := r.Read()
	if err != nil {
		return 0, err
	}

	headerMap := make(map[string]int)
	for idx, h := range headers {
		headerMap[strings.ToLower(strings.TrimSpace(h))] = idx
	}

	count := 0
	for {
		record, err := r.Read()
		if err == io.EOF {
			break
		}
		if err != nil {
			continue
		}

		// Détection de format SlaveVoyages ou générique
		vesselName := getCol(record, headerMap, "vessel", "ship_name", "navire")
		yearStr := getCol(record, headerMap, "year", "year_start", "annee")
		embarkedStr := getCol(record, headerMap, "embarked", "total_embarked", "captifs")
		disembarkedStr := getCol(record, headerMap, "disembarked", "total_disembarked")
		placeName := getCol(record, headerMap, "place", "port_arrival", "lieu")

		year, _ := strconv.Atoi(yearStr)
		if year == 0 {
			year = 1750
		}
		embarked, _ := strconv.Atoi(embarkedStr)
		disembarked, _ := strconv.Atoi(disembarkedStr)

		if vesselName != "" {
			vID := fmt.Sprintf("v_csv_%d", count+1)
			vyID := fmt.Sprintf("vy_csv_%d", count+1)
			arID := fmt.Sprintf("arc_csv_%d", count+1)

			s.AddVessel(&store.Vessel{
				ID:          vID,
				Name:        vesselName,
				Aliases:     []string{vesselName},
				AliasesText: strings.ToLower(vesselName),
			})

			mortality := 0.0
			if embarked > 0 && disembarked > 0 && disembarked <= embarked {
				mortality = float64(embarked-disembarked) / float64(embarked)
			}

			s.AddVoyage(&store.Voyage{
				ID:               vyID,
				YearStart:        year,
				YearEnd:          year,
				EmbarkedCount:    embarked,
				DisembarkedCount: disembarked,
				MortalityRate:    mortality,
			})

			s.AddArchiveRecord(&store.ArchiveRecord{
				ID:          arID,
				SourceDB:    "CSV_Import",
				Date:        fmt.Sprintf("%d-01-01", year),
				Year:        year,
				Perspective: "colonial_admin",
				Title:       fmt.Sprintf("Archive importée: %s (%d)", vesselName, year),
				Content:     fmt.Sprintf("Données d'archive CSV pour le navire %s, annee %d, lieu: %s.", vesselName, year, placeName),
				AliasesText: fmt.Sprintf("%s %s", vesselName, placeName),
				Embedding:   generateArchivalEmbedding(fmt.Sprintf("%s %s %d", vesselName, placeName, year)),
			})

			s.AddRelationship(&store.Relationship{
				ID:       fmt.Sprintf("rel_csv_op_%d", count+1),
				SourceID: vID,
				TargetID: vyID,
				Type:     "OPERATED_VOYAGE",
			})
			s.AddRelationship(&store.Relationship{
				ID:       fmt.Sprintf("rel_csv_doc_%d", count+1),
				SourceID: vyID,
				TargetID: arID,
				Type:     "DOCUMENTED_IN",
			})

			count++
		}
	}

	return count, nil
}

func getCol(record []string, headerMap map[string]int, possibleNames ...string) string {
	for _, name := range possibleNames {
		if idx, ok := headerMap[name]; ok && idx < len(record) {
			val := strings.TrimSpace(record[idx])
			if val != "" {
				return val
			}
		}
	}
	return ""
}
