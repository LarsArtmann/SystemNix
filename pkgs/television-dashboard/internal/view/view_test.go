package view

import (
	"encoding/json/v2"
	"testing"
	"time"

	"github.com/larsartmann/systemnix/television-dashboard/internal/homeassistant"
	"github.com/larsartmann/systemnix/television-dashboard/internal/layout"
	"github.com/larsartmann/systemnix/television-dashboard/internal/weather"
)

var home = time.FixedZone("CET", 60*60)

// A Saturday evening at home: every "now" of these tests.
var now = time.Date(2026, 12, 19, 18, 14, 0, 0, home)

func attributes(pairs ...string) map[string]any {
	bag := map[string]any{}
	for index := 0; index+1 < len(pairs); index += 2 {
		bag[pairs[index]] = pairs[index+1]
	}
	return bag
}

func state(value string, pairs ...string) homeassistant.State {
	return homeassistant.State{State: value, Attributes: attributes(pairs...)}
}

// player is a media player as Home Assistant lists it: its volume and mute
// flag are numbers and booleans, not text.
func player(value string, level float64, muted bool, pairs ...string) homeassistant.State {
	bag := attributes(pairs...)
	bag["volume_level"] = level
	bag["is_volume_muted"] = muted
	return homeassistant.State{State: value, Attributes: bag}
}

func TestFormatValueShapesAFigureTheWayAPersonReadsIt(t *testing.T) {
	cases := []struct {
		name      string
		state     homeassistant.State
		want      string
		wantUnit  string
		wantToday bool
	}{
		{"a reading that is unavailable", state("unavailable"), Missing, "", false},
		{"a reading that is unknown", state("unknown", "friendly_name", "Steps"), Missing, "", false},
		{"a timestamp of today", state("2026-12-19T08:08:16+01:00", "device_class", "timestamp"), "08:08", "", false},
		{"a timestamp in the zone of the server, shown in home's", state("2026-12-19T07:08:16Z", "device_class", "timestamp"), "08:08", "", false},
		{"a timestamp of yesterday evening", state("2026-12-18T23:30:00+01:00", "device_class", "timestamp"), "Fri 23:30", "", false},
		{"a date", state("2026-12-25", "device_class", "date"), "25 Dec", "", false},
		{"an input_datetime with seconds", state("2026-12-19 08:08:16"), "08:08", "", false},
		{"an input_datetime with minutes", state("2026-12-20 06:30"), "Sun 06:30", "", false},
		{"watts", state("22.14", "unit_of_measurement", "W"), "22.14", "W", false},
		{"many watts become kilowatts", state("22140", "unit_of_measurement", "W"), "22.14", "kW", false},
		{"a price", state("0.26", "unit_of_measurement", "PLN"), "0.26", "PLN", false},
		{"a temperature", state("3.14", "unit_of_measurement", "°C"), "3.1", "°C", false},
		{"hours under load", state("9.57", "unit_of_measurement", "h"), "9 h 34 min", "", false},
		{"minutes", state("37.5", "unit_of_measurement", "min"), "38 min", "", false},
		{"many minutes", state("157", "unit_of_measurement", "min"), "2 h 37 min", "", false},
		{"exactly ten hours of minutes", state("600", "unit_of_measurement", "min"), "10 h", "", false},
		{"a duration in days keeps its unit beside it", state("2.5", "unit_of_measurement", "d"), "2.5", "d", false},
		{"seconds", state("5999", "unit_of_measurement", "s"), "1 h 40 min", "", false},
		{"a negative length is no length", state("-5", "unit_of_measurement", "min"), "0 min", "", false},
		{"a count", state("1367"), "1367", "", false},
		{"a percent", state("20", "unit_of_measurement", "%"), "20", "%", false},
		{"a weight", state("113.0", "unit_of_measurement", "kg"), "113", "kg", false},
		{"a change with a minus", state("-1.7", "unit_of_measurement", "kg"), "−1.7", "kg", false},
		{"kilocalories", state("80", "unit_of_measurement", "kcal"), "80", "kcal", false},
		{"a rounded minus zero is zero", state("-0.04", "unit_of_measurement", "°C"), "0", "°C", false},
		{"words", state("showing"), "showing", "", false},
		{"words with spaces that are no moment", state("Light showers"), "Light showers", "", false},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			got, unit := FormatValue(testCase.state, home, now)
			if got != testCase.want || unit != testCase.wantUnit {
				t.Fatalf("got %q %q, wanted %q %q", got, unit, testCase.want, testCase.wantUnit)
			}
		})
	}
}

