// Package probe answers one question per target: does the server speak its
// protocol right now? Every probe opens one connection, sends one request
// and reads the smallest reply that proves the protocol.
package probe

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"io"
	"net"
	"strings"
	"sync"
	"time"
)

const (
	// The PostgreSQL SSLRequest packet: length 8, code 80877103. A server
	// that accepts connections answers one byte, N (no TLS) or S (TLS
	// offered), without any authentication.
	postgresSSLRequest = "\x00\x00\x00\x08\x04\xd2\x16\x2f"
	// The Redis PING command as a RESP array. A server that needs no
	// password answers the simple string +PONG.
	redisPingCommand = "*1\r\n$4\r\nPING\r\n"
	// fallbackTimeout bounds a probe whose context carries no deadline, so
	// that a probe can never hang.
	fallbackTimeout = 3 * time.Second
)

// Kind names the protocol a Target speaks.
type Kind string

const (
	KindPostgreSQL Kind = "postgres"
	KindRedis      Kind = "redis"
)

// Target is one server to probe: its protocol and where to reach it. A
// Redis address that starts with "/" is a unix socket path.
type Target struct {
	Kind    Kind
	Address string
}

func (t Target) String() string {
	return string(t.Kind) + "://" + t.Address
}

func (t Target) Run(ctx context.Context) error {
	switch t.Kind {
	case KindPostgreSQL:
		return PostgreSQL(ctx, t.Address)
	case KindRedis:
		return Redis(ctx, t.Address)
	}
	return errors.New("unknown probe kind " + string(t.Kind))
}

// Outcome is the result of probing one Target. Err is nil when the target
// answered.
type Outcome struct {
	Target Target
	Err    error
}

// PostgreSQL probes a PostgreSQL server at a host:port address.
func PostgreSQL(ctx context.Context, address string) error {
	return exchange(ctx, "tcp", address, "SSLRequest", postgresSSLRequest, readSSLRequestReply)
}

// Redis probes a Redis server at a host:port address or a unix socket path.
func Redis(ctx context.Context, address string) error {
	network := "tcp"
	if strings.HasPrefix(address, "/") {
		network = "unix"
	}
	return exchange(ctx, network, address, "PING", redisPingCommand, readPong)
}

func readSSLRequestReply(reader io.Reader) error {
	reply := make([]byte, 1)
	if _, err := io.ReadFull(reader, reply); err != nil {
		return fmt.Errorf("read SSLRequest reply: %w", err)
	}
	if reply[0] != 'N' && reply[0] != 'S' {
		return fmt.Errorf("reply %q is not a PostgreSQL server response", reply[0])
	}
	return nil
}

func readPong(reader io.Reader) error {
	line, err := bufio.NewReader(reader).ReadString('\n')
	if err != nil {
		return fmt.Errorf("read PING reply: %w", err)
	}
	if !strings.HasPrefix(line, "+PONG") {
		return fmt.Errorf("reply %q is not PONG", strings.TrimSpace(line))
	}
	return nil
}

// exchange dials the target, writes the request and lets read inspect the
// reply. Operation names the request in error messages. The connection is
// closed before exchange returns.
func exchange(
	ctx context.Context,
	network, address, operation, request string,
	read func(io.Reader) error,
) error {
	conn, err := dial(ctx, network, address)
	if err != nil {
		return err
	}
	defer func() { _ = conn.Close() }()
	if err := conn.SetDeadline(deadline(ctx)); err != nil {
		return err
	}
	if _, err := io.WriteString(conn, request); err != nil {
		return fmt.Errorf("send %s: %w", operation, err)
	}
	return read(bufio.NewReader(conn))
}

func dial(ctx context.Context, network, address string) (net.Conn, error) {
	dialer := net.Dialer{Deadline: deadline(ctx)}
	return dialer.DialContext(ctx, network, address)
}

// deadline is the one time budget of a probe: the context deadline when the
// caller set one, otherwise the fallback.
func deadline(ctx context.Context) time.Time {
	if fromContext, ok := ctx.Deadline(); ok {
		return fromContext
	}
	return time.Now().Add(fallbackTimeout)
}

// RunAll probes every target concurrently and returns one outcome per
// target, in the order the targets were given.
func RunAll(ctx context.Context, targets []Target) []Outcome {
	outcomes := make([]Outcome, len(targets))
	var pending sync.WaitGroup
	for index, target := range targets {
		pending.Add(1)
		go func() {
			defer pending.Done()
			outcomes[index] = Outcome{Target: target, Err: target.Run(ctx)}
		}()
	}
	pending.Wait()
	return outcomes
}
