package server

import (
	"bufio"
	"context"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"testing/fstest"
	"time"

	"github.com/larsartmann/systemnix/television-dashboard/internal/layout"
	"github.com/larsartmann/systemnix/television-dashboard/internal/page"
	"github.com/larsartmann/systemnix/television-dashboard/internal/poller"
)

// call is one order a button gave Home Assistant.
type call struct {
	domain  string
	service string
	data    map[string]any
}

type fakeCaller struct {
	calls []call
	err   error
}

func (f *fakeCaller) CallService(_ context.Context, domain, service string, data map[string]any) error {
	f.calls = append(f.calls, call{domain: domain, service: service, data: data})
	return f.err
}

var screen = layout.Layout{
	Title:       "Home",
	Groups:      []layout.Group{{Name: "A", Readings: []layout.Item{{Entity: "sensor.power"}}}},
	Toggles:     []layout.Item{{Entity: "switch.monitor"}},
	Scripts:     []layout.Item{{Entity: "script.sleep_now"}},
	Announce:    &layout.Announce{Script: "script.announce", Label: "Say it"},
	MediaPlayer: "media_player.television",
}

const origin = "https://tv.example"

var picture = poller.Snapshot{JSON: []byte(`{"title":"Home"}`), Ready: true, Version: 3}

func quiet() *slog.Logger {
	return slog.New(slog.NewTextHandler(io.Discard, nil))
}

func newScreen(t *testing.T, file layout.Layout, current *poller.Snapshot, caller *fakeCaller, origin string) (http.Handler, *Server) {
	t.Helper()
	handler, server, err := New(Options{
		File:    file,
		Current: func() poller.Snapshot { return *current },
		Caller:  caller,
		Origin:  origin,
		Static:  page.Files,
		Logger:  quiet(),
	})
	if err != nil {
		t.Fatalf("the server was not made: %v", err)
	}
	return handler, server
}

func get(t *testing.T, handler http.Handler, path string) *httptest.ResponseRecorder {
	t.Helper()
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, httptest.NewRequest(http.MethodGet, path, nil))
	return recorder
}

func TestNewRefusesWhatItNeeds(t *testing.T) {
	cases := []struct {
		name    string
		options Options
		want    string
	}{
		{"no snapshot source", Options{Caller: &fakeCaller{}, Static: page.Files}, "no snapshot source"},
		{"no caller", Options{Current: func() poller.Snapshot { return picture }, Static: page.Files}, "no caller"},
		{"no static files", Options{Current: func() poller.Snapshot { return picture }, Caller: &fakeCaller{}}, "no static files"},
		{"static files without a page", Options{
			Current: func() poller.Snapshot { return picture }, Caller: &fakeCaller{},
			Static: fstest.MapFS{"app.css": &fstest.MapFile{Data: []byte("body {}")}},
		}, "no index.html"},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			_, server, err := New(testCase.options)
			if err == nil || server != nil || !strings.Contains(err.Error(), testCase.want) {
				t.Fatalf("wanted an error with %q, got %v", testCase.want, err)
			}
		})
	}
}

func TestThePageIsServedWithItsPolicy(t *testing.T) {
	handler, _ := newScreen(t, screen, &picture, &fakeCaller{}, origin)
	answer := get(t, handler, "/")
	if answer.Code != http.StatusOK {
		t.Fatalf("status %d", answer.Code)
	}
	if got := answer.Header().Get("Content-Type"); got != "text/html; charset=utf-8" {
		t.Errorf("content type: %q", got)
	}
	policy := answer.Header().Get("Content-Security-Policy")
	for _, wanted := range []string{"default-src 'none'", "script-src 'self'", "frame-ancestors 'none'", "form-action 'none'"} {
		if !strings.Contains(policy, wanted) {
			t.Errorf("the policy has no %s: %q", wanted, policy)
		}
	}
	if answer.Header().Get("Referrer-Policy") != "no-referrer" || answer.Header().Get("X-Content-Type-Options") != "nosniff" {
		t.Errorf("the headers: %v", answer.Header())
	}
	if answer.Header().Get("Cache-Control") != "no-cache" {
		t.Errorf("a page that never changes its cache headers: %q", answer.Header().Get("Cache-Control"))
	}
	for _, wanted := range []string{`<main class="screen">`, "/static/app.css", "/static/app.js", `id="controls"`, `id="problems"`} {
		if !strings.Contains(answer.Body.String(), wanted) {
			t.Errorf("the page has no %s", wanted)
		}
	}
	for _, method := range []string{http.MethodPost, http.MethodPut} {
		recorder := httptest.NewRecorder()
		handler.ServeHTTP(recorder, httptest.NewRequest(method, "/", nil))
		if recorder.Code != http.StatusMethodNotAllowed {
			t.Errorf("%s /: %d", method, recorder.Code)
		}
	}
	if got := get(t, handler, "/nowhere").Code; got != http.StatusNotFound {
		t.Errorf("a path nobody serves: %d", got)
	}
}

