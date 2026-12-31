package main

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// The clock of every scenario: the minute the mail stack died.
var t0 = time.Date(2026, 12, 30, 19, 5, 0, 0, time.UTC)

func testRules() Rules {
	return Rules{Cooldown: 5 * time.Minute, RemindEvery: 30 * time.Minute, RingFor: 45 * time.Second, MaxRingsPerHour: 4}
}

func newTestPager(t *testing.T, armed bool) *Pager {
	t.Helper()
	pager, err := NewPager(testRules(), func() bool { return armed })
	if err != nil {
		t.Fatalf("NewPager: %v", err)
	}
	return pager
}

func triggered(group, name, label string) Event {
	return Event{State: StateTriggered, Group: group, Name: name, Label: label, Description: name + " is down"}
}

func resolved(group, name string) Event {
	return Event{State: StateResolved, Group: group, Name: name}
}

// one returns the single action of the wanted kind, failing on none or two.
func one(t *testing.T, actions []Action, kind ActionKind) Action {
	t.Helper()
	var found []Action
	for _, action := range actions {
		if action.Kind == kind {
			found = append(found, action)
		}
	}
	if len(found) != 1 {
		t.Fatalf("wanted exactly one %s action, got %d of %d actions (%v)", kind, len(found), len(actions), actions)
	}
	return found[0]
}

// step is one tick of the decision loop in which webphone takes every END
// (as it always answers 202); the RING actions are the test's to deliver
// or to refuse.
func step(t *testing.T, pager *Pager, now time.Time) ([]Action, *Held) {
	t.Helper()
	actions, held := pager.Tick(now)
	var rings []Action
	for _, action := range actions {
		if action.Kind == ActionEnd {
			pager.Delivered(action, "HTTP 202", nil, now)
			continue
		}
		rings = append(rings, action)
	}
	return rings, held
}

func took(t *testing.T, pager *Pager, ring Action, now time.Time) {
	t.Helper()
	pager.Delivered(ring, "HTTP 202 accepted", nil, now)
}

func TestFirstTriggerRingsAtOnce(t *testing.T) {
	pager := newTestPager(t, true)
	ring := one(t, pager.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), t0), ActionRing)
	if ring.Label != "MAILDOWN" || ring.Incident.Key != "Mail/Mail IMAPS" {
		t.Fatalf("the ring must name the label and the incident, got %+v", ring)
	}
	if want := fmt.Sprintf("page-%d-1", t0.Unix()); ring.CallID != want {
		t.Fatalf("call id = %q, want %q", ring.CallID, want)
	}
	took(t, pager, ring, t0)
	// Not due again before RemindEvery, whatever the ticker does.
	for _, offset := range []time.Duration{time.Minute, 10 * time.Minute, 29 * time.Minute} {
		if rings, held := step(t, pager, t0.Add(offset)); len(rings) != 0 || held != nil {
			t.Fatalf("at %s: %d rings and held=%v before the remind is due", offset, len(rings), held)
		}
	}
	rings, _ := step(t, pager, t0.Add(30*time.Minute))
	if len(rings) != 1 || rings[0].Label != "MAILDOWN" {
		t.Fatalf("the open incident must ring again at RemindEvery, got %v", rings)
	}
	if rings[0].CallID == ring.CallID {
		t.Fatalf("every ring is its own call, got the same id %q twice", ring.CallID)
	}
}

func TestRingIsStoodDownAfterRingForAndTheIncidentStaysOpen(t *testing.T) {
	pager := newTestPager(t, true)
	ring := one(t, pager.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), t0), ActionRing)
	took(t, pager, ring, t0)
	actions, _ := pager.Tick(t0.Add(30 * time.Second))
	if len(actions) != 0 {
		t.Fatalf("a ring that is still out is not stood down early, got %v", actions)
	}
	end := one(t, step2(t, pager, t0.Add(45*time.Second)), ActionEnd)
	if end.CallID != ring.CallID || end.Label != "MAILDOWN" {
		t.Fatalf("the end must close the call that was rung, got %+v (ring %s)", end, ring.CallID)
	}
	if got := len(pager.OpenIncidents()); got != 1 {
		t.Fatalf("a ring nobody answers is not a resolve: %d open incidents, want 1", got)
	}
}

