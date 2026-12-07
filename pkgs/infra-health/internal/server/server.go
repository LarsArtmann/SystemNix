package server

import (
	"context"
	"fmt"
	"net/http"
	"strings"
	"time"

	"github.com/larsartmann/systemnix/infra-health/internal/probe"
)

type Config struct {
	Postgres       []string
	Redis          []string
	ProbeTimeout   time.Duration
	Now            func() time.Time
}

func targets(kind string, addresses []string) []probe.Target {
	result := make([]probe.Target, 0, len(addresses))
	for _, address := range addresses {
		result = append(result, probe.Target{Kind: kind, Address: address})
	}
	return result
}

func New(config Config) http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /postgres", func(writer http.ResponseWriter, request *http.Request) {
		respond(writer, request, targets("postgres", config.Postgres), config.ProbeTimeout)
	})
	mux.HandleFunc("GET /redis", func(writer http.ResponseWriter, request *http.Request) {
		respond(writer, request, targets("redis", config.Redis), config.ProbeTimeout)
	})
	mux.HandleFunc("GET /{$}", func(writer http.ResponseWriter, request *http.Request) {
		respond(
			writer,
			request,
			append(targets("postgres", config.Postgres), targets("redis", config.Redis)...),
			config.ProbeTimeout,
		)
	})
	mux.HandleFunc("GET /healthz", func(writer http.ResponseWriter, _ *http.Request) {
		writer.Header().Set("Content-Type", "text/plain; charset=utf-8")
		writer.WriteHeader(http.StatusOK)
		_, _ = fmt.Fprintln(writer, "ok")
	})
	return mux
}

func respond(writer http.ResponseWriter, request *http.Request, targets []probe.Target, timeout time.Duration) {
	ctx, cancel := context.WithTimeout(request.Context(), timeout)
	defer cancel()
	outcomes := probe.RunAll(ctx, targets)
	failures := make([]string, 0)
	for _, outcome := range outcomes {
		if outcome.Err != nil {
			failures = append(failures, fmt.Sprintf("%s: %v", outcome.Target, outcome.Err))
		}
	}
	writer.Header().Set("Content-Type", "text/plain; charset=utf-8")
	writer.Header().Set("Cache-Control", "no-store")
	if len(failures) == 0 {
		writer.WriteHeader(http.StatusOK)
		_, _ = fmt.Fprintln(writer, "ok")
		return
	}
	writer.WriteHeader(http.StatusServiceUnavailable)
	_, _ = fmt.Fprint(writer, strings.Join(failures, "\n")+"\n")
}
