// Package view turns what Home Assistant and the forecast service answer
// into the words and figures the screen shows. The browser of a television
// only places them: every decision about a value's shape is made here.
package view

import (
	"fmt"
	"math"
	"strconv"
	"strings"
	"time"

	"github.com/larsartmann/systemnix/television-dashboard/internal/aimeter"
	"github.com/larsartmann/systemnix/television-dashboard/internal/homeassistant"
	"github.com/larsartmann/systemnix/television-dashboard/internal/layout"
	"github.com/larsartmann/systemnix/television-dashboard/internal/quotaboard"
	"github.com/larsartmann/systemnix/television-dashboard/internal/weather"
)

// Missing is what the screen shows for a value Home Assistant does not have.
const Missing = "—"

// Reading is one figure, ready to show. A state that is text (a display
// "showing") has no unit. Tone, Used and Note belong to the block about the
// AI agents; a figure of Home Assistant has none of them, on the wire too.
type Reading struct {
	Entity string `json:"entity"`
	Label  string `json:"label"`
	Value  string `json:"value"`
	Unit   string `json:"unit"`
	// Tone colours the figure on the page: ToneAccent while agents are
	// busy, or the quota board's judgement of an allowance.
	Tone string `json:"tone,omitzero"`
	// Used is how much of an allowance is spent, in percent: the thin bar
	// under the line.
	Used *float64 `json:"used,omitzero"`
	// Note is what is still to come for the allowance of the line: when it
	// runs dry, or when it comes back.
	Note string `json:"note,omitzero"`
}

// Group is one set of readings that belongs together.
type Group struct {
		Name string `json:"name"`
		// Headline is the group's answer at a glance, set beside its name on
		// the page: how many AI agents are in flight. A group of what Home
		// Assistant reports has none.
		Headline *Headline `json:"headline,omitzero"`
		Readings []Reading `json:"readings"`
}

// Headline is a figure with its words, set beside the name of its group.
type Headline struct {
		Label string `json:"label"`
		Value string `json:"value"`
		Tone  string `json:"tone,omitzero"`
}

// Toggle is one button that switches an entity.
type Toggle struct {
	Entity    string `json:"entity"`
	Label     string `json:"label"`
	On        bool   `json:"on"`
	Available bool   `json:"available"`
}

// Script is one button that runs a script.
type Script struct {
	Entity    string `json:"entity"`
	Label     string `json:"label"`
	Available bool   `json:"available"`
}

// Announce is the field that speaks a text through a script.
type Announce struct {
	Label string `json:"label"`
}

// Media is the media player the buttons drive.
type Media struct {
	Entity string `json:"entity"`
	Label  string `json:"label"`
	State  string `json:"state"`
	// On is true while the player is not off.
	On    bool `json:"on"`
	Muted bool `json:"muted"`
	// Volume in percent, or -1 when the player does not say.
	Volume int    `json:"volume"`
	Title  string `json:"title"`
	Artist string `json:"artist"`
	App    string `json:"app"`
}

// Hour is one hour of the forecast.
type Hour struct {
	Time        string `json:"time"`
	Temperature string `json:"temperature"`
	Words       string `json:"words"`
	Rain        int    `json:"rain"`
}

// Day is one day of the forecast.
type Day struct {
	Name  string `json:"name"`
	Words string `json:"words"`
	Range string `json:"range"`
	Rain  int    `json:"rain"`
}

// Weather is the forecast, in words. Available is false until the first
// answer arrived.
type Weather struct {
	Available   bool   `json:"available"`
	Temperature string `json:"temperature"`
	Apparent    string `json:"apparent"`
	Words       string `json:"words"`
	Summary     string `json:"summary"`
	Humidity    int    `json:"humidity"`
	Wind        string `json:"wind"`
	Daylight    string `json:"daylight"`
	Hours       []Hour `json:"hours"`
	Days        []Day  `json:"days"`
}

