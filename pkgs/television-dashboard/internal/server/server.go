// Package server serves the screen of the television: one page, its two
// files, a stream of snapshots, and four routes the page's buttons call.
// Every route that does something checks that the request comes from the
// page itself and names an entity the layout allows.
package server

import (
	"context"
	"errors"
	"fmt"
	"io/fs"
	"log/slog"
	"mime"
	"net/http"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/larsartmann/systemnix/television-dashboard/internal/layout"
	"github.com/larsartmann/systemnix/television-dashboard/internal/poller"
)

// Caller is what the buttons need from Home Assistant.
type Caller interface {
	CallService(ctx context.Context, domain, service string, data map[string]any) error
}

// Options is what a server is made from.
type Options struct {
	// File is the layout: what the screen shows and may switch.
	File layout.Layout
	// Current is the latest snapshot.
	Current func() poller.Snapshot
	// Caller calls the services.
	Caller Caller
	// Origin is the one origin the page is served from, for example
	// "https://tv.example": a request that carries another Origin header,
	// or none, is refused. Empty accepts every origin.
	Origin string
	// Font is a font file served as /static/font.ttf; empty serves none.
	Font string
	// Static holds index.html, app.css and app.js.
	Static fs.FS
	Logger *slog.Logger
}

// The longest text a button may send, and the longest request body.
const (
	maxAnnouncement = 500
	maxBody         = 4096
)

// The content security policy of the page: its own scripts, styles, font
// and connections, and nothing from anywhere else.
const contentSecurityPolicy = "default-src 'none'; script-src 'self'; style-src 'self'; font-src 'self'; " +
	"connect-src 'self'; img-src 'self' data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"

type Server struct {
	file    layout.Layout
	current func() poller.Snapshot
	caller  Caller
	origin  string
	font    string
	logger  *slog.Logger
	static  http.Handler
	hub     hub

	mu     sync.Mutex
	counts map[string]int
}

// New makes the server and its routes.
func New(options Options) (http.Handler, error) {
	if options.Current == nil || options.Caller == nil {
		return nil, errors.New("server: no snapshot source or no caller given")
	}
	if options.Static == nil {
		return nil, errors.New("server: no static files given")
	}
	logger := options.Logger
	if logger == nil {
		logger = slog.Default()
	}
	server := &Server{
		file:    options.File,
		current: options.Current,
		caller:  options.Caller,
		origin:  options.Origin,
		font:    options.Font,
		logger:  logger,
		static:  noStore(http.StripPrefix("/static/", http.FileServerFS(options.Static))),
		hub:     hub{sinks: map[chan []byte]struct{}{}},
		counts:  map[string]int{},
	}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /{$}", server.page)
	mux.Handle("GET /static/", server.static)
	mux.HandleFunc("GET /static/font.ttf", server.fontFile)
	mux.HandleFunc("GET /api/snapshot", server.snapshot)
	mux.HandleFunc("GET /events", server.events)
	mux.HandleFunc("POST /api/toggle", server.toggle)
	mux.HandleFunc("POST /api/script", server.script)
	mux.HandleFunc("POST /api/announce", server.announce)
	mux.HandleFunc("POST /api/media", server.media)
	mux.HandleFunc("GET /healthz", health)
	mux.HandleFunc("GET /readyz", server.ready)
	mux.HandleFunc("GET /metrics", server.metrics)
	return recoverer(mux, logger), nil
}

// Publish sends a snapshot to every open event stream.
func (s *Server) Publish(snapshot poller.Snapshot) {
	s.hub.publish(snapshot.JSON)
}

func noStore(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-cache")
		next.ServeHTTP(w, r)
	})
}

func recoverer(next http.Handler, logger *slog.Logger) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		defer func() {
			if problem := recover(); problem != nil {
				logger.Error("a handler panicked", "path", r.URL.Path, "panic", problem)
				http.Error(w, "internal error", http.StatusInternalServerError)
			}
		}()
		next.ServeHTTP(w, r)
	})
}

func (s *Server) page(w http.ResponseWriter, _ *http.Request) {
	page, err := fs.ReadFile(s.files(), "index.html")
	...
}
``(holder)