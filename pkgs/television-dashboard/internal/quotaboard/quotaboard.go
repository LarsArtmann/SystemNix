// Package quotaboard reads the quota board (quotaboard): how much of each
// AI plan's allowance is used, and when the plan gives it back. The board
// reads the plans itself and keeps their keys; this reader carries none.
package quotaboard

import (
	"context"
	"encoding/json/v2"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"time"
)

// The states of a plan on the wire.
const (
	// StateOK: the board read the plan and has its windows.
	StateOK = "ok"
	// StateError: the plan did not answer the board's last reads.
	StateError = "error"
	// StateUnconfigured: the board has no key for the plan.
	StateUnconfigured = "unconfigured"
)

// The reset kinds of a window on the wire.
const (
	// ResetFull: the whole allowance returns at once.
	ResetFull = "reset"
	// ResetRefill: a slice of the allowance returns (RefillPercent points).
	ResetRefill = "refill"
)

// Window is one allowance window of a plan: a five-hour burst, a weekly
// pool, a month of tool calls.
type Window struct {
	Label       string  `json:"label"`
	UsedPercent float64 `json:"usedPercent"`
	// Tone is the board's judgement of the figure: success, warning or
	// danger.
	Tone string `json:"tone"`
	// ResetsAt is the next change to the allowance; the zero moment when the
	// plan named none.
	ResetsAt time.Time `json:"resetsAt,omitzero"`
	// ResetKind says what ResetsAt returns: the whole allowance
	// (ResetFull) or a slice of it (ResetRefill).
	ResetKind string `json:"resetKind"`
	// RefillPercent is the size of a slice in percentage points; nil for a
	// full reset.
	RefillPercent *float64 `json:"refillPercent,omitzero"`
	// ProjectedExhaustAt estimates when the window runs dry at the pace the
	// board has seen since it opened; the zero moment when the board
	// projects none.
	ProjectedExhaustAt time.Time `json:"projectedExhaustAt,omitzero"`
}

// Plan is one plan the board tracks. Windows is what the board last read
// with numbers, absent while the plan is in no state to give them.
type Plan struct {
	Name        string   `json:"provider"`
	DisplayName string   `json:"displayName"`
	State       string   `json:"state"`
	// Error is why the plan did not answer, in the board's words.
	Error     string    `json:"error"`
	FetchedAt time.Time `json:"fetchedAt,omitzero"`
	Windows   []Window  `json:"windows"`
	// BlockedUntil is when a plan with an exhausted window gets quota back;
	// the zero moment while nothing sits at its cap.
	BlockedUntil time.Time `json:"blockedUntil,omitzero"`
}

// Quotas is one answer of the board: every plan it tracks.
type Quotas struct {
	GeneratedAt time.Time `json:"generatedAt"`
	Plans       []Plan    `json:"providers"`
}

// Plan is the plan of the answer with that name, or false when the board
// tracks none by that name.
func (q Quotas) Plan(name string) (Plan, bool) {
	for _, plan := range q.Plans {
		if plan.Name == name {
			return plan, true
		}
	}
	return Plan{}, false
}

// Window is the window of the plan with that label, or false when the plan
// reports none by that name.
func (p Plan) Window(label string) (Window, bool) {
	for _, window := range p.Windows {
		if window.Label == label {
			return window, true
		}
	}
	return Window{}, false
}

// Client reads the quotas of one board.
type Client struct {
	quotas *url.URL
	http   *http.Client
}

// New makes a client reading the quotas of the board at base (for example
// http://127.0.0.1:8791).
func New(base string, httpClient *http.Client) (*Client, error) {
	parsed, err := url.Parse(base)
	if err != nil {
		return nil, fmt.Errorf("quota board: address %q: %w", base, err)
	}
	if parsed.Scheme != "http" && parsed.Scheme != "https" {
		return nil, fmt.Errorf("quota board: address %q has no http or https scheme", base)
	}
	if httpClient == nil {
		httpClient = &http.Client{Timeout: 20 * time.Second}
	}
	return &Client{quotas: parsed.JoinPath("api", "quotas"), http: httpClient}, nil
}

// Quotas reads every plan the board tracks, as it stands now.
func (c *Client) Quotas(ctx context.Context) (Quotas, error) {
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, c.quotas.String(), nil)
	if err != nil {
		return Quotas{}, fmt.Errorf("quota board: %w", err)
	}
	request.Header.Set("Accept", "application/json")
	response, err := c.http.Do(request)
	if err != nil {
		return Quotas{}, fmt.Errorf("quota board: %w", err)
	}
	defer func() { _ = response.Body.Close() }()
	raw, err := io.ReadAll(io.LimitReader(response.Body, 4<<20))
	if err != nil {
		return Quotas{}, fmt.Errorf("quota board: reading the answer: %w", err)
	}
	if response.StatusCode != http.StatusOK {
		return Quotas{}, fmt.Errorf("quota board: answered %s", response.Status)
	}
	return ParseQuotas(raw)
}

// ParseQuotas reads one answer of the board. A member this reader does not
// know is passed over: the board's answer grows, and a screen that stops
// showing quotas over a new column would be the wrong trade.
func ParseQuotas(raw []byte) (Quotas, error) {
	var quotas Quotas
	if err := json.Unmarshal(raw, &quotas); err != nil {
		return Quotas{}, fmt.Errorf("quota board: reading the answer: %w", err)
	}
	return quotas, nil
}