// Model is everything on the screen, in the shape the browser reads.
type Model struct {
	// Generated is the clock of the server when the model was made, as an
	// RFC 3339 moment: the browser shows the server's time, not its own.
	Generated string `json:"generated"`
	// Date is the day under the clock, written in the time zone of home.
	Date string `json:"date"`
	// MinutesEast is how far home is east of UTC at Generated: the browser
	// may keep another zone, the clock shows home's.
	MinutesEast int       `json:"minutesEast"`
	Title       string    `json:"title"`
	Groups      []Group   `json:"groups"`
	Toggles     []Toggle  `json:"toggles"`
	Scripts     []Script  `json:"scripts"`
	Announce    *Announce `json:"announce"`
	Media       *Media    `json:"media"`
	Weather     Weather   `json:"weather"`
	Problems    []string  `json:"problems"`
}

// Source is what the model is made from: the layout, what Home Assistant
// answered last, its time zone, the forecast and what is wrong; for the
// block about the AI agents, what the meter answered last and the windows
// the quota board last answered with numbers for each plan.
type Source struct {
	Layout   layout.Layout
	States   map[string]homeassistant.State
	Zone     *time.Location
	Forecast *weather.Report
	Problems []string
	Now      time.Time
	// Live is the meter's live table as it answered last, or nil until it
	// answered.
	Live *aimeter.Live
	// Quotas are, per plan the layout names, the windows the quota board
	// last answered with numbers. A plan missing from it has none to show.
	Quotas map[string][]quotaboard.Window
}

// named is the name the screen uses for an entity: the label of the
// layout, else Home Assistant's name, else the entity id.
func named(file layout.Layout, items []layout.Item, entity string, state homeassistant.State) string {
	name := state.FriendlyName()
	if name == "" {
		name = entity
	}
	return file.Label(items, entity, name)
}

// Build makes the model.
func Build(source Source) Model {
	zone := source.Zone
	if zone == nil {
		zone = time.Local
	}
	_, minutesEast := source.Now.In(zone).Zone()
	model := Model{
		Generated:   source.Now.Format(time.RFC3339),
		Date:        source.Now.In(zone).Format("Saturday 2 January"),
		MinutesEast: minutesEast / 60,
		Title:       source.Layout.Title,
		Problems:    append([]string(nil), source.Problems...),
		Weather:     Weather{},
	}
	for _, group := range source.Layout.Groups {
		shown := Group{Name: group.Name}
		for _, reading := range group.Readings {
			state, _ := source.States[reading.Entity]
			value, unit := FormatValue(state, zone, source.Now)
			shown.Readings = append(shown.Readings, Reading{
				Entity: reading.Entity,
				Label:  named(source.Layout, group.Readings, reading.Entity, state),
				Value:  value,
				Unit:   unit,
			})
		}
		model.Groups = append(model.Groups, shown)
	}
	// The block about the AI agents is the last group of the ledger.
	if source.Layout.AI != nil {
		model.Groups = append(model.Groups, buildAgents(*source.Layout.AI, source.Live, source.Quotas, zone, source.Now))
	}
	for _, toggle := range source.Layout.Toggles {
		state, ok := source.States[toggle.Entity]
		model.Toggles = append(model.Toggles, Toggle{
			Entity:    toggle.Entity,
			Label:     named(source.Layout, source.Layout.Toggles, toggle.Entity, state),
			On:        state.State == "on",
			Available: ok && state.HasValue(),
		})
	}
	for _, script := range source.Layout.Scripts {
		state, ok := source.States[script.Entity]
		model.Scripts = append(model.Scripts, Script{
			Entity:    script.Entity,
			Label:     named(source.Layout, source.Layout.Scripts, script.Entity, state),
			Available: ok,
		})
	}
	if source.Layout.Announce != nil {
		label := source.Layout.Announce.Label
		if label == "" {
			label = "Say it on the speaker"
		}
		model.Announce = &Announce{Label: label}
	}
	// No player, no buttons: a player Home Assistant cannot reach is not shown.
	if source.Layout.MediaPlayer != "" && source.States[source.Layout.MediaPlayer].HasValue() {
		model.Media = buildMedia(source.Layout.MediaPlayer, source.States)
	}
	if source.Layout.Weather {
		model.Weather = BuildWeather(source.Forecast, zone, source.Now)
	}
	return model
}