// A page stays open on the set for days, through deploys. It carries the
// version of its files in one meta, which the service fills in, and asks for
// the version served when its stream comes back.
func TestThePageCarriesItsVersionAndNamesTheOneServed(t *testing.T) {
	handler, _, err := New(Options{
		File: screen, Current: func() poller.Snapshot { return picture }, Caller: &fakeCaller{},
		Origin: origin, Static: page.Files, Version: "0a1b2c3d4e5f", Logger: quiet(),
	})
	if err != nil {
		t.Fatalf("the server was not made: %v", err)
	}
	served := get(t, handler, "/page-version")
	if served.Code != http.StatusOK || served.Body.String() != "0a1b2c3d4e5f\n" {
		t.Errorf("the version served: %d %q", served.Code, served.Body.String())
	}
	if served.Header().Get("Cache-Control") != "no-store" {
		t.Errorf("a version that was cached: %q", served.Header().Get("Cache-Control"))
	}
	if wanted := `<meta name="page-version" content="0a1b2c3d4e5f"`; !strings.Contains(get(t, handler, "/").Body.String(), wanted) {
		t.Errorf("the page does not carry its version; it has no %s", wanted)
	}

	// Without a version the meta stays empty: the page then never loads
	// itself again.
	plain, _, err := New(Options{
		File: screen, Current: func() poller.Snapshot { return picture }, Caller: &fakeCaller{},
		Origin: origin, Static: page.Files, Logger: quiet(),
	})
	if err != nil {
		t.Fatalf("the server without a version was not made: %v", err)
	}
	if get(t, plain, "/").Body.String() != get(t, plain, "/").Body.String() || !strings.Contains(get(t, plain, "/").Body.String(), emptyVersion) {
		t.Errorf("a page without a version does not keep its empty meta")
	}

	// A page of another make, with no meta, is served as it is.
	other, _, err := New(Options{
		File: screen, Current: func() poller.Snapshot { return picture }, Caller: &fakeCaller{},
		Origin: origin, Version: "v1", Logger: quiet(),
		Static: fstest.MapFS{"index.html": &fstest.MapFile{Data: []byte("<!doctype html><title>another page</title>")}},
	})
	if err != nil {
		t.Fatalf("the server of another page was not made: %v", err)
	}
	if got := get(t, other, "/").Body.String(); got != "<!doctype html><title>another page</title>" {
		t.Errorf("another page was changed: %q", got)
	}
}

func TestThePageFilesAreServedFresh(t *testing.T) {
	handler, _ := newScreen(t, screen, &picture, &fakeCaller{}, origin)
	cases := []struct{ path, kind string }{
		{"/static/app.css", "text/css; charset=utf-8"},
		{"/static/app.js", "text/javascript; charset=utf-8"},
	}
	for _, testCase := range cases {
		answer := get(t, handler, testCase.path)
		if answer.Code != http.StatusOK || answer.Header().Get("Content-Type") != testCase.kind {
			t.Errorf("%s: %d %q", testCase.path, answer.Code, answer.Header().Get("Content-Type"))
		}
		// The browser of a television stays open for days: never an old file.
		if answer.Header().Get("Cache-Control") != "no-cache" || answer.Header().Get("X-Content-Type-Options") != "nosniff" {
			t.Errorf("%s: %v", testCase.path, answer.Header())
		}
		if answer.Body.Len() == 0 {
			t.Errorf("%s is empty", testCase.path)
		}
	}
	if got := get(t, handler, "/static/font.ttf").Code; got != http.StatusNotFound {
		t.Errorf("a font nobody gave: %d", got)
	}
	if got := get(t, handler, "/static/index.html").Code; got != http.StatusNotFound {
		t.Errorf("the page under /static: %d", got)
	}
}

