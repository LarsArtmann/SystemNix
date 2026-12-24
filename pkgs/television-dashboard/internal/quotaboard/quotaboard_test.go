package quotaboard

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

// quotasAnswer is an answer of the board as it stood on 2026-12-24: a plan
// whose burst is half used, one whose weekly pool is nearly gone and comes
// back in slices, one that stopped answering, one the board has no key for,
// and a member nobody here reads.
const quotasAnswer = `{
  "generatedAt": "2026-12-24T07:55:52Z",
  "providers": [
    {"provider": "zai", "displayName": "Z.ai GLM Coding Plan", "state": "ok", "fetchedAt": "2026-12-24T07:55:52Z",
     "windows": [
       {"label": "MCP tools (monthly)", "usedPercent": 0, "tone": "success", "detail": "0 of 4k prompts", "resetsAt": "2027-01-02T05:17:46Z", "resetKind": "reset"},
       {"label": "5-hour burst", "usedPercent": 55, "tone": "success", "resetsAt": "2026-12-24T11:58:44Z", "resetKind": "reset", "projectedExhaustAt": "2026-12-24T08:42:37Z"}
     ],
     "premiumBilling": {"inPeak": true, "multiplier": 3, "peakMultiplier": 3, "offPeakMultiplier": 1, "nextChangeAt": "2026-12-24T17:00:00Z", "schedule": "weekdays 9 to 18"}}
  ]},
    {"provider": "synthetic", "displayName": "Synthetic.new Subscription", "state": "ok", "fetchedAt": "2026-12-24T07:55:52Z",
     "windows": [
       {"label": "Weekly credits", "usedPercent": 98.48570217142857, "tone": "danger", "detail": "1.5% of the weekly pool left", "resetsAt": "2026-12-24T08:56:59Z", "resetKind": "refill", "refillPercent": 2},
       {"label": "Search (hourly)", "usedPercent": 0, "tone": "success", "detail": "0 of 250 searches used this hour", "resetsAt": "2026-12-24T08:55:52Z", "resetKind": "reset"}
     ]},
    {"provider": "kimi", "displayName": "Kimi", "state": "error", "error": "context deadline exceeded", "fetchedAt": "2026-12-24T06:40:00Z"},
    {"provider": "openrouter", "displayName": "OpenRouter", "state": "unconfigured", "error": "no API key"}
  ]
}`

func TestQuotasAsksTheBoardForEveryPlan(t *testing.T) {
	seen := make(chan *http.Request, 1)
	board := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		seen <- request.Clone(request.Context())
		writer.Header().Set("Content-Type", "application/json")
		writer.Header().Set("Cache-Control", "no-store")
		_, _ = writer.Write([]byte(quotasAnswer))
	}))
	defer board.Close()

	client, err := New(board.URL, nil)
	if err != nil {
		t.Fatalf("a good address: %v", err)
	}
	quotas, err := client.Quotas(context.Background())
	if err != nil {
		t.Fatalf("reading the quotas: %v", err)
	}
	request := <-seen
	if request.Method != http.MethodGet || request.URL.Path != "/api/quotas" || request.URL.RawQuery != "" {
		t.Errorf("asked %s %s?%s", request.Method, request.URL.Path, request.URL.RawQuery)
	}
	if request.Header.Get("Accept") != "application/json" || request.Header.Get("Authorization") != "" {
		t.Errorf("the request carries %q and the authorization %q", request.Header.Get("Accept"), request.Header.Get("Authorization"))
	}
	if len(quotas.Plans) != 4 {
		t.Fatalf("the plans: %+v", quotas)
	}
	if quotas.GeneratedAt.Hour() != 7 || quotas.GeneratedAt.Location() != time.UTC {
		t.Errorf("the board's clock: %s", quotas.GeneratedAt)
	}
}

