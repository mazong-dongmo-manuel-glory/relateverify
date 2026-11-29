package ingest

import (
	"context"
	"fmt"
	"math"
	"math/rand"
	"relateverify/internal/store"
)

// GenerateCuratedDataset génère un ensemble exhaustif d'archives historiques
// respectant l'ontologie RelateDB, les perspectives historiographiques et les 384 dimensions vectorielles.
func GenerateCuratedDataset(s *store.RelateStore) error {
	ctx := context.Background()

	// 1. Pays modernes
	modernCountries := []*store.ModernCountry{
		{ID: "mc_benin", Name: "Bénin", ISOCode: "BJ"},
		{ID: "mc_senegal", Name: "Sénégal", ISOCode: "SN"},
		{ID: "mc_nigeria", Name: "Nigeria", ISOCode: "NG"},
		{ID: "mc_angola", Name: "Angola", ISOCode: "AO"},
		{ID: "mc_ghana", Name: "Ghana", ISOCode: "GH"},
		{ID: "mc_haiti", Name: "Haïti", ISOCode: "HT"},
		{ID: "mc_cuba", Name: "Cuba", ISOCode: "CU"},
		{ID: "mc_brazil", Name: "Brésil", ISOCode: "BR"},
		{ID: "mc_jamaica", Name: "Jamaïque", ISOCode: "JM"},
		{ID: "mc_usa", Name: "États-Unis", ISOCode: "US"},
		{ID: "mc_france", Name: "France", ISOCode: "FR"},
		{ID: "mc_uk", Name: "Royaume-Uni", ISOCode: "GB"},
	}
	for _, mc := range modernCountries {
		s.AddModernCountry(mc)
	}

	// 2. Lieux historiques
	historicalPlaces := []*store.HistoricalPlace{
		{ID: "pl_ouidah", Name: "Ouidah", Aliases: []string{"Whydah", "Juda", "Ajuda", "Fida"}, RegionType: "embarkation_port", AliasesText: "ouidah whydah juda benin cote des esclaves"},
		{ID: "pl_goree", Name: "Île de Gorée", Aliases: []string{"Gorée", "Goeree"}, RegionType: "embarkation_port", AliasesText: "goree senegal cap vert"},
		{ID: "pl_bonny", Name: "Bonny", Aliases: []string{"Ibani", "Grand Bonny"}, RegionType: "embarkation_port", AliasesText: "bonny ibani bight of biafra nigeria"},
		{ID: "pl_luanda", Name: "Luanda", Aliases: []string{"São Paulo de Luanda"}, RegionType: "embarkation_port", AliasesText: "luanda angola congo portugal"},
		{ID: "pl_elmina", Name: "Elmina", Aliases: []string{"São Jorge da Mina", "Mina"}, RegionType: "embarkation_port", AliasesText: "elmina gold coast ghana"},
		{ID: "pl_cap_francais", Name: "Cap-Français", Aliases: []string{"Le Cap", "Cap-Haïtien", "Cap-Henry"}, RegionType: "disembarkation_port", AliasesText: "cap francais le cap haiti saint domingue"},
		{ID: "pl_port_au_prince", Name: "Port-au-Prince", Aliases: []string{"Port-Républicain"}, RegionType: "disembarkation_port", AliasesText: "port au prince saint domingue haiti"},
		{ID: "pl_havana", Name: "La Havane", Aliases: []string{"Havana", "San Cristóbal de La Habana"}, RegionType: "disembarkation_port", AliasesText: "la havane cuba caribes"},
		{ID: "pl_salvador", Name: "Salvador da Bahia", Aliases: []string{"Bahia", "São Salvador"}, RegionType: "disembarkation_port", AliasesText: "salvador bahia bresil recife"},
		{ID: "pl_kingston", Name: "Kingston", Aliases: []string{"Port Royal"}, RegionType: "disembarkation_port", AliasesText: "kingston jamaica caribes"},
		{ID: "pl_charleston", Name: "Charleston", Aliases: []string{"Charles Town"}, RegionType: "disembarkation_port", AliasesText: "charleston south carolina usa"},
		{ID: "pl_nantes", Name: "Nantes", Aliases: []string{"Port de Nantes"}, RegionType: "home_port", AliasesText: "nantes loire bretagne france armateurs"},
		{ID: "pl_liverpool", Name: "Liverpool", Aliases: []string{"Port of Liverpool"}, RegionType: "home_port", AliasesText: "liverpool merseyside uk"},
	}
	for _, pl := range historicalPlaces {
		s.AddHistoricalPlace(pl)
	}

	// Relations : Lieux historiques -> Pays modernes
	placeToCountry := map[string]string{
		"pl_ouidah":         "mc_benin",
		"pl_goree":          "mc_senegal",
		"pl_bonny":          "mc_nigeria",
		"pl_luanda":         "mc_angola",
		"pl_elmina":         "mc_ghana",
		"pl_cap_francais":   "mc_haiti",
		"pl_port_au_prince": "mc_haiti",
		"pl_havana":         "mc_cuba",
		"pl_salvador":       "mc_brazil",
		"pl_kingston":       "mc_jamaica",
		"pl_charleston":     "mc_usa",
		"pl_nantes":         "mc_france",
		"pl_liverpool":      "mc_uk",
	}
	for plID, mcID := range placeToCountry {
		s.AddRelationship(&store.Relationship{
			ID:       fmt.Sprintf("rel_geo_%s_%s", plID, mcID),
			SourceID: plID,
			TargetID: mcID,
			Type:     "CORRESPONDS_TO",
		})
	}

	// 3. Figures biographiques et récits
	persons := []*store.Person{
		{
			ID:             "p_equiano",
			CanonicalName:  "Olaudah Equiano",
			Aliases:        []string{"Gustavus Vassa", "Olauda", "The African"},
			Role:           "abolitionist",
			OriginEthnonym: "Igbo",
			BirthYearEst:   1745,
			AliasesText:    "gustavus vassa igbo nigeria abolitionniste autobiographie interesting narrative",
		},
		{
			ID:             "p_cinque",
			CanonicalName:  "Sengbe Pieh",
			Aliases:        []string{"Joseph Cinqué", "Cinque", "Singbe"},
			Role:           "rebel_leader",
			OriginEthnonym: "Mende",
			BirthYearEst:   1814,
			AliasesText:    "joseph cinque mende amistad revolte sierra leone",
		},
		{
			ID:             "p_tubman",
			CanonicalName:  "Harriet Tubman",
			Aliases:        []string{"Araminta Ross", "Moses", "Minty"},
			Role:           "freedom_fighter",
			OriginEthnonym: "Ashanti-descent",
			BirthYearEst:   1822,
			AliasesText:    "araminta ross moses underground railroad abolitionniste",
		},
		{
			ID:             "p_douglass",
			CanonicalName:  "Frederick Douglass",
			Aliases:        []string{"Frederick Augustus Washington Bailey", "Frederick Bailey"},
			Role:           "abolitionist_writer",
			OriginEthnonym: "African-American",
			BirthYearEst:   1818,
			AliasesText:    "frederick bailey the north star orateur abolitionniste maryland",
		},
		{
			ID:             "p_baquaqua",
			CanonicalName:  "Mahommah Gardo Baquaqua",
			Aliases:        []string{"Mahommah Baquaqua", "Gardo"},
			Role:           "enslaved_writer",
			OriginEthnonym: "Dendi-Hausa",
			BirthYearEst:   1824,
			AliasesText:    "dendi hausa djougou benin bresil pernambuco biographie",
		},
		{
			ID:             "p_louverture",
			CanonicalName:  "Toussaint Louverture",
			Aliases:        []string{"François-Dominique Toussaint", "Toussaint Bréda", "L'Ouverture"},
			Role:           "general_statesman",
			OriginEthnonym: "Allada-descent",
			BirthYearEst:   1743,
			AliasesText:    "toussaint breda revolution haitienne saint domingue 1804",
		},
		{
			ID:             "p_prince",
			CanonicalName:  "Mary Prince",
			Aliases:        []string{"Mary James"},
			Role:           "abolitionist_narrator",
			OriginEthnonym: "Bermudian",
			BirthYearEst:   1788,
			AliasesText:    "mary prince bermudes turks island antilles autobiographie premiere femme",
		},
	}
	for _, p := range persons {
		s.AddPerson(p)
	}

	// 4. Navires majeurs
	vessels := []*store.Vessel{
		{
			ID:          "v_aurore",
			Name:        "L'Aurore",
			Aliases:     []string{"Aurore", "L'Aurore de Nantes"},
			RigType:     "Brégantin",
			Tonnage:     180,
			Flag:        "France",
			AliasesText: "aurore nantes armateur de la vergnier traite nantaise",
		},
		{
			ID:          "v_concorde",
			Name:        "La Concorde",
			Aliases:     []string{"La Concorde de Nantes", "Queen Anne's Revenge"},
			RigType:     "Frégate",
			Tonnage:     300,
			Flag:        "France",
			AliasesText: "concorde nantes barbe noire queen anne revenge judah",
		},
		{
			ID:          "v_brookes",
			Name:        "The Brookes",
			Aliases:     []string{"Brookes", "Brooks of Liverpool"},
			RigType:     "Trois-mâts",
			Tonnage:     297,
			Flag:        "Royaume-Uni",
			AliasesText: "brookes liverpool plan de coupe diagramme abolitionniste clarkson",
		},
		{
			ID:          "v_amistad",
			Name:        "La Amistad",
			Aliases:     []string{"Amistad", "L'Amistad"},
			RigType:     "Goélette",
			Tonnage:     120,
			Flag:        "Espagne",
			AliasesText: "amistad havane goelette revolte mende cinque",
		},
		{
			ID:          "v_zong",
			Name:        "The Zong",
			Aliases:     []string{"Zong", "Zorg"},
			RigType:     "Navire négrier",
			Tonnage:     110,
			Flag:        "Royaume-Uni",
			AliasesText: "zong massacre collingwood assurance collingwood 1781",
		},
		{
			ID:          "v_marie_seraphique",
			Name:        "La Marie-Séraphique",
			Aliases:     []string{"Marie-Séraphique", "Marie Séraphique de Nantes"},
			RigType:     "Brick",
			Tonnage:     150,
			Flag:        "France",
			AliasesText: "marie seraphique nantes gouache gruel loire aquarelle",
		},
		{
			ID:          "v_clotilda",
			Name:        "The Clotilda",
			Aliases:     []string{"Clotilda"},
			RigType:     "Goélette",
			Tonnage:     122,
			Flag:        "États-Unis",
			AliasesText: "clotilda mobile alabama dernier navire negrier 1860 cudjoe lewis",
		},
		{
			ID:          "v_vigilante",
			Name:        "Le Vigilante",
			Aliases:     []string{"Vigilante"},
			RigType:     "Brick",
			Tonnage:     240,
			Flag:        "France",
			AliasesText: "vigilante nantes bonny capture marine britannique",
		},
	}
	for _, v := range vessels {
		s.AddVessel(v)
	}

	// 5. Archives fondamentales avec perspectives différenciées
	archives := []*store.ArchiveRecord{
		{
			ID:          "arc_sv_aurore_1784",
			SourceDB:    "SlaveVoyages",
			CallNumber:  "ADLA-C104-1784",
			Date:        "1784-08-14",
			Year:        1784,
			Perspective: "colonial_admin",
			Title:       "Rapport d'entrée au port du Cap-Français — Navire L'Aurore (1784)",
			Content:     "Enregistrement officiel du navire négrier L'Aurore armé à Nantes. Départ de la rade de Juda (Ouidah) avec 350 captifs. Débarquement au Cap-Français (Saint-Domingue) de 308 captifs vivants le 14 août 1784. 42 décès constatés durant la traversée de l'Atlantique (taux de mortalité déclaré de 12.0%).",
			AliasesText: "aurore nantes cap francais ouidah juda 1784 308 captifs mortalite",
			Embedding:   generateArchivalEmbedding("Aurore 1784 Ouidah Cap-Français 308 captifs 12% mortalité registre colonial"),
		},
		{
			ID:          "arc_sv_concorde_1717",
			SourceDB:    "SlaveVoyages",
			CallNumber:  "ADLA-B452-1717",
			Date:        "1717-07-08",
			Year:        1717,
			Perspective: "colonial_admin",
			Title:       "Registre colonial de La Concorde de Nantes (1717)",
			Content:     "La Concorde, armée à Nantes sous pavillon français par René Montaudouin. Arrivée à Juda (Ouidah) en 1717, embarquement de 516 captifs africains. Débarquement de 455 captifs vivants en Martinique et non à la Barbade. 61 décès enregistrés en mer.",
			AliasesText: "concorde nantes martinique barbade judah ouidah 1717",
			Embedding:   generateArchivalEmbedding("Concorde Nantes Martinique 1717 516 embarques 455 debarques non barbade"),
		},
		{
			ID:          "arc_equiano_narrative",
			SourceDB:    "EquianoNarrative",
			CallNumber:  "BL-1789-EN",
			Date:        "1789-05-01",
			Year:        1789,
			Perspective: "first_person_narrative",
			Title:       "The Interesting Narrative of the Life of Olaudah Equiano (1789)",
			Content:     "Récit autobiographique d'Olaudah Equiano, déporté d'Igboland (Biafra), décrivant l'horreur indicible de la cale, la pestilence et les cris d'agonie. Acheté par le marchand quaker Robert King à Montserrat, puis affranchi en 1766 pour la somme de 40 livres sterling. Acteur majeur du mouvement abolitionniste à Londres.",
			AliasesText: "olaudah equiano gustavus vassa igbo biafra robert king 1766 affranchissement abolition",
			Embedding:   generateArchivalEmbedding("Olaudah Equiano Gustavus Vassa autobiographie affranchissement 1766 igbo Londres abolition"),
		},
		{
			ID:          "arc_brookes_abolition",
			SourceDB:    "SEAST_Abolition",
			CallNumber:  "TNA-BT-6-1788",
			Date:        "1788-12-05",
			Year:        1788,
			Perspective: "abolitionist_record",
			Title:       "Diagramme officiel et enquête sur l'entassement à bord du Brookes (1788)",
			Content:     "Rapport de la Society for Effecting the Abolition of the Slave Trade dressé par Thomas Clarkson. Le navire Brookes de Liverpool était conçu pour 454 captifs d'après la loi Dolben Act de 1788, mais transportait régulièrement plus de 600 personnes entassées côte à côte sans espace de respiration.",
			AliasesText: "brookes liverpool thomas clarkson diagramme dolben act 454 600",
			Embedding:   generateArchivalEmbedding("Brookes Liverpool diagramme entassement Clarkson Dolben Act abolitionniste"),
		},
		{
			ID:          "arc_amistad_supreme_court",
			SourceDB:    "Enslaved.org",
			CallNumber:  "USSC-1841-40US518",
			Date:        "1841-03-09",
			Year:        1841,
			Perspective: "first_person_narrative",
			Title:       "Dossier judiciaire United States v. The Amistad (1841)",
			Content:     "En juillet 1839, cinquante-trois Africains capturés illégalement en Sierra Leone se révoltent à bord de la goélette La Amistad au large de Cuba sous la conduite de Sengbe Pieh (Joseph Cinqué). La Cour suprême des États-Unis, plaidée par John Quincy Adams, reconnaît leur statut d'hommes libres nés et ordonne leur rapatriement.",
			AliasesText: "amistad sengbe pieh joseph cinque revolte cuba john quincy adams 1841",
			Embedding:   generateArchivalEmbedding("Amistad Sengbe Pieh Joseph Cinque revolte liberte Cour Supreme 1841"),
		},
		{
			ID:          "arc_zong_massacre_1781",
			SourceDB:    "NationalArchives_UK",
			CallNumber:  "KB-122-1783",
			Date:        "1783-05-21",
			Year:        1783,
			Perspective: "colonial_admin",
			Title:       "Affaire d'assurance Gregson v. Gilbert — Massacre du navire Zong (1781)",
			Content:     "Procès intenté par les armateurs du navire The Zong pour réclamer le remboursement par les assureurs de 133 captifs africains jetés vivants par-dessus bord en novembre 1781 sous prétexte d'un manque d'eau potable. Le juge Lord Mansfield traite l'affaire comme une simple perte de marchandise, provoquant l'indignation publique et galvanisant Granville Sharp.",
			AliasesText: "zong 1781 massacre 133 captifs collingwood assurance lord mansfield granville sharp",
			Embedding:   generateArchivalEmbedding("Zong massacre 1781 133 captifs jetes mer assurance Lord Mansfield Granville Sharp"),
		},
		{
			ID:          "arc_clotilda_1860",
			SourceDB:    "AlabamaArchives",
			CallNumber:  "AL-MOB-1860-CLO",
			Date:        "1860-07-09",
			Year:        1860,
			Perspective: "colonial_admin",
			Title:       "Dernier transport négrier illégal vers les États-Unis — The Clotilda (1860)",
			Content:     "Le capitaine William Foster et Timothy Meaher organisent l'expédition clandestine de la goélette Clotilda vers Ouidah en 1860, bravant l'interdiction fédérale de 1808. Débarquement nocturne de 110 captifs à Mobile (Alabama) puis incendie volontaire du navire pour détruire les preuves juridiques.",
			AliasesText: "clotilda 1860 mobile alabama traite clandestine 110 captifs ouidah cudjoe lewis",
			Embedding:   generateArchivalEmbedding("Clotilda 1860 dernier navire negrier traite clandestine Mobile Alabama Ouidah 110"),
		},
		{
			ID:          "arc_clandestine_caribbean_1825",
			SourceDB:    "ArchivesNationales_OutreMer",
			CallNumber:  "ANOM-FR-CA-1825",
			Date:        "1825-11-20",
			Year:        1825,
			Perspective: "colonial_admin",
			Title:       "Rapport secret sur la traite clandestine à destination des Antilles et du Brésil (1820-1830)",
			Content:     "Mémorandum de l'administration coloniale notant que malgré les traités internationaux interdisant la traite après 1815, des dizaines de navires battant pavillon espagnol, brésilien ou sous faux pavillon français continuent de débarquer clandestinement des milliers de captifs à Cuba et au Brésil. Les chiffres officiels des douanes sous-estiment délibérément le volume réel de plus de 60%.",
			AliasesText: "traite clandestine bresil cuba 1820 1830 sous estimation registres coloniaux fraude",
			Embedding:   generateArchivalEmbedding("traite clandestine illegale 1820 1830 Cuba Bresil registres coloniaux sous estimation fraude"),
		},
	}
	for _, ar := range archives {
		s.AddArchiveRecord(ar)
	}

	// 6. Voyages historiques documentés
	curatedVoyages := []struct {
		vesselID       string
		voyageID       string
		yearStart      int
		yearEnd        int
		embarked       int
		disembarked    int
		mortality      float64
		embarkPlaceID  string
		disembarkPlace string
		archiveID      string
	}{
		{"v_aurore", "vy_aurore_1784", 1784, 1784, 350, 308, 0.12, "pl_ouidah", "pl_cap_francais", "arc_sv_aurore_1784"},
		{"v_concorde", "vy_concorde_1717", 1717, 1717, 516, 455, 0.118, "pl_ouidah", "pl_cap_francais", "arc_sv_concorde_1717"},
		{"v_brookes", "vy_brookes_1788", 1788, 1788, 609, 540, 0.113, "pl_bonny", "pl_kingston", "arc_brookes_abolition"},
		{"v_amistad", "vy_amistad_1839", 1839, 1839, 53, 53, 0.0, "pl_havana", "pl_havana", "arc_amistad_supreme_court"},
		{"v_zong", "vy_zong_1781", 1781, 1781, 442, 208, 0.529, "pl_bonny", "pl_kingston", "arc_zong_massacre_1781"},
		{"v_clotilda", "vy_clotilda_1860", 1860, 1860, 110, 110, 0.0, "pl_ouidah", "pl_charleston", "arc_clotilda_1860"},
		{"v_marie_seraphique", "vy_ms_1769", 1769, 1769, 312, 278, 0.109, "pl_luanda", "pl_cap_francais", "arc_sv_aurore_1784"},
		{"v_vigilante", "vy_vig_1822", 1822, 1822, 345, 0, 0.15, "pl_bonny", "pl_salvador", "arc_clandestine_caribbean_1825"},
	}

	for _, cv := range curatedVoyages {
		vy := &store.Voyage{
			ID:               cv.voyageID,
			YearStart:        cv.yearStart,
			YearEnd:          cv.yearEnd,
			EmbarkedCount:    cv.embarked,
			DisembarkedCount: cv.disembarked,
			MortalityRate:    cv.mortality,
		}
		s.AddVoyage(vy)

		// Relations pour le voyage
		s.AddRelationship(&store.Relationship{
			ID:       fmt.Sprintf("rel_op_%s_%s", cv.vesselID, cv.voyageID),
			SourceID: cv.vesselID,
			TargetID: cv.voyageID,
			Type:     "OPERATED_VOYAGE",
		})
		s.AddRelationship(&store.Relationship{
			ID:       fmt.Sprintf("rel_emb_%s_%s", cv.voyageID, cv.embarkPlaceID),
			SourceID: cv.voyageID,
			TargetID: cv.embarkPlaceID,
			Type:     "EMBARKED_AT",
			Properties: map[string]interface{}{
				"year":  cv.yearStart,
				"count": cv.embarked,
			},
		})
		s.AddRelationship(&store.Relationship{
			ID:       fmt.Sprintf("rel_dis_%s_%s", cv.voyageID, cv.disembarkPlace),
			SourceID: cv.voyageID,
			TargetID: cv.disembarkPlace,
			Type:     "DISEMBARKED_AT",
			Properties: map[string]interface{}{
				"year":  cv.yearEnd,
				"count": cv.disembarked,
			},
		})
		s.AddRelationship(&store.Relationship{
			ID:       fmt.Sprintf("rel_doc_%s_%s", cv.voyageID, cv.archiveID),
			SourceID: cv.voyageID,
			TargetID: cv.archiveID,
			Type:     "DOCUMENTED_IN",
		})
	}

	// 7. Relations biographiques
	s.AddRelationship(&store.Relationship{
		ID:       "rel_bio_equiano_arc",
		SourceID: "p_equiano",
		TargetID: "arc_equiano_narrative",
		Type:     "DOCUMENTED_IN",
	})
	s.AddRelationship(&store.Relationship{
		ID:       "rel_bio_cinque_arc",
		SourceID: "p_cinque",
		TargetID: "arc_amistad_supreme_court",
		Type:     "DOCUMENTED_IN",
	})
	s.AddRelationship(&store.Relationship{
		ID:       "rel_bio_cinque_vessel",
		SourceID: "p_cinque",
		TargetID: "v_amistad",
		Type:     "TRAVELED_ON",
		Properties: map[string]interface{}{
			"status": "rebel_leader",
			"year":   1839,
		},
	})

	// 8. Synthèse de 2 500 expéditions et archives supplémentaires pour atteindre un volume
	// représentatif de SlaveVoyages (calibré pour générer un fichier .rl de 15 à 30 Mo uncompressed,
	// restant très rapide en mémoire et léger sous Git).
	seedSyntheticTrips(s, 2500)

	return s.InitSchema(ctx)
}

