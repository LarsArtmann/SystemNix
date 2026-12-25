package main

import (
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"syscall"
	"testing"
	"time"
)

// fakeMeter is the admin plane of the meter with a table of two agents at
// work: one being answered by z.ai and one waiting there.
func fakeMeter(writer http.ResponseWriter, request *http.Request) {
	if request.URL.Path != "/live.json" {
		http.NotFound(writer, request)
		return
	}
	writer.Header().Set("Content-Type", "application/json")
	_, _ = io.WriteString(writer, `{
		"generated_at": "2026-12-24T13:07:11+01:00",
		"calls": [
			{"client": "crush", "upstream": "zai", "model": "glm-5.4", "stage": "streaming"},
			{"client": "crush-broadwell", "upstream": "zai", "model": "glm-5.4", "stage": "queued"},
			{"client": "paperless-gpt", "upstream": "zai", "model": "glm-5.4", "stage": "sent"}
		],
		"upstreams": [
			{"name": "zai", "gate": {"waiting": 1, "inflight": 1, "limit": 6}},
			{"name": "llama-chat", "gate": {"limit": 4}}
		]
	}`)
}

// fakeBoard is a quota board that read the plan of z.ai: its burst half
// used, back in an hour.
func fakeBoard(writer http.ResponseWriter, request *http.Request) {
	if request.URL.Path != "/api/quotas" {
		http.NotFound(writer, request)
		return
	}
	writer.Header().Set("Content-Type", "application/json")
	_, _ = io.WriteString(writer, fmt.Sprintf(`{
		"generatedAt": "%s",
		"providers": [{"provider": "zai", "displayName": "Z.ai GLM Coding Plan", "state": "ok", "fetchedAt": "%s",
			"windows": [{"label": "5-hour burst", "usedPercent": 55, "tone": "success", "resetsAt": "%s", "resetKind": "reset"}]}]
	}`, time.Now().UTC().Format(time.RFC3339), time.Now().UTC().Format(time.RFC3339), time.Now().Add(time.Hour).UTC().Format(time.RFC3339)))
}

// serveAgents runs the service on a free port with the block about the AI
// agents, against the meter and the quota board named, until it is stopped.
func serveAgents(t *testing.T, meter, board string) (address string, stopped chan error) {
	t.Helper()
	assistant := &fakeHome{}
	home := httptest.NewServer(http.HandlerFunc(assistant.serve))
	t.Cleanup(home.Close)
	address = freePort(t)
	token := write(t, "token", "a-token\n")
	stopped = make(chan error, 1)
	go func() {
		stopped <- run([]string{
			"-listen", address, "-home-assistant", home.URL, "-token-file", token,
			"-layout", write(t, "layout.json", agentsLayoutText), "-weather-url", "",
			"-ai-meter", meter, "-quotaboard", board, "-poll", "100ms", "-timeout", "2s", "-quotas-every", "300ms",
		})
	}()
	t.Cleanup(func() {
		_ = syscall.Kill(syscall.Getpid(), syscall.SIGTERM)
		select {
		case err := <-stopped:
			if err != nil {
				t.Errorf("the service ended with %v", err)
			}
		case <-time.After(15 * time.Second):
			t.Errorf("the service did not stop on SIGTERM")
		}
	})
	return address, stopped
}

// waitUntil reads the screen until its picture carries the words, or gives
// up.
func waitUntil(t *testing.T, address, wanted string) string {
	t.Helper()
	deadline := time.Now().Add(20 * time.Second)
	for time.Now().Before(deadline) {
		answer, err := http.Get(address + "/api/snapshot")
		if err == nil {
			raw, _ := io.ReadAll(answer.Body)
			_ = answer.Body.Close()
			if answer.StatusCode == http.StatusOK && strings.Contains(string(raw), wanted) {
				return string(raw)
			}
		}
		time.Sleep(50 * time.Millisecond)
	}
	t.Fatalf("the screen never said %s", wanted)
	return ""
}

func TestRunShowsTheAgentsAtWorkAndTheirQuota(t *testing.T) {
	meter := httptest.NewServer(http.HandlerFunc(fakeMeter))
	defer meter.Close()
	board := httptest.NewServer(http.HandlerFunc(fakeBoard))
	defer board.Close()
	address, _ := serveAgents(t, meter.URL, board.URL)

	snapshot := waitUntil(t, "http://"+address, `"tone":"accent"`)
	for _, wanted := range []string{
		`"name":"AI agents"`,
		`{"entity":"","label":"Busy now","value":"2","unit":"","tone":"accent"}`,
		`{"entity":"","label":"Z.ai","value":"1 running · 1 waiting","unit":"","tone":"accent"}`,
		`{"entity":"","label":"5-hour burst","value":"55","unit":"%","tone":"success","used":55,"note":"resets `,
		`{"entity":"","label":"Local brain","value":"idle","unit":""}`,
		`"problems":[]`,
	} {
		if !strings.Contains(snapshot, wanted) {
			t.Errorf("the snapshot has no %s: %s", wanted, snapshot)
		}
	}
	// The figure of home is in the same picture.
	if !strings.Contains(snapshot, `"value":"22.14"`) {
		t.Errorf("the snapshot has no figure of home: %s", snapshot)
	}
}

// A meter that does not answer costs the screen its agents and one line
// under the problems, and nothing else: the figures of home come all the
// same, and the service runs on.
func TestASilentMeterIsNamedAndTheFiguresOfHomeStillCome(t *testing.T) {
	board := httptest.NewServer(http.HandlerFunc(fakeBoard))
	defer board.Close()
	address, _ := serveAgents(t, "http://127.0.0.1:1", board.URL)

	snapshot := waitUntil(t, "http://"+address, "The AI meter is not answering; the agents are unknown.")
	for _, wanted := range []string{`{"entity":"","label":"Busy now","value":"—"`, `"value":"22.14"`, `"name":"AI agents"`} {
		if !strings.Contains(snapshot, wanted) {
			t.Errorf("the snapshot has no %s: %s", wanted, snapshot)
		}
	}
	if strings.Contains(snapshot, "quota board") {
		t.Errorf("a problem of the quota board that answers: %s", snapshot)
	}
}
