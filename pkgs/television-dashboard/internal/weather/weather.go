// Package weather reads Open-Meteo's forecast for one place. The service
// needs no key and answers plain JSON; the place comes from Home Assistant's
// configuration, so no coordinate is ever written into this tree.
package weather

import (
	"context"
	"encoding/json/v2"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"time"
)

// The address of the forecast, without the query. In a test the client is
// pointed at another one.
const DefaultAddress = "https://api.open-meteo.com/v1/forecast"

// HoursShown is how many hours of the forecast the screen's model carries,
// counting the one running. A report keeps every hour of the horizon: what
// is left of today decides today's line.
const HoursShown = 12

// DaysKept is how many days of the forecast a report carries, counting
// today.
const DaysKept = 4

// Current is what it is like now.
type Current struct {
	Time          time.Time
	Temperature   float64 // degrees
	Apparent      float64 // degrees, how it feels
	Humidity      int     // percent
	IsDay         bool
	Precipitation float64 // millimetres in the last hour
	WindSpeed     float64 // kilometres per hour
	Code          int     // the weather code of the World Meteorological Organization
}

// Hour is one hour of the forecast.
type Hour struct {
	Time        time.Time
	Temperature float64
	Rain        int // percent, the probability of precipitation
	Code        int
}

// Day is one day of the forecast.
type Day struct {
	Date    time.Time // local midnight
	Max     float64
	Min     float64
	Sunrise time.Time
	Sunset  time.Time
	Rain    int // percent, the highest probability of the day
	Code    int
}

// Report is one forecast for one place, in the place's time zone.
type Report struct {
	Fetched time.Time
	Current Current
	Hours   []Hour
	Days    []Day
}

// Client reads the forecast.
type Client struct {
	address string
	http    *http.Client
}

// New makes a client reading the forecast from address (DefaultAddress).
func New(address string, httpClient *http.Client) (*Client, error) {
	parsed, err := url.Parse(address)
	if err != nil {
		return nil, fmt.Errorf("weather: address %q: %w", address, err)
	}
	if parsed.Scheme != "http" && parsed.Scheme != "https" {
		return nil, fmt.Errorf("weather: address %q has no http or https scheme", address)
	}
	if httpClient == nil {
		httpClient = &http.Client{Timeout: 20 * time.Second}
	}
	return &Client{address: parsed.String(), http: httpClient}, nil
}

// column is one series of Open-Meteo's answer: every value of one quantity,
// in the order of its time series, a value absent where the forecast has
// none (a null).
type column []float64

func (c column) at(index int) float64 {
	if index < 0 || index >= len(c) {
		return 0
	}
	return c[index]
}

func (c column) rounded(index int) int {
	if index < 0 || index >= len(c) {
		return 0
	}
	return int(c[index] + 0.5)
}

// answer is the forecast as Open-Meteo writes it: every series is a column,
// so one hour is the same position in each of them, and every time is a
// local wall without an offset.
type answer struct {
	TimeZone string `json:"timezone"`
	Current  block  `json:"current"`
	Hourly   series `json:"hourly"`
	Daily    daily  `json:"daily"`
	Error    *bool  `json:"error"`
	Reason   string `json:"reason"`
}

type block struct {
	Time          string   `json:"time"`
	Temperature   *float64 `json:"temperature_2m"`
	Apparent      *float64 `json:"apparent_temperature"`
	Humidity      *float64 `json:"relative_humidity_2m"`
	IsDay         *float64 `json:"is_day"`
	Precipitation *float64 `json:"precipitation"`
	WindSpeed     *float64 `json:"wind_speed_10m"`
	Code          *float64 `json:"weather_code"`
}

type series struct {
	Time        []string `json:"time"`
	Temperature column   `json:"temperature_2m"`
	Rain        column   `json:"precipitation_probability"`
	Code        column   `json:"weather_code"`
}

type daily struct {
	Time    []string `json:"time"`
	Code    column   `json:"weather_code"`
	Max     column   `json:"temperature_2m_max"`
	Min     column   `json:"temperature_2m_min"`
	Sunrise []string `json:"sunrise"`
	Sunset  []string `json:"sunset"`
	Rain    column   `json:"precipitation_probability_max"`
}

func number(value *float64) float64 {
	if value == nil {
		return 0
	}
	return *value
}

func text(line []string, index int) string {
	if index < 0 || index >= len(line) {
		return ""
	}
	return line[index]
}

// Forecast reads the forecast for the next four days at the coordinates.
func (c *Client) Forecast(ctx context.Context, latitude, longitude float64) (Report, error) {
	raw, err := c.ask(ctx, latitude, longitude)
	if err != nil {
		return Report{}, err
	}
	return Parse(raw, time.Now())
}

// Parse reads one answer of the forecast service as it stands at now: the
// hours before now are left out.
func Parse(raw []byte, now time.Time) (Report, error) {
	var body answer
	if err := json.Unmarshal(raw, &body); err != nil {
		return Report{}, fmt.Errorf("weather: reading the answer: %w", err)
	}
	return body.report(now)
}

