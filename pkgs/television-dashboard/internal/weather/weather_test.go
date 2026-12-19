package weather

import (
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"
	"time"
)

const forecastAnswer = `{
  "latitude": 52.1, "longitude": 21.0, "timezone": "Europe/Warsaw",
  "current": {"time": "2026-12-19T10:15", "temperature_2m": 3.4, "relative_humidity_2m": 87,
              "apparent_temperature": 1.0, "is_day": 1, "precipitation": 0.0, "weather_code": 3, "wind_speed_10m": 9.8},
  "hourly": {
    "time": ["2026-12-19T08:00", "2026-12-19T09:00", "2026-12-19T10:00", "2026-12-19T11:00", "2026-12-20T00:00"],
    "temperature_2m": [3.0, 3.1, 3.4, 3.7, 4.2],
    "precipitation_probability": [null, 10, 0, 5, 3],
    "weather_code": [53, 51, 3, 3, 45]
  },
  "daily": {
    "time": ["2026-12-19", "2026-12-20"],
    "weather_code": [53, 45],
    "temperature_2m_max": [4.0, 5.6],
    "temperature_2m_min": [2.0, 4.0],
    "sunrise": ["2026-12-19T07:59", "2026-12-20T08:00"],
    "sunset": ["2026-12-19T15:21", "2026-12-20T15:21"],
    "precipitation_probability_max": [90, 25]
  }
}`

func forecastServer(t *testing.T, answer string, status int, seen *url.Values) *httptest.Server {
	t.Helper()
	return httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if seen != nil {
			*seen = r.URL.Query()
		}
		w.WriteHeader(status)
		_, _ = fmt.Fprint(w, answer)
	}))
}

func TestForecastAsksForTheRightThing(t *testing.T) {
	var query url.Values
	server := forecastServer(t, forecastAnswer, http.StatusOK, &query)
	defer server.Close()
	client, err := New(server.URL, nil)
	if err != nil {
		t.Fatalf("New: %v", err)
	}
	if _, err := client.Forecast(context.Background(), 52.1234, 21.4321); err != nil {
		t.Fatalf("Forecast: %v", err)
	}
	for name, want := range map[string]string{
		"latitude":           "52.1234",
		"longitude":          "21.4321",
		"timezone":           "auto",
		"forecast_days":      fmt.Sprint(DaysKept),
		"wind_speed_unit":    "kmh",
		"precipitation_unit": "mm",
	} {
		if query.Get(name) != want {
			t.Errorf("asked %s=%q, want %q", name, query.Get(name), want)
		}
	}
	if !strings.Contains(query.Get("current"), "weather_code") || !strings.Contains(query.Get("hourly"), "precipitation_probability") ||
		!strings.Contains(query.Get("daily"), "sunrise") {
		t.Errorf("the quantities asked for: %v", query)
	}
}

func TestParseReadsTheColumns(t *testing.T) {
	zone, err := time.LoadLocation("Europe/Warsaw")
	if err != nil {
		t.Fatal(err)
	}
	// Ten forty in the morning at home (nine forty UTC): the hours before ten are history.
	now := time.Date(2026, 12, 19, 9, 40, 0, 0, time.UTC)
	report, err := Parse([]byte(forecastAnswer), now)
	if err != nil {
		t.Fatalf("Parse: %v", err)
	}
	current := report.Current
	if !current.Time.Equal(time.Date(2026, 12, 19, 10, 15, 0, 0, zone)) {
		t.Errorf("current time %s", current.Time)
	}
	if current.Temperature != 3.4 || current.Apparent != 1.0 || current.Humidity != 87 || !current.IsDay || current.Code != 3 || current.WindSpeed != 9.8 {
		t.Errorf("current %+v", current)
	}
	// The answer holds eight, nine, ten and eleven o'clock today and midnight
	// tomorrow; from the running hour on that is three.
	if len(report.Hours) != 3 {
		t.Fatalf("kept %d hours, want the three from ten o'clock on: %v", len(report.Hours), report.Hours)
	}
	first := report.Hours[0]
	if first.Time.Hour() != 10 || first.Temperature != 3.4 || first.Rain != 0 || first.Code != 3 {
		t.Errorf("the first hour kept is %+v", first)
	}
	if last := report.Hours[2]; last.Time.Day() != 20 || last.Rain != 3 || last.Code != 45 {
		t.Errorf("the last hour kept is %+v", last)
	}
	if report.Hours[1].Rain != 5 {
		t.Errorf("the second hour's rain is %d, want 5: a null before it in the column shifted nothing", report.Hours[1].Rain)
	}
	if len(report.Days) != 2 {
		t.Fatalf("kept %d days", len(report.Days))
	}
	today := report.Days[0]
	if !today.Date.Equal(time.Date(2026, 12, 19, 0, 0, 0, 0, zone)) {
		t.Errorf("today %s", today.Date)
	}
	if today.Sunrise.Hour() != 7 || today.Sunset.Hour() != 15 || today.Max != 4 || today.Min != 2 || today.Rain != 90 || today.Code != 53 {
		t.Errorf("today %+v", today)
	}
}

