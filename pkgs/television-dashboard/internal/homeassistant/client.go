// Package homeassistant reads Home Assistant's REST API with a long-lived
// token and calls its services. Nothing here speaks the WebSocket API: the
// dashboard needs a picture every few seconds and a handful of buttons.
package homeassistant

import (
	"context"
	"encoding/json/v2"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"strings"
	"time"
)

// State is one entity as Home Assistant's /api/states lists it.
type State struct {
	EntityID    string         `json:"entity_id"`
	State       string         `json:"state"`
	Attributes  map[string]any `json:"attributes"`
	LastChanged time.Time      `json:"last_changed"`
	LastUpdated time.Time      `json:"last_updated"`
}

// The two states Home Assistant gives an entity that has no value. They are
// spelled out in its API and are not numbers.
const (
	StateUnavailable = "unavailable"
	StateUnknown     = "unknown"
)

// HasValue says whether the state is something to show: neither unavailable
// nor unknown nor empty.
func (s State) HasValue() bool {
	switch s.State {
	case "", StateUnavailable, StateUnknown:
		return false
	}
	return true
}

// Attribute is one attribute of the entity, or "" when it is absent or not text.
func (s State) Attribute(name string) string {
	value, ok := s.Attributes[name].(string)
	if !ok {
		return ""
	}
	return value
}

// FriendlyName is the name Home Assistant's interface shows for the entity,
// or the entity id when it has none.
func (s State) FriendlyName() string {
	if name := s.Attribute("friendly_name"); name != "" {
		return name
	}
	return s.EntityID
}

// Unit is the unit the state is measured in, if the entity has one.
func (s State) Unit() string {
	return s.Attribute("unit_of_measurement")
}

// DeviceClass is the entity's device class, if it has one (timestamp,
// temperature, power, ...).
func (s State) DeviceClass() string {
	return s.Attribute("device_class")
}

// Configuration is the part of Home Assistant's configuration the dashboard
// reads: where home is.
type Configuration struct {
	Latitude  float64 `json:"latitude"`
	Longitude float64 `json:"longitude"`
	// TimeZone is the IANA name of home's time zone, as Home Assistant has it.
	TimeZone string `json:"time_zone"`
}

// Client speaks to one Home Assistant.
type Client struct {
	base      *url.URL
	tokenFile string
	http      *http.Client
}

// New makes a client for the Home Assistant at base (for example
// http://127.0.0.1:8117) that authenticates with the long-lived access token
// in tokenFile. The file is read for every request, so a replaced token takes
// effect without a restart.
func New(base, tokenFile string, httpClient *http.Client) (*Client, error) {
	parsed, err := url.Parse(base)
	if err != nil {
		return nil, fmt.Errorf("home assistant: address %q: %w", base, err)
	}
	if parsed.Scheme != "http" && parsed.Scheme != "https" {
		return nil, fmt.Errorf("home assistant: address %q has no http or https scheme", base)
	}
	if tokenFile == "" {
		return nil, errors.New("home assistant: no token file given")
	}
	if httpClient == nil {
		httpClient = &http.Client{Timeout: 10 * time.Second}
	}
	return &Client{base: parsed.JoinPath("api"), tokenFile: tokenFile, http: httpClient}, nil
}

func token(tokenFile string) (string, error) {
	raw, err := os.ReadFile(tokenFile)
	if err != nil {
		return "", fmt.Errorf("home assistant: token file: %w", err)
	}
	text := strings.TrimSpace(string(raw))
	if text == "" {
		return "", errors.New("home assistant: the token file is empty")
	}
	return text, nil
}

// do sends one request and returns the body of a 200 answer. The answer of
// any other status is an error; the token never appears in one.
func (c *Client) do(ctx context.Context, method, path, contentType string, body io.Reader) ([]byte, error) {
	secret, err := token(c.tokenFile)
	if err != nil {
		return nil, err
	}
	address := c.base.JoinPath(path).String()
	request, err := http.NewRequestWithContext(ctx, method, address, body)
	if err != nil {
		return nil, fmt.Errorf("home assistant: %s %s: %w", method, path, err)
	}
	request.Header.Set("Authorization", "Bearer "+secret)
	if contentType != "" {
		request.Header.Set("Content-Type", contentType)
	}
	response, err := c.http.Do(request)
	if err != nil {
		return nil, fmt.Errorf("home assistant: %s %s: %w", method, path, err)
	}
	defer func() { _ = response.Body.Close() }()
	// A state list of some hundred entities is about 200 KB; eight leaves
	// room for years of growth and stops a runaway answer.
	raw, err := io.ReadAll(io.LimitReader(response.Body, 8<<20))
	if err != nil {
		return nil, fmt.Errorf("home assistant: %s %s: reading the answer: %w", method, path, err)
	}
	if response.StatusCode != http.StatusOK {
		return nil, fmt.Errorf(
			"home assistant: %s %s: answered %s: %s",
			method, path, response.Status, snippet(raw),
		)
	}
	return raw, nil
}

func snippet(raw []byte) string {
	const limit = 200
	text := strings.Join(strings.Fields(string(raw)), " ")
	if len(text) > limit {
		return text[:limit] + "..."
	}
	if text == "" {
		return "(no body)"
	}
	return text
}

// States lists every entity Home Assistant has, by entity id.
func (c *Client) States(ctx context.Context) (map[string]State, error) {
	raw, err := c.do(ctx, http.MethodGet, "states", "", nil)
	if err != nil {
		return nil, err
	}
	var list []State
	if err := json.Unmarshal(raw, &list); err != nil {
		return nil, fmt.Errorf("home assistant: states: reading the answer: %w", err)
	}
	states := make(map[string]State, len(list))
	for _, state := range list {
		states[state.EntityID] = state
	}
	return states, nil
}

// Configuration reads where home is.
func (c *Client) Configuration(ctx context.Context) (Configuration, error) {
	raw, err := c.do(ctx, http.MethodGet, "config", "", nil)
	if err != nil {
		return Configuration{}, err
	}
	var configuration Configuration
	if err := json.Unmarshal(raw, &configuration); err != nil {
		return Configuration{}, fmt.Errorf("home assistant: config: reading the answer: %w", err)
	}
	return configuration, nil
}

// CallService calls one service of one domain, for example ("switch",
// "toggle") with {"entity_id": "switch.desk"}. The call returns when Home
// Assistant accepted it, not when the service finished.
func (c *Client) CallService(ctx context.Context, domain, service string, data map[string]any) error {
	if domain == "" || service == "" {
		return fmt.Errorf("home assistant: call service: domain %q, service %q", domain, service)
	}
	if data == nil {
		data = map[string]any{}
	}
	body, err := json.Marshal(data)
	if err != nil {
		return fmt.Errorf("home assistant: call %s.%s: %w", domain, service, err)
	}
	path := "services/" + domain + "/" + service
	_, err = c.do(ctx, http.MethodPost, path, "application/json", strings.NewReader(string(body)))
	return err
}
