// pager.go — the decision core of the phone pager: which open incident
// rings, when it rings again, when the phone is stood down. Pure (a clock
// value in, actions out, the armed flag injected), so pager_test.go pins
// every rule without a network or a sleep.
package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"sync"
	"time"
)

// Rules pace the pager. Every field must be above zero.
type Rules struct {
	// Cooldown is the least time between two ring starts: the phone shows
	// one call at a time, so a second incident waits its turn.
	Cooldown time.Duration
	// RemindEvery is how long an open incident waits for its next ring.
	RemindEvery time.Duration
	// RingFor is how long a ring stays out before it is stood down, the
	// way an unanswered call stops by itself.
	RingFor time.Duration
	// MaxRingsPerHour caps the rings of any hour, whatever is open.
	MaxRingsPerHour int
}

func (r Rules) validate() error {
	if r.Cooldown <= 0 || r.RemindEvery <= 0 || r.RingFor <= 0 || r.MaxRingsPerHour <= 0 {
		return fmt.Errorf("rules must all be above zero, got %+v", r)
	}
	return nil
}

// asStrings renders the rules for the health route (durations as text).
func (r Rules) asStrings() map[string]string {
	return map[string]string{
		"cooldown":           r.Cooldown.String(),
		"remind_every":       r.RemindEvery.String(),
		"ring_for":           r.RingFor.String(),
		"max_rings_per_hour": fmt.Sprint(r.MaxRingsPerHour),
	}
}

// The two states gatus reports: the words its custom provider substitutes
// for [ALERT_TRIGGERED_OR_RESOLVED].
const (
	StateTriggered = "TRIGGERED"
	StateResolved  = "RESOLVED"
)

// ActionKind says what a delivery asks webphone for.
type ActionKind string

const (
	ActionRing ActionKind = "ring"
	ActionEnd  ActionKind = "end"
)

// Action is one call state on its way to webphone.
type Action struct {
	Kind     ActionKind
	Label    string
	CallID   string
	Incident Incident
}

// Event is one fact from gatus, the body of POST /page/<label>.
type Event struct {
	State       string
	Group       string
	Name        string
	Description string
	Label       string
}

// Key names the endpoint of an event the way gatus does: group and name.
func (e Event) Key() string {
	return e.Group + "/" + e.Name
}

// lenientEvent is the fallback for a body that is not JSON (a description
// with a line break in it, say): the three fields the decision needs,
// read as text.
var lenientEvent = map[string]*regexp.Regexp{
	"state": regexp.MustCompile(`"state"\s*:\s*"([A-Za-z]+)"`),
	"group": regexp.MustCompile(`"group"\s*:\s*"([^"\n]*)"`),
	"name":  regexp.MustCompile(`"name"\s*:\s*"([^"\n]*)"`),
}

// ParseEvent reads the custom-provider body. JSON first; a body that is not
// valid JSON is read field by field, because a page must not be lost to
// its own description text.
func ParseEvent(body []byte) (Event, error) {
	var decoded struct {
		State       string `json:"state"`
		Group       string `json:"group"`
		Name        string `json:"name"`
		Description string `json:"description"`
	}
	event := Event{}
	if err := json.Unmarshal(body, &decoded); err == nil && decoded.State != "" {
		event = Event{State: decoded.State, Group: decoded.Group, Name: decoded.Name, Description: decoded.Description}
	} else {
		for field, pattern := range lenientEvent {
			match := pattern.FindSubmatch(body)
			if match == nil {
				continue
			}
			switch field {
			case "state":
				event.State = string(match[1])
			case "group":
				event.Group = string(match[1])
			case "name":
				event.Name = string(match[1])
			}
		}
	}
	event.State = strings.ToUpper(strings.TrimSpace(event.State))
	event.Group = strings.TrimSpace(event.Group)
	event.Name = strings.TrimSpace(event.Name)
	event.Description = strings.TrimSpace(event.Description)
	if event.State != StateTriggered && event.State != StateResolved {
		return Event{}, fmt.Errorf("state must be %s or %s, got %q", StateTriggered, StateResolved, event.State)
	}
	if event.Name == "" {
		return Event{}, errors.New("the endpoint name is missing")
	}
	if strings.ContainsAny(event.Group+event.Name, "\n\r") {
		return Event{}, errors.New("group and name must be single lines")
	}
	return event, nil
}

