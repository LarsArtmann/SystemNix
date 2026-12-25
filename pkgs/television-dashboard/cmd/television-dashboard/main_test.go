package main

import (
	"bufio"
	"errors"
	"flag"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"syscall"
	"testing"
	"time"

	// The time of home by name, on any machine.
	_ "time/tzdata"

	"github.com/larsartmann/systemnix/television-dashboard/internal/page"
)

const layoutText = `{
  "title": "Home",
  "weather": true,
  "groups": [{"name": "The desk", "readings": [{"entity": "sensor.power", "label": "Power now"}]}],
  "toggles": [{"entity": "switch.monitor", "label": "Monitor"}]
}`

// agentsLayoutText is that layout with the block about the AI agents.
const agentsLayoutText = `{
  "title": "Home",
  "weather": true,
  "groups": [{"name": "The desk", "readings": [{"entity": "sensor.power", "label": "Power now"}]}],
  "toggles": [{"entity": "switch.monitor", "label": "Monitor"}],
  "ai": {
    "agents": ["crush", "crush-broadwell"],
    "providers": [
      {"upstream": "zai", "label": "Z.ai", "quota": "zai", "windows": ["5-hour burst"]},
      {"upstream": "llama-chat", "label": "Local brain"}
    ]
  }
}`

func write(t *testing.T, name, text string) string {
	t.Helper()
	path := filepath.Join(t.TempDir(), name)
	if err := os.WriteFile(path, []byte(text), 0o600); err != nil {
		t.Fatalf("writing %s: %v", name, err)
	}
	return path
}

func TestParseReadsTheCommandLine(t *testing.T) {
	var output strings.Builder
	settings, err := parse([]string{
		"-listen", "127.0.0.1:8124", "-home-assistant", "http://127.0.0.1:8117", "-token-file", "/run/token",
		"-layout", "/etc/layout.json", "-origin", "https://tv.example", "-weather-url", "", "-font-file", "/font.ttf",
		"-poll", "3s", "-weather-every", "20m", "-quotas-every", "45s", "-timeout", "2s", "-log-format", "json", "-check-config",
		"-ai-meter", "http://127.0.0.1:8108", "-quotaboard", "http://127.0.0.1:8791",
	}, &output)
	if err != nil {
		t.Fatalf("a good command line: %v", err)
	}
	if settings.listen != "127.0.0.1:8124" || settings.assistant != "http://127.0.0.1:8117" || settings.tokenFile != "/run/token" ||
		settings.layoutFile != "/etc/layout.json" || settings.origin != "https://tv.example" || settings.weatherURL != "" || settings.fontFile != "/font.ttf" {
		t.Errorf("the addresses: %+v", settings)
	}
	if settings.meterURL != "http://127.0.0.1:8108" || settings.boardURL != "http://127.0.0.1:8791" {
		t.Errorf("the meter and the quota board: %+v", settings)
	}
	if settings.poll != 3*time.Second || settings.weatherEvery != 20*time.Minute || settings.quotasEvery != 45*time.Second || settings.timeout != 2*time.Second {
		t.Errorf("the durations: %+v", settings)
	}
	if settings.logFormat != "json" || !settings.checkConfig {
		t.Errorf("the format and the check: %+v", settings)
	}
	if output.String() != "" {
		t.Errorf("a good command line printed %q", output.String())
	}
}

func TestParseHasDefaultsThatServeAScreen(t *testing.T) {
	var output strings.Builder
	settings, err := parse(nil, &output)
	if err != nil {
		t.Fatalf("no arguments: %v", err)
	}
	if settings.poll != 2*time.Second || settings.weatherEvery != 15*time.Minute || settings.quotasEvery != 30*time.Second || settings.timeout != 5*time.Second {
		t.Errorf("the durations: %+v", settings)
	}
	if settings.logFormat != "text" || settings.weatherURL == "" || settings.meterURL != "" || settings.boardURL != "" {
		t.Errorf("the format, the forecast, the meter and the quota board: %+v", settings)
	}
}

