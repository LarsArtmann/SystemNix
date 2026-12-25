package poller

import (
	"context"
	"errors"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/larsartmann/systemnix/television-dashboard/internal/aimeter"
	"github.com/larsartmann/systemnix/television-dashboard/internal/homeassistant"
	"github.com/larsartmann/systemnix/television-dashboard/internal/layout"
	"github.com/larsartmann/systemnix/television-dashboard/internal/quotaboard"
)

// agentsFile is a layout with the block about the AI agents: a provider with
// two windows, a local brain without a plan and a plan that never gave
// numbers.
var agentsFile = layout.Layout{
	Title:   "Home",
	Weather: true,
	Groups:  []layout.Group{{Name: "The desk", Readings: []layout.Item{{Entity: "sensor.power", Label: "Power now"}}}},
	AI: &layout.AI{
		Agents: []string{"crush"},
		Providers: []layout.Provider{
			{Upstream: "zai", Label: "Z.ai", Quota: "zai", Windows: []string{"5-hour burst", "Weekly tokens"}},
			{Upstream: "llama-chat", Label: "Local brain"},
			{Upstream: "kimi", Label: "Kimi", Quota: "kimi", Windows: []string{"Weekly credits"}},
		},
	},
}

// fakeMeter answers like the meter: at once, or held on its channel until
// the test closes it.
type fakeMeter struct {
	mu    sync.Mutex
	live  aimeter.Live
	err   error
	asked int
	held  chan struct{}
}

func (f *fakeMeter) Live(ctx context.Context) (aimeter.Live, error) {
	f.mu.Lock()
	f.asked++
	held := f.held
	f.mu.Unlock()
	if held != nil {
		select {
		case <-held:
		case <-ctx.Done():
			return aimeter.Live{}, ctx.Err()
		}
	}
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.live, f.err
}

func (f *fakeMeter) times() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.asked
}

func (f *fakeMeter) answer(live aimeter.Live, err error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.live, f.err = live, err
}

// fakeBoard answers like the quota board, in the same way.
type fakeBoard struct {
	mu     sync.Mutex
	quotas quotaboard.Quotas
	err    error
	asked  int
}

func (f *fakeBoard) Quotas(context.Context) (quotaboard.Quotas, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.asked++
	return f.quotas, f.err
}

func (f *fakeBoard) times() int {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.asked
}

func (f *fakeBoard) answer(quotas quotaboard.Quotas, err error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.quotas, f.err = quotas, err
}

func call(client, upstream, stage string) aimeter.Call {
	return aimeter.Call{Client: client, Upstream: upstream, Stage: stage}
}

// busyTable is the meter's table on a busy evening: two agents at z.ai, one
// of them being answered, and a document service that is not an agent.
var busyTable = aimeter.Live{
	Calls: []aimeter.Call{
		call("crush", "zai", aimeter.StageStreaming),
		call("crush", "zai", aimeter.StageQueued),
		call("paperless-gpt", "zai", aimeter.StageSent),
	},
	Upstreams: []aimeter.Upstream{
		{Name: "zai", Gate: &aimeter.Gate{Waiting: 1, Inflight: 1, Limit: 6}},
		{Name: "llama-chat", Gate: &aimeter.Gate{Limit: 4}},
		{Name: "kimi"},
	},
}

// quotasAnswer is the answer of a quota board that read both windows of
// the plan of z.ai and not the one of Kimi.
func quotasAnswer() quotaboard.Quotas {
	return quotaboard.Quotas{Plans: []quotaboard.Plan{
		{Name: "zai", DisplayName: "Z.ai GLM Coding Plan", State: quotaboard.StateOK, Windows: []quotaboard.Window{
			{Label: "5-hour burst", UsedPercent: 55, Tone: "success", ResetsAt: time.Date(2026, 12, 19, 17, 58, 0, 0, time.UTC), ResetKind: quotaboard.ResetFull},
			{Label: "Weekly tokens", UsedPercent: 10, Tone: "success"},
		}},
		{Name: "kimi", DisplayName: "Kimi", State: quotaboard.StateError, Error: "context deadline exceeded"},
	}}
}

