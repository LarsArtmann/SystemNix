// Command television-dashboard serves the screen of the owner's television
// at tv.<domain>: the time, the weather at home, what Home Assistant knows,
// the AI agents at work and a few buttons. It reads Home Assistant with a
// long-lived token and speaks to nothing else on the network; the forecast
// comes from Open-Meteo, which needs no key, and the block about the AI
// agents reads two admin planes of this host that need none either: the
// meter's live table and the quota board.
//
// Everything the screen shows and may switch is one file (the layout,
// rendered by Nix). The service itself decides nothing about the home.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"sync"
	"syscall"
	"time"

	// The time zone of home by name, wherever the service runs: the zone
	// database travels inside the binary.
	_ "time/tzdata"

	"github.com/larsartmann/systemnix/television-dashboard/internal/aimeter"
	"github.com/larsartmann/systemnix/television-dashboard/internal/homeassistant"
	"github.com/larsartmann/systemnix/television-dashboard/internal/layout"
	"github.com/larsartmann/systemnix/television-dashboard/internal/page"
	"github.com/larsartmann/systemnix/television-dashboard/internal/poller"
	"github.com/larsartmann/systemnix/television-dashboard/internal/quotaboard"
	"github.com/larsartmann/systemnix/television-dashboard/internal/server"
	"github.com/larsartmann/systemnix/television-dashboard/internal/weather"
)

// shutdownTimeout is how long a stop waits for the last connection to end
// by itself; the unit gives the stop ninety seconds.
const shutdownTimeout = 5 * time.Second

type settings struct {
	listen       string
	assistant    string
	tokenFile    string
	layoutFile   string
	origin       string
	weatherURL   string
	meterURL     string
	boardURL     string
	fontFile     string
	poll         time.Duration
	weatherEvery time.Duration
	quotasEvery  time.Duration
	timeout      time.Duration
	logFormat    string
	checkConfig  bool
}

func main() {
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, "television-dashboard:", err)
		os.Exit(1)
	}
}

// parse reads the command line; the usage and a wrong flag go to output.
func parse(arguments []string, output io.Writer) (settings, error) {
	var s settings
	flags := flag.NewFlagSet("television-dashboard", flag.ContinueOnError)
	flags.SetOutput(output)
	flags.StringVar(&s.listen, "listen", "", "address to serve on, for example 127.0.0.1:8124 (required)")
	flags.StringVar(&s.assistant, "home-assistant", "", "address of Home Assistant, for example http://127.0.0.1:8117 (required)")
	flags.StringVar(&s.tokenFile, "token-file", "", "file holding Home Assistant's long-lived access token (required)")
	flags.StringVar(&s.layoutFile, "layout", "", "the layout file: what the screen shows and may switch (required)")
	flags.StringVar(&s.origin, "origin", "", "the one origin the page is served from, for example https://tv.example: a button's request with another or no Origin header is refused")
	flags.StringVar(&s.weatherURL, "weather-url", weather.DefaultAddress, "address of the Open-Meteo forecast; empty shows no weather")
	flags.StringVar(&s.meterURL, "ai-meter", "", "address of the AI meter's admin plane, for example http://127.0.0.1:8108 (required when the layout has a block about the AI agents)")
	flags.StringVar(&s.boardURL, "quotaboard", "", "address of the quota board, for example http://127.0.0.1:8791 (required when that block names quota windows)")
	flags.StringVar(&s.fontFile, "font-file", "", "a font file served to the page as /static/font.ttf")
	flags.DurationVar(&s.poll, "poll", 2*time.Second, "how often Home Assistant is asked")
	flags.DurationVar(&s.weatherEvery, "weather-every", 15*time.Minute, "how often the forecast is asked")
	flags.DurationVar(&s.quotasEvery, "quotas-every", 30*time.Second, "how often the quota board is asked (the AI meter is asked at every poll)")
	flags.DurationVar(&s.timeout, "timeout", 5*time.Second, "budget of one request to Home Assistant, the forecast, the AI meter or the quota board")
	flags.StringVar(&s.logFormat, "log-format", "text", "text or json")
	flags.BoolVar(&s.checkConfig, "check-config", false, "check the layout file and exit")
	if err := flags.Parse(arguments); err != nil {
		return settings{}, err
	}
	if flags.NArg() > 0 {
		return settings{}, fmt.Errorf("not an option: %s (run with -h for the usage)", flags.Arg(0))
	}
	return s, nil
}