func TestParseNamesWhatItDoesNotUnderstand(t *testing.T) {
	var output strings.Builder
	_, err := parse([]string{"-nope"}, &output)
	if err == nil || !strings.Contains(err.Error(), "-nope") || !strings.Contains(output.String(), "Usage of television-dashboard:") {
		t.Errorf("a flag nobody knows: %v, %q", err, output.String())
	}
	output.Reset()
	_, err = parse([]string{"somewhere"}, &output)
	if err == nil || err.Error() != "not an option: somewhere (run with -h for the usage)" {
		t.Errorf("a word that is no option: %v", err)
	}
	output.Reset()
	_, err = parse([]string{"-poll", "soon"}, &output)
	if err == nil || !strings.Contains(err.Error(), "soon") {
		t.Errorf("a duration nobody can read: %v", err)
	}
}

func TestHelpIsWhatWasAskedFor(t *testing.T) {
	var output strings.Builder
	_, err := parse([]string{"-h"}, &output)
	if !errors.Is(err, flag.ErrHelp) {
		t.Fatalf("-h: %v", err)
	}
	for _, wanted := range []string{"-listen", "-home-assistant", "-token-file", "-layout", "-check-config", "-ai-meter", "-quotaboard", "-quotas-every"} {
		if !strings.Contains(output.String(), wanted) {
			t.Errorf("the usage does not name %s", wanted)
		}
	}
}

func TestRunRefusesWhatItNeeds(t *testing.T) {
	good := write(t, "layout.json", layoutText)
	withAgents := write(t, "agents.json", agentsLayoutText)
	empty := write(t, "empty.json", "{}")
	serve := func(layout string, more ...string) []string {
		arguments := []string{"-layout", layout, "-listen", "127.0.0.1:0", "-home-assistant", "http://127.0.0.1:1", "-token-file", "/run/token"}
		return append(arguments, more...)
	}
	agents := func(more ...string) []string {
		return append([]string{"-layout", withAgents, "-listen", "127.0.0.1:0", "-home-assistant", "http://127.0.0.1:1", "-token-file", "/run/token"}, more...)
	}
	cases := []struct {
		name      string
		arguments []string
		want      string
	}{
		{"nothing at all", nil, "-layout is required"},
		{"a layout but nothing to serve with", []string{"-layout", good}, "-listen -home-assistant -token-file is required"},
		{"a layout that is not there", []string{"-layout", good + ".nowhere"}, "layout: "},
		{"a layout that shows nothing", []string{"-layout", empty, "-listen", "127.0.0.1:0"}, "nothing to show"},
		{"a poll of nothing", serve(good, "-poll", "0s"), "-poll, -timeout, -weather-every and -quotas-every must be longer than zero"},
		{"a timeout of nothing", serve(good, "-timeout", "-1s"), "-poll, -timeout, -weather-every and -quotas-every must be longer than zero"},
		{"a quotas cadence of nothing", serve(good, "-quotas-every", "0s"), "-poll, -timeout, -weather-every and -quotas-every must be longer than zero"},
		{"a block about the agents without a meter", serve(withAgents), "-ai-meter is required: the layout has a block about the AI agents"},
		{"quota windows without a quota board", agents("-ai-meter", "http://127.0.0.1:8108"), "-quotaboard is required: the block about the AI agents names quota windows"},
		{"a meter without a scheme", agents("-ai-meter", "127.0.0.1:8108", "-quotaboard", "http://127.0.0.1:8791"), "ai meter: address"},
		{"a quota board without a scheme", agents("-ai-meter", "http://127.0.0.1:8108", "-quotaboard", "127.0.0.1:8791"), "quota board: address"},
		{"a log format nobody reads", serve(good, "-log-format", "yaml"), `-log-format is text or json, not "yaml"`},
		{"an assistant without a scheme", []string{"-layout", good, "-listen", "127.0.0.1:0", "-home-assistant", "127.0.0.1:8117", "-token-file", "/run/token"}, "home assistant: address"},
		{"a word that is no option", serve(good, "somewhere"), "not an option: somewhere"},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			err := run(testCase.arguments)
			if err == nil || !strings.Contains(err.Error(), testCase.want) {
				t.Fatalf("wanted an error with %q, got %v", testCase.want, err)
			}
		})
	}
}

func TestRunChecksTheLayoutAndExits(t *testing.T) {
	if err := run([]string{"-layout", write(t, "layout.json", layoutText), "-check-config"}); err != nil {
		t.Errorf("a good layout is refused: %v", err)
	}
	err := run([]string{"-layout", write(t, "broken.json", `{"groups": [{"name": "A", "readings": [{"entity": "no"}]}]}`), "-check-config"})
	if err == nil || !strings.Contains(err.Error(), `"no" is not an entity id`) {
		t.Errorf("a broken layout: %v", err)
	}
	if _, err := newLogger("yaml"); err == nil {
		t.Errorf("a log format nobody reads")
	}
	if logger, err := newLogger("json"); err != nil || logger == nil {
		t.Errorf("the json logger: %v", err)
	}
}

