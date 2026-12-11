//go:build embed_frontend

package main

import (
	"embed"
	"io/fs"
	"log"
	"net/http"
	"strings"
)

//go:embed all:embedded_frontend
var embeddedFrontendFS embed.FS

func staticHandler(explicitDir string) http.Handler {
	trimmed := strings.TrimSpace(explicitDir)
	if strings.EqualFold(trimmed, "none") || strings.EqualFold(trimmed, "off") {
		return nil
	}
	if dir, ok := resolveStaticDir(trimmed); ok {
		log.Printf("serving static files from %s", dir)
		return http.FileServer(http.Dir(dir))
	}

	sub, err := fs.Sub(embeddedFrontendFS, "embedded_frontend")
	if err != nil {
		log.Fatalf("embedded frontend error: %v", err)
	}
	log.Printf("serving embedded frontend")
	return http.FileServer(http.FS(sub))
}