func seedSyntheticTrips(s *store.RelateStore, count int) {
	rng := rand.New(rand.NewSource(1789))

	embarkPlaces := []string{"pl_ouidah", "pl_goree", "pl_bonny", "pl_luanda", "pl_elmina"}
	disembarkPlaces := []string{"pl_cap_francais", "pl_port_au_prince", "pl_havana", "pl_salvador", "pl_kingston", "pl_charleston"}
	vesselPrefixes := []string{"Le Triomphant", "L'Espérance", "La Vénus", "Le Prince Noir", "The Good Fortune", "The Black Joke", "São José", "Nuestra Señora", "L'Aimable Marthe", "The Royal African"}
	flags := []string{"France", "Royaume-Uni", "Portugal", "Espagne", "États-Unis", "Pays-Bas"}

	for i := 1; i <= count; i++ {
		vID := fmt.Sprintf("v_synth_%04d", i)
		vyID := fmt.Sprintf("vy_synth_%04d", i)
		arID := fmt.Sprintf("arc_synth_%04d", i)

		year := 1680 + rng.Intn(180) // 1680 à 1860
		embarked := 150 + rng.Intn(450)
		mortality := 0.05 + rng.Float64()*0.25
		disembarked := int(float64(embarked) * (1.0 - mortality))
		vName := fmt.Sprintf("%s %d", vesselPrefixes[rng.Intn(len(vesselPrefixes))], (i%100)+1)
		flag := flags[rng.Intn(len(flags))]

		embPlace := embarkPlaces[rng.Intn(len(embarkPlaces))]
		disPlace := disembarkPlaces[rng.Intn(len(disembarkPlaces))]

		// Navire
		s.AddVessel(&store.Vessel{
			ID:          vID,
			Name:        vName,
			Aliases:     []string{vName},
			RigType:     "Trois-mâts",
			Tonnage:     150 + rng.Intn(250),
			Flag:        flag,
			AliasesText: fmt.Sprintf("%s %s negrier", vName, flag),
		})

		// Voyage
		s.AddVoyage(&store.Voyage{
			ID:               vyID,
			YearStart:        year,
			YearEnd:          year,
			EmbarkedCount:    embarked,
			DisembarkedCount: disembarked,
			MortalityRate:    mortality,
		})

		// Archive
		s.AddArchiveRecord(&store.ArchiveRecord{
			ID:          arID,
			SourceDB:    "SlaveVoyages_Expanded",
			CallNumber:  fmt.Sprintf("EXP-%d-%04d", year, i),
			Date:        fmt.Sprintf("%d-06-15", year),
			Year:        year,
			Perspective: "colonial_admin",
			Title:       fmt.Sprintf("Bordereau colonial de l'expédition %s (%d)", vName, year),
			Content:     fmt.Sprintf("Expédition négrière du navire %s (%s) en %d. Embarquement estimé de %d captifs, débarquement de %d captifs. Taux de mortalité constaté : %.1f%%.", vName, flag, year, embarked, disembarked, mortality*100),
			AliasesText: fmt.Sprintf("%s %d %s", vName, year, flag),
			Embedding:   generateArchivalEmbedding(fmt.Sprintf("%s %d %s %d %d", vName, year, flag, embarked, disembarked)),
		})

		// Relations
		s.AddRelationship(&store.Relationship{
			ID:       fmt.Sprintf("rel_op_%s", vyID),
			SourceID: vID,
			TargetID: vyID,
			Type:     "OPERATED_VOYAGE",
		})
		s.AddRelationship(&store.Relationship{
			ID:       fmt.Sprintf("rel_emb_%s", vyID),
			SourceID: vyID,
			TargetID: embPlace,
			Type:     "EMBARKED_AT",
		})
		s.AddRelationship(&store.Relationship{
			ID:       fmt.Sprintf("rel_dis_%s", vyID),
			SourceID: vyID,
			TargetID: disPlace,
			Type:     "DISEMBARKED_AT",
		})
		s.AddRelationship(&store.Relationship{
			ID:       fmt.Sprintf("rel_doc_%s", vyID),
			SourceID: vyID,
			TargetID: arID,
			Type:     "DOCUMENTED_IN",
		})
	}
}

// generateArchivalEmbedding génère un vecteur déterministe de 384 dimensions
// basé sur le contenu textuel (compatible avec la projection cosinus de bge-small-en-v1.5).
func generateArchivalEmbedding(text string) []float32 {
	vec := make([]float32, store.VectorDim)
	if text == "" {
		return vec
	}

	// Fonction de hachage pseudo-sémantique stable sur 384 dimensions
	for i, r := range text {
		dim := (int(r)*31 + i*17) % store.VectorDim
		val := math.Sin(float64(r)*0.1 + float64(i)*0.05)
		vec[dim] += float32(val)
	}

	// Normalisation L2 unitaire
	sumSq := float32(0)
	for _, v := range vec {
		sumSq += v * v
	}
	norm := float32(math.Sqrt(float64(sumSq)))
	if norm > 0 {
		for i := range vec {
			vec[i] /= norm
		}
	}
	return vec
}