func newMeter() *fakeMeter {
	answer := &fakeMeter{}
	answer.answer(busyTable, nil)
	return answer
}

func newBoard() *fakeBoard {
	answer := &fakeBoard{}
	answer.answer(quotasAnswer(), nil)
	return answer
}

// withAgents makes a poller with the block about the AI agents, on the
// clock of the other tests.
func withAgents(t *testing.T, meter Meter, board Board) (*Poller, *clock, *fakeAssistant) {
	t.Helper()
	assistant := home()
	poller, watch := startWith(t, Sources{Assistant: assistant, Forecast: forecast(), Meter: meter, Board: board}, agentsFile)
	return poller, watch, assistant
}

// landed waits until the request of the agents' block has put its answer in
// the poller's channel, without taking it.
func landed(t *testing.T, poller *Poller) {
	t.Helper()
	select {
	case answer := <-poller.agentsDone:
		poller.agentsDone <- answer
	case <-time.After(10 * time.Second):
		t.Fatal("the request of the agents' block never came back")
	}
}

// settled makes the round that lets one request of the agents' block out and
// returns the picture once that round or the next took its answer. Which of
// the two takes it is not decided here: the request runs beside the round.
func settled(t *testing.T, poller *Poller) Snapshot {
	t.Helper()
	poller.Round(context.Background())
	poller.mu.Lock()
	out := poller.agentsBusy
	poller.mu.Unlock()
	if !out {
		return poller.Current()
	}
	landed(t, poller)
	return poller.Round(context.Background())
}

// await waits until the request of the agents' block reached the service,
// which happens beside the round that let it out, not within it.
func await(t *testing.T, happened func() bool) {
	t.Helper()
	deadline := time.Now().Add(10 * time.Second)
	for !happened() {
		if time.Now().After(deadline) {
			t.Fatal("the request of the agents' block never reached the service")
		}
		time.Sleep(time.Millisecond)
	}
}

// rows are the lines of the block about the AI agents, by label, as the
// browser reads them.
func rows(t *testing.T, snapshot Snapshot) map[string]map[string]any {
	t.Helper()
	groups, _ := read(t, snapshot)["groups"].([]any)
	if len(groups) == 0 {
		t.Fatalf("no group: %s", snapshot.JSON)
	}
	last := groups[len(groups)-1].(map[string]any)
	if last["name"] != "AI agents" {
		t.Fatalf("the agents are not the last group: %s", snapshot.JSON)
	}
	lines := map[string]map[string]any{}
	for _, reading := range last["readings"].([]any) {
		line := reading.(map[string]any)
		lines[line["label"].(string)] = line
	}
	return lines
}

// figure is the value of a line with its unit.
func figure(lines map[string]map[string]any, label string) string {
	line := lines[label]
	if unit, _ := line["unit"].(string); unit != "" {
		return line["value"].(string) + " " + unit
	}
	return line["value"].(string)
}

// headline is the value of the figure beside the name of the block: how
// many AI agents are in flight.
func headline(t *testing.T, snapshot Snapshot) string {
	t.Helper()
	groups, _ := read(t, snapshot)["groups"].([]any)
	last := groups[len(groups)-1].(map[string]any)
	line, _ := last["headline"].(map[string]any)
	if line == nil {
		t.Fatalf("the block has no headline: %s", snapshot.JSON)
	}
	return line["value"].(string)
}