func TestTheFontIsServedFromThePackage(t *testing.T) {
	font := filepath.Join(t.TempDir(), "font.ttf")
	if err := os.WriteFile(font, []byte("\x00\x01\x00\x00a font"), 0o600); err != nil {
		t.Fatalf("writing the font: %v", err)
	}
	handler, _, err := New(Options{
		File: screen, Current: func() poller.Snapshot { return picture }, Caller: &fakeCaller{},
		Static: page.Files, Font: font, Logger: quiet(),
	})
	if err != nil {
		t.Fatalf("the server was not made: %v", err)
	}
	answer := get(t, handler, "/static/font.ttf")
	if answer.Code != http.StatusOK || answer.Header().Get("Content-Type") != "font/ttf" || answer.Body.String() != "\x00\x01\x00\x00a font" {
		t.Errorf("the font: %d %q %d bytes", answer.Code, answer.Header().Get("Content-Type"), answer.Body.Len())
	}
	if !strings.Contains(answer.Header().Get("Cache-Control"), "max-age=86400") {
		t.Errorf("a font changes only with the package: %q", answer.Header().Get("Cache-Control"))
	}
	_, _, missing := New(Options{
		File: screen, Current: func() poller.Snapshot { return picture }, Caller: &fakeCaller{},
		Static: page.Files, Font: font + ".nowhere", Logger: quiet(),
	})
	if missing == nil || !strings.Contains(missing.Error(), "font file") {
		t.Errorf("a font that is not there: %v", missing)
	}
}

func TestHealthIsAlwaysFineAndReadinessFollowsHomeAssistant(t *testing.T) {
	waiting := poller.Snapshot{JSON: []byte(`{"title":"Home"}`), Ready: false}
	handler, _ := newScreen(t, screen, &waiting, &fakeCaller{}, origin)
	if answer := get(t, handler, "/healthz"); answer.Code != http.StatusOK || answer.Body.String() != "ok" {
		t.Errorf("health: %d %q", answer.Code, answer.Body.String())
	}
	answer := get(t, handler, "/readyz")
	if answer.Code != http.StatusServiceUnavailable || !strings.Contains(answer.Body.String(), "Home Assistant is not answering") {
		t.Errorf("not ready: %d %q", answer.Code, answer.Body.String())
	}
	waiting = picture
	if answer = get(t, handler, "/readyz"); answer.Code != http.StatusOK || answer.Body.String() != "ok" {
		t.Errorf("ready: %d %q", answer.Code, answer.Body.String())
	}
	if answer.Header().Get("Cache-Control") != "no-store" {
		t.Errorf("a readiness that may be cached: %v", answer.Header())
	}
}

func TestTheSnapshotRoute(t *testing.T) {
	empty := poller.Snapshot{}
	handler, _ := newScreen(t, screen, &empty, &fakeCaller{}, origin)
	answer := get(t, handler, "/api/snapshot")
	if answer.Code != http.StatusServiceUnavailable || !strings.Contains(answer.Body.String(), "There is no picture of home yet.") {
		t.Errorf("without a picture: %d %q", answer.Code, answer.Body.String())
	}
	empty = picture
	answer = get(t, handler, "/api/snapshot")
	if answer.Code != http.StatusOK || answer.Body.String() != `{"title":"Home"}` || answer.Header().Get("Cache-Control") != "no-store" {
		t.Errorf("with a picture: %d %q %q", answer.Code, answer.Body.String(), answer.Header().Get("Cache-Type"))
	}
}