func TestFormatMomentSeesAMomentFromNow(t *testing.T) {
	cases := []struct {
		name   string
		moment time.Time
		want   string
	}{
		{"today", time.Date(2026, 12, 19, 8, 8, 0, 0, home), "08:08"},
		{"tomorrow morning", time.Date(2026, 12, 20, 6, 0, 0, 0, home), "Sun 06:00"},
		{"six days ahead", time.Date(2026, 12, 25, 10, 0, 0, 0, home), "Fri 10:00"},
		{"seven days ahead", time.Date(2026, 12, 26, 10, 0, 0, 0, home), "26 Dec 10:00"},
		{"yesterday evening", time.Date(2026, 12, 18, 23, 30, 0, 0, home), "Fri 23:30"},
		{"five days back", time.Date(2026, 12, 14, 9, 0, 0, 0, home), "Mon 09:00"},
		{"six days back", time.Date(2026, 12, 13, 9, 0, 0, 0, home), "13 Dec 09:00"},
		{"another year", time.Date(2027, 1, 2, 9, 0, 0, 0, home), "2 Jan 2027"},
		{"a year that passed", time.Date(2026, 1, 2, 9, 0, 0, 0, home), "2 Jan 09:00"},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			if got := FormatMoment(testCase.moment, now); got != testCase.want {
				t.Fatalf("got %q, wanted %q", got, testCase.want)
			}
		})
	}
}

func TestFormatMomentKeepsAYearItHasToName(t *testing.T) {
	lastYear := time.Date(2025, 12, 31, 23, 0, 0, 0, home)
	if got := FormatMoment(lastYear, now); got != "31 Dec 2025" {
		t.Fatalf("got %q", got)
	}
}

// A server that keeps another clock than home (UTC against home's CET)
// still says "today" for what is today at home: the day is counted on the
// clock of the moment, not on the server's.
func TestFormatMomentCountsTheDayOnTheClockOfTheMoment(t *testing.T) {
	server := time.Date(2026, 12, 19, 17, 14, 0, 0, time.UTC)
	if got := FormatMoment(time.Date(2026, 12, 19, 18, 58, 0, 0, home), server); got != "18:58" {
		t.Errorf("this evening at home, from a server on UTC: %q", got)
	}
	// Half past midnight at home is the next day there and still the old
	// one on the server's clock.
	if got := FormatMoment(time.Date(2026, 12, 20, 0, 30, 0, 0, home), time.Date(2026, 12, 19, 23, 14, 0, 0, time.UTC)); got != "00:30" {
		t.Errorf("just past midnight at home: %q", got)
	}
}

func TestFormatDurationNamesEveryUnitItKeeps(t *testing.T) {
	cases := []struct {
		value float64
		unit  string
		want  string
	}{
		{0.99, "h", "59 min"},
		{24, "h", "24 h"},
		{59.6, "min", "1 h 00 min"},
		{90, "s", "2 min"},
		{5, "days", "5 days"},
	}
	for _, testCase := range cases {
		if got := FormatDuration(testCase.value, testCase.unit); got != testCase.want {
			t.Errorf("%v %s: got %q, wanted %q", testCase.value, testCase.unit, got, testCase.want)
		}
	}
}