// fakeHome is a Home Assistant that knows one reading and one switch, and
// writes down every service it is asked for.
type fakeHome struct {
	seen struct {
		authorization string
		services      []string
	}
	sync.Mutex
}

func (f *fakeHome) serve(writer http.ResponseWriter, request *http.Request) {
	f.Lock()
	f.seen.authorization = request.Header.Get("Authorization")
	f.Unlock()
	writer.Header().Set("Content-Type", "application/json")
	switch request.URL.Path {
	case "/api/states":
		_, _ = io.WriteString(writer, `[
			{"entity_id": "sensor.power", "state": "22.14", "attributes": {"friendly_name": "Metered power", "unit_of_measurement": "W"}},
			{"entity_id": "switch.monitor", "state": "off"}
		]`)
	case "/api/config":
		_, _ = io.WriteString(writer, `{"latitude": 52.1, "longitude": 21.0, "time_zone": "Europe/Berlin"}`)
	case "/api/services/homeassistant/toggle":
		f.Lock()
		f.seen.services = append(f.seen.services, request.URL.Path)
		f.Unlock()
		_, _ = io.WriteString(writer, `[]`)
	default:
		http.NotFound(writer, request)
	}
}

// forecastAnswer is an answer of the forecast service that is true at now:
// overcast for twelve hours, four days of it.
func forecastAnswer(now time.Time) string {
	zone, err := time.LoadLocation("Europe/Berlin")
	if err != nil {
		panic(err)
	}
	local := now.In(zone)
	running := local.Truncate(time.Hour)
	quoted := func(values []string) string { return `"` + strings.Join(values, `", "`) + `"` }
	repeat := func(value string) string { return strings.TrimSuffix(strings.Repeat(value+",", 12), ",") }
	days_ := func(value string, count int) string { return strings.TrimSuffix(strings.Repeat(value+",", count), ",") }
	var times []string
	for hour := range 12 {
		times = append(times, running.Add(time.Duration(hour)*time.Hour).Format("2006-01-02T15:04"))
	}
	var days, sunrises, sunsets []string
	for day := range 4 {
		date := time.Date(local.Year(), local.Month(), local.Day()+day, 0, 0, 0, 0, zone)
		days = append(days, date.Format("2006-01-02"))
		sunrises = append(sunrises, date.Add(8*time.Hour+10*time.Minute).Format("2006-01-02T15:04"))
		sunsets = append(sunsets, date.Add(15*time.Hour+55*time.Minute).Format("2006-01-02T15:04"))
	}
	return fmt.Sprintf(`{
		"latitude": 52.1, "longitude": 21.0, "timezone": "Europe/Berlin",
		"current": {"time": "%s", "temperature_2m": 3.4, "relative_humidity_2m": 87,
			"apparent_temperature": 1.0, "is_day": 0, "precipitation": 0.0, "weather_code": 3, "wind_speed_10m": 9.8},
		"hourly": {"time": [%s], "temperature_2m": [%s], "precipitation_probability": [%s], "weather_code": [%s]},
		"daily": {"time": [%s], "weather_code": [%s], "temperature_2m_max": [%s], "temperature_2m_min": [%s],
			"sunrise": [%s], "sunset": [%s], "precipitation_probability_max": [%s]}
	}`,
		running.Format("2006-01-02T15:04"),
		quoted(times), repeat("3.0"), repeat("10"), repeat("3"),
		quoted(days), days_("3", 4), days_("4.0", 4), days_("2.0", 4),
		quoted(sunrises), quoted(sunsets), days_("20", 4),
	)
}

func freePort(t *testing.T) string {
	t.Helper()
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("a port: %v", err)
	}
	address := listener.Addr().String()
	if err := listener.Close(); err != nil {
		t.Fatalf("giving the port back: %v", err)
	}
	return address
}

