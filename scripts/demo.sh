#!/usr/bin/env bash
# Tours the committed Relate store with the relate CLI: no build, no model.
# Usage: scripts/demo.sh [path/to/store.rl]
set -euo pipefail

cd "$(dirname "$0")/.."
DB="${1:-data/slavery_archives_enriched.rl}"

if ! command -v relate >/dev/null 2>&1; then
  if [ -x "$HOME/.local/bin/relate" ]; then
    PATH="$HOME/.local/bin:$PATH"
  else
    echo "The relate CLI is not installed. Install it with:" >&2
    echo "  curl -sSfL https://relatedb.ai/install.sh | bash" >&2
    exit 1
  fi
fi

run() {
  printf '\n\033[1m%s\033[0m\n%s\n' "$1" "$2"
  relate --read-only --mode table -d "$DB" "$2"
}

printf '\033[1mStore: %s\033[0m\n' "$DB"
relate info -d "$DB" | sed -n '1,11p'

run "1. What the graph holds" \
"MATCH (n)
RETURN labels(n)[0] AS label, count(*) AS nodes
ORDER BY nodes DESC"

run "2. Shortest path from a French captain (1717) to the Royal African Company" \
"MATCH p = SHORTEST 1 (a:Captain {name: 'Dosset, Pierre'})
  -[:COMMANDED|OWNED_VOYAGE|OPERATED_VOYAGE]-+
  (b:Owner {name: 'Royal African Company'})
RETURN length(p) AS hops,
  [n IN nodes(p) | coalesce(n.name, toString(n.voyageId))] AS path"

run "3. Voyages with the most people known by name" \
"MATCH (p:Person)-[:TRAVELED_ON]->(v:Voyage)<-[:OPERATED_VOYAGE]-(s:Vessel)
RETURN s.name AS vessel, v.voyageId AS voyage, v.YEARAM AS year,
  count(p) AS namedPeople
ORDER BY namedPeople DESC LIMIT 5"

run "4. Full-text search on vessel names" \
"MATCH (v:Vessel)
SEARCH v IN (FULLTEXT INDEX vessel_fts FOR 'Aurore' LIMIT 5) SCORE AS score
RETURN v.name AS vessel, v.flag AS flag, score"

run "5. Ports within 100 km of Whydah (point index)" \
"MATCH (w:Place {name: 'Whydah'})
MATCH (p:Place)
WHERE p <> w AND point.distance(p.location, w.location) < 100000
RETURN p.name AS port,
  round(point.distance(p.location, w.location) / 1000) AS km
ORDER BY km"

run "6. The Clotilda (1860): vessel, captain, ports, people and sources of one voyage" \
"MATCH (s:Vessel)-[:OPERATED_VOYAGE]->(v:Voyage {voyageId: 36990})
OPTIONAL MATCH (c:Captain)-[:COMMANDED]->(v)
OPTIONAL MATCH (v)-[:EMBARKED_AT]->(e:Place)
OPTIONAL MATCH (v)-[:DISEMBARKED_AT]->(d:Place)
OPTIONAL MATCH (p:Person)-[:TRAVELED_ON]->(v)
OPTIONAL MATCH (v)-[:DOCUMENTED_IN]->(a:ArchiveSource)
RETURN s.name AS vessel, v.YEARAM AS year, collect(DISTINCT c.name) AS captains,
  collect(DISTINCT e.name) AS embarked, collect(DISTINCT d.name) AS disembarked,
  collect(DISTINCT p.name) AS namedPeople, count(DISTINCT a) AS sources"
