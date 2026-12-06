# Archives SlaveVoyages

Copies de travail, téléchargées le **5 décembre 2026** depuis les pages et téléchargements de [SlaveVoyages](https://www.slavevoyages.org/). Les fichiers CSV originaux sont conservés sans normalisation; `structured/` est un index dérivé pour la recherche et les rapprochements prudents.

## Contenu

| Fichier | Contenu et portée | État de la copie |
| --- | --- | --- |
| `trans-atlantic-current-export.csv` | Export du tableau Trans-Atlantic, 36 340 voyages et 46 colonnes | Export du tableau courant à la date d’accès |
| `intra-american-current-export.csv` | Export du tableau Intra-American, 37 777 voyages et 46 colonnes | Export du tableau courant à la date d’accès |
| `AfricanNamesDatabase.csv` | Archive African Origins, 67 460 personnes documentées | Téléchargement officiel historique; même fichier que celui déjà présent dans le projet |
| `tastdb-exp-2019.csv` | Révision transatlantique, 36 108 voyages et 276 colonnes dans le fichier téléchargé | Révision historique, à garder distincte de l’export courant |
| `I-Am1.0.csv` | Révision intra-américaine, 11 521 voyages et 169 colonnes | Révision historique; elle ne couvre pas le tableau courant de 37 777 lignes |
| `versions/tastdb-2010.csv` | Révision transatlantique, 34 941 enregistrements | Version historique |
| `versions/tastdb-2016.csv` | Révision transatlantique, 35 938 enregistrements | Version historique |
| `documentation/SPSS_Codebook_2019.pdf` | Définitions des variables et codes de la base transatlantique | Codebook officiel téléchargé |
| `documentation/2010-estimates-excel.xlsx` | Feuilles d’estimations historiques | Fichier officiel téléchargé |
| [Méthode de calcul des estimations](https://legacy-aws.slavevoyages.org/documents/download/2010estimates-method.pdf) (Eltis et Lachance, 2010) | Essai signé expliquant les estimations | Non recopié ici : la republication d’un essai demande l’accord de ses auteurs; le lien pointe vers le document officiel |

Les totaux sont ceux des fichiers récupérés, en excluant la ligne d’en-tête. Les exports courants ont été obtenus par l’outil d’export des tableaux du site. Le site affiche 75 237 entrées African Origins, mais le tableau ne proposait pas de téléchargement complet accessible pendant la collecte. Le CSV local des noms reste donc une version antérieure et ne doit pas être présenté comme l’export actuel.

## Index relationnel

Exécuter `python3 scripts/archive_slavevoyages_exports.py` recrée les fichiers suivants à partir des deux exports courants et du CSV African Origins conservé ici:

- `structured/voyages.jsonl` : un enregistrement par voyage, champs de recherche pratiques et référence vers le CSV source. La ligne d’origine complète reste dans le CSV brut.
- `structured/nodes.jsonl` : nœuds de voyages, personnes et mentions de navire, lieu, région, attribution d’acteurs du trafic et citation d’archive.
- `structured/relationships.jsonl` : relations typées entre ces nœuds (lieu indiqué, citation, attribution, personne explicitement enregistrée sur un voyage).
- `structured/manifest.json` : date d’accès, empreintes SHA-256, nombre de lignes et compte des relations.

Les identifiants sont préfixés par le corpus (`voyage:trans-atlantic:…`, `voyage:intra-american:…`, `person:african-origins:…`) afin que des nombres identiques dans deux bases ne deviennent jamais la même fiche. Une personne d’African Origins n’est reliée à un voyage transatlantique que si son champ `voyageId` le nomme explicitement. Dans la version actuelle des exports, 613 références explicites ne correspondent pas à un ID présent dans l’export courant; elles restent représentées comme références non résolues, sans effacement ni attribution inventée.

Les nœuds de navire, port, région et attribution sont des **mentions documentaires**. Deux voyages avec la même chaîne « nom du navire » sont retrouvables ensemble, mais cette égalité textuelle ne prouve pas qu’il s’agit du même bâtiment, d’une même personne ou d’un lieu exactement identique. Les variantes de noms, homonymes, traductions et libellés géographiques restent à examiner à partir des sources et du contexte chronologique. Aucun rapprochement automatique n’est fait par nom seul.

Les colonnes marquées `(IMP)` sont conservées telles quelles et signalées dans `imputed_variable_labels`. Ce marqueur décrit une variable prévue pour des données imputées; il ne permet pas toujours de décider, ligne par ligne, si la valeur affichée est observée ou estimée. Certaines cellules exportées sous la forme `0` ou `0.0` peuvent signifier « inconnu/non renseigné » dans le vocabulaire de la base. Le traitement garde les valeurs brutes et ne les transforme pas en zéros historiques établis.

## Lire ces données avec prudence

SlaveVoyages rassemble des traces produites surtout par des administrations, tribunaux, ports, assureurs, négociants, propriétaires et autorités de répression. Elles permettent de reconstituer une partie des voyages et des expériences, mais la documentation conservée n’est ni complète, ni uniformément répartie dans le temps et l’espace. Les personnes réduites en esclavage sont souvent nommées, classées ou comptées par les institutions qui les ont marchandisées ou contrôlées; leurs voix directes apparaissent beaucoup moins souvent.

African Origins décrit des personnes enregistrées dans des procédures de saisie, de condamnation et de « libération » par les tribunaux de répression du trafic, notamment dans les registres de Sierra Leone et les séries des archives britanniques. Ce corpus est essentiel, mais il ne représente pas toutes les personnes déportées ni toutes les trajectoires africaines. Les noms, origines, âges et catégories consignés sont des formes historiques de documentation; ils ne doivent pas être pris automatiquement pour des identités choisies par les personnes concernées.

Le Trans-Atlantic et l’Intra-American documentent des phénomènes différents. Le second comprend des déplacements forcés à l’intérieur des Amériques et après le passage atlantique; il ne faut pas additionner ou confondre ses voyages avec des traversées d’Afrique vers les Amériques. Les estimations sont des reconstructions à l’échelle de flux et de périodes, reposant sur des données incomplètes; elles ne sont pas des listes de personnes ou de voyages tous individuellement documentés. Une absence de valeur ne signifie pas zéro, et une valeur imputée doit être affichée comme telle.

Les fichiers de 2010, 2016, 2019 et les exports courants sont des **instantanés différents**. Les écarts de nombre et de variables reflètent des révisions, des changements de couverture ou des évolutions de l’interface. Ne pas fusionner les versions sans conserver leur provenance, date, vocabulaire, codebook et identifiant d’origine.

## Provenance, droits et limites de collecte

Sources officielles:

- [Tableaux SlaveVoyages](https://www.slavevoyages.org/)
- [Téléchargements transatlantiques historiques](https://legacy.slavevoyages.org/voyage/downloads)
- [Téléchargements intra-américains historiques](https://legacy.slavevoyages.org/american/downloads)
- [Ressources African Origins](https://legacy.slavevoyages.org/resources/downloads)
- [Conditions et droits d’utilisation](https://legacy.slavevoyages.org/blog/legal)
- [FAQ sur les tableaux et téléchargements](https://legacy.slavevoyages.org/blog/faqs)

Selon les conditions du site, les données historiques issues des sources sont dans le domaine public; les données imputées et les estimations sont diffusées sous licence **CC BY-NC 3.0** et nécessitent attribution et usage non commercial. Vérifier la licence attachée à chaque composante avant toute redistribution. Les images d’archives en haute résolution nécessitent l’autorisation de leur dépôt de conservation; les essais attribués peuvent relever des droits de leurs auteurs. Cette collecte n’a donc pas aspiré les images ni les textes éditoriaux. Elle archive les tableaux et documents téléchargeables retenus ci-dessus, pas l’intégralité des pages, médias ou dossiers d’archives externes référencés par le site.

Cette archive est un instantané documentaire local. `make build-enriched` l’ajoute au graphe de base `data/slavery_archives.rl`, qui n’est pas modifié, pour produire `data/slavery_archives_enriched.rl`, le graphe ouvert par l’application.