func TestTheAgentsAreAskedBesideTheRoundAndTheirAnswerTakenByTheNext(t *testing.T) {
	meter, board := newMeter(), newBoard()
	poller, _, _ := withAgents(t, meter, board)
	snapshot := settled(t, poller)
	lines := rows(t, snapshot)
	if len(lines) != 6 {
		t.Fatalf("the block has %d lines: %s", len(lines), snapshot.JSON)
	}
	for label, want := range map[string]string{
		"Z.ai": "1 running · 1 waiting", "5-hour burst": "55 %", "Weekly tokens": "10 %",
		"Local brain": "idle", "Kimi": "idle", "Weekly credits": "—",
	} {
		if got := figure(lines, label); got != want {
			t.Errorf("%s: %q, wanted %q", label, got, want)
		}
	}
	if got := headline(t, snapshot); got != "2" {
		t.Errorf("the agents in flight: %q", got)
	}
	if got := lines["5-hour burst"]["note"]; got != "resets 18:58" {
		t.Errorf("what is still to come for the burst: %v", got)
	}
	if got := problemLines(t, snapshot); got != "" {
		t.Errorf("problems after a good round: %q", got)
	}
	// One request to each; the round that took the answer let none out.
	if meter.times() != 1 || board.times() != 1 {
		t.Errorf("asked the meter %d times and the board %d times", meter.times(), board.times())
	}
	// The same answer at the same moment is the same picture.
	again := settled(t, poller)
	if again.Version != snapshot.Version {
		t.Errorf("the same answer made a new snapshot: %d then %d", snapshot.Version, again.Version)
	}
}

func TestAMeterThatHangsHoldsNoFigureOfHomeBack(t *testing.T) {
	meter, board := newMeter(), newBoard()
	meter.held = make(chan struct{})
	poller, _, assistant := withAgents(t, meter, board)

	first := poller.Round(context.Background())
	lines := rows(t, first)
	for _, label := range []string{"Z.ai", "5-hour burst", "Local brain"} {
		if got := figure(lines, label); got != "—" {
			t.Errorf("%s before the meter answered: %q", label, got)
		}
	}
	if got := headline(t, first); got != "—" {
		t.Errorf("the agents in flight before the meter answered: %q", got)
	}
	if !strings.Contains(string(first.JSON), `"value":"22.14"`) {
		t.Errorf("the figure of home waited for the meter: %s", first.JSON)
	}
	if got := problemLines(t, first); got != "Waiting for the first answer of the AI meter.\nWaiting for the first answer of the quota board." {
		t.Errorf("problems while the request is out: %q", got)
	}

	// While the request hangs the rounds go on, the figures of home with
	// them, and nothing asks the meter a second time.
	await(t, func() bool { return meter.times() == 1 })
	assistant.states["sensor.power"] = homeassistant.State{EntityID: "sensor.power", State: "99", Attributes: map[string]any{"unit_of_measurement": "W", "friendly_name": "Metered power"}}
	second := poller.Round(context.Background())
	if meter.times() != 1 || !strings.Contains(string(second.JSON), `"value":"99"`) || headline(t, second) != "—" {
		t.Errorf("the hanging request: meter asked %d times, picture %s", meter.times(), second.JSON)
	}

	close(meter.held)
	landed(t, poller)
	third := poller.Round(context.Background())
	if got := headline(t, third); got != "2" {
		t.Errorf("after the meter came back: %q", got)
	}
	if got := problemLines(t, third); got != "" {
		t.Errorf("problems after the meter came back: %q", got)
	}
}

func TestASilentMeterKeepsItsLastTableAndSaysSo(t *testing.T) {
	meter, board := newMeter(), newBoard()
	poller, watch, _ := withAgents(t, meter, board)
	settled(t, poller)

	meter.answer(aimeter.Live{}, errors.New("connection refused"))
	watch.tick(time.Minute)
	snapshot := settled(t, poller)
	if got := headline(t, snapshot); got != "2" {
		t.Errorf("a silent meter: the figures of before are gone: %q", got)
	}
	if got := problemLines(t, snapshot); got != "The AI meter has not answered since 18:14; the agents are from 18:14." {
		t.Errorf("problems: %q", got)
	}
}

