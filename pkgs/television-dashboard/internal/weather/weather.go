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
	"strings"
	"time"
)

// The address of the forecast, without the query. In a test the client is
// pointed at another one.
const DefaultAddress = "https://api.open-meteo.com/v1/forecast"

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
	Rain        int  // percent, the probability of precipitation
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
	Fetched  time.Time
	TimeZone *time.Location
	Current  Current
	Hours    []Hour
	Days     []Day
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

// The forecast as Open-Meteo writes it: every series is a column, so one
// hour is the same position in three arrays.
type answer struct {
	TimeZone string `json:"timezone"`
	Current  struct {
		Time          time.Time `json:"time"`
		Temperature   *float64  `json:"temperature_2m"`
		Apparent      *float64  `json:"apparent_temperature"`
		Humidity      *int      `json:"relative_humidity_2m"`
		IsDay         *int      `json:"is_day"`
		Precipitation *float64  `json:"precipitation"`
		WindSpeed     *float64  `json:"wind_speed_10m"`
		Code          *int      `json:"weather_code"`
	} `json:"current"`
	Hourly struct {
		Time        []string   `json:"time"`
		Temperature []*float64 `json:"temperature_2m"`
		Rain        []*int     `json:"precipitation_probability"`
		Code        []*int     `json:"weather_code"`
	} `json:"hourly"`
	Daily struct {
		Time     []string   `json:"time"`
		Code     []*int     `json:"weather_code"`
		Max      []*float64 `json:"temperature_2m_max"`
		Min      []*float64 `json:"temperature_2m_min"`
		Sunrise  []string   `json:"sunrise"`
		Sunset   []string   `json:"sunset"`
		Rain     []*int     `json:"precipitation_probability_max"`
	} `json:"daily"`
}

// Forecast reads the forecast for the next four days at the coordinates.
func (c *Client) Forecast(ctx context.Context, latitude, longitude float64) (Report, error) {
	query := url.Values{}
	query.Set("latitude", fmt.Sprintf("%.4f", latitude))
	query.Set("longitude", fmt.Sprintf("%.4f", longitude))
	query.Set("timezone", "auto")
	query.Set("forecast_days", "4")
	query.Set("wind_speed_unit", "kmh")
	query.Set("precipitation_unit", "mm")
	query.Set("current", "temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,weather_code,wind_speed_10m")
	query.Set("hourly", "temperature_2m,precipitation_probability,weather_code")
	query.Set("daily", "weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,precipitation_probability_max")

	address := c.address + "?" + query.Encode()
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, address, nil)
	if err != nil {
		return Report{}, fmt.Errorf("weather: %w", err)
	}
	request.Header.Set("Accept", "application/json")
	response, err := c.http.Do(request)
	if err != nil {
		return Report{}, fmt.Errorf("weather: %w", err)
	}
	defer response.Body.Close()
	raw, err := io.ReadAll(io.LimitReader(response.Body, 4<<20))
	if err != nil {
		return Report{}, fmt.Errorf("weather: reading the answer: %w", err)
	}
	if response.StatusCode != http.StatusOK {
		text := strings.Join(strings.Fields(string(raw)), " ")
		if len(text) > 200 {
			text = text[:200] + "..."
		}
		return Report{}, fmt.Errorf("weather: answered %s: %s", response.Status, text)
	}
	var body answer
	if err := json.Unmarshal(raw, &body); err != nil {
		return Report{}, fmt.Errorf("weather: reading the answer: %w", err)
	}
	return body.report()
}

func (a answer) report() (Report, error) {
	if a.TimeZone == "" {
		return Report{}, errors.New("weather: the answer names no time zone")
	}
	zone, err := time.LoadLocation(a.TimeZone)
	if err != nil {
		return Report{}, fmt.Errorf("weather: time zone %q: %w", a.TimeZone, err)
	}
	// Open-Meteo writes its times as local walls without an offset.
	local := func(wall string) (time.Time, error) {
		moment, err := time.ParseInLocation("2006-01-02T15:04", wall, zone)
		if err != nil {
			return time.Time{}, fmt.Errorf("weather: time %q: %w", wall, err)
		}
		return moment, nil
	}
	value := func(number *float64) float64 {
		if number == nil {
			return 0
		}
		return *number
	}
	count := func(number *int) int {
		if number == nil {
			return 0
		}
		return *number
	}

	// The current block's time is also a local wall, although the field is
	// declared as time.Time above only to keep the shape of the answer in one
	// place; it is re-read from the raw text.
	current := Current{
		Time:          time.Time{},
		Temperature:   value(a.Current.Temperature),
		Apparent:      value(a.Current.Apparent),
		Humidity:      count(a.Current.Humidity),
		IsDay:         count(a.Current.IsDay) == 1,
		Precipitation: value(a.Current.Precipitation),
		WindSpeed:     value(a.Current.WindSpeed),
		Code:          count(a.Current.Code),
	}
	report := Report{Fetched: time.Now(), TimeZone: zone, Current: current}
	if !a.Current.Time.IsZero() {
		wall := a.Current.Time.Format("2006-01-02T15:04")
		if moment, err := local(wall); err == nil {
			report.Current.Time = moment
		}
	}
	for index, wall := range a.Hourly.Time {
		moment, err := local(wall)
		if err != nil {
			return Report{}, err
		}
		// The hours before now are history.
		if moment.Before(time.Now().In(zone).Truncate(time.Hour)) {
			continue
		}
		if len(report.Hours) == 12 {
			break
		}
		report.Hours = append(report.Hours, Hour{
			Time:        moment,
			Temperature: at(a.Hourly.Temperature, index),
			Rain:        atInt(a.Hourly.Rain, index),
			Code:        atInt(a.Hourly.Code, index),
		})
	}
	for index, wall := range a.Daily.Time {
		day, err := local(wall)
		if err != nil {
			return Report{}, err
		}
		sunrise, err := local(a.Daily.Sunrise[index])
		if err != nil {
			return Report{}, err
		}
		sunset, err := local(a.Daily.Sunset[index])
		if err != nil {
			return Report{}, err
		}
		report.Days = append(report.Days, Day{
			Date:    day,
			Max:     at(a.Daily.Max, index),
			Min:     at(a.Daily.Min, index),
			Sunrise: sunrise,
			Sunset:  sunset,
			Rain:    atInt(a.Daily.Rain, index),
			Code:    atInt(a.Daily.Code, index),
		})
	}
	return report, nil
}

func at(column []*float64, index int) float64 {
	if index >= len(column) || column[index] == nil {
		return 0
	}
	return *column[index]
}

func atInt(column []*int, index int) int {
	if index >= len(column) || column[index] == nil {
		return 0
	}
	return *column[index]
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
	case 65, 80:
		return "Heavy rain"
	case 66, 67:
		return "Freezing rain"
	case 71, 85:
		return "Light snow"
	case 73:
		return "Snow"
	case 75, 77, 86:
		return "Heavy snow"
	case 81, 82:
		return "Rain showers"
	case 95, 96, 99:
		return "Thunderstorm"
	}
	return "Changeable"
}
