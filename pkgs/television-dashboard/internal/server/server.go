// Package server serves the screen of the television: one page, its two
// files, a stream of snapshots, and four routes the page's buttons call.
// Every route that does something checks that the request comes from the
// page itself and names an entity the layout allows.
package server

import (
	"bytes"
	"context"
	"encoding/json/v2"
	"errors"
	"fmt"
	"html"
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
	// Static holds index.html, app.css, app.js and mark.svg at its root.
	Static fs.FS
	// Version names the files of the page (page.Version). The page carries
	// it in one meta, and asks for it at /page-version when its stream comes
	// back: a page that stayed open through a deploy loads itself again.
	// Empty names nothing, and the page then stays as it is.
	Version string
	// Stop is closed when the service is told to stop. It ends every open
	// event stream, so the server shuts down without waiting for a page to
	// let go of its connection. Nil is a stop that never comes.
	Stop   <-chan struct{}
	Logger *slog.Logger
}

// The longest text a button may send, the longest request body, and how
// long one service call may take.
const (
	maxAnnouncement = 500
	maxBody         = 4096
	callTimeout     = 10 * time.Second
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
	font    []byte
	logger  *slog.Logger
	static  fs.FS
	// index is the page with its version filled in; version is the version
	// served.
	index    []byte
	version  string
	stop     <-chan struct{}
	hub      hub
	counters counters
}

// counters is what the metrics route reports.
type counters struct {
	mu      sync.Mutex
	actions map[string]int
	clients int
}

func (c *counters) add(name string, delta int) int {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.actions == nil {
		c.actions = map[string]int{}
	}
	c.actions[name] += delta
	return c.actions[name]
}

// addClient counts an open event stream and says how many are open.
func (c *counters) addClient() int {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.clients += 1
	return c.clients
}

func (c *counters) dropClient() int {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.clients -= 1
	return c.clients
}

// New makes the server and its routes.
func New(options Options) (http.Handler, *Server, error) {
	if options.Current == nil {
		return nil, nil, errors.New("server: no snapshot source given")
	}
	if options.Caller == nil {
		return nil, nil, errors.New("server: no caller given")
	}
	if options.Static == nil {
		return nil, nil, errors.New("server: no static files given")
	}
	index, err := fs.ReadFile(options.Static, "index.html")
	if err != nil {
		return nil, nil, fmt.Errorf("server: the static files hold no index.html: %w", err)
	}
	// The page carries its version in one meta, which is empty in the file.
	index = bytes.Replace(index, []byte(emptyVersion), []byte(`name="page-version" content="`+html.EscapeString(options.Version)+`"`), 1)
	logger := options.Logger
	if logger == nil {
		logger = slog.Default()
	}
	server := &Server{
		file:    options.File,
		current: options.Current,
		caller:  options.Caller,
		origin:  options.Origin,
		logger:  logger,
		static:  options.Static,
		index:   index,
		version: options.Version,
		stop:    options.Stop,
		hub:     hub{sinks: map[chan []byte]struct{}{}},
	}
	if options.Font != "" {
		font, err := os.ReadFile(options.Font)
		if err != nil {
			return nil, nil, fmt.Errorf("server: font file: %w", err)
		}
		server.font = font
	}

	mux := http.NewServeMux()
	mux.HandleFunc("GET /{$}", server.page)
	mux.HandleFunc("GET /page-version", server.pageVersion)
	mux.Handle("GET /static/app.css", noStore(server.fileOf("app.css", "text/css; charset=utf-8")))
	mux.Handle("GET /static/app.js", noStore(server.fileOf("app.js", "text/javascript; charset=utf-8")))
	mux.HandleFunc("GET /static/font.ttf", server.fontFile)
	mux.HandleFunc("GET /static/mark.svg", server.markFile)
	mux.HandleFunc("GET /api/snapshot", server.snapshot)
	mux.HandleFunc("GET /events", server.events)
	mux.HandleFunc("POST /api/toggle", server.toggle)
	mux.HandleFunc("POST /api/script", server.script)
	mux.HandleFunc("POST /api/announce", server.announce)
	mux.HandleFunc("POST /api/media", server.media)
	mux.HandleFunc("GET /healthz", health)
	mux.HandleFunc("GET /readyz", server.ready)
	mux.HandleFunc("GET /metrics", server.metrics)
	return recoverer(mux, logger), server, nil
}

