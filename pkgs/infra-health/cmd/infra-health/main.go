// Command infra-health is a loopback HTTP health bridge for infrastructure
// that speaks no HTTP (PostgreSQL, Redis): Gatus and the dashboard read its
// routes instead of guessing from a bare TCP connect.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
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

const (
	defaultProbeTimeout = 3 * time.Second
	readHeaderTimeout   = 5 * time.Second
	shutdownBudget      = 5 * time.Second
)

// targetList collects a repeatable command-line flag.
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

func parseConfig(arguments []string, output io.Writer) (config, error) {
	parsed := config{}
	flags := flag.NewFlagSet("infra-health", flag.ContinueOnError)
	flags.SetOutput(output)
	flags.StringVar(&parsed.listen, "listen", "", "host:port to serve on (required)")
	flags.Var(&parsed.postgres, "postgres", "PostgreSQL host:port to probe (repeatable)")
	flags.Var(&parsed.redis, "redis", "Redis host:port or unix socket path to probe (repeatable)")
	flags.DurationVar(&parsed.timeout, "timeout", defaultProbeTimeout, "per-request probe budget")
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

func newLogger(encoding string, output io.Writer) *slog.Logger {
	handlerOptions := &slog.HandlerOptions{Level: slog.LevelInfo}
	if encoding == "json" {
		return slog.New(slog.NewJSONHandler(output, handlerOptions))
	}
	return slog.New(slog.NewTextHandler(output, handlerOptions))
}

// run parses the command line and serves until ctx is cancelled.
func run(ctx context.Context, arguments []string, output io.Writer) error {
	parsed, err := parseConfig(arguments, output)
	if err != nil {
		return err
	}
	listener, err := net.Listen("tcp", parsed.listen)
	if err != nil {
		return fmt.Errorf("listen on %s: %w", parsed.listen, err)
	}
	return serve(ctx, listener, parsed, newLogger(parsed.logEncoding, os.Stderr))
}

// serve answers on listener until ctx is cancelled, then stops accepting
// and gives in-flight requests shutdownBudget to finish.
func serve(ctx context.Context, listener net.Listener, parsed config, logger *slog.Logger) error {
	httpServer := &http.Server{
		Handler: server.New(server.Config{
			Postgres:     parsed.postgres,
			Redis:        parsed.redis,
			ProbeTimeout: parsed.timeout,
		}),
		ReadHeaderTimeout: readHeaderTimeout,
	}
	logger.Info("listening",
		"addr", listener.Addr().String(),
		"postgres", parsed.postgres.String(),
		"redis", parsed.redis.String())
	finished := make(chan error, 1)
	go func() { finished <- httpServer.Serve(listener) }()
	select {
	case err := <-finished:
		return err
	case <-ctx.Done():
		logger.Info("shutting down", "reason", ctx.Err().Error())
	}
	shutdownCtx, cancel := context.WithTimeout(context.Background(), shutdownBudget)
	defer cancel()
	return httpServer.Shutdown(shutdownCtx)
}

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()
	// A second signal after the first falls through to Go's default
	// handling and ends the process at once instead of waiting for the
	// shutdown budget.
	go func() {
		<-ctx.Done()
		stop()
	}()
	if err := run(ctx, os.Args[1:], os.Stderr); err != nil && !errors.Is(err, http.ErrServerClosed) {
		fmt.Fprintln(os.Stderr, "infra-health:", err)
		os.Exit(1)
	}
}