func buildMedia(entity string, states map[string]homeassistant.State) *Media {
	state := states[entity]
	label := state.FriendlyName()
	if label == "" {
		label = entity
	}
	media := &Media{Entity: entity, Label: label, Volume: -1}
	if !state.HasValue() {
		media.State = "unavailable"
		return media
	}
	media.State = state.State
	media.On = state.State != "off" && state.State != "standby"
	if level, ok := state.Attributes["volume_level"].(float64); ok {
		media.Volume = int(math.Round(level * 100))
	}
	if muted, ok := state.Attributes["is_volume_muted"].(bool); ok {
		media.Muted = muted
	}
	media.Title = state.Attribute("media_title")
	media.Artist = state.Attribute("media_artist")
	media.App = state.Attribute("app_name")
	return media
}

// FormatValue is the figure of one state in the shape a person reads:
// "19.7 W", "134 W", "21 min", "05:08", "showing". A state without a value
// is Missing.
func FormatValue(state homeassistant.State, zone *time.Location, now time.Time) (string, string) {
	if !state.HasValue() {
		return Missing, ""
	}
	unit := state.Unit()
	class := state.DeviceClass()
	if class == "timestamp" || unit == "ISO8601" {
		if moment, err := time.Parse(time.RFC3339Nano, state.State); err == nil {
			return FormatMoment(moment.In(zone), now), ""
		}
	}
	if class == "date" {
		if moment, err := time.Parse("2006-01-02", state.State); err == nil {
			return moment.Format("2 Jan"), ""
		}
	}
	// An input_datetime keeps its moment as "2026-12-19 08:08:16", with no
	// class and no unit.
	if class == "" && unit == "" && strings.Contains(state.State, " ") {
		for _, shape := range []string{"2006-01-02 15:04:05", "2006-01-02 15:04"} {
			if moment, err := time.ParseInLocation(shape, state.State, zone); err == nil {
				return FormatMoment(moment, now), ""
			}
		}
	}
	value, err := strconv.ParseFloat(strings.TrimSpace(state.State), 64)
	if err != nil {
		return state.State, ""
	}
	if class == "duration" || unit == "h" || unit == "min" || unit == "s" {
		return FormatDuration(value, unit), ""
	}
	switch unit {
	case "W":
		if math.Abs(value) >= 1000 {
			return Fixed(value/1000, 2), "kW"
		}
		return Number(value), unit
	case "kWh", "PLN", "PLN/kWh", "kcal", "kcal/day":
		return Fixed(value, 2), unit
	case "°C", "°F":
		return Fixed(value, 1), unit
	}
	if unit == "" {
		return Number(value), ""
	}
	return Number(value), unit
}

// FormatMoment is a moment on the screen, seen from now: a clock time while
// it is today, the weekday with it in the same week, the date with it
// before that.
func FormatMoment(moment, now time.Time) string {
	// The day is counted on the clock of the moment: "today" is the day of
	// now on that clock, whatever clock the server itself keeps.
	here := now.In(moment.Location())
	today := time.Date(here.Year(), here.Month(), here.Day(), 0, 0, 0, 0, moment.Location())
	day := time.Date(moment.Year(), moment.Month(), moment.Day(), 0, 0, 0, 0, moment.Location())
	switch {
	case day.Equal(today):
		return moment.Format("15:04")
	case day.After(today) && day.Before(today.AddDate(0, 0, 7)), day.Before(today) && day.After(today.AddDate(0, 0, -6)):
		return moment.Format("Mon 15:04")
	case moment.Year() == now.Year():
		return moment.Format("2 Jan 15:04")
	}
	return moment.Format("2 Jan 2006")
}

// FormatDuration is a length of time in the unit Home Assistant keeps it
// (hours, minutes or seconds), shown in the unit a person reads it in.
func FormatDuration(value float64, unit string) string {
	var minutes float64
	switch unit {
	case "h":
		minutes = value * 60
	case "min":
		minutes = value
	case "s":
		minutes = value / 60
	default:
		// Days, or a length with no unit at all.
		if unit == "" {
			return Number(value)
		}
		return Number(value) + " " + unit
	}
	if minutes < 0 {
		minutes = 0
	}
	rounded := math.Round(minutes)
	switch {
	case rounded < 60:
		return fmt.Sprintf("%d min", int(rounded))
	case rounded < 600:
		return fmt.Sprintf("%d h %02d min", int(rounded/60), int(math.Mod(rounded, 60)))
	}
	return Fixed(minutes/60, 1) + " h"
}

// Number is a figure with at most two decimals and none of them spare:
// 113, 8.63, 0.35.
func Number(value float64) string {
	return Fixed(value, 2)
}