func TestRunServesTheScreenUntilItIsStopped(t *testing.T) {
	assistant := &fakeHome{}
	home := httptest.NewServer(http.HandlerFunc(assistant.serve))
	defer home.Close()
	forecast := httptest.NewServer(http.HandlerFunc(func(writer http.ResponseWriter, _ *http.Request) {
		writer.Header().Set("Content-Type", "application/json")
		_, _ = io.WriteString(writer, forecastAnswer(time.Now()))
	}))
	defer forecast.Close()
	address := freePort(t)
	token := write(t, "token", "a-token\n")

	stopped := make(chan error, 1)
	go func() {
		stopped <- run([]string{
			"-listen", address, "-home-assistant", home.URL, "-token-file", token,
			"-layout", write(t, "layout.json", layoutText), "-weather-url", forecast.URL,
			"-origin", "https://tv.example", "-poll", "100ms", "-log-format", "json",
		})
	}()
	wanted := []string{`"title":"Home"`, `"value":"22.14"`, `"label":"Power now"`, `"unit":"W"`, `"available":true`, "Overcast", `"problems":[]`}
	snapshot := waitFor(t, "http://"+address, wanted...)
	for _, text := range wanted {
		if !strings.Contains(snapshot, text) {
			t.Errorf("the snapshot has no %s: %s", text, snapshot)
		}
	}
	home_, err := time.LoadLocation("Europe/Berlin")
	if err != nil {
		t.Fatal(err)
	}
	_, offset := time.Now().In(home_).Zone()
	if !strings.Contains(snapshot, fmt.Sprintf(`"minutesEast":%d`, offset/60)) {
		t.Errorf("the time of the screen is not the time of home: %s", snapshot)
	}

	// A button reaches the Home Assistant that was named, with the token.
	button, err := http.NewRequest(http.MethodPost, "http://"+address+"/api/toggle", strings.NewReader(`{"entity":"switch.monitor"}`))
	if err != nil {
		t.Fatalf("the button: %v", err)
	}
	button.Header.Set("Origin", "https://tv.example")
	button.Header.Set("Content-Type", "application/json")
	answer, err := http.DefaultClient.Do(button)
	if err != nil {
		t.Fatalf("pressing the button: %v", err)
	}
	_, _ = io.Copy(io.Discard, answer.Body)
	_ = answer.Body.Close()
	if answer.StatusCode != http.StatusOK {
		t.Errorf("the button: %d", answer.StatusCode)
	}
	assistant.Lock()
	calls, authorization := len(assistant.seen.services), assistant.seen.authorization
	assistant.Unlock()
	if calls != 1 || authorization != "Bearer a-token" {
		t.Errorf("Home Assistant was asked %d times with %q", calls, authorization)
	}

	// SIGTERM is what systemd sends: the service ends and lets the port go.
	if err := syscall.Kill(syscall.Getpid(), syscall.SIGTERM); err != nil {
		t.Fatalf("the signal: %v", err)
	}
	select {
	case err := <-stopped:
		if err != nil {
			t.Fatalf("the service ended with %v", err)
		}
	case <-time.After(15 * time.Second):
		t.Fatalf("the service did not stop on SIGTERM")
	}
	if _, err := http.Get("http://" + address + "/healthz"); err == nil {
		t.Errorf("the port still answers after the service stopped")
	}
}

// waitFor reads the first picture of the screen that carries every wanted
// text, or gives up. The service answers before Home Assistant answered
// once (a picture that says it is waiting), so a caller that reads figures
// waits for them: under load the first picture of 200 was that waiting one
// once in twenty runs.
func waitFor(t *testing.T, address string, wanted ...string) string {
	t.Helper()
	deadline := time.Now().Add(20 * time.Second)
	picture := ""
	for time.Now().Before(deadline) {
		answer, err := http.Get(address + "/api/snapshot")
		if err == nil {
			raw, _ := io.ReadAll(answer.Body)
			_ = answer.Body.Close()
			if answer.StatusCode == http.StatusOK {
				picture = string(raw)
				if shows(picture, wanted) {
					return picture
				}
			}
		}
		time.Sleep(50 * time.Millisecond)
	}
	if len(wanted) == 0 {
		t.Fatalf("the screen never got a picture from %s", address)
	} else {
		t.Fatalf("the screen never showed %q from %s; its last picture: %s", wanted, address, picture)
	}
	return ""
}

// shows says whether a picture carries every wanted text.
func shows(picture string, wanted []string) bool {
	for _, text := range wanted {
		if !strings.Contains(picture, text) {
			return false
		}
	}
	return true
}