func TestParseKeepsAnHourThatIsRunning(t *testing.T) {
	// Ten minutes past ten at home (nine ten UTC): the ten o'clock hour is the one running.
	now := time.Date(2026, 12, 19, 9, 10, 0, 0, time.UTC)
	report, err := Parse([]byte(forecastAnswer), now)
	if err != nil {
		t.Fatalf("Parse: %v", err)
	}
	if len(report.Hours) != 3 || report.Hours[0].Time.Hour() != 10 || report.Hours[0].Time.Day() != 19 || report.Hours[2].Time.Day() != 20 {
		t.Errorf("kept %v, want ten, eleven and the first hour of tomorrow", report.Hours)
	}
}

func TestForecastNamesItsRefusal(t *testing.T) {
	server := forecastServer(t, `{"error": true, "reason": "Cannot initialize weather data from the default forecast database"}`, http.StatusBadRequest, nil)
	defer server.Close()
	client, _ := New(server.URL, nil)
	_, err := client.Forecast(context.Background(), 52, 21)
	if err == nil || !strings.Contains(err.Error(), "Cannot initialize") {
		t.Errorf("got %v, want the service's reason", err)
	}
}

func TestForecastRefusesAnAnswerWithoutAZone(t *testing.T) {
	server := forecastServer(t, `{"timezone": ""}`, http.StatusOK, nil)
	defer server.Close()
	client, _ := New(server.URL, nil)
	if _, err := client.Forecast(context.Background(), 52, 21); err == nil {
		t.Error("an answer without a time zone is no forecast")
	}
}

func TestForecastNamesATimeItCannotRead(t *testing.T) {
	broken := strings.Replace(forecastAnswer, `"2026-12-19T07:59"`, `"yesterday"`, 1)
	server := forecastServer(t, broken, http.StatusOK, nil)
	defer server.Close()
	client, _ := New(server.URL, nil)
	_, err := client.Forecast(context.Background(), 52, 21)
	if err == nil || !strings.Contains(err.Error(), "yesterday") {
		t.Errorf("got %v, want the error naming the time", err)
	}
}

func TestNewRefusesWhatItCannotAsk(t *testing.T) {
	if _, err := New("ftp://example.invalid", nil); err == nil {
		t.Error("a client for another scheme")
	}
	if _, err := New("http://[::1", nil); err == nil {
		t.Error("a client for an address that is not one")
	}
	if _, err := New(DefaultAddress, nil); err != nil {
		t.Errorf("the default address: %v", err)
	}
}

func TestDescribeNamesEveryCode(t *testing.T) {
	cases := map[int]string{
		0: "Clear", 1: "Mostly clear", 2: "Partly cloudy", 3: "Overcast", 45: "Fog", 48: "Fog",
		51: "Light drizzle", 53: "Drizzle", 55: "Drizzle", 56: "Freezing drizzle", 57: "Freezing drizzle",
		61: "Light rain", 63: "Rain", 65: "Heavy rain", 66: "Freezing rain", 67: "Freezing rain",
		71: "Light snow", 73: "Snow", 75: "Heavy snow", 77: "Heavy snow",
		80: "Light showers", 81: "Showers", 82: "Showers", 85: "Light snow showers", 86: "Snow showers",
		95: "Thunderstorm", 96: "Thunderstorm with hail", 99: "Thunderstorm with hail",
		123: "Changeable",
	}
	for code, want := range cases {
		if got := Describe(code); got != want {
			t.Errorf("code %d: %q, want %q", code, got, want)
		}
	}
}
