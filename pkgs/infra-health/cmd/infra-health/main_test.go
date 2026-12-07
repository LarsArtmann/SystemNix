package main

import (
	"bytes"
	"context"
	"io"
	"log/slog"
	"net"
	"net/http"
	"strings"
	"testing"
	"time"
)

const requestBudget = 2 * time.Second

// closedPort returns a loopback address nothing listens on.
func closedPort(t *testing.T) string {
	t.Helper()
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	address := listener.Addr().String()
	_ = listener.Close()
	return address
}

func get(t *testing.T, url string) (int, string) {
	t.Helper()
	client := http.Client{Timeout: requestBudget}
	response, err := client.Get(url)
	if err != nil {
		t.Fatalf("GET %s: %v", url, err)
	}
	body, err := io.ReadAll(response.Body)
	_ = response.Body.Close()
	if err != nil {
		t.Fatalf("GET %s: read body: %v", url, err)
	}
	return response.StatusCode, string(body)
}

func discardLogger() *slog.Logger {
	return slog.New(slog.NewTextHandler(io.Discard, nil))
}

func TestParseConfig(t *testing.T) {
	t.Run("defaults and repeated targets", func(t *testing.T) {
		parsed, err := parseConfig([]string{"-listen", "127.0.0.1:8114", "-redis", "/run/redis.sock", "-redis", "127.0.0.1:6379"}, io.Discard)
		if err != nil {
			t.Fatalf("parse: %v", err)
		}
		if parsed.listen != "127.0.0.1:8114" || parsed.timeout != 3*time.Second || parsed.logEncoding != "text" {
			t.Fatalf("unexpected config %+v", parsed)
		}
		if parsed.redis.String() != "/run/redis.sock,127.0.0.1:6379" || parsed.postgres.String() != "" {
			t.Fatalf("unexpected targets %q / %q", parsed.redis.String(), parsed.postgres.String())
		}
	})
	t.Run("missing listen", func(t *testing.T) {
		if _, err := parseConfig(nil, io.Discard); err == nil {
			t.Fatal("expected an error without -listen")
		}
	})
	t.Run("empty target", func(t *testing.T) {
		if _, err := parseConfig([]string{"-listen", "x", "-postgres", " "}, io.Discard); err == nil {
			t.Fatal("expected an error for a blank target")
		}
	})
	t.Run("unknown log format", func(t *testing.T) {
		if _, err := parseConfig([]string{"-listen", "x", "-log-format", "yaml"}, io.Discard); err == nil {
			t.Fatal("expected an error for an unknown log format")
		}
	})
	t.Run("unknown flag", func(t *testing.T) {
		if _, err := parseConfig([]string{"-nope"}, io.Discard); err == nil {
			t.Fatalf("expected a flag parse error, got %v", err)
		}
	})
}

func TestRunRejectsBadInput(t *testing.T) {
	cases := []struct {
		name          string
		arguments     []string
		wantInMessage string
	}{
		{name: "unknown flag", arguments: []string{"-nope"}, wantInMessage: "flag provided but not defined"},
		{name: "missing listen", arguments: nil, wantInMessage: "-listen is required"},
		{name: "unusable listen address", arguments: []string{"-listen", "bogus"}, wantInMessage: "listen on bogus"},
	}
	for _, testCase := range cases {
		t.Run(testCase.name, func(t *testing.T) {
			var output bytes.Buffer
			err := run(t.Context(), testCase.arguments, &output)
			if err == nil {
				t.Fatalf("expected an error, output %q", output.String())
			}
			if message := err.Error() + output.String(); !strings.Contains(message, testCase.wantInMessage) {
				t.Fatalf("message %q does not name the cause %q", message, testCase.wantInMessage)
			}
		})
	}
}

func TestNewLoggerEncodings(t *testing.T) {
	var textOutput, jsonOutput bytes.Buffer
	newLogger("text", &textOutput).Info("listening", "addr", "127.0.0.1:1")
	newLogger("json", &jsonOutput).Info("listening", "addr", "127.0.0.1:1")
	if !strings.Contains(textOutput.String(), "msg=listening addr=127.0.0.1:1") {
		t.Fatalf("text encoding: %q", textOutput.String())
	}
	if !strings.Contains(jsonOutput.String(), `"msg":"listening","addr":"127.0.0.1:1"`) {
		t.Fatalf("json encoding: %q", jsonOutput.String())
	}
}

func TestServeStopsWhenItsContextIsCancelled(t *testing.T) {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	t.Cleanup(func() { _ = listener.Close() })
	ctx, cancel := context.WithCancel(t.Context())
	served := make(chan error, 1)
	go func() {
		served <- serve(ctx, listener, config{
			postgres: targetList{closedPort(t)},
			timeout:  time.Second,
		}, discardLogger())
	}()

	address := "http://" + listener.Addr().String()
	if status, body := get(t, address+"/healthz"); status != http.StatusOK || body != "ok\n" {
		t.Fatalf("/healthz: got %d %q, want 200 ok", status, body)
	}
	// A dead target turns its route into 503 while the bridge itself stays
	// healthy: that difference is what tells a dead database from a dead
	// bridge.
	if status, body := get(t, address+"/postgres"); status != http.StatusServiceUnavailable {
		t.Fatalf("/postgres with a dead target: got %d %q, want 503", status, body)
	}

	cancel()
	select {
	case err := <-served:
		if err != nil {
			t.Fatalf("serve returned %v after its context was cancelled", err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("serve did not return after its context was cancelled")
	}
	if conn, err := net.DialTimeout("tcp", listener.Addr().String(), requestBudget); err == nil {
		_ = conn.Close()
		t.Fatal("the listener still accepts connections after shutdown")
	}
}
