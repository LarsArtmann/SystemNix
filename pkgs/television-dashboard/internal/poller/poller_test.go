package poller

import (
	"context"
	"encoding/json/v2"
	"errors"
	"io"
	"log/slog"
	"strings"
	"testing"
	"time"

	// The zone of a test does not depend on the files of the build machine.
	_ "time/tzdata"

	"github.com/larsartmann/systemnix/television-dashboard/internal/homeassistant"
	"github.com/larsartmann/systemnix/television-dashboard/internal/layout"
	"github.com/larsartmann/systemnix/television-dashboard/internal/weather"
)

type fakeAssistant struct {
	states    map[string]homeassistant.State
	statesErr error
	place     homeassistant.Configuration
	placeErr  error
	asked     []string
}

func (f *fakeAssistant) States(context.Context) (map[string]homeassistant.State, error) {
	f.asked = append(f.asked, "states")
	return f.states, f.statesErr
}

func (f *fakeAssistant) Configuration(context.Context) (homeassistant.Configuration, error) {
	f.asked = append(f.asked, "config")
	return f.place, f.placeErr
}

func (f *fakeAssistant) times(what string) int {
	count := 0
	for _, asked := range f.asked {
		if asked == what {
			count += 1
		}
	}
	return count
}

type fakeForecaster struct {
	report weather.Report
	err    error
	asked  int
	place  [2]float64
}

func (f *fakeForecaster) Forecast(_ context.Context, latitude, longitude float64) (weather.Report, error) {
	f.asked += 1
	f.place = [2]float64{latitude, longitude}
	return f.report, f.err
}

// clock is the poller's own clock, moved by hand.
type clock struct {
	moment time.Time
}

func (c *clock) tick(length time.Duration) {
	c.moment = c.moment.Add(length)
}

var file = layout.Layout{
	Title:   "Home",
	Weather: true,
	Groups: []layout.Group{
		{Name: "The desk", Readings: []layout.Item{{Entity: "sensor.power", Label: "Power now"}}},
	},
	Toggles: []layout.Item{{Entity: "switch.monitor"}},
}

func home() *fakeAssistant {
	return &fakeAssistant{
		states: map[string]homeassistant.State{
			"sensor.power":   {EntityID: "sensor.power", State: "22.14", Attributes: map[string]any{"unit_of_measurement": "W", "friendly_name": "Metered power"}},
			"switch.monitor": {EntityID: "switch.monitor", State: "on"},
		},
		place: homeassistant.Configuration{Latitude: 52.1, Longitude: 21.0, TimeZone: "Europe/Berlin"},
	}
}

func forecast() *fakeForecaster {
	evening := time.Date(2026, 12, 19, 18, 0, 0, 0, time.UTC)
	return &fakeForecaster{report: weather.Report{
		Current: weather.Current{Time: evening, Temperature: 2.6, Code: 3},
		Hours:   []weather.Hour{{Time: evening, Temperature: 2.6, Rain: 10, Code: 3}},
		Days: []weather.Day{{
			Date: time.Date(2026, 12, 19, 0, 0, 0, 0, time.UTC),
			Max:  4, Min: 3,
			Sunrise: time.Date(2026, 12, 19, 8, 10, 0, 0, time.UTC),
			Sunset:  time.Date(2026, 12, 19, 15, 55, 0, 0, time.UTC),
			Code:    3,
		}},
	}}
}

// start makes a poller on its own clock: a Saturday evening at home.
func start(t *testing.T, assistant *fakeAssistant, forecaster Forecaster, layoutFile layout.Layout) (*Poller, *clock) {
	t.Helper()
	return startWith(t, Sources{Assistant: assistant, Forecast: forecaster}, layoutFile)
}

func startWith(t *testing.T, sources Sources, layoutFile layout.Layout) (*Poller, *clock) {
	t.Helper()
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	poller := New(sources, layoutFile, Cadence{
		States:        2 * time.Second,
		Configuration: 12 * time.Hour,
		Weather:       15 * time.Minute,
		Quotas:        30 * time.Second,
		Timeout:       5 * time.Second,
		Retry:         time.Minute,
	}, logger)
	watch := &clock{moment: time.Date(2026, 12, 19, 17, 14, 0, 0, time.UTC)}
	poller.now = func() time.Time { return watch.moment }
	return poller, watch
}

func read(t *testing.T, snapshot Snapshot) map[string]any {
	t.Helper()
	var model map[string]any
	if err := json.Unmarshal(snapshot.JSON, &model); err != nil {
		t.Fatalf("the snapshot is not JSON: %v", err)
	}
	return model
}