func TestTheStreamSendsTheCurrentPictureAndEveryNewOne(t *testing.T) {
	current := poller.Snapshot{JSON: []byte(`{"title":"Home","n":1}`), Ready: true, Version: 1}
	handler, server := newScreen(t, screen, &current, &fakeCaller{}, origin)
	site := httptest.NewServer(handler)
	defer site.Close()

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, site.URL+"/events", nil)
	if err != nil {
		t.Fatalf("the request: %v", err)
	}
	response, err := http.DefaultClient.Do(request)
	if err != nil {
		t.Fatalf("the stream: %v", err)
	}
	defer func() { _ = response.Body.Close() }()
	if response.StatusCode != http.StatusOK || !strings.HasPrefix(response.Header.Get("Content-Type"), "text/event-stream") {
		t.Fatalf("the stream: %d %q", response.StatusCode, response.Header.Get("Content-Type"))
	}
	reader := bufio.NewReader(response.Body)
	next := func() (string, string) {
		event, _ := reader.ReadString('\n')
		data, _ := reader.ReadString('\n')
		_, _ = reader.ReadString('\n')
		return strings.TrimSpace(event), strings.TrimSpace(data)
	}
	if event, data := next(); event != "event: snapshot" || data != `data: {"title":"Home","n":1}` {
		t.Fatalf("the first picture: %q %q", event, data)
	}
	// One reader counts as one open stream.
	if metrics := get(t, handler, "/metrics").Body.String(); !strings.Contains(metrics, "television_dashboard_clients 1") {
		t.Errorf("the open stream is not counted: %s", metrics)
	}
	current = poller.Snapshot{JSON: []byte(`{"title":"Home","n":2}`), Ready: true, Version: 2}
	server.Publish(current)
	if event, data := next(); event != "event: snapshot" || data != `data: {"title":"Home","n":2}` {
		t.Fatalf("the next picture: %q %q", event, data)
	}
	cancel()
}

func TestAStreamNobodyCanFlushIsRefused(t *testing.T) {
	// A recorder of a kind that cannot flush stands in for a server without
	// streaming; the handler says so instead of hanging.
	server := &Server{current: func() poller.Snapshot { return picture }, logger: quiet(), hub: hub{sinks: map[chan []byte]struct{}{}}}
	stiff := &stiffWriter{header: http.Header{}}
	server.events(stiff, httptest.NewRequest(http.MethodGet, "/events", nil))
	if stiff.status != http.StatusInternalServerError || !strings.Contains(stiff.body, "streaming is not possible here") {
		t.Errorf("status %d, body %q", stiff.status, stiff.body)
	}
}

type stiffWriter struct {
	header http.Header
	status int
	body   string
}

func (w *stiffWriter) Header() http.Header           { return w.header }
func (w *stiffWriter) Write(raw []byte) (int, error) { w.body += string(raw); return len(raw), nil }
func (w *stiffWriter) WriteHeader(status int)        { w.status = status }