func TestParseReadsThePlansAndTheirWindows(t *testing.T) {
	quotas, err := ParseQuotas([]byte(quotasAnswer))
	if err != nil {
		t.Fatalf("a good answer: %v", err)
	}
	zai, known := quotas.Plan("zai")
	if !known || zai.DisplayName != "Z.ai GLM Coding Plan" || zai.State != StateOK || zai.Error != "" {
		t.Fatalf("the plan of z.ai: %+v", zai)
	}
	if len(zai.Windows) != 2 {
		t.Fatalf("the windows of z.ai: %+v", zai.Windows)
	}
	burst, known := zai.Window("5-hour burst")
	if !known || burst.UsedPercent != 55 || burst.Tone != "success" || burst.ResetKind != ResetFull || burst.RefillPercent != nil {
		t.Fatalf("the burst: %+v", burst)
	}
	if want := time.Date(2026, 12, 24, 11, 58, 44, 0, time.UTC); !burst.ResetsAt.Equal(want) {
		t.Errorf("the burst resets at %s, wanted %s", burst.ResetsAt, want)
	}
	if want := time.Date(2026, 12, 24, 8, 42, 37, 0, time.UTC); !burst.ProjectedExhaustAt.Equal(want) {
		t.Errorf("the burst runs dry at %s, wanted %s", burst.ProjectedExhaustAt, want)
	}
	tools, _ := zai.Window("MCP tools (monthly)")
	if !tools.ProjectedExhaustAt.IsZero() || !tools.RefillPercent == nil {
		t.Errorf("a window the board projects nothing for: %+v", tools)
	}

	synthetic, _ := quotas.Plan("synthetic")
	weekly, known := synthetic.Window("Weekly credits")
	if !known || weekly.Tone != "danger" || weekly.ResetKind != ResetRefill || weekly.RefillPercent == nil || *weekly.RefillPercent != 2 {
		t.Fatalf("the weekly pool: %+v", weekly)
	}
	if weekly.UsedPercent < 98.48 || weekly.UsedPercent > 98.49 {
		t.Errorf("the weekly pool is %v used", weekly.UsedPercent)
	}

	kimi, _ := quotas.Plan("kimi")
	if kimi.State != StateError || kimi.Error != "context deadline exceeded" || kimi.Windows != nil {
		t.Errorf("a plan that stopped answering: %+v", kimi)
	}
	if want := time.Date(2026, 12, 24, 6, 40, 0, 0, time.UTC); !kimi.FetchedAt.Equal(want) {
		t.Errorf("kimi was last read at %s", kimi.FetchedAt)
	}
	openrouter, _ := quotas.Plan("openrouter")
	if openrouter.State != StateUnconfigured || !openrouter.FetchedAt.IsZero() {
		t.Errorf("a plan without a key: %+v", openrouter)
	}
	if _, known := quotas.Plan("grok"); known {
		t.Errorf("the board was given a plan it does not track")
	}
	if _, known := zai.Window("Weekly tokens"); known {
		t.Errorf("the plan was given a window it does not report")
	}
}

func TestQuotasNamesItsRefusal(t *testing.T) {
	refused := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, _ *http.Request) {
		writer.WriteHeader(http.StatusForbidden)
	}))
	defer refused.Close()
	client, err := New(refused.URL, nil)
	if err != nil {
		t.Fatalf("the address of a board that refuses: %v", err)
	}
	if _, err := client.Quotas(context.Background()); err == nil || err.Error() != "quota board: answered 403 Forbidden" {
		t.Errorf("a refusal: %v", err)
	}

	gone, err := New("http://127.0.0.1:1", &http.Client{Timeout: 2 * time.Second})
	if err != nil {
		t.Fatalf("an address nobody serves: %v", err)
	}
	if _, err := gone.Quotas(context.Background()); err == nil || !strings.HasPrefix(err.Error(), "quota board: ") {
		t.Errorf("a board that is not there: %v", err)
	}
}

func TestParseQuotasRefusesAnAnswerThatIsNoQuotas(t *testing.T) {
	for _, answer := range []string{`<html>the page of the board</html>`, `{"providers": "none"}`, `{"providers": [{"provider": "zai", "windows": [{"usedPercent": "much"}]}]}`} {
		if _, err := ParseQuotas([]byte(answer)); err == nil || !strings.Contains(err.Error(), "quota board: reading the answer") {
			t.Errorf("%s gave %v", answer, err)
		}
	}
	// A board that tracks nothing is no error: there is no quota to show.
	none, err := ParseQuotas([]byte(`{"generatedAt": "2026-12-24T07:55:52Z", "providers": []}`))
	if err != nil || none.Plans == nil {
		t.Errorf("no plan: %+v, %v", none, err)
	}
}

func TestNewRefusesAnAddressItCannotAsk(t *testing.T) {
	for _, address := range []string{"", "127.0.0.1:8791", "ftp://127.0.0.1:8791", "http://127.0.0.1:8791/%zz"} {
		if client, err := New(address, nil); err == nil || client != nil || !strings.HasPrefix(err.Error(), "quota board: ") {
			t.Errorf("%q gave %v", address, err)
		}
	}
	for _, address := range []struct{ given, quotas string }{
		{"http://127.0.0.1:8791", "http://127.0.0.1:8791/api/quotas"},
		{"http://127.0.0.1:8791/", "http://127.0.0.1:8791/api/quotas"},
		{"http://example.invalid/board", "http://example.invalid/board/api/quotas"},
	} {
		client, err := New(address.given, nil)
		if err != nil {
			t.Fatalf("%q: %v", address.given, err)
		}
		if client.http == nil || client.quotas.String() != address.quotas {
			t.Errorf("%q asks %q, wanted %q", address.given, client.quotas, address.quotas)
		}
	}
}