func TestEndIsOfferedAgainUntilWebphoneTakesItThenGiveUp(t *testing.T) {
	pager := newTestPager(t, true)
	ring := one(t, pager.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), t0), ActionRing)
	took(t, pager, ring, t0)
	var refused error = errors.New("webphone answered HTTP 502")
	for attempt := 1; attempt <= 8; attempt++ {
		end := one(t, step2(t, pager, t0.Add(45*time.Second+time.Duration(attempt)*15*time.Second)), ActionEnd)
		if end.CallID != ring.CallID {
			t.Fatalf("attempt %d: the end names call %q, want %q", attempt, end.CallID, ring.CallID)
		}
		pager.Delivered(end, "HTTP 502", refused, t0)
	}
	actions, held := pager.Tick(t0.Add(45*time.Second + 9*15*time.Second))
	if len(actions) != 0 || held == nil || held.Reason != "end-gave-up" {
		t.Fatalf("after eight refusals the pager must give up loudly, got %v and %v", actions, held)
	}
	if got := len(pager.OpenIncidents()); got != 1 {
		t.Fatalf("giving up on an end must not close the incident: %d open, want 1", got)
	}
}

func TestSecondIncidentWaitsForThePhoneAndRingsAfterCooldown(t *testing.T) {
	pager := newTestPager(t, true)
	ringA := one(t, pager.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), t0), ActionRing)
	took(t, pager, ringA, t0)
	if actions := pager.Apply(triggered("Mail", "Mail Submissions", "MAILDOWN"), t0.Add(time.Minute)); len(actions) != 0 {
		t.Fatalf("a second incident during an open page is recorded, not rung at once: %v", actions)
	}
	if got := len(pager.OpenIncidents()); got != 2 {
		t.Fatalf("%d open incidents, want 2", got)
	}
	if rings, held := step(t, pager, t0.Add(4*time.Minute)); len(rings) != 0 || held == nil || held.Reason != "cooldown" {
		t.Fatalf("the second incident must wait out the cooldown, got %v and %v", rings, held)
	}
	rings, _ := step(t, pager, t0.Add(5*time.Minute))
	if len(rings) != 1 || rings[0].Incident.Key != "Mail/Mail Submissions" {
		t.Fatalf("the second incident rings after the cooldown, got %v", rings)
	}
	took(t, pager, rings[0], t0.Add(5*time.Minute))
	// Each incident keeps its own pace.
	if rings, _ := step(t, pager, t0.Add(30*time.Minute)); len(rings) != 1 || rings[0].Incident.Key != "Mail/Mail IMAPS" {
		t.Fatalf("the first incident reminds at its own RemindEvery, got %v", rings)
	}
}

func TestResolveEndsTheIncidentAndStandsThePhoneDownAtOnce(t *testing.T) {
	pager := newTestPager(t, true)
	ring := one(t, pager.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), t0), ActionRing)
	took(t, pager, ring, t0)
	end := one(t, pager.Apply(resolved("Mail", "Mail IMAPS"), t0.Add(20*time.Second)), ActionEnd)
	if end.CallID != ring.CallID {
		t.Fatalf("the resolve must stand down the call that is out, got %q want %q", end.CallID, ring.CallID)
	}
	pager.Delivered(end, "HTTP 202", nil, t0.Add(20*time.Second))
	if got := len(pager.OpenIncidents()); got != 0 {
		t.Fatalf("%d open incidents after the resolve, want 0", got)
	}
	for _, offset := range []time.Duration{time.Minute, 45 * time.Minute, 90 * time.Minute} {
		if rings, held := step(t, pager, t0.Add(offset)); len(rings) != 0 || held != nil {
			t.Fatalf("a resolved incident never rings again, got %v and %v at %s", rings, held, offset)
		}
	}
}

func TestResolveOfAnotherIncidentLeavesTheRingOut(t *testing.T) {
	pager := newTestPager(t, true)
	ringA := one(t, pager.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), t0), ActionRing)
	took(t, pager, ringA, t0)
	pager.Apply(triggered("Mail", "Mail Submissions", "MAILDOWN"), t0.Add(time.Minute))
	if actions := pager.Apply(resolved("Mail", "Mail Submissions"), t0.Add(2*time.Minute)); len(actions) != 0 {
		t.Fatalf("resolving an incident that is not the one rung stands nothing down, got %v", actions)
	}
	if got := len(pager.OpenIncidents()); got != 1 {
		t.Fatalf("%d open incidents, want 1 (the one that rung)", got)
	}
	end := one(t, step2(t, pager, t0.Add(45*time.Second)), ActionEnd)
	if end.CallID != ringA.CallID {
		t.Fatalf("the call still out is the first incident's, got %q want %q", end.CallID, ringA.CallID)
	}
}