func TestButtonsDoOnlyWhatTheLayoutAllows(t *testing.T) {
	cases := []struct {
		name       string
		file       layout.Layout
		path       string
		origin     string
		dropOrigin bool
		kind       string
		body       string
		wantStatus int
		wantAnswer string
		wantCalls  []call
	}{
		{
			name: "a toggle of the screen", path: "/api/toggle",
			origin: origin, kind: "application/json", body: `{"entity":"switch.monitor"}`,
			wantStatus: http.StatusOK, wantAnswer: `{"ok": true}`,
			wantCalls: []call{{"homeassistant", "toggle", map[string]any{"entity_id": "switch.monitor"}}},
		},
		{
			name: "a switch that is not on the screen", file: screen, path: "/api/toggle",
			origin: origin, kind: "application/json", body: `{"entity":"switch.other"}`,
			wantStatus: http.StatusForbidden, wantAnswer: "That switch is not on this screen.",
		},
		{
			name: "a script the page may name as a toggle", path: "/api/toggle",
			origin: origin, kind: "application/json", body: `{"entity":"script.sleep_now"}`,
			wantStatus: http.StatusForbidden, wantAnswer: "That switch is not on this screen.",
		},
		{
			name: "a script of the screen", path: "/api/script",
			origin: origin, kind: "application/json", body: `{"entity":"script.sleep_now"}`,
			wantStatus: http.StatusOK, wantCalls: []call{{"script", "sleep_now", nil}},
		},
		{
			name: "a script that is not on the screen", path: "/api/script",
			origin: origin, kind: "application/json", body: `{"entity":"script.other"}`,
			wantStatus: http.StatusForbidden, wantAnswer: "That script is not on this screen.",
		},
		{
			name: "the announcement", path: "/api/announce",
			origin: origin, kind: "application/json", body: `{"message":"  Dinner in ten minutes.  "}`,
			wantStatus: http.StatusOK, wantCalls: []call{{"script", "announce", map[string]any{"message": "Dinner in ten minutes."}}},
		},
		{
			name: "an announcement without words", path: "/api/announce",
			origin: origin, kind: "application/json", body: `{"message":"   "}`,
			wantStatus: http.StatusBadRequest, wantAnswer: "The text has 1 to 500 characters.",
		},
		{
			name: "an announcement that is too long", path: "/api/announce",
			origin: origin, kind: "application/json", body: `{"message":"` + strings.Repeat("a", 501) + `"}`,
			wantStatus: http.StatusBadRequest, wantAnswer: "The text has 1 to 500 characters.",
		},
		{
			name: "an announcement with exactly five hundred characters", path: "/api/announce",
			origin: origin, kind: "application/json", body: `{"message":"` + strings.Repeat("a", 500) + `"}`,
			wantStatus: http.StatusOK, wantCalls: []call{{"script", "announce", map[string]any{"message": strings.Repeat("a", 500)}}},
		},
		{
			name: "a screen that speaks through no speaker", file: layout.Layout{Groups: screen.Groups}, path: "/api/announce",
			origin: origin, kind: "application/json", body: `{"message":"Hello"}`,
			wantStatus: http.StatusNotFound, wantAnswer: "This screen speaks through no speaker.",
		},
		{
			name: "a media button", path: "/api/media",
			origin: origin, kind: "application/json", body: `{"action":"volume_up"}`,
			wantStatus: http.StatusOK, wantCalls: []call{{"media_player", "volume_up", map[string]any{"entity_id": "media_player.television"}}},
		},
		{
			name: "a media service the screen has no button for", path: "/api/media",
			origin: origin, kind: "application/json", body: `{"action":"volume_set"}`,
			wantStatus: http.StatusForbidden, wantAnswer: "The media buttons of this screen do not do that.",
		},
		{
			name: "a media button on a screen without a player", file: layout.Layout{Groups: screen.Groups}, path: "/api/media",
			origin: origin, kind: "application/json", body: `{"action":"volume_up"}`,
			wantStatus: http.StatusForbidden, wantAnswer: "The media buttons of this screen do not do that.",
		},
		{
			name: "a button from another page", path: "/api/toggle",
			origin: "https://evil.example", kind: "application/json", body: `{"entity":"switch.monitor"}`,
			wantStatus: http.StatusForbidden, wantAnswer: "Only the page of this screen may press its buttons.",
		},
		{
			name: "a button with no origin at all", path: "/api/toggle",
			origin: origin, dropOrigin: true, kind: "application/json", body: `{"entity":"switch.monitor"}`,
			wantStatus: http.StatusForbidden, wantAnswer: "Only the page of this screen may press its buttons.",
		},
		{
			name: "a button that sends a form", path: "/api/toggle",
			origin: origin, kind: "application/x-www-form-urlencoded", body: `entity=switch.monitor`,
			wantStatus: http.StatusUnsupportedMediaType, wantAnswer: "A button sends JSON.",
		},
		{
			name: "a body that is not JSON", path: "/api/toggle",
			origin: origin, kind: "application/json", body: `<entity>switch.monitor</entity>`,
			wantStatus: http.StatusBadRequest, wantAnswer: "The request is not a JSON object this screen understands.",
		},
		{
			name: "a body that is an array", path: "/api/toggle",
			origin: origin, kind: "application/json", body: `["switch.monitor"]`,
			wantStatus: http.StatusBadRequest, wantAnswer: "The request is not a JSON object this screen understands.",
		},
		{
			name: "a body that is too long", path: "/api/announce",
			origin: origin, kind: "application/json", body: `{"message":"` + strings.Repeat("a", 9000) + `"}`,
			wantStatus: http.StatusBadRequest, wantAnswer: "The request is not a JSON object this screen understands.",
		},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			file := testCase.file
			if len(file.Groups) == 0 {
				file = screen
			}
			caller := &fakeCaller{}
			handler, _ := newScreen(t, file, &picture, caller, origin)
			request := httptest.NewRequest(http.MethodPost, testCase.path, strings.NewReader(testCase.body))
			request.Header.Set("Origin", testCase.origin)
			request.Header.Set("Content-Type", testCase.kind)
			if testCase.dropOrigin {
				request.Header.Del("Origin")
			}
			recorder := httptest.NewRecorder()
			handler.ServeHTTP(recorder, request)
			if recorder.Code != testCase.wantStatus {
				t.Fatalf("status %d, wanted %d: %s", recorder.Code, testCase.wantStatus, recorder.Body.String())
			}
			if testCase.wantAnswer != "" && !strings.Contains(recorder.Body.String(), testCase.wantAnswer) {
				t.Errorf("answer %q, wanted it to say %q", recorder.Body.String(), testCase.wantAnswer)
			}
			if len(caller.calls) != len(testCase.wantCalls) {
				t.Fatalf("Home Assistant was called %+v, wanted %+v", caller.calls, testCase.wantCalls)
			}
			for index, wanted := range testCase.wantCalls {
				if caller.calls[index].domain != wanted.domain || caller.calls[index].service != wanted.service {
					t.Errorf("call %d: %s.%s, wanted %s.%s", index, caller.calls[index].domain, caller.calls[index].service, wanted.domain, wanted.service)
				}
				if len(wanted.data) == 0 {
					if len(caller.calls[index].data) != 0 {
						t.Errorf("call %d carried data: %v", index, caller.calls[index].data)
					}
					continue
				}
				for name, value := range wanted.data {
					if caller.calls[index].data[name] != value {
						t.Errorf("call %d: %s is %v, wanted %v", index, name, caller.calls[index].data[name], value)
					}
				}
			}
		})
	}
}

