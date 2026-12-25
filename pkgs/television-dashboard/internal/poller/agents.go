package poller

import (
	"context"
	"time"

	"github.com/larsartmann/systemnix/television-dashboard/internal/aimeter"
	"github.com/larsartmann/systemnix/television-dashboard/internal/quotaboard"
)

// plan is what the quota board confirmed for one plan of the layout: the
// windows it last answered with numbers, and when.
type plan struct {
	windows []quotaboard.Window
	at      time.Time
	// stale is true when the board did not confirm the windows at its last
	// answer: the plan did not answer, or the whole board did not.
	stale bool
}

// agentsAnswer is what the request of one round brought back: the meter's
// table or its refusal, and the quotas when their time had come.
type agentsAnswer struct {
	// at is the moment of the round that asked.
	at          time.Time
	live        aimeter.Live
	liveErr     error
	quotasAsked bool
	quotas      quotaboard.Quotas
	quotasErr   error
}

// quotasDue says whether a round at that moment asks the quota board: the
// first one, then every cadence.Quotas, and Retry after a refusal. It reads
// what the rounds wrote, so it belongs to the goroutine of the rounds.
func (p *Poller) quotasDue(now time.Time) bool {
	if p.board == nil {
		return false
	}
	wait := p.cadence.Quotas
	if p.quotasError != "" {
		wait = p.cadence.retryAfter()
	}
	return now.Sub(p.quotasTried) >= wait
}

// askAgents asks the meter's live table, and the quota board when due. It
// runs beside a round and touches nothing of the poller but the channel:
// the round takes its answer under the lock, or a later round does.
func (p *Poller) askAgents(ctx context.Context, at time.Time, quotasDue bool) {
	answer := agentsAnswer{at: at}
	liveContext, cancel := context.WithTimeout(ctx, p.cadence.Timeout)
	answer.live, answer.liveErr = p.meter.Live(liveContext)
	cancel()
	if quotasDue && p.board != nil {
		boardContext, cancel := context.WithTimeout(ctx, p.cadence.Timeout)
		answer.quotasAsked = true
		answer.quotas, answer.quotasErr = p.board.Quotas(boardContext)
		cancel()
	}
	p.agentsDone <- answer
}

// takeAgents takes the answer of the agents' request when it has come: the
// table of the meter as it stands, and the quotas, which keep their last
// confirmed windows for a plan the board did not confirm again. The caller
// holds the lock.
func (p *Poller) takeAgents() {
	var answer agentsAnswer
	select {
	case answer = <-p.agentsDone:
	default:
		return
	}
	p.agentsBusy = false
	if answer.liveErr != nil {
		if answer.liveErr.Error() != p.liveError {
			p.logger.Warn("no table from the AI meter", "err", answer.liveErr)
		}
		p.liveError = answer.liveErr.Error()
	} else {
		p.live, p.liveAt, p.liveError = &answer.live, answer.at, ""
	}
	if !answer.quotasAsked {
		return
	}
	p.quotasTried = answer.at
	if answer.quotasErr != nil {
		if answer.quotasErr.Error() != p.quotasError {
			p.logger.Warn("no quotas from the quota board", "err", answer.quotasErr)
		}
		p.quotasError = answer.quotasErr.Error()
		for name, known := range p.plans {
			known.stale = true
			p.plans[name] = known
		}
		return
	}
	p.quotasError = ""
	p.quotasAt = answer.at
	if p.plans == nil {
		p.plans = map[string]plan{}
	}
	for _, provider := range p.file.AI.Providers {
		p.keepPlan(provider.Quota, answer.quotas, answer.at)
	}
}

// keepPlan keeps what the board confirmed for one plan: the windows of a
// plan in the state to give them, from now. A plan that did not answer
// keeps its last confirmed windows, marked stale; one that never gave any
// gets no entry.
func (p *Poller) keepPlan(name string, quotas quotaboard.Quotas, at time.Time) {
	if name == "" {
		return
	}
	answered, known := quotas.Plan(name)
	if known && answered.State == quotaboard.StateOK {
		p.plans[name] = plan{windows: answered.Windows, at: at}
		return
	}
	if last, had := p.plans[name]; had {
		last.stale = true
		p.plans[name] = last
	}
}

// planWindows is, per plan, the windows the screen shows: the confirmed
// ones, stale or not.
func (p *Poller) planWindows() map[string][]quotaboard.Window {
	if len(p.plans) == 0 {
		return nil
	}
	windows := make(map[string][]quotaboard.Window, len(p.plans))
	for name, known := range p.plans {
		if len(known.windows) > 0 {
			windows[name] = known.windows
		}
	}
	return windows
}
