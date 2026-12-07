package server

import (
	"context"
	"io"
	"net"
	"strings"
	"testing"

	"github.com/larsartmann/systemnix/infra-health/internal/probe"
)

func fakeRedis(t *testing.T, reply string) string {
	t.Helper()
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	t.Cleanup(func() { listener.Close() })
	go func() {
		for {
			conn, err := listener.Accept()
			if err != nil {
				return
			}
			go func(conn net.Conn) {
				defer conn.Close()
				command := make([]byte, 32)
				if _, err := io.ReadFull(conn, command[:21]); err != nil {
					return
				}
				if strings.HasPrefix(string(command), "*1\r\n$4\r\nPING\r\n") {
					_, _ = conn.Write([]byte(reply))
					return
				}
				_, _ = conn.Write([]byte("N"))
			}(conn)
		}
	}()
	return listener.Addr().String()
}

func fakePostgres(t *testing.T) string {
	t.Helper()
	healthy := fakeRedis(t, "N")
	if err := probe.PostgreSQL(context.Background(), healthy); err != nil {
		t.Fatalf("fake postgres is not healthy: %v", err)
	}
	return healthy
}

func closedAddress(t *testing.T) string {
	t.Helper()
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	address := listener.Addr().String()
	listener.Close()
	return address
}
