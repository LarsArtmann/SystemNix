// Package poller keeps one current picture of home. It asks Home Assistant
// every few seconds, the forecast service every quarter of an hour, and the
// meter and the quota board about the AI agents beside every second round,
// and makes a new snapshot whenever something on the screen would change.
package poller

import (
	"context"
	"encoding/json/v2"
	"fmt"
	"log/slog"
	"slices"
	"sync"
	"time"

	"github.com/larsartmann/systemnix/television-dashboard/internal/aimeter"
	"github.com/larsartmann/systemnix/television-dashboard/internal/homeassistant"
	"github.com/larsartmann/systemnix/television-dashboard/internal/layout"
	"github.com/larsartmann/systemnix/television-dashboard/internal/quotaboard"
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

// Meter is what it needs from the meter: the live table of the calls in
// flight.
type Meter interface {
	Live(ctx context.Context) (aimeter.Live, error)
}

// Board is what it needs from the quota board.
type Board interface {
	Quotas(ctx context.Context) (quotaboard.Quotas, error)
}

// Sources are the services the poller asks. Assistant is the one the screen
// cannot do without; a nil Forecast, Meter or Board means the screen shows
// nothing of that service.
type Sources struct {
	Assistant Assistant
	Forecast  Forecaster
	Meter     Meter
	Board     Board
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
	States        time.Duration
	Configuration time.Duration
	Weather       time.Duration
	// Quotas is how often the quota board is asked. The meter is asked on
	// every round.
	Quotas time.Duration
	// Timeout bounds one request.
	Timeout time.Duration
	// Retry is how long a failed request waits before it is made again
	// (zero: a minute).
	Retry time.Duration
}

// retryAfter is how long a failed request waits before it is made again.
func (c Cadence) retryAfter() time.Duration {
	if c.Retry > 0 {
		return c.Retry
	}
	return time.Minute
}

// DefaultCadence is what the dashboard runs with: states every two seconds
// (a light reading changes every second, and nobody sees two), where home
// is twice a day, the forecast every fifteen minutes, the quotas every
// thirty seconds (the board reads the plans itself; a window that comes
// back changes from one minute to the next).
func DefaultCadence() Cadence {
	return Cadence{States: 2 * time.Second, Configuration: 12 * time.Hour, Weather: 15 * time.Minute, Quotas: 30 * time.Second, Timeout: 5 * time.Second}
}

// Poller makes the snapshots.
type Poller struct {
	assistant Assistant
	forecast  Forecaster
	// meter and board answer for the block about the AI agents; both are nil
	// without that block.
	meter   Meter
	board   Board
	file    layout.Layout
	cadence Cadence
	logger  *slog.Logger
	// now is the clock the poller reads; a test may set its own.
	now func() time.Time

	mu       sync.Mutex
	snapshot Snapshot
	previous string
	// What the last round asked and got.
	states        map[string]homeassistant.State
	statesAt      time.Time
	statesError   string
	configuration homeassistant.Configuration
	place         bool
	// placeError is why Home Assistant did not say where home is, or "".
	placeError string
	// configTried and weatherTried are when the last request for each went
	// out, answered or not: a failed one waits Retry, an answered one its
	// cadence.
	configTried  time.Time
	report       *weather.Report
	weatherTried time.Time
	weatherAt    time.Time
	weatherError string

	// agentsBusy is true from the round that let a request to the meter and
	// the quota board go out until the round that takes its answer: one is
	// in flight at a time. It belongs to the goroutine of the rounds.
	agentsBusy bool
	// agentsDone receives that answer; it holds one, so a request nobody
	// waits for ends all the same.
	agentsDone chan agentsAnswer
	// What those requests asked and got: the meter's table, and per plan the
	// windows the quota board confirmed.
	live        *aimeter.Live
	liveAt      time.Time
	liveError   string
	quotasTried time.Time
	quotasAt    time.Time
	quotasError string
	plans       map[string]plan
}

// New makes the poller, with a first snapshot that says it is waiting: the
// screen has its shape before Home Assistant answered once. The forecast is
// left out when the layout shows no weather (forecast may then be nil), and
// so are the meter and the quota board when it has no block about the AI
// agents. With that block the meter is asked from the first round on, and
// the quota board too when there is one.
func New(sources Sources, file layout.Layout, cadence Cadence, logger *slog.Logger) *Poller {
	if logger == nil {
		logger = slog.Default()
	}
	poller := &Poller{assistant: sources.Assistant, forecast: sources.Forecast, file: file, cadence: cadence, logger: logger, now: time.Now}
	if file.AI != nil && sources.Meter != nil {
		poller.meter = sources.Meter
		poller.board = sources.Board
		poller.agentsDone = make(chan agentsAnswer, 1)
	}
	poller.compose(poller.now())
	return poller
}

// Current is the latest snapshot. Before the first round it is the waiting
// snapshot: the screen's shape, every figure missing, and one line saying so.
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
// time came, and makes the snapshot. The meter's table and, when their time
// came, the quotas are asked beside the round: one request at a time, so a
// meter or a quota board that hangs holds no figure of home back. Their
// answer is taken at the end of this round when it has come, and else at
// the end of a later one. A service that does not answer leaves its last
// answer in place and a line under the problems.
func (p *Poller) Round(ctx context.Context) Snapshot {
	now := p.now()
	if p.meter != nil && !p.agentsBusy {
		p.agentsBusy = true
		go p.askAgents(ctx, now, p.quotasDue(now))
	}
	ctx, cancel := context.WithTimeout(ctx, p.cadence.Timeout)
	defer cancel()

	states, err := p.assistant.States(ctx)
	p.logger.Debug("asked home assistant", "err", err)
	p.mu.Lock()
	defer p.mu.Unlock()
	if err != nil {
		p.statesError = err.Error()
	} else {
		p.states, p.statesAt, p.statesError = states, now, ""
	}

	if p.file.Weather && p.forecast != nil {
		// A failed request waits Retry, an answered one its cadence: neither
		// service may be asked again on every round.
		configWait := p.cadence.Configuration
		if !p.place {
			configWait = p.cadence.retryAfter()
		}
		if now.Sub(p.configTried) >= configWait {
			p.configTried = now
			if configuration, err := p.assistant.Configuration(ctx); err != nil {
				p.placeError = err.Error()
				p.logger.Warn("home assistant did not say where home is", "err", err)
			} else {
				p.configuration, p.place, p.placeError = configuration, true, ""
			}
		}
		weatherWait := p.cadence.Weather
		if p.weatherError != "" {
			weatherWait = p.cadence.retryAfter()
		}
		if p.place && now.Sub(p.weatherTried) >= weatherWait {
			p.weatherTried = now
			if report, err := p.forecast.Forecast(ctx, p.configuration.Latitude, p.configuration.Longitude); err != nil {
				p.weatherError = err.Error()
				p.logger.Warn("no forecast", "err", err)
			} else {
				p.report, p.weatherAt, p.weatherError = &report, now, ""
			}
		}
	}
	p.takeAgents()
	p.compose(now)
	return p.snapshot
}

// compose makes the snapshot from what the last rounds asked and got. The
// caller holds the lock. A picture that is the same as the one before keeps
// its snapshot; only the readiness follows the last answer.
func (p *Poller) compose(now time.Time) {
	var report *weather.Report
	if p.file.Weather {
		report = p.report
	}
	model := view.Build(view.Source{
		Layout:   p.file,
		States:   p.states,
		Zone:     p.zone(),
		Forecast: report,
		Live:     p.live,
		Quotas:   p.planWindows(),
		Problems: p.problems(now),
		Now:      now,
	})
	raw, err := json.Marshal(model)
	if err != nil {
		// A model of plain strings, numbers and booleans cannot fail to
		// marshal; if it does, the screen keeps the snapshot it had.
		p.logger.Error("making the snapshot", "err", err)
		return
	}
	text := string(raw)
	if text == p.previous {
		p.snapshot.Ready = p.answered()
		return
	}
	p.previous = text
	p.snapshot = Snapshot{JSON: raw, Ready: p.answered(), Version: p.snapshot.Version + 1}
}

// answered says whether Home Assistant confirmed the figures: it answered the
// last request, and it answered once.
func (p *Poller) answered() bool {
	return p.statesError == "" && !p.statesAt.IsZero()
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
		problems = append(problems, "Home Assistant has not answered since "+p.clock(p.statesAt)+"; the figures are from "+p.clock(p.statesAt)+".")
	case p.statesAt.IsZero():
		problems = append(problems, "Waiting for the first answer of Home Assistant.")
	}
	if p.file.Weather && p.forecast != nil {
		switch {
		case p.weatherError != "" && p.weatherAt.IsZero():
			problems = append(problems, "The forecast service is not answering; the weather is missing.")
		case p.weatherError != "":
			problems = append(problems, "The forecast is from "+p.clock(p.weatherAt)+"; the service has not answered since.")
		case !p.place:
			// Asked and refused: the forecast needs the place.
			if !p.configTried.IsZero() {
				problems = append(problems, "The weather is missing: Home Assistant did not say where home is.")
			}
		}
	}
	problems = append(problems, p.agentProblems()...)
	return problems
}