// step2 is a tick without the auto-delivery of ends.
func step2(t *testing.T, pager *Pager, now time.Time) []Action {
	t.Helper()
	actions, held := pager.Tick(now)
	if held != nil {
		t.Fatalf("unexpected held decision: %+v", *held)
	}
	return actions
}

func TestUnarmedPagerRecordsEveryIncidentAndRingsNothing(t *testing.T) {
	pager := newTestPager(t, false)
	if actions := pager.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), t0); len(actions) != 0 {
		t.Fatalf("an unarmed pager rings nothing, got %v", actions)
	}
	if got := len(pager.OpenIncidents()); got != 1 {
		t.Fatalf("the incident must still be recorded, %d open", got)
	}
	for _, offset := range []time.Duration{0, 10 * time.Minute, 40 * time.Minute} {
		rings, held := step(t, pager, t0.Add(offset))
		if len(rings) != 0 || held == nil || held.Reason != "unarmed" {
			t.Fatalf("at %s: the held decision must say unarmed, got %v and %v", offset, rings, held)
		}
	}
	if pager.Health().Armed {
		t.Fatal("health must say unarmed")
	}
	// Arming later (the credential appears) makes the next tick ring.
	pager.armed = func() bool { return true }
	if rings, _ := step(t, pager, t0.Add(time.Hour)); len(rings) != 1 {
		t.Fatalf("once armed the recorded incident rings, got %v", rings)
	}
}

func TestMuteHoldsEveryRingUntilItEnds(t *testing.T) {
	pager := newTestPager(t, true)
	pager.SetMutedUntil(t0.Add(8*time.Hour), t0)
	if actions := pager.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), t0); len(actions) != 0 {
		t.Fatalf("a muted pager rings nothing, got %v", actions)
	}
	if rings, held := step(t, pager, t0.Add(time.Minute)); len(rings) != 0 || held == nil || held.Reason != "muted" {
		t.Fatalf("the held decision must say muted, got %v and %v", rings, held)
	}
	if !pager.Muted(t0.Add(time.Hour)) || pager.Muted(t0.Add(9*time.Hour)) {
		t.Fatal("the mute must last exactly until its time")
	}
	if rings, _ := step(t, pager, t0.Add(8*time.Hour)); len(rings) != 1 {
		t.Fatalf("after the mute the open incident rings, got %v", rings)
	}
	pager.SetMutedUntil(time.Time{}, t0.Add(9*time.Hour))
	if pager.Muted(t0.Add(9*time.Hour)) || pager.Health().MutedUntil != "" {
		t.Fatal("the zero time unmutes and the health says so")
	}
}

func TestHourlyCapHoldsTheRingThatWouldBeTheFifth(t *testing.T) {
	rules := testRules()
	rules.MaxRingsPerHour = 2
	pager, err := NewPager(rules, func() bool { return true })
	if err != nil {
		t.Fatalf("NewPager: %v", err)
	}
	close := func(at time.Time) {
		t.Helper()
		end := one(t, pager.Apply(resolved("Mail", "Mail IMAPS"), at.Add(10*time.Second)), ActionEnd)
		pager.Delivered(end, "HTTP 202", nil, at)
	}
	for _, at := range []time.Time{t0, t0.Add(10 * time.Minute)} {
		ring := one(t, pager.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), at), ActionRing)
		took(t, pager, ring, at)
		close(at)
	}
	at := t0.Add(20 * time.Minute)
	if actions := pager.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), at); len(actions) != 0 {
		t.Fatalf("the third ring inside the cap must not go out, got %v", actions)
	}
	if rings, held := step(t, pager, at.Add(15*time.Second)); len(rings) != 0 || held == nil || held.Reason != "capped" {
		t.Fatalf("the held decision must say capped, got %v and %v", rings, held)
	}
	if got := pager.Health().RingsLastHour; got != 2 {
		t.Fatalf("health counts %d rings in the hour, want 2", got)
	}
	// An hour after the first ring the ledger lets one through again.
	if rings, _ := step(t, pager, t0.Add(61*time.Minute)); len(rings) != 1 {
		t.Fatalf("a ring aged out of the ledger frees the cap, got %v", rings)
	}
}

