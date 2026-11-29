package web

import "embed"

// Files contient les fichiers du frontend web embarqué (HTML, JS, CSS)
//
//go:embed dist/*
var Files embed.FS