func problemLines(t *testing.T, snapshot Snapshot) string {
	t.Helper()
	problems, _ := read(t, snapshot)["problems"].([]any)
	words := make([]string, 0, len(problems))
	for _, problem := range problems {
		words = append(words, problem.(string))
	}
	return strings.Join(words, "\n")
}

func TestANewPollerHandsOutAScreenThatSaysItIsWaiting(t *testing.T) {
	poller, _ := start(t, home(), forecast(), file)
	snapshot := poller.Current()
	if snapshot.IsReady() {
		t.Fatalf("nothing was asked, and the snapshot is ready")
	}
	if len(snapshot.JSON) == 0 || snapshot.Version != 1 {
		t.Fatalf("the waiting snapshot: %s", snapshot.Describe())
	}
	model := read(t, snapshot)
	if got := problemLines(t, snapshot); got != "Waiting for the first answer of Home Assistant." {
		t.Errorf("problems: %q", got)
	}
	groups, _ := model["groups"].([]any)
	if len(groups) != 1 || groups[0].(map[string]any)["name"] != "The desk" {
		t.Errorf("the screen has no shape yet: %s", snapshot.JSON)
	}
	if !strings.Contains(string(snapshot.JSON), `"value":"—"`) {
		t.Errorf("a figure without an answer is the missing mark: %s", snapshot.JSON)
	}
}

func TestTheFirstRoundAsksEverythingInTheRightOrder(t *testing.T) {
	assistant, forecaster := home(), forecast()
	poller, _ := start(t, assistant, forecaster, file)
	snapshot := poller.Round(context.Background())
	if strings.Join(assistant.asked, ",") != "states,config" {
		t.Errorf("asked %v", assistant.asked)
	}
	if forecaster.asked != 1 || forecaster.place != [2]float64{52.1, 21} {
		t.Errorf("the forecast was asked %d times for %v", forecaster.asked, forecaster.place)
	}
	if !snapshot.IsReady() || snapshot.Version != 2 {
		t.Fatalf("after the first round: %s", snapshot.Describe())
	}
	picture := string(snapshot.JSON)
	for _, wanted := range []string{`"value":"22.14"`, "Power now", "Overcast", `"on":true`} {
		if !strings.Contains(picture, wanted) {
			t.Errorf("the picture has no %s: %s", wanted, picture)
		}
	}
	if got := problemLines(t, snapshot); got != "" {
		t.Errorf("problems after a good round: %q", got)
	}
	if poller.Current().Version != snapshot.Version {
		t.Errorf("Current is not the round's snapshot")
	}
}

func TestTheSamePictureKeepsItsSnapshot(t *testing.T) {
	poller, watch := start(t, home(), forecast(), file)
	first := poller.Round(context.Background())
	if second := poller.Round(context.Background()); second.Version != first.Version {
		t.Errorf("the same second made a new snapshot: %d then %d", first.Version, second.Version)
	}
	// The clock of the server is part of the picture, so a new second is a
	// new picture.
	watch.tick(time.Second)
	if third := poller.Round(context.Background()); third.Version != first.Version+1 {
		t.Errorf("the next second: version %d, wanted %d", third.Version, first.Version+1)
	}
}

func TestASilentHomeAssistantKeepsTheFiguresItGave(t *testing.T) {
	assistant := home()
	poller, watch := start(t, assistant, forecast(), file)
	poller.Round(context.Background())
	watch.tick(10 * time.Minute)
	assistant.statesErr = errors.New("connection refused")
	snapshot := poller.Round(context.Background())
	if snapshot.IsReady() {
		t.Errorf("a poller without an answer is ready")
	}
	if got := problemLines(t, snapshot); got != "Home Assistant has not answered since 18:14; the figures are from 18:14." {
		t.Errorf("problems: %q", got)
	}
	if !strings.Contains(string(snapshot.JSON), `"value":"22.14"`) {
		t.Errorf("the figures of the last answer are gone: %s", snapshot.JSON)
	}

	assistant.statesErr = nil
	if again := poller.Round(context.Background()); !again.IsReady() || problemLines(t, again) != "" {
		t.Errorf("after the answer came back: %s, %q", again.Describe(), problemLines(t, again))
	}
}

