// webphone.go — the transport: webphone's wake lane. One route takes a
// call state (POST /hooks/ring, the shared webhook secret as a bearer),
// one public route says whether the service is up (GET /version).
//
// What a 202 proves and what it does not: webphone acknowledges every
// well-formed ring, whatever its push seam did with it — a seam with no
// transport configured ("inert"), an owner with no registered device and
// a delivered wake all answer alike, and no route without a session tells
// the three apart. So the verdict here names the host, the route and the
// secret. The last mile is proven by a drill ring and by nothing else.
package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"regexp"
	"strings"
	"time"
)

// ownerPattern is an extension as webphone parses it: digits.
var ownerPattern = regexp.MustCompile(`^[0-9]+$`)

// Webphone is the client for one webphone origin.
type Webphone struct {
	origin     string
	secretFile string
	client     *http.Client
}

func NewWebphone(origin, secretFile string, timeout time.Duration) *Webphone {
	return &Webphone{
		origin:     strings.TrimRight(origin, "/"),
		secretFile: secretFile,
		client:     &http.Client{Timeout: timeout},
	}
}

// Secret reads the credential on every call, never cached: the stack's
// own ring shim does the same, so a rotated secret bites on the next ring
// and a placeholder never outlives its replacement.
func (w *Webphone) Secret() (string, error) {
	data, err := os.ReadFile(w.secretFile)
	if err != nil {
		return "", err
	}
	return strings.TrimSpace(string(data)), nil
}

// IsPlaceholder says whether a secret value can ring nothing: absent,
// empty, or the word the sops file ships until the owner pastes the value.
func IsPlaceholder(secret string) bool {
	return strings.TrimSpace(secret) == "" || strings.HasPrefix(strings.ToUpper(strings.TrimSpace(secret)), "PLACEHOLDER")
}

// Armed is true once the credential holds a value that is not a
// placeholder. An unreadable credential is unarmed.
func (w *Webphone) Armed() bool {
	secret, err := w.Secret()
	if err != nil {
		return false
	}
	return !IsPlaceholder(secret)
}

// Ring posts one state of one call to the wake lane.
func (w *Webphone) Ring(ctx context.Context, owner, label, callID, state string) (string, error) {
	if !ownerPattern.MatchString(owner) {
		return "", fmt.Errorf("the owner %q is not an extension (digits)", owner)
	}
	if state != "ring" && state != "end" {
		return "", fmt.Errorf("the state %q is neither ring nor end", state)
	}
	secret, err := w.Secret()
	if err != nil {
		return "", fmt.Errorf("reading the webhook secret: %w", err)
	}
	if IsPlaceholder(secret) {
		return "", errors.New("the webhook secret is missing or a placeholder")
	}
	body, err := json.Marshal(map[string]string{
		"owner":   owner,
		"from":    label,
		"call_id": callID,
		"state":   state,
	})
	if err != nil {
		return "", err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, w.origin+"/hooks/ring", bytes.NewReader(body))
	if err != nil {
		return "", err
	}
	req.Header.Set("Authorization", "Bearer "+secret)
	req.Header.Set("Content-Type", "application/json")
	resp, err := w.client.Do(req)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	reply, _ := io.ReadAll(io.LimitReader(resp.Body, 512))
	verdict := fmt.Sprintf("HTTP %d %s", resp.StatusCode, firstLine(string(reply)))
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return verdict, fmt.Errorf("webphone answered %s", verdict)
	}
	return verdict, nil
}

// Reach asks webphone's public version route: the one answer that says
// the host and the service are up without a session. It returns the
// version webphone reports.
func (w *Webphone) Reach(ctx context.Context) (string, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, w.origin+"/version", nil)
	if err != nil {
		return "", err
	}
	resp, err := w.client.Do(req)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 4<<10))
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return "", fmt.Errorf("GET /version answered HTTP %d", resp.StatusCode)
	}
	var version struct {
		Version string `json:"version"`
	}
	if err := json.Unmarshal(body, &version); err != nil || version.Version == "" {
		return "", fmt.Errorf("GET /version answered no version")
	}
	return version.Version, nil
}

func firstLine(text string) string {
	line, _, _ := strings.Cut(text, "\n")
	return strings.TrimSpace(line)
}