func TestNumbersDropSpareDecimalsAndNeverShowAMinusZero(t *testing.T) {
	cases := []struct {
		value    float64
		decimals int
		want     string
	}{
		{113, 2, "113"},
		{8.63, 2, "8.63"},
		{0.35, 2, "0.35"},
		{-0.001, 2, "0"},
		{-12.5, 1, "−12.5"},
		{100, 0, "100"},
	}
	for _, testCase := range cases {
		if got := Fixed(testCase.value, testCase.decimals); got != testCase.want {
			t.Errorf("Fixed(%v, %d): got %q, wanted %q", testCase.value, testCase.decimals, got, testCase.want)
		}
	}
	if got := Number(0.1 + 0.2); got != "0.3" {
		t.Errorf("Number(0.30000000000000004): %q", got)
	}
}

func TestTemperatureIsInWholeDegrees(t *testing.T) {
	cases := []struct {
		degrees float64
		want    string
	}{
		{2.6, "3°"},
		{-0.4, "0°"},
		{-1.5, "−2°"},
		{12, "12°"},
	}
	for _, testCase := range cases {
		if got := Temperature(testCase.degrees); got != testCase.want {
			t.Errorf("Temperature(%v): got %q, wanted %q", testCase.degrees, got, testCase.want)
		}
	}
}

var screen = layout.Layout{
	Title:   "Home",
	Weather: true,
	Groups: []layout.Group{
		{Name: "The desk", Readings: []layout.Item{{Entity: "sensor.power", Label: "Power now"}, {Entity: "sensor.cost"}}},
		{Name: "Screens", Readings: []layout.Item{{Entity: "sensor.monitor"}}},
	},
	Toggles:     []layout.Item{{Entity: "switch.monitor", Label: "Monitor"}, {Entity: "switch.gone"}},
	Scripts:     []layout.Item{{Entity: "script.sleep_now", Label: "Sleep now"}, {Entity: "script.missing"}},
	Announce:    &layout.Announce{Script: "script.announce"},
	MediaPlayer: "media_player.television",
}

var states = map[string]homeassistant.State{
	"sensor.power":            state("22.14", "unit_of_measurement", "W", "friendly_name", "Metered power"),
	"sensor.cost":             state("0.26", "unit_of_measurement", "PLN", "friendly_name", "Cost today"),
	"sensor.monitor":          state("showing", "friendly_name", "Monitor state"),
	"switch.monitor":          state("on"),
	"switch.gone":             state("unavailable"),
	"script.sleep_now":        state("off", "friendly_name", "Sleep now"),
	"media_player.television": player("playing", 0.2, true, "media_title", "Title of a song", "app_name", "Spotify"),
}

func TestBuildMakesTheModelTheBrowserReads(t *testing.T) {
	model := Build(Source{Layout: screen, States: states, Zone: home, Now: now, Problems: []string{"One problem"}})
	if model.Title != "Home" || model.Date != "Saturday 19 December" || model.MinutesEast != 60 {
		t.Errorf("the head of the screen: %q %q %d", model.Title, model.Date, model.MinutesEast)
	}
	if want := "2026-12-19T18:14:00+01:00"; model.Generated != want {
		t.Errorf("generated: %q, wanted %q", model.Generated, want)
	}
	if len(model.Groups) != 2 {
		t.Fatalf("groups: %d", len(model.Groups))
	}
	desk := model.Groups[0]
	if desk.Name != "The desk" || len(desk.Readings) != 2 {
		t.Fatalf("the desk: %+v", desk)
	}
	if desk.Readings[0] != (Reading{Entity: "sensor.power", Label: "Power now", Value: "22.14", Unit: "W"}) {
		t.Errorf("the first reading: %+v", desk.Readings[0])
	}
	// No label in the layout: Home Assistant's name, the unit beside it.
	if desk.Readings[1] != (Reading{Entity: "sensor.cost", Label: "Cost today", Value: "0.26", Unit: "PLN"}) {
		t.Errorf("the second reading: %+v", desk.Readings[1])
	}
	if model.Groups[1].Readings[0].Value != "showing" || model.Groups[1].Readings[0].Unit != "" {
		t.Errorf("a state in words: %+v", model.Groups[1].Readings[0])
	}
	if len(model.Toggles) != 2 || model.Toggles[0] != (Toggle{Entity: "switch.monitor", Label: "Monitor", On: true, Available: true}) {
		t.Errorf("the first toggle: %+v", model.Toggles)
	}
	if model.Toggles[1].On || model.Toggles[1].Available {
		t.Errorf("a toggle Home Assistant cannot reach: %+v", model.Toggles[1])
	}
	if len(model.Scripts) != 2 || model.Scripts[0] != (Script{Entity: "script.sleep_now", Label: "Sleep now", Available: true}) {
		t.Errorf("the scripts: %+v", model.Scripts)
	}
	if model.Scripts[1].Available || model.Scripts[1].Label != "script.missing" {
		t.Errorf("a script that is not there: %+v", model.Scripts[1])
	}
	if model.Announce == nil || model.Announce.Label != "Say it on the speaker" {
		t.Errorf("the announcement without a label: %+v", model.Announce)
	}
	if model.Problems == nil || len(model.Problems) != 1 || model.Problems[0] != "One problem" {
		t.Errorf("the problems: %+v", model.Problems)
	}
	if model.Weather.Available {
		t.Errorf("weather without a forecast is not available")
	}
}