func TestRefusedRingIsNotARingAndIsTriedAgainAfterTheCooldown(t *testing.T) {
	pager := newTestPager(t, true)
	ring := one(t, pager.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), t0), ActionRing)
	pager.Delivered(ring, "HTTP 502", errors.New("webphone answered HTTP 502"), t0.Add(2*time.Second))
	// No call is out on the phone: nothing is stood down at RingFor.
	if actions, held := pager.Tick(t0.Add(45 * time.Second)); len(actions) != 0 || held != nil {
		t.Fatalf("a refused ring leaves no call to stand down, got %v and %v", actions, held)
	}
	if rings, held := step(t, pager, t0.Add(4*time.Minute)); len(rings) != 0 || held != nil {
		t.Fatalf("the retry waits one cooldown after the refusal, got %v and %v", rings, held)
	}
	rings, _ := step(t, pager, t0.Add(5*time.Minute+2*time.Second))
	if len(rings) != 1 || rings[0].CallID == ring.CallID {
		t.Fatalf("the incident rings again under a new call id, got %v (first %s)", rings, ring.CallID)
	}
	if !strings.Contains(pager.Health().LastDelivery, "ring refused") {
		t.Fatalf("health must name the refusal, got %q", pager.Health().LastDelivery)
	}
	took(t, pager, rings[0], t0.Add(5*time.Minute+2*time.Second))
	// The delivered ring paces from its own delivery.
	if rings, _ := step(t, pager, t0.Add(35*time.Minute+2*time.Second)); len(rings) != 1 {
		t.Fatalf("the remind counts from the delivered ring, got %v", rings)
	}
}

func TestDrillActionsNeverTouchThePagersOwnRing(t *testing.T) {
	pager := newTestPager(t, true)
	ring := one(t, pager.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), t0), ActionRing)
	took(t, pager, ring, t0)
	drill := Action{Kind: ActionEnd, Label: "DRILL", CallID: "drill-1", Incident: Incident{Key: "drill/DRILL"}}
	pager.Delivered(drill, "HTTP 202", nil, t0.Add(10*time.Second))
	end := one(t, step2(t, pager, t0.Add(45*time.Second)), ActionEnd)
	if end.CallID != ring.CallID {
		t.Fatalf("the drill's end must not stand the real ring down early or in its place, got %q want %q", end.CallID, ring.CallID)
	}
	if got := len(pager.OpenIncidents()); got != 1 {
		t.Fatalf("a drill opens and closes no incident, %d open", got)
	}
}

func TestStateSurvivesARestart(t *testing.T) {
	path := filepath.Join(t.TempDir(), "state.json")
	pager := newTestPager(t, true)
	if warning, err := pager.Load(path); warning != "" || err != nil {
		t.Fatalf("a missing state file is a fresh pager, got %q and %v", warning, err)
	}
	ring := one(t, pager.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), t0), ActionRing)
	took(t, pager, ring, t0)
	if err := pager.Persist(path); err != nil {
		t.Fatalf("Persist: %v", err)
	}
	info, err := os.Stat(path)
	if err != nil || info.Mode().Perm() != 0o600 {
		t.Fatalf("the state file must be 0600, got %v and %v", info, err)
	}
	// The temporary file is renamed away: nothing beside the state remains.
	if leftovers, _ := filepath.Glob(path + ".tmp-*"); len(leftovers) != 0 {
		t.Fatalf("the temporary files must be gone, found %v", leftovers)
	}
	again := newTestPager(t, true)
	if warning, err := again.Load(path); warning != "" || err != nil {
		t.Fatalf("Load: %q and %v", warning, err)
	}
	if got := len(again.OpenIncidents()); got != 1 {
		t.Fatalf("%d open incidents after the restart, want 1", got)
	}
	if actions := again.Apply(resolved("Mail", "Mail IMAPS"), t0.Add(2*time.Minute)); len(actions) != 0 {
		t.Fatalf("a resolve after the restart ends the carried incident silently (no ring is out), got %v", actions)
	}
	if got := len(again.OpenIncidents()); got != 0 {
		t.Fatalf("%d open incidents after the resolve, want 0", got)
	}

	// A carried incident that is still open rings again at its pace.
	pager3 := newTestPager(t, true)
	ring3 := one(t, pager3.Apply(triggered("Mail", "Mail IMAPS", "MAILDOWN"), t0), ActionRing)
	took(t, pager3, ring3, t0)
	if err := pager3.Persist(path); err != nil {
		t.Fatalf("Persist: %v", err)
	}
	reborn := newTestPager(t, true)
	if _, err := reborn.Load(path); err != nil {
		t.Fatalf("Load: %v", err)
	}
	// The ring that was out when the process died is stood down first.
	end := one(t, step2(t, reborn, t0.Add(50*time.Second)), ActionEnd)
	if end.CallID != ring3.CallID {
		t.Fatalf("the ring left out by the dead process is stood down under its own id, got %q want %q", end.CallID, ring3.CallID)
	}
	reborn.Delivered(end, "HTTP 202", nil, t0.Add(50*time.Second))
	if rings, _ := step(t, reborn, t0.Add(30*time.Minute)); len(rings) != 1 {
		t.Fatalf("an outage that outlives the process rings again, got %v", rings)
	}
}

