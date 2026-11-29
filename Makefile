# Makefile RelateVerify — Hackathon Relate by Neo4j
# Moteur local de vérification factuelle historique sur l'esclavage propulsé par RelateDB (relatedb.ai)

.PHONY: all build ingest serve stats test clean

all: build

# 1. Compile le binaire autonome avec l'interface web embarquée
build:
	@mkdir -p bin
	go build -o bin/relateverify ./cmd/relateverify

# 2. Génère le fichier persistant .rl depuis les archives curatées et CSV
ingest:
	go run ./cmd/relateverify ingest \
		--input ./raw_archives \
		--output ./data/slavery_archives.rl \
		--lmstudio http://localhost:1234/v1

# 3. Lance le serveur en mode ReadOnly (protection du graphe pour la démo jury)
serve: build
	./bin/relateverify serve \
		--db ./data/slavery_archives.rl \
		--readonly \
		--port 8080 \
		--lmstudio http://localhost:1234/v1 \
		--model gemma-4-e4b

# 4. Affiche les métriques et statistiques de la base RelateDB (.rl)
stats: build
	./bin/relateverify stats --db ./data/slavery_archives.rl

# 5. Lance la suite de tests unitaires et d'intégration
test:
	go test -v ./...

# 6. Nettoie les fichiers de compilation
clean:
	rm -rf bin/
