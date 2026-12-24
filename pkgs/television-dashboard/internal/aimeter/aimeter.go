// Package aimeter reads the live table of ai-meter, the metering proxy the
// model calls of this host are sent through: which calls are in flight, from
// which client, at which upstream, and whether an upstream's gate is closed
// for a spent quota. The table is metadata only: the meter lists no prompt
// and no answer.
package aimeter

import (
	"context"
	"encoding/json/v2"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"time"
)

// The stages a call goes through at the meter, in the meter's own words. A
// call takes a slot when it is sent and gives it back when its attempt ends.
const (
	StageReadingBody = "reading_body"
	StageQueued      = "queued"
	StageSent        = "sent"
	StageReceiving   = "receiving"
	StageStreaming   = "streaming"
	StageRetrying    = "retrying"
)

// Call is one call in flight: who sent it, where it is going, and how far it
// got.
type Call struct {
	Client   string `json:"client"`
	Upstream string `json:"upstream"`
	Stage    string `json:"stage"`
}

// Running says whether the upstream is answering the call now: it was sent
// and its attempt has not ended. Every other call is waiting: in the queue
// for a slot, between two attempts, or still arriving.
func (c Call) Running() bool {
	switch c.Stage {
	case StageSent, StageReceiving, StageStreaming:
		return true
	}
	return false
}

// Gate is the state of an upstream's gate: the calls waiting for a slot, the
// slots taken and the limit, and whether a quota circuit is open.
type Gate struct {
	Waiting        int  `json:"waiting"`
	Inflight       int  `json:"inflight"`
	Limit          int  `json:"limit"`
	QuotaExhausted bool `json:"quota_exhausted"`
	// QuotaResetAt is when the spent window returns its quota, or the zero
	// moment while none is spent.
	QuotaResetAt time.Time `json:"quota_reset_at,omitzero"`
}

// Upstream is one upstream of the meter. Gate is nil at an ungated upstream.
type Upstream struct {
	Name string `json:"name"`
	Gate *Gate  `json:"gate"`
}

// Live is one live snapshot: the calls in flight and every upstream's state.
type Live struct {
	GeneratedAt time.Time  `json:"generated_at"`
	Calls       []Call     `json:"calls"`
	Upstreams   []Upstream `json:"upstreams"`
}

// Upstream is the upstream of the snapshot with that name, or false when the
// meter has none by that name.
func (l Live) Upstream(name string) (Upstream, bool) {
	for _, upstream := range l.Upstreams {
		if upstream.Name == name {
			return upstream, true
		}
	}
	return Upstream{}, false
}

// Client reads the live table of one meter.
type Client struct {
	live *url.URL
	http *http.Client
}

// New makes a client reading the live table of the meter at base, its admin
// plane (for example http://127.0.0.1:8108). The plane answers without a
// key, so the client carries none.
func New(base string, httpClient *http.Client) (*Client, error) {
	parsed, err := url.Parse(base)
	if err != nil {
		return nil, fmt.Errorf("ai meter: address %q: %w", base, err)
	}
	if parsed.Scheme != "http" && parsed.Scheme != "https" {
		return nil, fmt.Errorf("ai meter: address %q has no http or https scheme", base)
	}
	if httpClient == nil {
		httpClient = &http.Client{Timeout: 20 * time.Second}
	}
	return &Client{live: parsed.JoinPath("live.json"), http: httpClient}, nil
}

// Live reads the live table as it stands now.
func (c *Client) Live(ctx context.Context) (Live, error) {
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, c.live.String(), nil)
	if err != nil {
		return Live{}, fmt.Errorf("ai meter: %w", err)
	}
	request.Header.Set("Accept", "application/json")
	response, err := c.http.Do(request)
	if err != nil {
		return Live{}, fmt.Errorf("ai meter: %w", err)
	}
	defer func() { _ = response.Body.Close() }()
	// The table grows with the queue; a few thousand calls are a few
	// megabytes, and nothing here needs more.
	raw, err := io.ReadAll(io.LimitReader(response.Body, 16<<20))
	if err != nil {
		return Live{}, fmt.Errorf("ai meter: reading the answer: %w", err)
	}
	if response.StatusCode != http.StatusOK {
		return Live{}, fmt.Errorf("ai meter: answered %s", response.Status)
	}
	return ParseLive(raw)
}

// ParseLive reads one answer of the meter. A member this reader does not
// know is passed over: the meter's table grows, and a screen that stops
// counting agents over a new column would be the wrong trade.
func ParseLive(raw []byte) (Live, error) {
	var live Live
	if err := json.Unmarshal(raw, &live); err != nil {
		return Live{}, fmt.Errorf("ai meter: reading the answer: %w", err)
	}
	return live, nil
}