func TestAScreenThatNamesNoOriginTakesButtonsFromAnywhere(t *testing.T) {
	caller := &fakeCaller{}
	handler, _ := newScreen(t, screen, &picture, caller, "")
	request := httptest.NewRequest(http.MethodPost, "/api/toggle", strings.NewReader(`{"entity":"switch.monitor"}`))
	request.Header.Set("Content-Type", "application/json")
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, request)
	if recorder.Code != http.StatusOK || len(caller.calls) != 1 {
		t.Errorf("status %d, calls %+v", recorder.Code, caller.calls)
	}
}

func TestAHomeAssistantThatRefusesMakesTheButtonSaySo(t *testing.T) {
	caller := &fakeCaller{err: errors.New("connection refused")}
	handler, _ := newScreen(t, screen, &picture, caller, origin)
	bodies := map[string]string{
		"/api/toggle":   `{"entity":"switch.monitor"}`,
		"/api/script":   `{"entity":"script.sleep_now"}`,
		"/api/announce": `{"message":"Hello"}`,
		"/api/media":    `{"action":"volume_up"}`,
	}
	for _, path := range []string{"/api/toggle", "/api/script", "/api/announce", "/api/media"} {
		request := httptest.NewRequest(http.MethodPost, path, strings.NewReader(bodies[path]))
		request.Header.Set("Origin", origin)
		request.Header.Set("Content-Type", "application/json")
		recorder := httptest.NewRecorder()
		handler.ServeHTTP(recorder, request)
		if recorder.Code != http.StatusBadGateway || !strings.Contains(recorder.Body.String(), "Home Assistant did not take the order.") {
			t.Errorf("%s: %d %q", path, recorder.Code, recorder.Body.String())
		}
	}
}