// emptyVersion is the meta of the page that names its version before the
// service fills it in.
const emptyVersion = `name="page-version" content=""`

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

// A script of the page may never be cached for long: it changes with a
// deploy, and the browser of a television stays open for days.
func (s *Server) fileOf(name, contentType string) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		content, err := fs.ReadFile(s.static, name)
		if err != nil {
			http.Error(w, "the file is missing", http.StatusInternalServerError)
			return
		}
		w.Header().Set("Content-Type", contentType)
		w.Header().Set("X-Content-Type-Options", "nosniff")
		_, _ = w.Write(content)
	})
}

func (s *Server) page(w http.ResponseWriter, _ *http.Request) {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	w.Header().Set("Content-Security-Policy", contentSecurityPolicy)
	w.Header().Set("Referrer-Policy", "no-referrer")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.Header().Set("Cache-Control", "no-cache")
	_, _ = w.Write(s.index)
}

// pageVersion is what the page asks for when its stream comes back: the
// version of the files the service serves now.
func (s *Server) pageVersion(w http.ResponseWriter, _ *http.Request) {
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.Header().Set("Cache-Control", "no-store")
	_, _ = w.Write([]byte(s.version + "\n"))
}

// markFile serves the mark of the screen: the page's icon and the tile's.
func (s *Server) markFile(w http.ResponseWriter, _ *http.Request) {
	raw, err := fs.ReadFile(s.static, "mark.svg")
	if err != nil {
		http.Error(w, "the package has no mark", http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", "image/svg+xml")
	// The mark changes only with the package it comes from.
	w.Header().Set("Cache-Control", "public, max-age=86400")
	_, _ = w.Write(raw)
}

func (s *Server) fontFile(w http.ResponseWriter, _ *http.Request) {
	if len(s.font) == 0 {
		http.NotFound(w, nil)
		return
	}
	// The font changes only with the package it comes from.
	w.Header().Set("Content-Type", "font/ttf")
	w.Header().Set("Cache-Control", "public, max-age=86400")
	_, _ = w.Write(s.font)
}

// snapshot is the screen as JSON, for a client that only wants to look.
func (s *Server) snapshot(w http.ResponseWriter, _ *http.Request) {
	current := s.current()
	if len(current.JSON) == 0 {
		refuse(w, http.StatusServiceUnavailable, "There is no picture of home yet.")
		return
	}
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	_, _ = w.Write(current.JSON)
}

type hub struct {
	mu    sync.Mutex
	sinks map[chan []byte]struct{}
}

// subscribe returns the channel the next snapshots arrive on, and the
// function that ends the subscription.
func (h *hub) subscribe() (<-chan []byte, func()) {
	sink := make(chan []byte, 8)
	h.mu.Lock()
	h.sinks[sink] = struct{}{}
	h.mu.Unlock()
	return sink, func() {
		h.mu.Lock()
		defer h.mu.Unlock()
		delete(h.sinks, sink)
		// Nobody sends any more once the sink is gone, so closing is safe.
		close(sink)
	}
}

// publish hands the payload to every subscriber that has room for it. One
// that fell behind keeps its place and gets the next.
func (h *hub) publish(payload []byte) {
	h.mu.Lock()
	defer h.mu.Unlock()
	for sink := range h.sinks {
		select {
		case sink <- payload:
		default:
		}
	}
}

// events is the stream of snapshots: the current one at once, every new
// one when it is made, and a comment every twenty seconds so no proxy
// closes a quiet connection.
func (s *Server) events(w http.ResponseWriter, r *http.Request) {
	flusher, ok := w.(http.Flusher)
	if !ok {
		http.Error(w, "streaming is not possible here", http.StatusInternalServerError)
		return
	}
	sink, unsubscribe := s.hub.subscribe()
	defer unsubscribe()
	clients := s.counters.addClient()
	defer s.counters.dropClient()
	s.logger.Debug("event stream opened", "clients", clients)

	w.Header().Set("Content-Type", "text/event-stream; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.Header().Set("X-Accel-Buffering", "no")
	send := func(payload []byte) error {
		// A JSON document of this package has no line break in it.
		_, err := fmt.Fprintf(w, "event: snapshot\ndata: %s\n\n", payload)
		flusher.Flush()
		return err
	}
	if current := s.current(); len(current.JSON) > 0 {
		if err := send(current.JSON); err != nil {
			return
		}
	}
	still := time.NewTicker(20 * time.Second)
	defer still.Stop()
	for {
		select {
		case <-r.Context().Done():
			return
		case <-s.stop:
			return
		case <-still.C:
			if _, err := fmt.Fprint(w, ": still here\n\n"); err != nil {
				return
			}
			flusher.Flush()
		case payload := <-sink:
			if err := send(payload); err != nil {
				return
			}
		}
	}
}

// action is the body of every button: each route reads its own field.
type action struct {
	Entity  string `json:"entity"`
	Message string `json:"message"`
	Name    string `json:"action"`
}

// readAction checks that the request is one of the page's own and reads
// its body.
func (s *Server) readAction(w http.ResponseWriter, r *http.Request) (action, bool) {
	if s.origin != "" && r.Header.Get("Origin") != s.origin {
		refuse(w, http.StatusForbidden, "Only the page of this screen may press its buttons.")
		return action{}, false
	}
	if kind, _, err := mime.ParseMediaType(r.Header.Get("Content-Type")); err != nil || kind != "application/json" {
		refuse(w, http.StatusUnsupportedMediaType, "A button sends JSON.")
		return action{}, false
	}
	var request action
	r.Body = http.MaxBytesReader(w, r.Body, maxBody)
	if err := json.UnmarshalRead(r.Body, &request); err != nil {
		refuse(w, http.StatusBadRequest, "The request is not a JSON object this screen understands.")
		return action{}, false
	}
	return request, true
}

func refuse(w http.ResponseWriter, status int, message string) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(status)
	_, _ = fmt.Fprintf(w, "{\"error\": %q}\n", message)
}

// call hands one service call to Home Assistant and answers the button.
func (s *Server) call(w http.ResponseWriter, r *http.Request, button, domain, service string, data map[string]any) {
	s.logger.Info("button pressed", "button", button, "service", domain+"."+service)
	ctx, cancel := context.WithTimeout(r.Context(), callTimeout)
	defer cancel()
	if err := s.caller.CallService(ctx, domain, service, data); err != nil {
		s.counters.add("failed", 1)
		s.logger.Warn("a button's call failed", "button", button, "err", err)
		refuse(w, http.StatusBadGateway, "Home Assistant did not take the order.")
		return
	}
	s.counters.add("ok", 1)
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write([]byte("{\"ok\": true}\n"))
}

func (s *Server) toggle(w http.ResponseWriter, r *http.Request) {
	request, ok := s.readAction(w, r)
	if !ok {
		s.counters.add("refused", 1)
		return
	}
	if !s.file.AllowsToggle(request.Entity) {
		s.counters.add("refused", 1)
		refuse(w, http.StatusForbidden, "That switch is not on this screen.")
		return
	}
	s.call(w, r, "toggle "+request.Entity, "homeassistant", "toggle", map[string]any{"entity_id": request.Entity})
}

// scriptObject is the part of a script's entity id after the domain.
func scriptObject(entity string) string {
	return strings.TrimPrefix(entity, "script.")
}

func (s *Server) script(w http.ResponseWriter, r *http.Request) {
	request, ok := s.readAction(w, r)
	if !ok {
		s.counters.add("refused", 1)
		return
	}
	if !s.file.AllowsScript(request.Entity) {
		s.counters.add("refused", 1)
		refuse(w, http.StatusForbidden, "That script is not on this screen.")
		return
	}
	s.call(w, r, "script "+request.Entity, "script", scriptObject(request.Entity), nil)
}

func (s *Server) announce(w http.ResponseWriter, r *http.Request) {
	request, ok := s.readAction(w, r)
	if !ok {
		s.counters.add("refused", 1)
		return
	}
	if s.file.Announce == nil {
		s.counters.add("refused", 1)
		refuse(w, http.StatusNotFound, "This screen speaks through no speaker.")
		return
	}
	message := strings.TrimSpace(request.Message)
	if message == "" || len([]rune(message)) > maxAnnouncement {
		s.counters.add("refused", 1)
		refuse(w, http.StatusBadRequest, fmt.Sprintf("The text has 1 to %d characters.", maxAnnouncement))
		return
	}
	s.call(w, r, "announce", "script", scriptObject(s.file.Announce.Script), map[string]any{"message": message})
}

func (s *Server) media(w http.ResponseWriter, r *http.Request) {
	request, ok := s.readAction(w, r)
	if !ok {
		s.counters.add("refused", 1)
		return
	}
	if s.file.MediaPlayer == "" || !layout.MediaActions[request.Name] {
		s.counters.add("refused", 1)
		refuse(w, http.StatusForbidden, "The media buttons of this screen do not do that.")
		return
	}
	s.call(w, r, "media "+request.Name, "media_player", request.Name, map[string]any{"entity_id": s.file.MediaPlayer})
}

func health(w http.ResponseWriter, _ *http.Request) {
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	_, _ = w.Write([]byte("ok"))
}

// ready says whether the screen has a picture Home Assistant just confirmed.
func (s *Server) ready(w http.ResponseWriter, _ *http.Request) {
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	if !s.current().IsReady() {
		w.WriteHeader(http.StatusServiceUnavailable)
		_, _ = w.Write([]byte("Home Assistant is not answering; the screen shows what it had.\n"))
		return
	}
	_, _ = w.Write([]byte("ok"))
}

// metrics is the little the service knows about itself, in the text format
// Prometheus reads.
func (s *Server) metrics(w http.ResponseWriter, _ *http.Request) {
	s.counters.mu.Lock()
	defer s.counters.mu.Unlock()
	lines := []string{
		"# HELP television_dashboard_ready Whether Home Assistant answered the last request.",
		"# TYPE television_dashboard_ready gauge",
		"television_dashboard_ready " + oneZero(s.current().IsReady()),
		"# HELP television_dashboard_snapshot_version How many differing snapshots were made.",
		"# TYPE television_dashboard_snapshot_version gauge",
		"television_dashboard_snapshot_version " + strconv.FormatUint(s.current().Version, 10),
		"# HELP television_dashboard_clients Open event streams.",
		"# TYPE television_dashboard_clients gauge",
		"television_dashboard_clients " + strconv.Itoa(s.counters.clients),
		"# HELP television_dashboard_actions_total Buttons pressed, by outcome.",
		"# TYPE television_dashboard_actions_total counter",
	}
	for _, outcome := range []string{"ok", "refused", "failed"} {
		lines = append(lines, "television_dashboard_actions_total{outcome=\""+outcome+"\"} "+strconv.Itoa(s.counters.actions[outcome]))
	}
	w.Header().Set("Content-Type", "text/plain; version=0.0.4; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	_, _ = w.Write([]byte(strings.Join(lines, "\n") + "\n"))
}

func oneZero(value bool) string {
	if value {
		return "1"
	}
	return "0"
}
