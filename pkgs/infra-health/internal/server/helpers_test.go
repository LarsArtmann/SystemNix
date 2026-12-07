package server

import (
	"io"
	"net"
	"testing"
	"time"

	"github.com/larsartmann/systemnix/infra-health/internal/probe"
)

const redisPingCommand = "*1\r\n$4\r\nPING\r\n"

func fakeListener(t *testing.T, wantBytes int, reply string) string {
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
				_ = conn.SetDeadline(time.Now().Add(5 * time.Second))
				request := make([]byte, wantBytes)
				if _, err := io.ReadFull(conn, request); err != nil {
					return
				}
				_, _ = conn.Write([]byte(reply))
			}(conn)
		}
	}()
	return listener.Addr().String()
}

func fakeRedis(t *testing.T, reply string) string {
	t.Helper()
	return fakeListener(t, len(redisPingCommand), reply)
}

func fakePostgres(t *testing.T) string {
	t.Helper()
	address := fakeListener(t, 8, "N")
	if err := probe.PostgreSQL(t.Context(), address); err != nil {
		t.Fatalf("fake postgres is not healthy: %v", err)
	}
	return address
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