func TestAHomeAssistantThatNeverAnsweredIsNamed(t *testing.T) {
	assistant := home()
	assistant.statesErr = errors.New("connection refused")
	poller, _ := start(t, assistant, forecast(), file)
	snapshot := poller.Round(context.Background())
	if got := problemLines(t, snapshot); got != "Home Assistant is not answering; there are no figures yet." {
		t.Errorf("problems: %q", got)
	}
	if !strings.Contains(string(snapshot.JSON), `"value":"—"`) {
		t.Errorf("a figure without an answer: %s", snapshot.JSON)
	}
	if snapshot.IsReady() {
		t.Errorf("ready without an answer")
	}
}

func TestTheForecastIsAskedAgainOnlyAfterItsWait(t *testing.T) {
	forecaster := forecast()
	forecaster.err = errors.New("timed out")
	poller, watch := start(t, home(), forecaster, file)
	snapshot := poller.Round(context.Background())
	if !snapshot.IsReady() {
		t.Errorf("the forecast is not Home Assistant: %s", snapshot.Describe())
	}
	if got := problemLines(t, snapshot); got != "The forecast service is not answering; the weather is missing." {
		t.Errorf("problems: %q", got)
	}
	if weather, _ := read(t, snapshot)["weather"].(map[string]any); weather["available"] != false {
		t.Errorf("the weather is shown as available: %v", weather)
	}
	watch.tick(2 * time.Second)
	poller.Round(context.Background())
	if forecaster.asked != 1 {
		t.Fatalf("a failed request was made again on the next round: %d", forecaster.asked)
	}
	watch.tick(time.Minute)
	snapshot = poller.Round(context.Background())
	if forecaster.asked != 2 {
		t.Fatalf("a failed request was not made again after the wait: %d", forecaster.asked)
	}
	if !strings.Contains(problemLines(t, snapshot), "The forecast service is not answering; the weather is missing.") {
		t.Errorf("still failing: %q", problemLines(t, snapshot))
	}
	forecaster.err = nil
	watch.tick(time.Minute)
	snapshot = poller.Round(context.Background())
	if forecaster.asked != 3 {
		t.Fatalf("asked %d times", forecaster.asked)
	}
	if problemLines(t, snapshot) != "" || !strings.Contains(string(snapshot.JSON), "Overcast") {
		t.Errorf("after the forecast came back: %q, %s", problemLines(t, snapshot), snapshot.JSON)
	}
}

func TestAForecastThatStoppedKeepsTheOldOneAndSaysSo(t *testing.T) {
	forecaster := forecast()
	poller, watch := start(t, home(), forecaster, file)
	poller.Round(context.Background())
	watch.tick(16 * time.Minute)
	forecaster.err = errors.New("timed out")
	snapshot := poller.Round(context.Background())
	if got := problemLines(t, snapshot); got != "The forecast is from 18:14; the service has not answered since." {
		t.Errorf("problems: %q", got)
	}
	if !strings.Contains(string(snapshot.JSON), "Overcast") {
		t.Errorf("the old forecast is gone: %s", snapshot.JSON)
	}
	if !snapshot.IsReady() {
		t.Errorf("the forecast is not Home Assistant: the screen is ready")
	}
}

func TestThePlaceIsAskedTwiceADay(t *testing.T) {
	assistant := home()
	poller, watch := start(t, assistant, forecast(), file)
	for round := 0; round < 3; round += 1 {
		poller.Round(context.Background())
		watch.tick(2 * time.Second)
	}
	if assistant.times("config") != 1 || assistant.times("states") != 3 {
		t.Fatalf("asked %v", assistant.asked)
	}
	watch.tick(13 * time.Hour)
	poller.Round(context.Background())
	if assistant.times("config") != 2 {
		t.Fatalf("after half a day: %v", assistant.asked)
	}
}

func TestAPlaceThatWasRefusedIsAskedAgainAfterTheWait(t *testing.T) {
	assistant := home()
	assistant.placeErr = errors.New("timed out")
	poller, watch := start(t, assistant, forecast(), file)
	poller.Round(context.Background())
	watch.tick(2 * time.Second)
	poller.Round(context.Background())
	if assistant.times("config") != 1 {
		t.Fatalf("a refused request was made again on the next round: %v", assistant.asked)
	}
	watch.tick(time.Minute)
	assistant.placeErr = nil
	poller.Round(context.Background())
	if assistant.times("config") != 2 {
		t.Fatalf("after the wait: %v", assistant.asked)
	}
}