// The page on the set holds the event stream for as long as it is open, and
// a stop arrives while it does. On 2026-12-22 the stop of the switch waited
// out its deadline on that stream and the service ended with exit 1, which
// fired the failure route. A stop with a stream open is clean and at once.
func TestRunStopsCleanlyWhileAPageHoldsTheStream(t *testing.T) {
	assistant := &fakeHome{}
	home := httptest.NewServer(http.HandlerFunc(assistant.serve))
	defer home.Close()
	address := freePort(t)
	token := write(t, "token", "a-token\n")

	stopped := make(chan error, 1)
	go func() {
		stopped <- run([]string{
			"-listen", address, "-home-assistant", home.URL, "-token-file", token,
			"-layout", write(t, "layout.json", layoutText), "-poll", "100ms", "-log-format", "json",
		})
	}()
	waitFor(t, "http://"+address)
	stream, err := http.Get("http://" + address + "/events")
	if err != nil {
		t.Fatalf("the stream: %v", err)
	}
	defer func() { _ = stream.Body.Close() }()
	event, err := bufio.NewReader(stream.Body).ReadString('\n')
	if err != nil || !strings.HasPrefix(event, "event: snapshot") {
		t.Fatalf("the first picture of the stream: %q %v", event, err)
	}
	metrics, err := http.Get("http://" + address + "/metrics")
	if err != nil {
		t.Fatalf("the metrics: %v", err)
	}
	counted, _ := io.ReadAll(metrics.Body)
	_ = metrics.Body.Close()
	if !strings.Contains(string(counted), "television_dashboard_clients 1") {
		t.Fatalf("the stream is not counted as open: %s", counted)
	}

	sent := time.Now()
	if err := syscall.Kill(syscall.Getpid(), syscall.SIGTERM); err != nil {
		t.Fatalf("the signal: %v", err)
	}
	select {
	case err := <-stopped:
		if err != nil {
			t.Fatalf("the service ended with %v", err)
		}
		// Far under the five seconds of the deadline: the stream was told,
		// not waited out.
		if took := time.Since(sent); took > 2*time.Second {
			t.Errorf("the stop took %s: the deadline was waited out", took)
		}
	case <-time.After(15 * time.Second):
		t.Fatalf("the service did not stop on SIGTERM")
	}
	if _, err := io.ReadAll(stream.Body); err != nil {
		t.Errorf("the stream did not end cleanly: %v", err)
	}
	if _, err := http.Get("http://" + address + "/healthz"); err == nil {
		t.Errorf("the port still answers after the service stopped")
	}
}

// A page stays open on the set for days, through deploys: it carries the
// version of its files and asks the service for the one it serves now.
func TestTheScreenTellsTheVersionOfItsPage(t *testing.T) {
	assistant := &fakeHome{}
	home := httptest.NewServer(http.HandlerFunc(assistant.serve))
	defer home.Close()
	address := freePort(t)
	token := write(t, "token", "a-token\n")

	stopped := make(chan error, 1)
	go func() {
		stopped <- run([]string{
			"-listen", address, "-home-assistant", home.URL, "-token-file", token,
			"-layout", write(t, "layout.json", layoutText), "-poll", "100ms", "-log-format", "json",
		})
	}()
	defer func() {
		_ = syscall.Kill(syscall.Getpid(), syscall.SIGTERM)
		if err := <-stopped; err != nil {
			t.Errorf("the service ended with %v", err)
		}
	}()
	waitFor(t, "http://"+address)
	served, err := http.Get("http://" + address + "/page-version")
	if err != nil {
		t.Fatalf("the version: %v", err)
	}
	version, _ := io.ReadAll(served.Body)
	_ = served.Body.Close()
	if got := strings.TrimSpace(string(version)); got != page.Version() {
		t.Errorf("the version served is %q; the page is made of %q", got, page.Version())
	}
	answer, err := http.Get("http://" + address + "/")
	if err != nil {
		t.Fatalf("the page: %v", err)
	}
	html, _ := io.ReadAll(answer.Body)
	_ = answer.Body.Close()
	if wanted := `<meta name="page-version" content="` + page.Version() + `"`; !strings.Contains(string(html), wanted) {
		t.Errorf("the page does not carry its version; it has no %s", wanted)
	}
}
