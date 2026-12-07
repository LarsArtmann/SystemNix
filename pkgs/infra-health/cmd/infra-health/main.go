package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"log/slog"
	"net"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"syscall"
	"time"

	"github.com/larsartmann/systemnix/infra-health/internal/server"
)

type targetList []string

func (t *targetList) String() string {
	return strings.Join(*t, ",")
}

func (t *targetList) Set(value string) error {
	if strings.TrimSpace(value) == "" {
		return errors.New("target must not be empty")
	}
	*t = append(*t, value)
	return nil
}

type config struct {
	listen      string
	postgres    targetList
	redis       targetList
	timeout     time.Duration
	logEncoding string
}

func parseConfig(arguments []string, output *os.File) (config, error) {
	parsed := config{}
	flags := flag.NewFlagSet("infra-health", flag.ContinueOnError)
	flags.SetOutput(output)
	flags.StringVar(&parsed.listen, "listen", "", "host:port to serve on (required)")
	flags.Var(&parsed.postgres, "postgres", "PostgreSQL host:port to probe (repeatable)")
	flags.Var(&parsed.redis, "redis", "Redis host:port or unix socket path to probe (repeatable)")
	flags.DurationVar(&parsed.timeout, "timeout", 3*time.Second, "per-request probe budget")
	flags.StringVar(&parsed.logEncoding, "log-format", "text", "log encoding: text or json")
	if err := flags.Parse(arguments); err != nil {
		return parsed, err
	}
	if parsed.listen == "" {
		return parsed, errors.New("-listen is required")
	}
	if parsed.logEncoding != "text" && parsed.logEncoding != "json" {
		return parsed, errors.New("-log-format must be text or json")
	}
	return parsed, nil
}

func newLogger(encoding string) *slog.Logger {
	handlerOptions := &slog.HandlerOptions{Level: slog.LevelInfo}
	if encoding == "json" {
		return slog.New(slog.NewJSONHandler(os.Stderr, handlerOptions))
	}
	return slog.New(slog.NewTextHandler(os.Stderr, handlerOptions))
}

func run(arguments []string, output *os.File) error {
	parsed, err := parseConfig(arguments, output)
	if err != nil {
		return err
	}
	logger := newLogger(parsed.logEncoding)
	httpServer := &http.Server{
		Addr:              parsed.listen,
		Handler:           server.New(server.Config{Postgres: parsed.postgres, Redis: parsed.redis, ProbeTimeout: parsed.timeout}),
		ReadHeaderTimeout: 5 * time.Second,
	}
	listener, err := net.Listen("tcp", parsed.listen)
	if err != nil {
		return fmt.Errorf("listen on %s: %w", parsed.listen, err)
	}
	logger.Info("listening", "addr", parsed.listen, "postgres", parsed.postgres.String(), "redis", parsed.redis.String())
	finished := make(chan error, 1)
	go func() { finished <- httpServer.Serve(listener) }()
	signals := make(chan os.Signal, 1)
	signal.Notify(signals, syscall.SIGINT, syscall.SIGTERM)
	select {
	case err := <-finished:
		return err
	case received := <-signals:
		logger.Info("shutting down", "signal", received.String())
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	return httpServer.Shutdown(ctx)
}

func main() {
	if err := run(os.Args[1:], os.Stderr); err != nil && !errors.Is(err, http.ErrServerClosed) {
		fmt.Fprintln(os.Stderr, "infra-health:", err)
		os.Exit(1)
	}
}