// agentProblems are the lines under the screen when the meter or the quota
// board does not answer, or when the layout names something they do not
// know. The caller holds the lock.
func (p *Poller) agentProblems() []string {
	var problems []string
	if p.meter == nil {
		return problems
	}
	switch {
	case p.liveError != "" && p.liveAt.IsZero():
		problems = append(problems, "The AI meter is not answering; the agents are unknown.")
	case p.liveError != "":
		problems = append(problems, "The AI meter has not answered since "+p.clock(p.liveAt)+"; the agents are from "+p.clock(p.liveAt)+".")
	case p.liveAt.IsZero():
		problems = append(problems, "Waiting for the first answer of the AI meter.")
	default:
		// The meter answered: a provider it does not list has no line that
		// could count its agents.
		for _, provider := range p.file.AI.Providers {
			if _, known := p.live.Upstream(provider.Upstream); !known {
				problems = append(problems, fmt.Sprintf("The AI meter lists no upstream %q.", provider.Upstream))
			}
		}
	}
	if p.board != nil {
		problems = append(problems, p.quotaProblems()...)
	}
	return problems
}

// quotaProblems are the lines of the quota board: the board itself, a plan
// that stopped answering it, and a window the layout names that the plan
// does not report.
func (p *Poller) quotaProblems() []string {
	var problems []string
	switch {
	case p.quotasError != "" && p.quotasAt.IsZero():
		return []string{"The quota board is not answering; the quotas are missing."}
	case p.quotasError != "":
		problems = append(problems, "The quota board has not answered since "+p.clock(p.quotasAt)+"; the quotas are from "+p.clock(p.quotasAt)+".")
	case p.quotasAt.IsZero():
		return []string{"Waiting for the first answer of the quota board."}
	}
	for _, provider := range p.file.AI.Providers {
		if provider.Quota == "" {
			continue
		}
		known, had := p.plans[provider.Quota]
		switch {
		case !had:
			// Never gave numbers: its windows are the missing mark.
		case known.stale && p.quotasError == "":
			problems = append(problems, fmt.Sprintf("The quota of %s is from %s; the plan did not answer the quota board.", provider.Label, p.clock(known.at)))
		case known.stale:
			// The whole board is silent; its line says so.
		default:
			for _, label := range provider.Windows {
				if !slices.ContainsFunc(known.windows, func(window quotaboard.Window) bool { return window.Label == label }) {
					problems = append(problems, fmt.Sprintf("The plan of %s reports no window %q to the quota board.", provider.Label, label))
				}
			}
		}
	}
	return problems
}

// clock writes a moment in the time of home.
func (p *Poller) clock(moment time.Time) string {
	zone := p.zone()
	if zone == nil {
		zone = time.Local
	}
	return moment.In(zone).Format("15:04")
}

// IsReady says whether the picture is one Home Assistant just confirmed.
func (s Snapshot) IsReady() bool {
	return s.Ready && len(s.JSON) > 0
}

// Describe is a snapshot for a log line.
func (s Snapshot) Describe() string {
	return fmt.Sprintf("snapshot version %d, %d bytes, ready %t", s.Version, len(s.JSON), s.Ready)
}