// Fixed is a figure with at most the given decimals, spare ones dropped.
func Fixed(value float64, decimals int) string {
	text := strconv.FormatFloat(value, 'f', decimals, 64)
	if strings.Contains(text, ".") {
		text = strings.TrimRight(text, "0")
		text = strings.TrimSuffix(text, ".")
	}
	// A rounded -0.4 is minus zero, which is no number to show.
	if text == "-0" {
		text = "0"
	}
	return strings.Replace(text, "-", "−", 1)
}

// Temperature is a temperature in whole degrees, the way a forecast is
// spoken: 3°, −1°.
func Temperature(degrees float64) string {
	return Fixed(math.Round(degrees), 0) + "°"
}

// BuildWeather is the forecast in words. Without an answer it is the empty
// weather, which says so.
func BuildWeather(report *weather.Report, zone *time.Location, now time.Time) Weather {
	if report == nil || len(report.Days) == 0 {
		return Weather{}
	}
	current := report.Current
	shown := Weather{
		Available:   true,
		Temperature: Temperature(current.Temperature),
		Apparent:    Temperature(current.Apparent),
		Words:       weather.Describe(current.Code),
		Humidity:    current.Humidity,
		Wind:        Fixed(current.WindSpeed, 0) + " km/h",
		Daylight:    report.Days[0].Sunrise.Format("15:04") + " to " + report.Days[0].Sunset.Format("15:04"),
	}
	for _, hour := range report.Hours {
		if len(shown.Hours) == weather.HoursShown {
			break
		}
		shown.Hours = append(shown.Hours, Hour{
			Time:        hour.Time.Format("15:04"),
			Temperature: Temperature(hour.Temperature),
			Words:       weather.Describe(hour.Code),
			Rain:        hour.Rain,
		})
	}
	for index, day := range report.Days {
		name := day.Date.Format("Mon")
		code, rain := day.Code, day.Rain
		if index == 0 {
			name = "Today"
			// The day's own code and figure cover its small hours too; the
			// line says what is still to come.
			if rest := whatIsLeft(report.Hours, now); len(rest) > 0 {
				code, rain = dominant(rest), highest(rest)
			}
		}
		shown.Days = append(shown.Days, Day{
			Name:  name,
			Words: weather.Describe(code),
			Range: Temperature(day.Max) + " / " + Temperature(day.Min),
			Rain:  rain,
		})
	}
	shown.Summary = summarize(report, now.In(zone))
	return shown
}

// whatIsLeft is the hours of today from now on.
func whatIsLeft(hours []weather.Hour, now time.Time) []weather.Hour {
	var rest []weather.Hour
	today := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, now.Location())
	for _, hour := range hours {
		if hour.Time.Before(today) || !hour.Time.Before(today.AddDate(0, 0, 1)) {
			continue
		}
		rest = append(rest, hour)
	}
	return rest
}

// dominant is the weather code most of the hours carry.
func dominant(hours []weather.Hour) int {
	counts := map[int]int{}
	best, bestCount := 0, -1
	for _, hour := range hours {
		counts[hour.Code] += 1
		if counts[hour.Code] > bestCount {
			best, bestCount = hour.Code, counts[hour.Code]
		}
	}
	return best
}

func highest(hours []weather.Hour) int {
	top := 0
	for _, hour := range hours {
		if hour.Rain > top {
			top = hour.Rain
		}
	}
	return top
}

// summarize is one sentence over the hours ahead: when rain is likely
// today, when it is likely later in the forecast, or that none is expected.
func summarize(report *weather.Report, now time.Time) string {
	const likely = 50
	shown := report.Hours
	if len(shown) > weather.HoursShown {
		shown = shown[:weather.HoursShown]
	}
	for _, hour := range shown {
		if hour.Rain >= likely && hour.Time.After(now) {
			return "Rain likely from " + hour.Time.Format("15:04") + "."
		}
	}
	for _, hour := range report.Hours {
		if hour.Rain >= likely && hour.Time.After(now) {
			return "Rain likely " + FormatMoment(hour.Time, now) + "."
		}
	}
	if len(shown) == 0 {
		return "No hourly forecast."
	}
	last := shown[len(shown)-1].Time.Add(time.Hour)
	return "No rain expected before " + FormatMoment(last, now) + "."
}