func TestWithoutAPlaceThereIsNoForecastAndTheScreenSaysWhy(t *testing.T) {
	assistant := home()
	assistant.placeErr = errors.New("timed out")
	forecaster := forecast()
	poller, _ := start(t, assistant, forecaster, file)
	snapshot := poller.Round(context.Background())
	if forecaster.asked != 0 {
		t.Fatalf("the forecast was asked without a place: %d", forecaster.asked)
	}
	if got := problemLines(t, snapshot); got != "The weather is missing: Home Assistant did not say where home is." {
		t.Errorf("problems: %q", got)
	}
	if !snapshot.IsReady() {
		t.Errorf("the figures are there: %s", snapshot.Describe())
	}
}

func TestWithoutWeatherInTheLayoutTheForecastIsNeverAsked(t *testing.T) {
	plain := layout.Layout{Title: "Home", Groups: file.Groups}
	forecaster := forecast()
	forecaster.err = errors.New("timed out")
	assistant := home()
	assistant.placeErr = errors.New("timed out")
	poller, _ := start(t, assistant, forecaster, plain)
	snapshot := poller.Round(context.Background())
	if forecaster.asked != 0 || assistant.times("config") != 0 {
		t.Fatalf("asked for a forecast nobody shows: forecast %d, %v", forecaster.asked, assistant.asked)
	}
	if problemLines(t, snapshot) != "" || !snapshot.IsReady() {
		t.Errorf("problems without weather: %q, %s", problemLines(t, snapshot), snapshot.Describe())
	}
	if shown, _ := read(t, snapshot)["weather"].(map[string]any); shown["available"] != false {
		t.Errorf("weather is shown: %v", shown)
	}
}

func TestWithoutAForecasterTheWeatherIsSimplyNotThere(t *testing.T) {
	assistant := home()
	poller, _ := start(t, assistant, nil, file)
	snapshot := poller.Round(context.Background())
	if assistant.times("config") != 0 {
		t.Fatalf("the place was asked for a forecast that cannot be made: %v", assistant.asked)
	}
	if problemLines(t, snapshot) != "" || !snapshot.IsReady() {
		t.Errorf("problems without a forecaster: %q", problemLines(t, snapshot))
	}
}

func TestTheTimeOfTheScreenIsTheTimeOfHome(t *testing.T) {
	assistant := home()
	assistant.place.TimeZone = "America/New_York"
	poller, watch := start(t, assistant, forecast(), file)
	// Ten to midnight on the server's clock is still Saturday at home.
	watch.moment = time.Date(2026, 12, 19, 23, 40, 0, 0, time.UTC)
	model := read(t, poller.Round(context.Background()))
	if model["date"] != "Saturday 19 December" || model["minutesEast"] != float64(-300) {
		t.Errorf("the date and the zone: %v, %v", model["date"], model["minutesEast"])
	}
}

func TestAZoneNobodyKnowsFallsBackToTheServerSClock(t *testing.T) {
	assistant := home()
	assistant.place.TimeZone = "Nowhere/Land"
	poller, _ := start(t, assistant, forecast(), file)
	model := read(t, poller.Round(context.Background()))
	_, serverOffset := time.Now().Zone()
	if model["minutesEast"] != float64(serverOffset/60) {
		t.Errorf("minutes east: %v, the server's zone says %d", model["minutesEast"], serverOffset/60)
	}
}

func TestRunPublishesTheFirstPictureAndEveryRound(t *testing.T) {
	poller, _ := start(t, home(), forecast(), file)
	poller.cadence.States = 5 * time.Millisecond
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	published := make(chan uint64, 64)
	stopped := make(chan struct{})
	go func() {
		defer close(stopped)
		poller.Run(ctx, func(snapshot Snapshot) { published <- snapshot.Version })
	}()
	first := <-published
	if first != 2 {
		t.Errorf("the first published picture is version %d", first)
	}
	<-published
	<-published
	cancel()
	select {
	case <-stopped:
	case <-time.After(5 * time.Second):
		t.Fatalf("Run did not stop with its context")
	}
}

func TestDescribeNamesTheSnapshot(t *testing.T) {
	snapshot := Snapshot{JSON: []byte("{}"), Ready: true, Version: 7}
	if got := snapshot.Describe(); got != "snapshot version 7, 2 bytes, ready true" {
		t.Errorf("%q", got)
	}
	if (Snapshot{JSON: []byte("{}"), Ready: false}).IsReady() || (Snapshot{Ready: true}).IsReady() {
		t.Errorf("ready needs an answer and a picture")
	}
}