func TestCorruptStateIsMovedAsideAndReported(t *testing.T) {
	path := filepath.Join(t.TempDir(), "state.json")
	if err := os.WriteFile(path, []byte("{not json"), 0o600); err != nil {
		t.Fatal(err)
	}
	pager := newTestPager(t, true)
	warning, err := pager.Load(path)
	if err != nil || warning == "" {
		t.Fatalf("a corrupt state file is a warning, not a start loop: %q and %v", warning, err)
	}
	if _, err := os.Stat(path); !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("the corrupt file must be moved aside, stat says %v", err)
	}
	matches, _ := filepath.Glob(path + ".corrupt-*")
	if len(matches) != 1 {
		t.Fatalf("the corrupt file must sit beside the state under its own name, found %v", matches)
	}
	if got := len(pager.OpenIncidents()); got != 0 {
		t.Fatalf("%d open incidents after a reset, want 0", got)
	}
}

func TestParseEvent(t *testing.T) {
	body := []byte(`{"state":"TRIGGERED","group":"Mail","name":"Mail IMAPS","description":"Mail is down"}`)
	event, err := ParseEvent(body)
	if err != nil {
		t.Fatalf("ParseEvent: %v", err)
	}
	if event.State != StateTriggered || event.Group != "Mail" || event.Name != "Mail IMAPS" || event.Description != "Mail is down" || event.Key() != "Mail/Mail IMAPS" {
		t.Fatalf("parsed %+v", event)
	}
	if event, err := ParseEvent([]byte(`{"state":"resolved","group":"","name":"Ping","description":""}`)); err != nil || event.State != StateResolved || event.Key() != "/Ping" {
		t.Fatalf("a lowercase state and an empty group parse, got %+v and %v", event, err)
	}
	// A body that is not JSON (here a stray comma) still yields the three
	// fields the decision needs.
	event, err = ParseEvent([]byte(`{"state":"RESOLVED","group":"Mail","name":"Mail MX",}`))
	if err != nil || event.State != StateResolved || event.Group != "Mail" || event.Name != "Mail MX" {
		t.Fatalf("the lenient read must rescue a page from its own text, got %+v and %v", event, err)
	}
	for name, bad := range map[string]string{
		"unknown state": `{"state":"HEALTHY","group":"Mail","name":"Mail IMAPS"}`,
		"no name":       `{"state":"TRIGGERED","group":"Mail"}`,
		"empty body":    ``,
		"newline name":  "{\"state\":\"TRIGGERED\",\"group\":\"Mail\",\"name\":\"Mail\nIMAPS\",}",
	} {
		if _, err := ParseEvent([]byte(bad)); err == nil {
			t.Fatalf("%s: ParseEvent must fail on %q", name, bad)
		}
	}
}

func TestRulesAndArmedProbeAreRequired(t *testing.T) {
	if _, err := NewPager(Rules{}, func() bool { return true }); err == nil {
		t.Fatal("zero rules must be refused")
	}
	if _, err := NewPager(testRules(), nil); err == nil {
		t.Fatal("a pager without an armed probe must be refused")
	}
}
