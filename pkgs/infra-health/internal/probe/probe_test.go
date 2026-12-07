package probe

import (
	"context"
	"io"
	"net"
	"path/filepath"
	"testing"
)

func fakePostgres(t *testing.T) string {
	t.Helper()
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	t.Cleanup(func() { _ = listener.Close() })
	go func() {
		for {
			conn, err := listener.Accept()
			if err != nil {
				return
			}
			go func(conn net.Conn) {
				defer func() { _ = conn.Close() }()
				request := make([]byte, len(postgresSSLRequest))
				if _, err := io.ReadFull(conn, request); err != nil {
					return
				}
				if string(request) != postgresSSLRequest {
					_, _ = conn.Write([]byte("X"))
					return
				}
				_, _ = conn.Write([]byte("N"))
			}(conn)
		}
	}()
	return listener.Addr().String()
}

func fakeRedis(t *testing.T, reply string) string {
	t.Helper()
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	t.Cleanup(func() { _ = listener.Close() })
	go func() {
		for {
			conn, err := listener.Accept()
			if err != nil {
				return
			}
			go func(conn net.Conn) {
				defer func() { _ = conn.Close() }()
				command := make([]byte, len(redisPingCommand))
				if _, err := io.ReadFull(conn, command); err != nil {
					return
				}
				_, _ = conn.Write([]byte(reply))
			}(conn)
		}
	}()
	return listener.Addr().String()
}

func closedAddress(t *testing.T) string {
	t.Helper()
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	address := listener.Addr().String()
	_ = listener.Close()
	return address
}

func TestPostgreSQL(t *testing.T) {
	t.Run("accepting server", func(t *testing.T) {
		if err := PostgreSQL(context.Background(), fakePostgres(t)); err != nil {
			t.Fatalf("expected healthy, got %v", err)
		}
	})
	t.Run("nothing listening", func(t *testing.T) {
		if err := PostgreSQL(context.Background(), closedAddress(t)); err == nil {
			t.Fatal("expected an error for a closed port")
		}
	})
	t.Run("not a postgresql server", func(t *testing.T) {
		if err := PostgreSQL(context.Background(), fakeRedis(t, "+PONG\r\n")); err == nil {
			t.Fatal("expected an error for a non-PostgreSQL listener")
		}
	})
}

func TestRedis(t *testing.T) {
	t.Run("pong over tcp", func(t *testing.T) {
		if err := Redis(context.Background(), fakeRedis(t, "+PONG\r\n")); err != nil {
			t.Fatalf("expected healthy, got %v", err)
		}
	})
	t.Run("pong over unix socket", func(t *testing.T) {
		path := filepath.Join(t.TempDir(), "redis.sock")
		listener, err := net.Listen("unix", path)
		if err != nil {
			t.Fatalf("listen: %v", err)
		}
		t.Cleanup(func() { _ = listener.Close() })
		go func() {
			conn, err := listener.Accept()
			if err != nil {
				return
			}
			defer func() { _ = conn.Close() }()
			command := make([]byte, len(redisPingCommand))
			if _, err := io.ReadFull(conn, command); err != nil {
				return
			}
			_, _ = conn.Write([]byte("+PONG\r\n"))
		}()
		if err := Redis(context.Background(), path); err != nil {
			t.Fatalf("expected healthy, got %v", err)
		}
	})
	t.Run("error reply", func(t *testing.T) {
		if err := Redis(context.Background(), fakeRedis(t, "-NOAUTH Authentication required.\r\n")); err == nil {
			t.Fatal("expected an error for a NOAUTH reply")
		}
	})
	t.Run("nothing listening", func(t *testing.T) {
		if err := Redis(context.Background(), closedAddress(t)); err == nil {
			t.Fatal("expected an error for a closed port")
		}
	})
	t.Run("cancelled context", func(t *testing.T) {
		ctx, cancel := context.WithCancel(context.Background())
		cancel()
		if err := Redis(ctx, fakeRedis(t, "+PONG\r\n")); err == nil {
			t.Fatal("expected an error for a cancelled context")
		}
	})
}

func TestTargetStringAndUnknownKind(t *testing.T) {
	target := Target{Kind: KindRedis, Address: "/run/redis.sock"}
	if target.String() != "redis:///run/redis.sock" {
		t.Fatalf("unexpected label %q", target.String())
	}
	if err := (Target{Kind: "other"}).Run(context.Background()); err == nil {
		t.Fatal("expected an error for an unknown kind")
	}
}

func TestRunAllKeepsOrderAndCounts(t *testing.T) {
	healthy := fakeRedis(t, "+PONG\r\n")
	targets := []Target{
		{Kind: KindRedis, Address: healthy},
		{Kind: KindRedis, Address: closedAddress(t)},
		{Kind: KindPostgreSQL, Address: fakePostgres(t)},
	}
	outcomes := RunAll(context.Background(), targets)
	if len(outcomes) != len(targets) {
		t.Fatalf("expected %d outcomes, got %d", len(targets), len(outcomes))
	}
	if outcomes[0].Err != nil || outcomes[1].Err == nil || outcomes[2].Err != nil {
		t.Fatalf("unexpected outcome order or results: %+v", outcomes)
	}
	if outcomes[1].Target.Address != targets[1].Address {
		t.Fatalf("outcome 1 reports %q", outcomes[1].Target.Address)
	}
}
