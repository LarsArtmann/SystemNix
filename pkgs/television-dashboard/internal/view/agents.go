package view

import (
	"fmt"
	"math"
	"strings"
	"time"

	"github.com/larsartmann/systemnix/television-dashboard/internal/aimeter"
	"github.com/larsartmann/systemnix/television-dashboard/internal/layout"
	"github.com/larsartmann/systemnix/television-dashboard/internal/quotaboard"
)

// The tones of a figure on the page: the colour of agents at work, and the
// three judgements of an allowance.
const (
	ToneAccent  = "accent"
	ToneSuccess = "success"
	ToneWarning = "warning"
	ToneDanger  = "danger"
)

// quotaTones is the quota board's judgement of a window, in the tones of
// the page. A word the board adds later colours nothing.
var quotaTones = map[string]string{
	"success": ToneSuccess,
	"warning": ToneWarning,
	"danger":  ToneDanger,
}

// buildAgents is the group about the AI agents, the last of the ledger: how
// many calls of agents are in flight, how many at each provider and how many
// of those still wait for a slot, and how much of each allowance is spent.
// A call of a client the block does not name as an agent is not counted.
func buildAgents(block layout.AI, live *aimeter.Live, quotas map[string][]quotaboard.Window, zone *time.Location, now time.Time) Group {
	// The shape first, whatever the sources answered: the line of every
	// provider and of every window, with no figure.
	shown := Group{Name: block.Title(), Readings: []Reading{{Label: block.BusyLabel(), Value: Missing}}}
	for _, provider := range block.Providers {
		shown.Readings = append(shown.Readings, Reading{Label: provider.Label, Value: Missing})
		for _, label := range provider.Windows {
			shown.Readings = append(shown.Readings, Reading{Label: label, Value: Missing})
		}
	}
	if live == nil {
		return shown
	}
	every, loads := agentLoads(block, *live)
	shown.Readings[0] = Reading{Label: block.BusyLabel(), Value: Number(float64(every))}
	if every > 0 {
		shown.Readings[0].Tone = ToneAccent
	}
	next := 1
	for _, provider := range block.Providers {
		shown.Readings[next] = providerReading(provider, loads[provider.Upstream], *live, zone, now)
		next++
		for _, label := range provider.Windows {
			shown.Readings[next] = quotaReading(label, quotas[provider.Quota], zone, now)
			next++
		}
	}
	return shown
}

// load is how many calls of agents are at one upstream: the running ones
// the upstream is answering, the waiting ones still before their slot.
type load struct {
	running int
	waiting int
}

// words is the figure of a provider's line.
func (l load) words() string {
	switch {
	case l.running == 0 && l.waiting == 0:
		return "idle"
	case l.waiting == 0:
		return fmt.Sprintf("%d running", l.running)
	case l.running == 0:
		return fmt.Sprintf("%d waiting", l.waiting)
	}
	return fmt.Sprintf("%d running · %d waiting", l.running, l.waiting)
}

// agentLoads counts the calls of agents in the live table: every one,
// wherever it goes, and at each upstream the running and the waiting.
func agentLoads(block layout.AI, live aimeter.Live) (int, map[string]load) {
	loads := make(map[string]load)
	every := 0
	for _, call := range live.Calls {
		if !block.IsAgent(call.Client) {
			continue
		}
		every++
		at := loads[call.Upstream]
		if call.Running() {
			at.running++
		} else {
			at.waiting++
		}
		loads[call.Upstream] = at
	}
	return every, loads
}

// providerReading is the line of one provider: its calls in flight, and
// when the meter's gate for it is closed for a spent quota, a line saying
// until when.
func providerReading(provider layout.Provider, at load, live aimeter.Live, zone *time.Location, now time.Time) Reading {
	reading := Reading{Label: provider.Label, Value: at.words()}
	if at.running+at.waiting > 0 {
		reading.Tone = ToneAccent
	}
	if upstream, known := live.Upstream(provider.Upstream); known && upstream.Gate != nil && upstream.Gate.QuotaExhausted {
		// The gate answers the calls of this upstream from the upstream's
		// own quota answer until the window returns: nothing is sent,
		// whatever the agents do.
		reading.Tone = ToneDanger
		reading.Note = "quota spent"
		if !upstream.Gate.QuotaResetAt.IsZero() && upstream.Gate.QuotaResetAt.After(now) {
			reading.Note += " until " + FormatMoment(upstream.Gate.QuotaResetAt.In(zone), now)
		}
	}
	return reading
}

// quotaReading is the line of one allowance window: how much of it is
// spent, as the figure and as the bar, and what is still to come: when it
// runs dry at the pace the board has seen, and when it comes back. A window
// the quota board did not report with numbers is Missing.
func quotaReading(label string, windows []quotaboard.Window, zone *time.Location, now time.Time) Reading {
	reading := Reading{Label: label, Value: Missing}
	for _, window := range windows {
		if window.Label != label {
			continue
		}
		used := math.Min(100, math.Max(0, window.UsedPercent))
		reading = Reading{
			Label: label,
			Value: Fixed(used, 1),
			Unit:  "%",
			Used:  &used,
			Tone:  quotaTones[window.Tone],
			Note:  quotaNote(window, zone, now),
		}
		break
	}
	return reading
}

// quotaNote is what is still to come for a window, in the order it will
// happen: when it runs dry at the pace the board has seen, and when it
// comes back, as a whole or as a slice. A moment that has passed is left
// out: the board will have read the window again since.
func quotaNote(window quotaboard.Window, zone *time.Location, now time.Time) string {
	var words []string
	if stillToCome(window.ProjectedExhaustAt, now) {
		words = append(words, "runs dry "+FormatMoment(window.ProjectedExhaustAt.In(zone), now))
	}
	if stillToCome(window.ResetsAt, now) {
		if window.ResetKind == quotaboard.ResetRefill {
			words = append(words, "refills "+FormatMoment(window.ResetsAt.In(zone), now))
		} else {
			words = append(words, "resets "+FormatMoment(window.ResetsAt.In(zone), now))
		}
	}
	return strings.Join(words, " · ")
}

func stillToCome(moment, now time.Time) bool {
	return !moment.IsZero() && moment.After(now)
}