func TestMetricsCountTheButtons(t *testing.T) {
	caller := &fakeCaller{}
	handler, _ := newScreen(t, screen, &picture, caller, origin)
	press := func(path, body string) {
		request := httptest.NewRequest(http.MethodPost, path, strings.NewReader(body))
		request.Header.Set("Origin", origin)
		request.Header.Set("Content-Type", "application/json")
		handler.ServeHTTP(httptest.NewRecorder(), request)
	}
	press("/api/toggle", `{"entity":"switch.monitor"}`)
	press("/api/toggle", `{"entity":"switch.other"}`)
	press("/api/script", `{"entity":"script.sleep_now"}`)
	press("/api/media", `{"action":"volume_set"}`)
	caller.err = errors.New("connection refused")
	press("/api/media", `{"action":"volume_up"}`)
	press("/api/toggle", "not json")

	metrics := get(t, handler, "/metrics")
	if metrics.Header().Get("Content-Type") != "text/plain; version=0.0.4; charset=utf-8" {
		t.Errorf("content type: %q", metrics.Header().Get("Content-Type"))
	}
	text := metrics.Body.String()
	for _, line := range []string{
		"television_dashboard_ready 1",
		"television_dashboard_snapshot_version 3",
		"television_dashboard_clients 0",
		`television_dashboard_actions_total{outcome="ok"} 2`,
		`television_dashboard_actions_total{outcome="refused"} 3`,
		`television_dashboard_actions_total{outcome="failed"} 1`,
		"# TYPE television_dashboard_actions_total counter",
	} {
		if !strings.Contains(text, line+"\n") {
			t.Errorf("the metrics have no line %q:\n%s", line, text)
		}
	}
	waiting := poller.Snapshot{}
	server := &Server{current: func() poller.Snapshot { return waiting }, counters: counters{actions: map[string]int{}}}
	recorder := httptest.NewRecorder()
	server.metrics(recorder, nil)
	if !strings.Contains(recorder.Body.String(), "television_dashboard_ready 0\n") || !strings.Contains(recorder.Body.String(), `television_dashboard_actions_total{outcome="ok"} 0`) {
		t.Errorf("a server without any button:\n%s", recorder.Body.String())
	}
}

// The page on the set holds its stream for hours. A stop of the service is
// what ends it: without that, shutting down waits out its deadline on the
// open stream (2026-12-22: exit 1 at every stop that found the page open).
func TestAStreamEndsWhenTheServiceIsToldToStop(t *testing.T) {
	current := picture
	stop := make(chan struct{})
	handler, _, err := New(Options{
		File:    screen,
		Current: func() poller.Snapshot { return current },
		Caller:  &fakeCaller{},
		Origin:  origin,
		Static:  page.Files,
		Logger:  quiet(),
		Stop:    stop,
	})
	if err != nil {
		t.Fatalf("the server was not made: %v", err)
	}
	site := httptest.NewServer(handler)
	defer site.Close()

	response, err := http.Get(site.URL + "/events")
	if err != nil {
		t.Fatalf("the stream: %v", err)
	}
	defer func() { _ = response.Body.Close() }()
	reader := bufio.NewReader(response.Body)
	if event, _ := reader.ReadString('\n'); !strings.HasPrefix(event, "event: snapshot") {
		t.Fatalf("the first picture: %q", event)
	}
	ended := make(chan error, 1)
	go func() {
		_, err := io.ReadAll(reader)
		ended <- err
	}()
	// Until the stop is told, the stream stays open: its end below is the
	// stop's doing.
	select {
	case err := <-ended:
		t.Fatalf("the stream ended before the stop: %v", err)
	case <-time.After(300 * time.Millisecond):
	}
	close(stop)
	select {
	case err := <-ended:
		if err != nil {
			t.Errorf("the stream ended with %v", err)
		}
	case <-time.After(3 * time.Second):
		t.Fatalf("the stream is open three seconds after the stop")
	}
	if metrics := get(t, handler, "/metrics").Body.String(); !strings.Contains(metrics, "television_dashboard_clients 0") {
		t.Errorf("the ended stream is still counted: %s", metrics)
	}
}