func TestBuildNamesAFigureHomeAssistantHasNot(t *testing.T) {
	model := Build(Source{Layout: screen, Now: now})
	if got := model.Groups[0].Readings[0]; got.Value != Missing || got.Unit != "" || got.Label != "Power now" {
		t.Errorf("a reading without a state: %+v", got)
	}
	if got := model.Groups[0].Readings[1]; got.Label != "sensor.cost" {
		t.Errorf("no layout label and no name: %+v", got)
	}
	if len(model.Problems) != 0 {
		t.Errorf("problems were invented: %+v", model.Problems)
	}
	_, serverOffset := now.In(time.Local).Zone()
	if model.MinutesEast != serverOffset/60 || model.Date != "Saturday 19 December" {
		t.Errorf("without a zone the server's own is used: %q %d", model.Date, model.MinutesEast)
	}
}

func TestBuildShowsTheMediaPlayerOnlyWhileHomeAssistantHasIt(t *testing.T) {
	model := Build(Source{Layout: screen, States: states, Now: now})
	want := &Media{Entity: "media_player.television", Label: "media_player.television", State: "playing", On: true, Muted: true, Volume: 20, Title: "Title of a song", App: "Spotify"}
	if model.Media == nil || *model.Media != *want {
		t.Fatalf("the media player: %+v", model.Media)
	}

	away := map[string]homeassistant.State{}
	for entity, one := range states {
		away[entity] = one
	}
	away["media_player.television"] = state("unavailable")
	model = Build(Source{Layout: screen, States: away, Now: now})
	if model.Media != nil {
		t.Fatalf("a player Home Assistant cannot reach is shown: %+v", model.Media)
	}

	off := map[string]homeassistant.State{}
	for entity, one := range states {
		off[entity] = one
	}
	off["media_player.television"] = player("off", 0.155, false, "friendly_name", "Television")
	model = Build(Source{Layout: screen, States: off, Now: now})
	if model.Media == nil || model.Media.On || model.Media.Label != "Television" || model.Media.Volume != 16 {
		t.Fatalf("a player that is off: %+v", model.Media)
	}
}

func TestBuildLeavesOutWhatTheLayoutDoesNotAskFor(t *testing.T) {
	plain := layout.Layout{Title: "Home", Groups: []layout.Group{{Name: "A", Readings: []layout.Item{{Entity: "sensor.power"}}}}}
	model := Build(Source{Layout: plain, States: states, Now: now, Forecast: &weather.Report{Days: []weather.Day{{Date: now}}}})
	if model.Announce != nil || model.Media != nil || len(model.Toggles) != 0 || len(model.Scripts) != 0 {
		t.Errorf("parts the layout does not have: %+v", model)
	}
	if model.Weather.Available {
		t.Errorf("weather the layout does not show")
	}
}

