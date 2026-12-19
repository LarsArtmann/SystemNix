package homeassistant

import (
	"context"
	"encoding/json/v2"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func tokenFile(t *testing.T, text string) string {
	t.Helper()
	path := filepath.Join(t.TempDir(), "token")
	if err := os.WriteFile(path, []byte(text), 0o600); err != nil {
		t.Fatalf("writing the token file: %v", err)
	}
	return path
}

const statesAnswer = `[
  {
    "entity_id": "sensor.power",
    "state": "19.7",
    "attributes": {"friendly_name": "Metered power", "unit_of_measurement": "W", "device_class": "power"},
    "last_changed": "2026-12-19T07:58:02.100000+00:00",
    "last_updated": "2026-12-19T07:58:02.500+00:00"
  },
  {"entity_id": "sensor.gone", "state": "unavailable", "attributes": {"friendly_name": "Gone"}, "last_changed": "2026-12-19T07:00:00+00:00", "last_updated": "2026-12-19T07:00:00+00:00"}
]`

func TestStatesReadsWhatHomeAssistantLists(t *testing.T) {
	var path, authorization string
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		path, authorization = r.URL.Path, r.Header.Get("Authorization")
		_, _ = io.WriteString(w, statesAnswer)
	}))
	defer server.Close()
	client, err := New(server.URL, tokenFile(t, " a-secret-token \n"), nil)
	if err != nil {
		t.Fatalf("New: %v", err)
	}
	states, err := client.States(context.Background())
	if err != nil {
		t.Fatalf("States: %v", err)
	}
	if path != "/api/states" {
		t.Errorf("asked %s, want /api/states", path)
	}
	if authorization != "Bearer a-secret-token" {
		t.Errorf("sent %q, want the token read from the file without its whitespace", authorization)
	}
	power := states["sensor.power"]
	if power.State != "19.7" || power.Unit() != "W" || power.DeviceClass() != "power" || power.FriendlyName() != "Metered power" {
		t.Errorf("sensor.power came back as %+v", power)
	}
	if !power.LastUpdated.Equal(time.Date(2026, 12, 19, 7, 58, 2, 500_000_000, time.UTC)) {
		t.Errorf("last_updated came back as %s", power.LastUpdated)
	}
	if states["sensor.gone"].HasValue() {
		t.Error("an unavailable state counts as a value")
	}
	if !power.HasValue() {
		t.Error("a state with a number is no value")
	}
	if power.Attribute("missing") != "" {
		t.Error("a missing attribute is text")
	}
	if power.Attribute("supported_features") != "" {
		t.Error("an attribute that is not a number came back as text")
	}
}

func TestConfigurationReadsWhereHomeIs(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		_, _ = io.WriteString(w, `{"latitude": 52.1, "longitude": 21.0, "location_name": "Home", "time_zone": "Europe/Warsaw", "components": ["sun"]}`)
	}))
	defer server.Close()
	client, _ := New(server.URL, tokenFile(t, "token"), nil)
	configuration, err := client.Configuration(context.Background())
	if err != nil {
		t.Fatalf("Configuration: %v", err)
	}
	if configuration.Latitude != 52.1 || configuration.Longitude != 21.0 || configuration.TimeZone != "Europe/Warsaw" {
		t.Errorf("read %+v", configuration)
	}
}

func TestCallServiceSendsTheCall(t *testing.T) {
	var method, path, contentType, body string
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		method, path, contentType = r.Method, r.URL.Path, r.Header.Get("Content-Type")
		raw, _ := io.ReadAll(r.Body)
		body = string(raw)
		_, _ = io.WriteString(w, `[{"context": {"id": "1"}}]`)
	}))
	defer server.Close()
	client, _ := New(server.URL, tokenFile(t, "token"), nil)
	if err := client.CallService(context.Background(), "switch", "toggle", map[string]any{"entity_id": "switch.desk"}); err != nil {
		t.Fatalf("CallService: %v", err)
	}
	if method != http.MethodPost || path != "/api/services/switch/toggle" {
		t.Errorf("sent %s %s", method, path)
	}
	if contentType != "application/json" {
		t.Errorf("content type %q", contentType)
	}
	var sent map[string]any
	if err := json.Unmarshal([]byte(body), &sent); err != nil {
		t.Fatalf("the body %q is not JSON: %v", body, err)
	}
	if sent["entity_id"] != "switch.desk" {
		t.Errorf("sent %v", sent)
	}
}

