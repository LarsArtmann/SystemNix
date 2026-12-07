// Package server exposes probe results as loopback HTTP routes. A route
// answers 200 with the body "ok" when every target behind it answered, and
// 503 with one line per failing target otherwise.
package server

import (
	"context"
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/larsartmann/systemnix/infra-health/internal/probe"
)

// Config lists the targets per protocol and the time budget of one request.
type Config struct {
	Postgres     []string
	Redis        []string
	ProbeTimeout time.Duration
}

// New returns the HTTP handler: GET /postgres, GET /redis, GET / (both) and
// GET /healthz (the bridge itself, no target probed).
func New(config Config) http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /postgres", func(writer http.ResponseWriter, request *http.Request) {
		respond(writer, request, config.ProbeTimeout, targets(probe.KindPostgreSQL, config.Postgres))
	})
	mux.HandleFunc("GET /redis", func(writer http.ResponseWriter, request *http.Request) {
		respond(writer, request, config.ProbeTimeout, targets(probe.KindRedis, config.Redis))
	})
	mux.HandleFunc("GET /{$}", func(writer http.ResponseWriter, request *http.Request) {
		all := append(
			targets(probe.KindPostgreSQL, config.Postgres),
			targets(probe.KindRedis, config.Redis)...,
		)
		respond(writer, request, config.ProbeTimeout, all)
	})
	mux.HandleFunc("GET /healthz", func(writer http.ResponseWriter, _ *http.Request) {
		prepare(writer)
		_, _ = fmt.Fprintln(writer, "ok")
	})
	return mux
}

func targets(kind probe.Kind, addresses []string) []probe.Target {
	result := make([]probe.Target, 0, len(addresses))
	for _, address := range addresses {
		result = append(result, probe.Target{Kind: kind, Address: address})
	}
	return result
}

// prepare sets the headers every route shares: plain text that no cache may
// keep, because the next request must reflect the targets as they are now.
func prepare(writer http.ResponseWriter) {
	writer.Header().Set("Content-Type", "text/plain; charset=utf-8")
	writer.Header().Set("Cache-Control", "no-store")
}

func respond(
	writer http.ResponseWriter,
	request *http.Request,
	timeout time.Duration,
	probed []probe.Target,
) {
	ctx, cancel := context.WithTimeout(request.Context(), timeout)
	defer cancel()
	failures := failingLines(probe.RunAll(ctx, probed))
	prepare(writer)
	if len(failures) == 0 {
		writer.WriteHeader(http.StatusOK)
		_, _ = fmt.Fprintln(writer, "ok")
		return
	}
	writer.WriteHeader(http.StatusServiceUnavailable)
	_, _ = fmt.Fprint(writer, strings.Join(failures, "\n")+"\n")
}

// failingLines renders one "target: error" line per failed outcome, in
// target order, so a reader learns which instance is down.
func failingLines(outcomes []probe.Outcome) []string {
	var failures []string
	for _, outcome := range outcomes {
		if outcome.Err != nil {
			failures = append(failures, fmt.Sprintf("%s: %v", outcome.Target, outcome.Err))
		}
	}
	return failures
}