func TestTheModelTravelsUnderTheNamesTheBrowserReads(t *testing.T) {
	model := Build(Source{Layout: screen, States: states, Zone: home, Now: now})
	raw, err := json.Marshal(model)
	if err != nil {
		t.Fatalf("marshalling: %v", err)
	}
	var read map[string]any
	if err := json.Unmarshal(raw, &read); err != nil {
		t.Fatalf("the browser's reading: %v", err)
	}
	for _, name := range []string{"generated", "date", "minutesEast", "title", "groups", "toggles", "scripts", "announce", "media", "weather", "problems"} {
		if _, ok := read[name]; !ok {
			t.Errorf("the model has no %q", name)
		}
	}
	group := read["groups"].([]any)[0].(map[string]any)
	reading := group["readings"].([]any)[0].(map[string]any)
	for _, name := range []string{"entity", "label", "value", "unit"} {
		if _, ok := reading[name]; !ok {
			t.Errorf("a reading has no %q", name)
		}
	}
	media := read["media"].(map[string]any)
	if media["volume"] != float64(20) || media["muted"] != true || media["on"] != true {
		t.Errorf("the media player on the wire: %+v", media)
	}
	weatherRead := read["weather"].(map[string]any)
	if _, ok := weatherRead["available"]; !ok {
		t.Errorf("the weather has no available flag")
	}
}

func TestBuildWeatherPutsTheForecastInWords(t *testing.T) {
	report := forecast()
	shown := BuildWeather(&report, home, now)
	if !shown.Available {
		t.Fatalf("a report makes the weather available")
	}
	if shown.Temperature != "3°" || shown.Apparent != "0°" || shown.Words != "Overcast" || shown.Humidity != 81 || shown.Wind != "12 km/h" {
		t.Errorf("now: %+v", shown)
	}
	if shown.Daylight != "08:10 to 15:55" {
		t.Errorf("daylight: %q", shown.Daylight)
	}
	if len(shown.Hours) != 12 {
		t.Fatalf("hours: %d", len(shown.Hours))
	}
	if shown.Hours[0] != (Hour{Time: "18:00", Temperature: "3°", Words: "Overcast", Rain: 10}) {
		t.Errorf("the first hour: %+v", shown.Hours[0])
	}
	if shown.Hours[1] != (Hour{Time: "19:00", Temperature: "2°", Words: "Light rain", Rain: 80}) {
		t.Errorf("the second hour: %+v", shown.Hours[1])
	}
	if len(shown.Days) != 4 {
		t.Fatalf("days: %d", len(shown.Days))
	}
	// Today's line says what is still to come, not the whole day.
	if shown.Days[0] != (Day{Name: "Today", Words: "Light rain", Range: "4° / 3°", Rain: 80}) {
		t.Errorf("today: %+v", shown.Days[0])
	}
	if shown.Days[1].Name != "Sun" || shown.Days[3].Name != "Tue" || shown.Days[3].Words != "Clear" {
		t.Errorf("the other days: %+v", shown.Days)
	}
	if shown.Summary != "Rain likely from 19:00." {
		t.Errorf("summary: %q", shown.Summary)
	}
}

func TestBuildWeatherKeepsTwelveHoursAndNoMore(t *testing.T) {
	report := forecast()
	for hour := 1; hour <= 20; hour += 1 {
		report.Hours = append(report.Hours, weather.Hour{Time: now.Add(time.Duration(hour) * time.Hour), Code: 0})
	}
	shown := BuildWeather(&report, home, now)
	if len(shown.Hours) != weather.HoursShown {
		t.Fatalf("hours: %d, wanted %d", len(shown.Hours), weather.HoursShown)
	}
}

