package main

import (
	"errors"
	"os"
	"testing"
	"time"
)

func TestParseConfig(t *testing.T) {
	t.Run("defaults and repeated targets", func(t *testing.T) {
		parsed, err := parseConfig([]string{"-listen", "127.0.0.1:8114", "-redis", "/run/redis.sock", "-redis", "127.0.0.1:6379"}, os.Stderr)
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
		if _, err := parseConfig(nil, os.Stderr); err == nil {
			t.Fatal("expected an error without -listen")
		}
	})
	t.Run("empty target", func(t *testing.T) {
		if _, err := parseConfig([]string{"-listen", "x", "-postgres", " "}, os.Stderr); err == nil {
			t.Fatal("expected an error for a blank target")
		}
	})
	t.Run("unknown log format", func(t *testing.T) {
		if _, err := parseConfig([]string{"-listen", "x", "-log-format", "yaml"}, os.Stderr); err == nil {
			t.Fatal("expected an error for an unknown log format")
		}
	})
	t.Run("unknown flag", func(t *testing.T) {
		if _, err := parseConfig([]string{"-nope"}, os.Stderr); !errors.Is(err, errFlagHelp()) {
			t.Fatalf("expected a flag parse error, got %v", err)
		}
	})
}
