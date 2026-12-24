package aimeter

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

// liveAnswer is an answer of the meter as it stands: two calls running at
// zai, one waiting there, a local upstream with both its models unloaded,
// and a member nobody here reads.
const liveAnswer = `{
  "generated_at": "2026-12-24T09:04:38.448266724+01:00",
  "calls": [
    {"id": 12025, "client": "crush", "upstream": "zai", "model": "glm-5.4", "stage": "streaming", "queue_place": 1798098826319681566},
    {"client": "crush-broadwell", "upstream": "llama-chat", "model": "qwen", "stage": "reading_body"},
    {"client": "paperless-gpt", "upstream": "zai", "stage": "sent"},
    {"client": "crush", "upstream": "zai", "stage": "queued"},
    {"client": "crush", "upstream": "synthetic", "stage": "retrying"},
    {"client": "crush", "upstream": "zai", "stage": "receiving"}
  ],
  "upstreams": [
    {"name": "zai", "gate": {"waiting": 1, "inflight": 2, "limit": 6, "quota_exhausted": true, "quota_reset_at": "2026-12-24T10:58:44Z"}, "priority_aging_seconds": 60},
    {"name": "gemini", "gate": null},
    {"name": "llama-chat", "gate": {"waiting": 0, "inflight": 0, "limit": 4, "quota_exhausted": false},
     "model_states": [{"model": "qwen", "loaded": false}], "model_state_read_ok": true}
  ]
}`

func TestLiveAsksTheAdminPlaneForItsTable(t *testing.T) {
	seen := make(chan *http.Request, 1)
	meter := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		seen <- request.Clone(request.Context())
		writer.Header().Set("Content-Type", "application/json")
		_, _ = writer.Write([]byte(liveAnswer))
	}))
	defer meter.Close()

	client, err := New(meter.URL+"/", nil)
	if err != nil {
		t.Fatalf("a good address: %v", err)
	}
	live, err := client.Live(context.Background())
	if err != nil {
		t.Fatalf("reading the table: %v", err)
	}
	request := <-seen
	if request.Method != http.MethodGet || request.URL.Path != "/live.json" {
		t.Errorf("asked %s %s", request.Method, request.URL.Path)
	}
	if request.Header.Get("Accept") != "application/json" || request.Header.Get("Authorization") != "" {
		t.Errorf("the request carries %q and the authorization %q", request.Header.Get("Accept"), request.Header.Get("Authorization"))
	}
	if len(live.Calls) != 6 || len(live.Upstreams) != 3 {
		t.Fatalf("the table: %+v", live)
	}
	if live.GeneratedAt.Month() != time.December || live.GeneratedAt.Hour() != 9 {
		t.Errorf("the meter's clock: %s", live.GeneratedAt)
	}
}

func TestParseReadsTheCallsAndTheGates(t *testing.T) {
	live, err := ParseLive([]byte(liveAnswer))
	if err != nil {
		t.Fatalf("a good answer: %v", err)
	}
	if live.Calls[0] != (Call{Client: "crush", Upstream: "zai", Stage: StageStreaming}) {
		t.Errorf("the first call: %+v", live.Calls[0])
	}
	zai, known := live.Upstream("zai")
	if !known || zai.Gate == nil || !zai.Gate.QuotaExhausted {
		t.Fatalf("the gate of zai: %+v", zai)
	}
	if want := time.Date(2026, 12, 24, 10, 58, 44, 0, time.UTC); !zai.Gate.QuotaResetAt.Equal(want) {
		t.Errorf("the quota returns at %s, wanted %s", zai.Gate.QuotaResetAt, want)
	}
	local, _ := live.Upstream("llama-chat")
	if local.Gate == nil || local.Gate.QuotaExhausted || !local.Gate.QuotaResetAt.IsZero() || local.Gate.Limit != 4 {
		t.Errorf("the gate of the local brain: %+v", local.Gate)
	}
	gemini, _ := live.Upstream("gemini")
	if gemini.Gate != nil {
		t.Errorf("an ungated upstream has a gate: %+v", gemini.Gate)
	}
	if _, known := live.Upstream("kimi"); known {
		t.Errorf("the meter was given an upstream it does not have")
	}
}

func TestRunningIsACallTheUpstreamIsAnswering(t *testing.T) {
	cases := map[string]bool{
		StageReadingBody: false, StageQueued: false, StageRetrying: false, "": false, "a stage nobody knows": false,
		StageSent: true, StageReceiving: true, StageStreaming: true,
	}
	for stage, want := range cases {
		if got := (Call{Stage: stage}).Running(); got != want {
			t.Errorf("stage %q running %t, wanted %t", stage, got, want)
		}
	}
}

func TestLiveNamesItsRefusal(t *testing.T) {
	refused := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, _ *http.Request) {
		writer.WriteHeader(http.StatusServiceUnavailable)
		_, _ = writer.Write([]byte("the meter is starting"))
	}))
	defer refused.Close()
	client, err := New(refused.URL, nil)
	if err != nil {
		t.Fatalf("the address of a meter that refuses: %v", err)
	}
	_, err = client.Live(context.Background())
	if err == nil || err.Error() != "ai meter: answered 503 Service Unavailable" {
		t.Errorf("a refusal: %v", err)
	}

	gone, err := New("http://127.0.0.1:1", &http.Client{Timeout: 2 * time.Second})
	if err != nil {
		t.Fatalf("an address nobody serves: %v", err)
	}
	if _, err := gone.Live(context.Background()); err == nil || !strings.HasPrefix(err.Error(), "ai meter: ") {
		t.Errorf("a meter that is not there: %v", err)
	}
}

func TestLiveRefusesAnAnswerThatIsNotATable(t *testing.T) {
	if _, err := ParseLive([]byte(`<html>a login page</html>`)); err == nil || !strings.Contains(err.Error(), "ai meter: reading the answer") {
		t.Errorf("a page: %v", err)
	}
	if _, err := ParseLive([]byte(`{"calls": "none"}`)); err == nil {
		t.Errorf("calls that are no list")
	}
	// Nothing in the table is not an error: the table is empty.
	empty, err := ParseLive([]byte(`{}`))
	if err != nil || empty.Calls != nil || empty.Upstreams != nil {
		t.Errorf("an empty table: %+v, %v", empty, err)
	}
}

func TestNewRefusesAnAddressItCannotAsk(t *testing.T) {
	for _, address := range []string{"", "127.0.0.1:8108", "ftp://127.0.0.1:8108", "http://127.0.0.1:8108/%zz"} {
		if client, err := New(address, nil); err == nil || client != nil || !strings.HasPrefix(err.Error(), "ai meter: ") {
			t.Errorf("%q gave %v", address, err)
		}
	}
	for _, address := range []struct{ given, table string }{
		{"http://127.0.0.1:8108", "http://127.0.0.1:8108/live.json"},
		{"http://127.0.0.1:8108/", "http://127.0.0.1:8108/live.json"},
		{"http://example.invalid/meter", "http://example.invalid/meter/live.json"},
	} {
		client, err := New(address.given, nil)
		if err != nil {
			t.Fatalf("%q: %v", address.given, err)
		}
		if client.http == nil || client.live.String() != address.table {
			t.Errorf("%q asks %q, wanted %q", address.given, client.live, address.table)
		}
	}
}
