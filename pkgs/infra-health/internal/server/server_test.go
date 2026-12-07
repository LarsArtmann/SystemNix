package server

import (
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func get(t *testing.T, handler http.Handler, path string) (int, string) {
	t.Helper()
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, httptest.NewRequest(http.MethodGet, path, nil))
	body, err := io.ReadAll(recorder.Body)
	if err != nil {
		t.Fatalf("read body: %v", err)
	}
	return recorder.Code, string(body)
}

func TestRoutes(t *testing.T) {
	healthyRedis := fakeRedis(t, "+PONG\r\n")
	healthyPostgres := fakePostgres(t)
	handler := New(Config{
		Postgres:     []string{healthyPostgres},
		Redis:        []string{healthyRedis},
		ProbeTimeout: 2 * time.Second,
	})
	cases := []struct {
		path       string
		wantStatus int
		wantBody   string
	}{
		{"/healthz", http.StatusOK, "ok\n"},
		{"/postgres", http.StatusOK, "ok\n"},
		{"/redis", http.StatusOK, "ok\n"},
		{"/", http.StatusOK, "ok\n"},
		{"/other", http.StatusNotFound, "404 page not found\n"},
	}
	for _, testCase := range cases {
		t.Run(testCase.path, func(t *testing.T) {
			status, body := get(t, handler, testCase.path)
			if status != testCase.wantStatus || body != testCase.wantBody {
				t.Fatalf("got %d %q, want %d %q", status, body, testCase.wantStatus, testCase.wantBody)
			}
		})
	}
}

func TestRoutesReportFailures(t *testing.T) {
	handler := New(Config{
		Postgres:     []string{closedAddress(t)},
		Redis:        []string{closedAddress(t), fakeRedis(t, "+PONG\r\n")},
		ProbeTimeout: 2 * time.Second,
	})
	for _, path := range []string{"/", "/postgres", "/redis"} {
		t.Run(path, func(t *testing.T) {
			status, body := get(t, handler, path)
			if status != http.StatusServiceUnavailable {
				t.Fatalf("got %d %q, want 503", status, body)
			}
			if path == "/redis" && strings.Count(body, "\n") != 1 {
				t.Fatalf("expected exactly the one failing redis target in %q", body)
			}
			if path == "/postgres" && !strings.HasPrefix(body, "postgres://") {
				t.Fatalf("expected the postgres target in %q", body)
			}
			if path == "/" && strings.Count(body, "\n") != 2 {
				t.Fatalf("expected both failures in %q", body)
			}
		})
	}
}

func TestNoTargetsIsHealthy(t *testing.T) {
	handler := New(Config{ProbeTimeout: time.Second})
	for _, path := range []string{"/", "/postgres", "/redis"} {
		if status, body := get(t, handler, path); status != http.StatusOK || body != "ok\n" {
			t.Fatalf("%s: got %d %q", path, status, body)
		}
	}
}

func TestPostOnly(t *testing.T) {
	handler := New(Config{ProbeTimeout: time.Second})
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, httptest.NewRequest(http.MethodPost, "/redis", nil))
	if recorder.Code != http.StatusMethodNotAllowed {
		t.Fatalf("got %d, want 405", recorder.Code)
	}
}