func (c *Client) ask(ctx context.Context, latitude, longitude float64) ([]byte, error) {
	query := url.Values{}
	query.Set("latitude", fmt.Sprintf("%.4f", latitude))
	query.Set("longitude", fmt.Sprintf("%.4f", longitude))
	query.Set("timezone", "auto")
	query.Set("forecast_days", fmt.Sprint(DaysKept))
	query.Set("wind_speed_unit", "kmh")
	query.Set("precipitation_unit", "mm")
	query.Set("current", "temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,weather_code,wind_speed_10m")
	query.Set("hourly", "temperature_2m,precipitation_probability,weather_code")
	query.Set("daily", "weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,precipitation_probability_max")

	address := c.address + "?" + query.Encode()
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, address, nil)
	if err != nil {
		return nil, fmt.Errorf("weather: %w", err)
	}
	request.Header.Set("Accept", "application/json")
	response, err := c.http.Do(request)
	if err != nil {
		return nil, fmt.Errorf("weather: %w", err)
	}
	defer func() { _ = response.Body.Close() }()
	raw, err := io.ReadAll(io.LimitReader(response.Body, 4<<20))
	if err != nil {
		return nil, fmt.Errorf("weather: reading the answer: %w", err)
	}
	if response.StatusCode != http.StatusOK {
		// The service names its reason in the body of a refusal; that is
		// worth more than the status.
		if _, err := Parse(raw, time.Now()); err != nil {
			return nil, err
		}
		return nil, fmt.Errorf("weather: answered %s", response.Status)
	}
	return raw, nil
}

func (a answer) report(now time.Time) (Report, error) {
	if a.Error != nil && *a.Error {
		return Report{}, fmt.Errorf("weather: refused the request: %s", a.Reason)
	}
	if a.TimeZone == "" {
		return Report{}, errors.New("weather: the answer names no time zone")
	}
	zone, err := time.LoadLocation(a.TimeZone)
	if err != nil {
		return Report{}, fmt.Errorf("weather: time zone %q: %w", a.TimeZone, err)
	}
	local := func(wall string) (time.Time, error) {
		moment, err := time.ParseInLocation("2006-01-02T15:04", wall, zone)
		if err != nil {
			return time.Time{}, fmt.Errorf("weather: time %q is not a local wall time", wall)
		}
		return moment, nil
	}

	currentTime, err := local(a.Current.Time)
	if err != nil {
		return Report{}, err
	}
	report := Report{
		Fetched: now,
		Current: Current{
			Time:          currentTime,
			Temperature:   number(a.Current.Temperature),
			Apparent:      number(a.Current.Apparent),
			Humidity:      int(number(a.Current.Humidity) + 0.5),
			IsDay:         number(a.Current.IsDay) == 1,
			Precipitation: number(a.Current.Precipitation),
			WindSpeed:     number(a.Current.WindSpeed),
			Code:          int(number(a.Current.Code) + 0.5),
		},
	}

	// The hours before the one running are history.
	running := now.In(zone).Truncate(time.Hour)
	for index, wall := range a.Hourly.Time {
		if len(report.Hours) == 24*DaysKept {
			break
		}
		moment, err := local(wall)
		if err != nil {
			return Report{}, err
		}
		if moment.Before(running) {
			continue
		}
		report.Hours = append(report.Hours, Hour{
			Time:        moment,
			Temperature: a.Hourly.Temperature.at(index),
			Rain:        a.Hourly.Rain.rounded(index),
			Code:        a.Hourly.Code.rounded(index),
		})
	}

	for index, wall := range a.Daily.Time {
		if len(report.Days) == DaysKept {
			break
		}
		// A day is written as a date alone; the sunrise and sunset carry a time.
		day, err := time.ParseInLocation("2006-01-02", wall, zone)
		if err != nil {
			return Report{}, fmt.Errorf("weather: day %q is not a date", wall)
		}
		// A day is written as a date alone; the sunrise and sunset carry a time.
		sunrise, err := local(text(a.Daily.Sunrise, index))
		if err != nil {
			return Report{}, err
		}
		sunset, err := local(text(a.Daily.Sunset, index))
		if err != nil {
			return Report{}, err
		}
		report.Days = append(report.Days, Day{
			Date:    day,
			Max:     a.Daily.Max.at(index),
			Min:     a.Daily.Min.at(index),
			Sunrise: sunrise,
			Sunset:  sunset,
			Rain:    a.Daily.Rain.rounded(index),
			Code:    a.Daily.Code.rounded(index),
		})
	}
	return report, nil
}

// Describe names a weather code of the World Meteorological Organization the
// way a person would: "Clear", "Partly cloudy", "Light rain". A code the
// table does not know is "Changeable".
func Describe(code int) string {
	switch code {
	case 0:
		return "Clear"
	case 1:
		return "Mostly clear"
	case 2:
		return "Partly cloudy"
	case 3:
		return "Overcast"
	case 45, 48:
		return "Fog"
	case 51:
		return "Light drizzle"
	case 53, 55:
		return "Drizzle"
	case 56, 57:
		return "Freezing drizzle"
	case 61:
		return "Light rain"
	case 63:
		return "Rain"
	case 65:
		return "Heavy rain"
	case 66, 67:
		return "Freezing rain"
	case 71:
		return "Light snow"
	case 73:
		return "Snow"
	case 75, 77:
		return "Heavy snow"
	case 80:
		return "Light showers"
	case 81, 82:
		return "Showers"
	case 85:
		return "Light snow showers"
	case 86:
		return "Snow showers"
	case 95:
		return "Thunderstorm"
	case 96, 99:
		return "Thunderstorm with hail"
	}
	return "Changeable"
}