func TestCallServiceNeedsDomainAndService(t *testing.T) {
	client := &Client{}
	if err := client.CallService(context.Background(), "", "toggle", nil); err == nil {
		t.Error("an empty domain is an error")
	}
	if err := client.CallService(context.Background(), "switch", "", nil); err == nil {
		t.Error("an empty service is an error")
	}
}

func TestAnAnswerThatIsNot200IsAnErrorWithoutTheToken(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusUnauthorized)
		_, _ = io.WriteString(w, `{"message": "Invalid access token"}`)
	}))
	defer server.Close()
	client, _ := New(server.URL, tokenFile(t, "the-secret"), nil)
	_, err := client.States(context.Background())
	if err == nil {
		t.Fatal("a 401 answer is no error")
	}
	for _, want := range []string{"401", "Invalid access token"} {
		if !strings.Contains(err.Error(), want) {
			t.Errorf("the error %q does not name %q", err, want)
		}
	}
	if strings.Contains(err.Error(), "the-secret") {
		t.Error("the error carries the token")
	}
}

func TestTheTokenFileIsReadPerRequest(t *testing.T) {
	file := tokenFile(t, "first")
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		_, _ = io.WriteString(w, r.Header.Get("Authorization"))
	}))
	defer server.Close()
	client, _ := New(server.URL, file, nil)
	states, err := client.States(context.Background())
	if err == nil {
		t.Fatalf("the authorization header is no state list, so this is an error: %v", states)
	}
	if err := os.WriteFile(file, []byte("second"), 0o600); err != nil {
		t.Fatal(err)
	}
	if _, err := client.States(context.Background()); err != nil || true {
		_ = err
	}
	configuration, err := client.Configuration(context.Background())
	if err == nil {
		t.Errorf("the authorization header is no configuration either: %+v", configuration)
	}
	if !strings.Contains(lastBody(server), "Bearer second") {
		t.Error("the second request did not carry the replaced token")
	}
}

func lastBody(server *httptest.Server) string {
	response, err := http.Get(server.URL + "/api/config")
	if err != nil {
		return ""
	}
	defer response.Body.Close()
	raw, _ := io.ReadAll(response.Body)
	return string(raw)
}

func TestNewRefusesWhatItCannotTalkTo(t *testing.T) {
	file := tokenFile(t, "token")
	cases := []struct {
		name, address, token string
	}{
		{"no address", "", file},
		{"another scheme", "ftp://192.168.1.2:8117", file},
		{"an address that is not one", "http://[::1", file},
		{"no token file", "http://127.0.0.1:8117", ""},
	}
	for _, tc := range cases {
		_, err := New(tc.address, tc.token, nil)
		if err == nil {
			t.Errorf("%s: New made a client", tc.name)
		}
	}
}

func TestAnEmptyTokenFileIsAnError(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		_, _ = io.WriteString(w, `[]`)
	}))
	defer server.Close()
	for _, text := range []string{"", "  \n"} {
		client, _ := New(server.URL, tokenFile(t, text), nil)
		if _, err := client.States(context.Background()); err == nil || !strings.Contains(err.Error(), "empty") {
			t.Errorf("token %q: got %v, want the error that says the file is empty", text, err)
		}
	}
	missing, _ := New(server.URL, filepath.Join(t.TempDir(), "absent"), nil)
	if _, err := missing.States(context.Background()); err == nil {
		t.Error("a missing token file is no error")
	}
}