// Incident is one open page-tier failure. It leaves the open set only on
// a RESOLVED event: a ring that nobody answers, or that webphone did not
// take, changes nothing about the failure itself.
type Incident struct {
	Key         string    `json:"key"`
	Label       string    `json:"label"`
	Description string    `json:"description,omitempty"`
	FirstSeen   time.Time `json:"first_seen"`
	// LastRung is when this incident last rang the phone (webphone took
	// the ring). Zero means it has not rung yet.
	LastRung time.Time `json:"last_rung,omitzero"`
	// RetryAt holds the next attempt back after a ring webphone refused.
	RetryAt time.Time `json:"retry_at,omitzero"`
}

// due says whether the incident asks for a ring at this moment.
func (i Incident) due(now time.Time, remindEvery time.Duration) bool {
	if i.LastRung.IsZero() {
		return i.RetryAt.IsZero() || !now.Before(i.RetryAt)
	}
	return !now.Before(i.LastRung.Add(remindEvery))
}

// rank orders due incidents: the one that waited longest rings first.
func (i Incident) rank() time.Time {
	if i.LastRung.IsZero() {
		return i.FirstSeen
	}
	return i.LastRung
}

const stateVersion = 1

// diskState is the persisted shape. The process may die between two
// deliveries or during an outage; what must survive is the open set (so a
// resolve still stands the phone down and an outage rings again) and the
// ring ledger (so the cap holds across a restart).
type diskState struct {
	Version      int                 `json:"version"`
	Open         map[string]Incident `json:"open"`
	Rings        []time.Time         `json:"rings"`
	LastRing     time.Time           `json:"last_ring,omitzero"`
	CallID       string              `json:"call_id,omitempty"`
	RingKey      string              `json:"ring_key,omitempty"`
	RingLabel    string              `json:"ring_label,omitempty"`
	RingUntil    time.Time           `json:"ring_until,omitzero"`
	EndAttempts  int                 `json:"end_attempts,omitempty"`
	Seq          int                 `json:"seq"`
	MutedUntil   time.Time           `json:"muted_until,omitzero"`
	LastDelivery string              `json:"last_delivery,omitempty"`
	DeliveredAt  time.Time           `json:"delivered_at,omitzero"`
}

// Health is what GET /healthz reports: the lane's honest state, read by
// the gatus self-check and by the drill's reader.
type Health struct {
	Version           string            `json:"version"`
	Armed             bool              `json:"armed"`
	MutedUntil        string            `json:"muted_until,omitempty"`
	Open              []Incident        `json:"open"`
	RingsLastHour     int               `json:"rings_last_hour"`
	LastRing          string            `json:"last_ring,omitempty"`
	RingActiveUntil   string            `json:"ring_active_until,omitempty"`
	LastDelivery      string            `json:"last_delivery,omitempty"`
	LastDeliveryAt    string            `json:"last_delivery_at,omitempty"`
	Webphone          string            `json:"webphone"`
	WebphoneReachable bool              `json:"webphone_reachable"`
	WebphoneVersion   string            `json:"webphone_version,omitempty"`
	WebphoneError     string            `json:"webphone_error,omitempty"`
	Rules             map[string]string `json:"rules"`
}

// Held is an incident that asked for a ring and did not get one.
type Held struct {
	Incident Incident
	Reason   string // unarmed, muted, cooldown, capped
}

// Pager holds the open incidents and decides. Every method is safe for
// the HTTP handlers and the ticker together.
type Pager struct {
	mu    sync.Mutex
	rules Rules
	armed func() bool
	state diskState
	dirty bool
}

func NewPager(rules Rules, armed func() bool) (*Pager, error) {
	if err := rules.validate(); err != nil {
		return nil, err
	}
	if armed == nil {
		return nil, errors.New("the armed probe is required")
	}
	return &Pager{rules: rules, armed: armed, state: freshState()}, nil
}

func freshState() diskState {
	return diskState{Version: stateVersion, Open: map[string]Incident{}}
}

// Load reads the state file. A missing file is a fresh pager. A file that
// cannot be parsed is moved aside and reported: the pager starts fresh,
// loudly, instead of failing into a restart loop over its own ledger.
// Only an unreadable file is an error (then nothing can be persisted
// either).
func (p *Pager) Load(path string) (warning string, err error) {
	p.mu.Lock()
	defer p.mu.Unlock()
	data, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		return "", nil
	}
	if err != nil {
		return "", err
	}
	var loaded diskState
	if err := json.Unmarshal(data, &loaded); err != nil || loaded.Version != stateVersion || loaded.Open == nil {
		aside := fmt.Sprintf("%s.corrupt-%d", path, time.Now().Unix())
		if renameErr := os.Rename(path, aside); renameErr != nil {
			return "", fmt.Errorf("the state file %s is unreadable (%v) and could not be moved aside: %w", path, err, renameErr)
		}
		return fmt.Sprintf("the state file was unreadable (%v) and was moved to %s; starting with no open incident", err, aside), nil
	}
	p.state = loaded
	return "", nil
}