func run(arguments []string) error {
	s, err := parse(arguments, os.Stderr)
	if err != nil {
		// -h printed the usage: that is what was asked for.
		if errors.Is(err, flag.ErrHelp) {
			return nil
		}
		return err
	}
	logger, err := newLogger(s.logFormat)
	if err != nil {
		return err
	}
	if s.layoutFile == "" {
		return errors.New("-layout is required")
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
	for _, required := range []struct {
		name  string
		value string
	}{
		{"listen", s.listen},
		{"home-assistant", s.assistant},
		{"token-file", s.tokenFile},
	} {
		if required.value == "" {
			missing = append(missing, required.name)
		}
	}
	if len(missing) > 0 {
		return fmt.Errorf("-%s is required", strings.Join(missing, " -"))
	}
	if s.poll <= 0 || s.timeout <= 0 || s.weatherEvery <= 0 || s.quotasEvery <= 0 {
		return errors.New("-poll, -timeout, -weather-every and -quotas-every must be longer than zero")
	}
	// The block about the AI agents says at start what it needs: a meter
	// to count the agents, and a quota board for every window it names.
	if file.AI != nil {
		if s.meterURL == "" {
			return errors.New("-ai-meter is required: the layout has a block about the AI agents")
		}
		for _, provider := range file.AI.Providers {
			if len(provider.Windows) > 0 && s.boardURL == "" {
				return errors.New("-quotaboard is required: the block about the AI agents names quota windows")
			}
		}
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
	sources := poller.Sources{Assistant: assistant, Forecast: forecaster}
	if file.AI != nil {
		meter, err := aimeter.New(s.meterURL, nil)
		if err != nil {
			return err
		}
		sources.Meter = meter
		if s.boardURL != "" {
			board, err := quotaboard.New(s.boardURL, nil)
			if err != nil {
				return err
			}
			sources.Board = board
		}
	}
	tracker := poller.New(sources, file, poller.Cadence{
		States:        s.poll,
		Configuration: 12 * time.Hour,
		Weather:       s.weatherEvery,
		Quotas:        s.quotasEvery,
		Timeout:       s.timeout,
	}, logger)
	// A signal stops the service: the poller ends on it, and so does every
	// event stream a page holds.
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	handler, screen, err := server.New(server.Options{
		File:    file,
		Current: tracker.Current,
		Caller:  assistant,
		Origin:  s.origin,
		Font:    s.fontFile,
		Static:  page.Files,
		Stop:    ctx.Done(),
		Logger:  logger,
	})
	if err != nil {
		return err
	}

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
	serving := make(chan error, 1)
	go func() {
		logger.Info("listening", "address", s.listen, "home_assistant", s.assistant, "weather", forecaster != nil, "ai_meter", sources.Meter != nil, "quotaboard", sources.Board != nil, "origin", s.origin)
		serving <- httpServer.ListenAndServe()
	}()
	select {
	case err := <-serving:
		if !errors.Is(err, http.ErrServerClosed) {
			return fmt.Errorf("serving: %w", err)
		}
	case <-ctx.Done():
	}
	logger.Info("shutting down")
	shutdown, cancel := context.WithTimeout(context.Background(), shutdownTimeout)
	defer cancel()
	// The streams ended at the stop. A connection that is still open when
	// the deadline passes is closed, not waited for: a stop that was asked
	// for is not a failure of the service.
	if err := httpServer.Shutdown(shutdown); err != nil {
		logger.Warn("connections were still open at the end of the stop's deadline; closing them", "after", shutdownTimeout.String(), "err", err)
		_ = httpServer.Close()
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
