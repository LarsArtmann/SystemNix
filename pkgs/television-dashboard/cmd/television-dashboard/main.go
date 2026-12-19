// Command television-dashboard serves the screen of the owner's television
// at tv.<domain>: the time, the weather at home, what Home Assistant knows,
// and a few buttons. It reads Home Assistant with a long-lived token and
// speaks to nothing else on the network; the forecast comes from
// Open-Meteo, which needs no key.
//
// Everything the screen shows and may switch is one file (the layout,
// rendered by Nix). The service itself decides nothing about the home.
package main

import (
	"context"
	"embed"
	"errors"
	"flag"
	"fmt"
	"io/fs"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/larsartmann/systemnix/television-dashboard/internal/homeassistant"
	"github.com/larsartmann/systemnix/television-dashboard/internal/layout"
	"github.com/larsartmann/systemnix/television-dashboard/internal/poller"
	"github.com/larsartmann/systemnix/television-dashboard/internal/server"
	"github.com/larsartmann/systemnix/television-dashboard/internal/weather"
)

//go:embed static/index.html static/app.css static/app.js
var embedded embed.FS

// The deadline of one request, over what the poller's cadence says.
const shutdownTimeout = 5 * time.Second

type settings struct {
	listen       string
	assistant    string
	tokenFile    string
	layoutFile   string
	origin       string
	weatherURL   string
	fontFile     string
	poll         time.Duration
	weatherEvery time.Duration
	timeout      time.Duration
	logFormat    string
	checkConfig  bool
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, "television-dashboard:", err)
		os.Exit(1)
	}
}

func run() error {
	var s settings
	flag.StringVar(&s.listen, "listen", "", "address to serve on, for example 127.0.0.1:8124 (required)")
	flag.StringVar(&s.assistant, "home-assistant", "", "address of Home Assistant, for example http://127.0.0.1:8117 (required)")
	flag.StringVar(&s.tokenFile, "token-file", "", "file holding Home Assistant's long-lived access token (required)")
	flag.StringVar(&s.layoutFile, "layout", "", "the layout file: what the screen shows and may switch (required)")
	flag.StringVar(&s.origin, "origin", "", "the one origin the page is served from, for example https://tv.example: a button's request with another or no Origin header is refused")
	flag.StringVar(&s.weatherURL, "weather-url", weather.DefaultAddress, "address of the Open-Meteo forecast; empty shows no weather")
	flag.StringVar(&s.fontFile, "font-file", "", "a font file served to the page as /static/font.ttf")
	flag.DurationVar(&s.poll, "poll", 2*time.Second, "how often Home Assistant is asked")
	flag.DurationVar(&s.weatherEvery, "weather-every", 15*time.Minute, "how often the forecast is asked")
	flag.DurationVar(&s.timeout, "timeout", 5*time.Second, "budget of one request to Home Assistant or the forecast")
	flag.StringVar(&s.logFormat, "log-format", "text", "text or json")
	flag.BoolVar(&s.checkConfig, "check-config", false, "check the layout file and exit")
	flag.Parse()

	logger, err := newLogger(s.logFormat)
	if err != nil {
		return err
	}
	file, err := layout.Load(s.layoutFile)
	if err != nil {
		return err
	}
	if s.checkConfig {
		fmt.Println("ok")
		return nil
	}
	missing := make([]string, 0, 3)
	for name, value := range map[string]string{
		"listen":         s.listen,
		"home-assistant": s.assistant,
		"token-file":     s.tokenFile,
	} {
		if value == "" {
			missing = append(missing, name)
		}
	}
	if len(missing) > 0 {
		return fmt.Errorf("-%s is required", strings.Join(missing, " -"))
	}
	if s.poll <= 0 || s.timeout <= 0 || s.weatherEvery <= 0 {
		return errors.New("-poll, -timeout and -weather-every must be longer than zero")
	}

	assistant, err := homeassistant.New(s.assistant, s.tokenFile, nil)
	if err != nil {
		return err
	}
	var forecaster poller.Forecaster
	if file.Weather && s.weatherURL != "" {
		service, err := weather.New(s.weatherURL, nil)
		if err != nil {
			return err
		}
		forecaster = service
	}
	static, err := fs.Sub(embedded, "static")
	if err != nil {
		return err
	}
	tracker := poller.New(assistant, forecaster, file, poller.Cadence{
		States:        s.poll,
		Configuration: 12 * time.Hour,
		Weather:       s.weatherEvery,
		Timeout:       s.timeout,
	}, logger)
	handler, screen, err := server.New(server.Options{
		File:    file,
		Current: tracker.Current,
		Caller:  assistant,
		Origin:  s.origin,
		Font:    s.fontFile,
		Static:  static,
		Logger:  logger,
	})
	if err != nil {
		return err
	}

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	var running sync.WaitGroup
	running.Add(1)
	go func() {
		defer running.Done()
		tracker.Run(ctx, screen.Publish)
	}()

	httpServer := &http.Server{
		Addr:              s.listen,
		Handler:           handler,
		ReadHeaderTimeout: 10 * time.Second,
		// No write timeout: an event stream stays open for hours.
		IdleTimeout: 2 * time.Minute,
		ErrorLog:    slog.NewLogLogger(logger.Handler(), slog.LevelWarn),
	}
	errors := make(chan error, 1)
	go func() {
		logger.Info("listening", "address", s.listen, "home_assistant", s.assistant, "weather", forecaster != nil, "origin", s.origin)
		errors <- httpServer.ListenAndServe()
	}()
	select {
	case err := <-errors:
		if !errors.Is(err, http.ErrServerClosed) {
			return fmt.Errorf("serving: %w", err)
		}
	case <-ctx.Done():
	}
	logger.Info("shutting down")
	shutdown, cancel := context.WithTimeout(context.Background(), shutdownTimeout)
	defer cancel()
	if err := httpServer.Shutdown(shutdown); err != nil {
		return fmt.Errorf("shutting down: %w", err)
	}
	running.Wait()
	return nil
}

func newLogger(format string) (*slog.Logger, error) {
	options := &slog.HandlerOptions{Level: slog.LevelInfo}
	switch format {
	case "text":
		return slog.New(slog.NewTextHandler(os.Stderr, options)), nil
	case "json":
		return slog.New(slog.NewJSONHandler(os.Stderr, options)), nil
	}
	return nil, fmt.Errorf("-log-format is text or json, not %q", format)
}