// Persist writes the state file when something changed: a temporary file
// beside it, then a rename, so a crash leaves either the old or the new
// ledger and never a half of one.
func (p *Pager) Persist(path string) error {
	p.mu.Lock()
	defer p.mu.Unlock()
	if !p.dirty {
		return nil
	}
	data, err := json.Marshal(p.state)
	if err != nil {
		return err
	}
	tmp, err := os.CreateTemp(filepath.Dir(path), filepath.Base(path)+".tmp-*")
	if err != nil {
		return err
	}
	tmpName := tmp.Name()
	defer os.Remove(tmpName)
	if _, err := tmp.Write(data); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	if err := os.Chmod(tmpName, 0o600); err != nil {
		return err
	}
	if err := os.Rename(tmpName, path); err != nil {
		return err
	}
	p.dirty = false
	return nil
}

func (p *Pager) Armed() bool {
	return p.armed()
}

func (p *Pager) Muted(now time.Time) bool {
	p.mu.Lock()
	defer p.mu.Unlock()
	return now.Before(p.state.MutedUntil)
}

// SetMutedUntil silences the rings (incidents stay recorded). The zero
// time unmutes.
func (p *Pager) SetMutedUntil(until time.Time, now time.Time) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.state.MutedUntil = until
	p.dirty = true
}

// OpenIncidents lists the open incidents, oldest first.
func (p *Pager) OpenIncidents() []Incident {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.sortedOpen()
}

func (p *Pager) sortedOpen() []Incident {
	open := make([]Incident, 0, len(p.state.Open))
	for _, incident := range p.state.Open {
		open = append(open, incident)
	}
	sort.Slice(open, func(a, b int) bool {
		if open[a].FirstSeen.Equal(open[b].FirstSeen) {
			return open[a].Key < open[b].Key
		}
		return open[a].FirstSeen.Before(open[b].FirstSeen)
	})
	return open
}

// ringsLastHour prunes the ledger to the last hour and counts it.
func (p *Pager) ringsLastHour(now time.Time) int {
	kept := p.state.Rings[:0]
	for _, at := range p.state.Rings {
		if now.Sub(at) < time.Hour {
			kept = append(kept, at)
		}
	}
	p.state.Rings = kept
	return len(kept)
}

// Apply folds one event from gatus into the state. A trigger that finds
// no other incident open rings at once; a trigger during an open page is
// recorded and gets its ring from the ticker; a resolve ends the incident
// and stands the phone down when the ring that is out was its own.
func (p *Pager) Apply(event Event, now time.Time) []Action {
	p.mu.Lock()
	defer p.mu.Unlock()
	switch event.State {
	case StateTriggered:
		incident, open := p.state.Open[event.Key()]
		if !open {
			incident = Incident{Key: event.Key(), FirstSeen: now}
		}
		incident.Label = event.Label
		incident.Description = event.Description
		p.state.Open[event.Key()] = incident
		p.dirty = true
		if len(p.state.Open) == 1 && p.state.RingKey == "" && p.ringAllowed(now) == "" {
			return []Action{p.startRing(incident, now)}
		}
		return nil
	case StateResolved:
		_, wasOpen := p.state.Open[event.Key()]
		delete(p.state.Open, event.Key())
		p.dirty = true
		if wasOpen && p.state.RingKey == event.Key() {
			return []Action{p.endRing()}
		}
		return nil
	}
	return nil
}

// ringAllowed returns why no ring may start now, or "" when one may.
func (p *Pager) ringAllowed(now time.Time) string {
	if !p.armed() {
		return "unarmed"
	}
	if now.Before(p.state.MutedUntil) {
		return "muted"
	}
	if !p.state.LastRing.IsZero() && now.Sub(p.state.LastRing) < p.rules.Cooldown {
		return "cooldown"
	}
	if p.ringsLastHour(now) >= p.rules.MaxRingsPerHour {
		return "capped"
	}
	return ""
}

func (p *Pager) startRing(incident Incident, now time.Time) Action {
	p.state.Seq++
	action := Action{
		Kind:     ActionRing,
		Label:    incident.Label,
		CallID:   fmt.Sprintf("page-%d-%d", now.Unix(), p.state.Seq),
		Incident: incident,
	}
	p.state.CallID = action.CallID
	p.state.RingKey = incident.Key
	p.state.RingLabel = incident.Label
	p.state.RingUntil = now.Add(p.rules.RingFor)
	p.state.EndAttempts = 0
	p.state.LastRing = now
	p.state.Rings = append(p.state.Rings, now)
	p.dirty = true
	return action
}