func TestTheSummaryNamesWhenRainIsLikely(t *testing.T) {
	later := forecast()
	for index := range later.Hours {
		later.Hours[index].Rain = 10
	}
	later.Hours = append(later.Hours,
		weather.Hour{Time: time.Date(2026, 12, 20, 7, 0, 0, 0, home), Code: 61, Rain: 60},
		weather.Hour{Time: time.Date(2026, 12, 20, 8, 0, 0, 0, home), Code: 61, Rain: 90},
	)
	shown := BuildWeather(&later, home, now)
	if shown.Summary != "Rain likely Sun 07:00." {
		t.Errorf("rain beyond the hours shown: %q", shown.Summary)
	}

	dry := forecast()
	for index := range dry.Hours {
		dry.Hours[index].Rain = 0
	}
	shown = BuildWeather(&dry, home, now)
	if shown.Summary != "No rain expected before Sun 06:00." {
		t.Errorf("no rain: %q", shown.Summary)
	}
	if shown.Days[0].Rain != 0 || shown.Days[0].Words != "Light rain" {
		t.Errorf("a dry rest of today: %+v", shown.Days[0])
	}

	none := weather.Report{Current: later.Current, Days: later.Days}
	if got := BuildWeather(&none, home, now).Summary; got != "No hourly forecast." {
		t.Errorf("no hours: %q", got)
	}
}

func TestBuildWeatherSaysNothingWithoutAReport(t *testing.T) {
	if shown := BuildWeather(nil, home, now); shown.Available || shown.Summary != "" {
		t.Errorf("without a report: %+v", shown)
	}
	empty := weather.Report{}
	if shown := BuildWeather(&empty, home, now); shown.Available {
		t.Errorf("a report without days is no report")
	}
}

func TestWhatIsLeftIsTodayFromNowOn(t *testing.T) {
	hours := []weather.Hour{
		{Time: time.Date(2026, 12, 19, 17, 0, 0, 0, home), Code: 1},
		{Time: time.Date(2026, 12, 19, 18, 0, 0, 0, home), Code: 2},
		{Time: time.Date(2026, 12, 19, 23, 0, 0, 0, home), Code: 2},
		{Time: time.Date(2026, 12, 20, 0, 0, 0, 0, home), Code: 3},
	}
	rest := whatIsLeft(hours, now)
	if len(rest) != 3 || rest[0].Code != 1 {
		t.Fatalf("the rest of today: %+v", rest)
	}
	if dominant(rest) != 2 || highest(rest) != 0 {
		t.Errorf("the code most hours carry: %d", dominant(rest))
	}
}

// forecast is a Saturday evening at home: overcast now, rain in the evening,
// a clear Sunday after a wet morning.
func forecast() weather.Report {
	morning := time.Date(2026, 12, 19, 18, 0, 0, 0, home)
	hours := []weather.Hour{
		{Time: morning, Temperature: 2.6, Rain: 10, Code: 3},
		{Time: morning.Add(time.Hour), Temperature: 2.1, Rain: 80, Code: 61},
		{Time: morning.Add(2 * time.Hour), Temperature: 2.0, Rain: 70, Code: 61},
		{Time: morning.Add(3 * time.Hour), Temperature: 1.4, Rain: 20, Code: 3},
	}
	for hour := 4; hour < weather.HoursShown; hour += 1 {
		hours = append(hours, weather.Hour{Time: morning.Add(time.Duration(hour) * time.Hour), Temperature: 0.4, Code: 0})
	}
	today := time.Date(2026, 12, 19, 0, 0, 0, 0, home)
	return weather.Report{
		Fetched: now,
		Current: weather.Current{Time: now, Temperature: 2.6, Apparent: 0.4, Humidity: 81, IsDay: false, WindSpeed: 12.4, Code: 3},
		Hours:   hours,
		Days: []weather.Day{
			{Date: today, Max: 4, Min: 3, Sunrise: time.Date(2026, 12, 19, 8, 10, 0, 0, home), Sunset: time.Date(2026, 12, 19, 15, 55, 0, 0, home), Rain: 90, Code: 61},
			{Date: today.AddDate(0, 0, 1), Max: 6, Min: 1, Sunrise: time.Date(2026, 12, 20, 8, 10, 0, 0, home), Sunset: time.Date(2026, 12, 20, 15, 55, 0, 0, home), Rain: 38, Code: 61},
			{Date: today.AddDate(0, 0, 2), Max: 7, Min: 2, Rain: 38, Code: 61},
			{Date: today.AddDate(0, 0, 3), Max: 6, Min: 2, Rain: 0, Code: 0},
		},
	}
}