func TestAMeterThatNeverAnsweredIsNamed(t *testing.T) {
	meter, board := newMeter(), newBoard()
	meter.answer(aimeter.Live{}, errors.New("connection refused"))
	poller, _, _ := withAgents(t, meter, board)
	snapshot := settled(t, poller)
	if got := problemLines(t, snapshot); got != "The AI meter is not answering; the agents are unknown." {
		t.Errorf("problems: %q", got)
	}
	if got := figure(rows(t, snapshot), "Z.ai"); got != "—" {
		t.Errorf("a provider without a table: %q", got)
	}
}

func TestTheQuotaBoardIsAskedOnItsOwnCadenceAndTheMeterEveryRound(t *testing.T) {
	meter, board := newMeter(), newBoard()
	poller, watch, _ := withAgents(t, meter, board)
	settled(t, poller)

	watch.tick(10 * time.Second)
	settled(t, poller)
	if meter.times() != 2 || board.times() != 1 {
		t.Errorf("ten seconds on: the meter %d times, the board %d times", meter.times(), board.times())
	}
	watch.tick(21 * time.Second)
	settled(t, poller)
	if meter.times() != 3 || board.times() != 2 {
		t.Errorf("thirty-one seconds on: the meter %d times, the board %d times", meter.times(), board.times())
	}
}

func TestASilentQuotaBoardKeepsTheConfirmedWindowsAndIsAskedAgainAfterTheWait(t *testing.T) {
	meter, board := newMeter(), newBoard()
	poller, watch, _ := withAgents(t, meter, board)
	settled(t, poller)

	board.answer(quotaboard.Quotas{}, errors.New("timed out"))
	watch.tick(40 * time.Second)
	snapshot := settled(t, poller)
	if got := figure(rows(t, snapshot), "5-hour burst"); got != "55 %" {
		t.Errorf("a silent board: the window of before is gone: %q", got)
	}
	if got := problemLines(t, snapshot); got != "The quota board has not answered since 18:14; the quotas are from 18:14." {
		t.Errorf("problems: %q", got)
	}
	// A refused request waits Retry (a minute), not the cadence: at seventy
	// seconds the board is left alone, at a hundred and one asked again.
	watch.tick(31 * time.Second)
	settled(t, poller)
	if board.times() != 2 {
		t.Errorf("seventy-one seconds on: the board was asked %d times", board.times())
	}
	watch.tick(30 * time.Second)
	settled(t, poller)
	if board.times() != 3 {
		t.Errorf("a hundred and one seconds on: the board was asked %d times", board.times())
	}
}

func TestAQuotaBoardThatNeverAnsweredIsNamed(t *testing.T) {
	meter, board := newMeter(), newBoard()
	board.answer(quotaboard.Quotas{}, errors.New("connection refused"))
	poller, _, _ := withAgents(t, meter, board)
	snapshot := settled(t, poller)
	if got := problemLines(t, snapshot); got != "The quota board is not answering; the quotas are missing." {
		t.Errorf("problems: %q", got)
	}
}

func TestAPlanThatStoppedAnsweringKeepsItsOldWindowsAndIsNamed(t *testing.T) {
	meter, board := newMeter(), newBoard()
	poller, watch, _ := withAgents(t, meter, board)
	settled(t, poller)

	stopped := quotasAnswer()
	stopped.Plans[0].State, stopped.Plans[0].Error, stopped.Plans[0].Windows = quotaboard.StateError, "context deadline exceeded", nil
	board.answer(stopped, nil)
	watch.tick(40 * time.Second)
	snapshot := settled(t, poller)
	if got := figure(rows(t, snapshot), "5-hour burst"); got != "55 %" {
		t.Errorf("a plan that stopped: the window of before is gone: %q", got)
	}
	if got := problemLines(t, snapshot); got != "The quota of Z.ai is from 18:14; the plan did not answer the quota board." {
		t.Errorf("problems: %q", got)
	}
	// The plan answers again: the line leaves, and the windows are the new
	// ones.
	fresh := quotasAnswer()
	fresh.Plans[0].Windows[0].UsedPercent = 80
	board.answer(fresh, nil)
	watch.tick(40 * time.Second)
	snapshot = settled(t, poller)
	if got := problemLines(t, snapshot); got != "" {
		t.Errorf("problems after the plan answered: %q", got)
	}
	if got := figure(rows(t, snapshot), "5-hour burst"); got != "80 %" {
		t.Errorf("the new window: %q", got)
	}
}

