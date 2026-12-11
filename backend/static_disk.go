//go:build !embed_frontend

package main

import (
	"log"
	"net/http"
)

func staticHandler(explicitDir string) http.Handler {
	dir, ok := resolveStaticDir(explicitDir)
	if !ok {
		return nil
	}
	log.Printf("serving static files from %s", dir)
	return http.FileServer(http.Dir(dir))
}
