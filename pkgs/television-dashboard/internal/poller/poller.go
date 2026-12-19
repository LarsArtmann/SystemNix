// Package poller keeps one current picture of home. It asks Home Assistant
// every few seconds and the forecast service every quarter of an hour, and
// makes a new snapshot whenever something on the screen would change.
package poller

import (
	"context"
	"encoding/json/v2"
	"errors"
	"fmt"
	"log/slog"
	"sync"
	"time"

	"github.com/larsartmann/systemnix/television-dashboard/internal/homeassistant"
	"github.com/larsartmann/systemnix/television-dashboard/internal/layout"
	"github.com/larsartmann/systemnix/television-dashboard/internal/view"
	"github.com/larsartmann/systemnix/television-dashboard/internal/weather"
)

// Assistant is what the poller needs from Home Assistant.
type Assistant interface {
	States(ctx context.Context) (map[string]homeassistant.State, error)
	Configuration(ctx context.Context) (homeassistant.Configuration, error)
}

// Forecaster is what it needs from the forecast service.
type Forecaster interface {
	Forecast(ctx context.Context, latitude, longitude float64) (weather.Report, error)
}

// Snapshot is one picture of the screen, ready to send: the model as the
// browser reads it, and whether Home Assistant answered now.
type Snapshot struct {
	// JSON is the model in the shape of the browser, marshalled once.
	JSON []byte
	// Ready is true when the last request for states succeeded.
	Ready bool
	// Version counts the snapshots whose JSON differs from the one before.
	Version uint64
}

// Cadence is how often the poller asks.
type Cadence struct {
	States         time.Duration
	Configuration time.Duration
	Weather        time.Duration
	// Timeout bounds one request.
	Timeout time.Duration
}

// DefaultCadence is what the dashboard runs with: states every two seconds
// (a light reading changes every second, and nobody sees two), where home
// is twice a day, the forecast every fifteen minutes.
func DefaultCadence() Cadence {
	return Cadence{States: 2 * time.Second, Configuration: 12 * time.Hour, Weather: 15 * time.Minute, Timeout: 5 * time.Second}
}

// Poller makes the snapshots.
type Poller struct {
	assistant Assistant
	forecast  Forecaster
	file      layout.Layout
	cadence   Cadence
	logger    *slog.Logger

	mu       sync.Mutex
	snapshot Snapshot
	previous string
	// What the last round asked and got.
	states         map[string]homeassistant.State
	statesAt       time.Time
	statesError    string
	configuration  homeassistant.Configuration
	configAt       time.Time
	place          bool
	report         *weather.Report
	weatherAt      time.Time
	weatherError   string
	hasAskedStates bool
}

// New makes a poller. The forecast is left out when the layout shows no
// weather (forecast may then be nil).
func New(assistant Assistant, forecast Forecaster, file layout.Layout, cadence Cadence, logger *slog.Logger) *Poller {
	if logger == nil {
		logger = slog.Default()
	}
	return &Poller{assistant: assistant, forecast: forecast, file: file, cadence: cadence, logger: logger}
}

// Current is the latest snapshot. Before the first round it is empty.
func (p *Poller) Current() Snapshot {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.snapshot
}

// Run asks until the context ends, starting at once, and hands every round's
// snapshot to publish.
func (p *Poller) Run(ctx context.Context, publish func(Snapshot)) {
	p.Round(ctx)
	publish(p.Current())
	ticker := time.NewTicker(p.cadence.States)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			p.Round(ctx)
			publish(p.Current())
		}
	}
}

// Round asks Home Assistant for the states, and the other two when their
// time came, and makes the snapshot. A service that does not answer leaves
// its last answer in place and a line under the problems.
func (p *Poller) Round(ctx context.Context) Snapshot {
	now := time.Now()
	ctx, cancel := context.WithTimeout(ctx, p.cadence.Timeout)
	defer cancel()

	states, err := p.assistant.States(ctx)
	p.logger.Debug("asked home assistant", "err", err)
	p.mu.Lock()
	defer p.mu.Unlock()
	p.hasAskedStates = true
	if err != nil {
		p.statesError = err.Error()
	} else {
		p.states, p.statesAt, p.statesError = states, now, ""
	}

	if p.file.Weather && p.forecast != nil {
		if !p.place || now.Sub(p.configAt) >= p.cadence.Configuration {
			if configuration, err := p.assistant.Configuration(ctx); err != nil {
				p.logger.Warn("home assistant did not say where home is", "err", err)
			} else {
				p.configuration, p.configAt, p.place = configuration, now, true
			}
		}
		if p.place && (p.weatherAt.IsZero() || now.Sub(p.weatherAt) >= p.cadence.Weather) {
			if report, err := p.forecast.Forecast(ctx, p.configuration.Latitude, p.configuration.Longitude); err != nil {
				p.weatherError = err.Error()
				p.logger.Warn("no forecast", "err", err)
			} else {
				p.report, p.weatherAt, p.weatherError = &report, now, ""
			}
		}
	}

	var report *weather.Report
	if p.file.Weather {
		report = p.report
	}
	model := view.Build(view.Source{
		Layout:   p.file,
		States:   p.states,
		Zone:     p.zone(),
		Forecast: report,
		Problems: p.problems(now),
		Now:      now,
	})
	raw, err := json.Marshal(model)
	if err != nil {
		// A model of plain strings, numbers and booleans cannot fail to
		// marshal; if it does, the screen keeps the snapshot it had.
		p.logger.Error("making the snapshot", "err", err)
		return p.snapshot
	}
	text := string(raw)
	if text == p.previous {
		p.snapshot.Ready = err == nil && p.statesError == ""
		return p.snapshot
	}
	p.previous = text
	p.snapshot = Snapshot{JSON: raw, Ready: p.statesError == "", Version: p.snapshot.Version + 1}
	return p.snapshot
}

func (p *Poller) zone() *time.Location {
	if p.configuration.TimeZone != "" {
		if zone, err := time.LoadLocation(p.configuration.TimeZone); err == nil {
			return zone
		}
	}
	return nil
}

func (p *Poller) problems(now time.Time) []string {
	var problems []string
	switch {
	case p.statesError != "" && p.statesAt.IsZero():
		problems = append(problems, "Home Assistant is not answering; there are no figures yet.")
	case p.statesError != "":
		problems = append(problems, "Home Assistant has not answered since "+clock(p.statesAt)+"; the figures are from "+clock(p.statesAt)+".")
	case p.statesAt.IsZero():
		problems = append(problems, "Waiting for the first answer of Home Assistant.")
	}
	if p.file.Weather && p.forecast != nil {
		switch {
		case p.weatherError != "" && p.weatherAt.IsZero() && p.place:
			problems = append(problems, "The forecast service is not answering; the weather is missing.")
		case p.weatherError != "":
			problems = append(problems, "The forecast is from "+clock(p.weatherAt)+"; the service has not answered since.")
		}
	}
	return problems
}

func clock(moment time.Time) string {
	return moment.Format("15:04")
}

// ErrNotReady is what the ready route says while Home Assistant has not
// answered.
var ErrNotReady = errors.New("home assistant has not answered yet")

// Problems is what is wrong, for the routes that only report.
func (s Snapshot) IsReady() bool {
	return s.Ready && len(s.JSON) > 0
}

// Describe is a snapshot for a log line.
func (s Snapshot) Describe() string {
	return fmt.Sprintf("snapshot version %d, %d bytes, ready %t", s.Version, len(s.JSON), s.Ready)
}
