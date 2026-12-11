package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"log"
	"net"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"sort"
	"strings"
	"time"
)

type apiServer struct {
	entities []Entity
}

func main() {
	defaultAddr := envOr("LISTEN_ADDR", ":8081")
	defaultStatic := strings.TrimSpace(os.Getenv("STATIC_DIR"))
	autoOpenDefault := runtime.GOOS == "windows" && len(os.Args) == 1 && os.Getenv("NO_OPEN") == "" && os.Getenv("LISTEN_ADDR") == ""

	addrFlag := flag.String("addr", defaultAddr, "HTTP listen address (or LISTEN_ADDR env)")
	staticFlag := flag.String("static", defaultStatic, "path to frontend static dir, or 'none' (or STATIC_DIR env)")
	openFlag := flag.Bool("open", autoOpenDefault, "open browser after starting server")
	flag.Parse()

	addr := strings.TrimSpace(*addrFlag)
	if addr == "" {
		addr = ":8081"
	}

	entities := getDataset()
	mux := newMux(entities, strings.TrimSpace(*staticFlag))

	ln, err := net.Listen("tcp", addr)
	if err != nil {
		log.Fatalf("listen %s: %v", addr, err)
	}

	srv := &http.Server{
		Handler:           withCORS(withLogging(mux)),
		ReadHeaderTimeout: 5 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	url := browserURL(ln.Addr().String())
	log.Printf("pop-density-lab started on %s (%d entities) -> %s", addr, len(entities), url)
	if *openFlag {
		go func() {
			time.Sleep(150 * time.Millisecond)
			openBrowser(url)
		}()
	}

	log.Fatal(srv.Serve(ln))
}

func envOr(key, fallback string) string {
	if value := strings.TrimSpace(os.Getenv(key)); value != "" {
		return value
	}
	return fallback
}

func resolveStaticDir(explicit string) (string, bool) {
	explicit = strings.TrimSpace(explicit)
	if strings.EqualFold(explicit, "none") || strings.EqualFold(explicit, "off") {
		return "", false
	}
	if explicit != "" {
		info, err := os.Stat(explicit)
		if err != nil || !info.IsDir() {
			log.Fatalf("STATIC_DIR %q is not a directory", explicit)
		}
		return explicit, true
	}

	candidates := []string{"frontend", filepath.Join("..", "frontend")}
	if exe, err := os.Executable(); err == nil {
		candidates = append(candidates, filepath.Join(filepath.Dir(exe), "frontend"))
	}
	for _, candidate := range candidates {
		if info, err := os.Stat(candidate); err == nil && info.IsDir() {
			if abs, err := filepath.Abs(candidate); err == nil {
				return abs, true
			}
			return candidate, true
		}
	}
	return "", false
}

func browserURL(listenAddr string) string {
	host, port, err := net.SplitHostPort(listenAddr)
	if err != nil {
		return "http://localhost:8081"
	}
	if host == "" || host == "0.0.0.0" || host == "::" {
		host = "localhost"
	}
	return fmt.Sprintf("http://%s", net.JoinHostPort(host, port))
}

func openBrowser(url string) {
	var cmd *exec.Cmd
	switch runtime.GOOS {
	case "windows":
		cmd = exec.Command("rundll32", "url.dll,FileProtocolHandler", url)
	case "darwin":
		cmd = exec.Command("open", url)
	default:
		cmd = exec.Command("xdg-open", url)
	}
	if err := cmd.Start(); err != nil {
		log.Printf("open browser skipped: %v", err)
	}
}

func newMux(entities []Entity, explicitStaticDir string) *http.ServeMux {
	api := &apiServer{entities: entities}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /api/health", api.handleHealth)
	mux.HandleFunc("GET /api/meta", api.handleMeta)
	mux.HandleFunc("GET /api/entities", api.handleEntities)
	mux.HandleFunc("GET /api/entities/{id}", api.handleEntity)
	if h := staticHandler(explicitStaticDir); h != nil {
		mux.Handle("GET /", h)
	}
	return mux
}

func (a *apiServer) handleHealth(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]string{
		"status":  "ok",
		"service": "pop-density-lab",
	})
}

func (a *apiServer) handleMeta(w http.ResponseWriter, _ *http.Request) {
	years := make(map[int]struct{})
	countries, cities := 0, 0
	for _, entity := range a.entities {
		switch entity.Type {
		case "country":
			countries++
		case "city":
			cities++
		}
		for _, stat := range entity.History {
			years[stat.Year] = struct{}{}
		}
	}

	list := make([]int, 0, len(years))
	for year := range years {
		list = append(list, year)
	}
	sort.Ints(list)

	writeJSON(w, http.StatusOK, map[string]any{
		"service":   "pop-density-lab",
		"years":     list,
		"count":     len(a.entities),
		"countries": countries,
		"cities":    cities,
	})
}

func (a *apiServer) handleEntities(w http.ResponseWriter, r *http.Request) {
	filterType := strings.ToLower(strings.TrimSpace(r.URL.Query().Get("type")))
	query := strings.ToLower(strings.TrimSpace(r.URL.Query().Get("q")))

	result := make([]Entity, 0, len(a.entities))
	for _, entity := range a.entities {
		if filterType != "" && filterType != "all" && entity.Type != filterType {
			continue
		}
		if query != "" &&
			!strings.Contains(strings.ToLower(entity.Name), query) &&
			!strings.Contains(strings.ToLower(entity.Country), query) {
			continue
		}
		result = append(result, entity)
	}
	writeJSON(w, http.StatusOK, result)
}

func (a *apiServer) handleEntity(w http.ResponseWriter, r *http.Request) {
	id := r.PathValue("id")
	for _, entity := range a.entities {
		if entity.ID == id {
			writeJSON(w, http.StatusOK, entity)
			return
		}
	}
	writeJSON(w, http.StatusNotFound, map[string]string{
		"error": "entity not found",
		"id":    id,
	})
}

func writeJSON(w http.ResponseWriter, status int, payload any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(status)
	encoder := json.NewEncoder(w)
	encoder.SetIndent("", "  ")
	if err := encoder.Encode(payload); err != nil {
		log.Printf("encode response: %v", err)
	}
}

func withCORS(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Methods", "GET, OPTIONS")
		w.Header().Set("Access-Control-Allow-Headers", "Content-Type")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(w, r)
	})
}

type statusRecorder struct {
	http.ResponseWriter
	status int
}

func (r *statusRecorder) WriteHeader(status int) {
	r.status = status
	r.ResponseWriter.WriteHeader(status)
}

func withLogging(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		started := time.Now()
		recorder := &statusRecorder{ResponseWriter: w, status: http.StatusOK}
		next.ServeHTTP(recorder, r)
		log.Printf("%s %s -> %d (%s)", r.Method, r.URL.Path, recorder.status, time.Since(started).Round(time.Millisecond))
	})
}