func (p *Pager) endRing() Action {
	p.dirty = true
	return Action{Kind: ActionEnd, Label: p.state.RingLabel, CallID: p.state.CallID, Incident: Incident{Key: p.state.RingKey, Label: p.state.RingLabel}}
}

// resetRing forgets the call that is out: it was stood down, or it never
// reached webphone. The open set is not touched.
func (p *Pager) resetRing() {
	p.state.CallID = ""
	p.state.RingKey = ""
	p.state.RingLabel = ""
	p.state.RingUntil = time.Time{}
	p.state.EndAttempts = 0
	p.dirty = true
}

// Tick is one decision interval. First the ring that timed out is stood
// down (the end is offered again every tick until webphone takes it, a
// bounded number of times); then the due incident that waited longest
// rings. held is set when an incident is due and nothing rang.
func (p *Pager) Tick(now time.Time) (actions []Action, held *Held) {
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.state.RingKey != "" && !now.Before(p.state.RingUntil) {
		p.state.EndAttempts++
		p.dirty = true
		if p.state.EndAttempts > 8 {
			p.resetRing()
			return nil, &Held{Reason: "end-gave-up"}
		}
		return []Action{p.endRing()}, nil
	}
	var due []Incident
	for _, incident := range p.state.Open {
		if incident.due(now, p.rules.RemindEvery) {
			due = append(due, incident)
		}
	}
	if len(due) == 0 {
		return nil, nil
	}
	sort.Slice(due, func(a, b int) bool { return due[a].rank().Before(due[b].rank()) })
	pick := due[0]
	if reason := p.ringAllowed(now); reason != "" {
		return nil, &Held{Incident: pick, Reason: reason}
	}
	// A ring that is still out for another incident is stood down first;
	// the due one rings on a later tick.
	if p.state.RingKey != "" {
		return []Action{p.endRing()}, nil
	}
	return []Action{p.startRing(pick, now)}, nil
}

// Delivered records what webphone did with an action. A ring webphone did
// not take is not a ring: the incident waits one cooldown and tries
// again, and no call is out. An end webphone took stands the phone down
// for good. An action of a drill (a call id the pager did not issue) is
// recorded and nothing else.
func (p *Pager) Delivered(action Action, verdict string, err error, now time.Time) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.dirty = true
	if action.CallID != p.state.CallID {
		return
	}
	if action.Kind == ActionRing {
		incident, open := p.state.Open[action.Incident.Key]
		if !open {
			return
		}
		if err != nil {
			incident.LastRung = time.Time{}
			incident.RetryAt = now.Add(p.rules.Cooldown)
			p.state.LastDelivery = "ring refused: " + err.Error()
			p.resetRing()
		} else {
			incident.LastRung = now
			incident.RetryAt = time.Time{}
			p.state.LastDelivery = "ring " + verdict
		}
		p.state.Open[action.Incident.Key] = incident
		p.state.DeliveredAt = now
		return
	}
	if err != nil {
		p.state.LastDelivery = "end refused: " + err.Error()
	} else {
		p.state.LastDelivery = "end " + verdict
		p.resetRing()
	}
	p.state.DeliveredAt = now
}

// Health reports the lane: armed or not, muted or not, what is open, what
// rang. The webphone fields are filled by the caller, who owns the probe.
func (p *Pager) Health() Health {
	p.mu.Lock()
	defer p.mu.Unlock()
	health := Health{
		Armed:         p.armed(),
		Open:          p.sortedOpen(),
		RingsLastHour: p.ringsLastHour(time.Now().UTC()),
		Rules:         p.rules.asStrings(),
		LastDelivery:  p.state.LastDelivery,
	}
	if !p.state.MutedUntil.IsZero() {
		health.MutedUntil = p.state.MutedUntil.Format(time.RFC3339)
	}
	if !p.state.LastRing.IsZero() {
		health.LastRing = p.state.LastRing.Format(time.RFC3339)
	}
	if p.state.RingKey != "" {
		health.RingActiveUntil = p.state.RingUntil.Format(time.RFC3339)
	}
	if !p.state.DeliveredAt.IsZero() {
		health.LastDeliveryAt = p.state.DeliveredAt.Format(time.RFC3339)
	}
	return health
}