func TestAWindowThePlanDoesNotReportIsNamed(t *testing.T) {
	meter, board := newMeter(), newBoard()
	thin := quotasAnswer()
	thin.Plans[0].Windows = thin.Plans[0].Windows[:1]
	board.answer(thin, nil)
	poller, _, _ := withAgents(t, meter, board)
	snapshot := settled(t, poller)
	if got := figure(rows(t, snapshot), "Weekly tokens"); got != "—" {
		t.Errorf("a window the plan does not report: %q", got)
	}
	if got := problemLines(t, snapshot); got != `The plan of Z.ai reports no window "Weekly tokens" to the quota board.` {
		t.Errorf("problems: %q", got)
	}
}

func TestAnUpstreamTheMeterDoesNotListIsNamed(t *testing.T) {
	meter, board := newMeter(), newBoard()
	known := busyTable
	known.Upstreams = known.Upstreams[:2]
	meter.answer(known, nil)
	poller, _, _ := withAgents(t, meter, board)
	snapshot := settled(t, poller)
	if got := problemLines(t, snapshot); got != `The AI meter lists no upstream "kimi".` {
		t.Errorf("problems: %q", got)
	}
	// The calls of that upstream are counted all the same: the table lists
	// them by upstream.
	if got := figure(rows(t, snapshot), "Kimi"); got != "idle" {
		t.Errorf("Kimi: %q", got)
	}
}

func TestWithoutTheAgentBlockTheMeterIsNeverAsked(t *testing.T) {
	meter, board := newMeter(), newBoard()
	poller, watch := startWith(t, Sources{Assistant: home(), Forecast: forecast(), Meter: meter, Board: board}, file)
	poller.Round(context.Background())
	watch.tick(time.Second)
	poller.Round(context.Background())
	if meter.times() != 0 || board.times() != 0 {
		t.Errorf("asked the meter %d times and the board %d times", meter.times(), board.times())
	}
	if strings.Contains(string(poller.Current().JSON), "AI agents") {
		t.Errorf("a block the layout does not have")
	}
}

func TestWithoutAQuotaBoardTheBlockCountsTheAgentsAndSaysNothingOfQuotas(t *testing.T) {
	meter := newMeter()
	poller, _, _ := withAgents(t, meter, nil)
	snapshot := settled(t, poller)
	lines := rows(t, snapshot)
	if got := headline(t, snapshot); got != "2" {
		t.Errorf("the agents in flight: %q", got)
	}
	if got := figure(lines, "5-hour burst"); got != "—" {
		t.Errorf("a window without a board: %q", got)
	}
	if got := problemLines(t, snapshot); got != "" {
		t.Errorf("problems without a board: %q", got)
	}
}

func TestARunThatEndsWhileTheRequestIsOutEndsToo(t *testing.T) {
	meter, board := newMeter(), newBoard()
	meter.held = make(chan struct{})
	poller, _, _ := withAgents(t, meter, board)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	ended := make(chan struct{})
	go func() {
		poller.Run(ctx, func(Snapshot) {})
		close(ended)
	}()
	await(t, func() bool { return meter.times() == 1 })
	cancel()
	select {
	case <-ended:
	case <-time.After(5 * time.Second):
		t.Fatal("the run waited for the hanging request")
	}
}
