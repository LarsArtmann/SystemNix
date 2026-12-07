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
	postgresSSLRequest = "\x00\x00\x00\x08\x04\xd2\x16\x2f"
	redisPingCommand   = "*1\r\n$4\r\nPING\r\n"
	dialTimeout        = 3 * time.Second
)

func dial(ctx context.Context, network, address string) (net.Conn, error) {
	dialer := net.Dialer{Timeout: dialTimeout}
	return dialer.DialContext(ctx, network, address)
}

func PostgreSQL(ctx context.Context, address string) error {
	conn, err := dial(ctx, "tcp", address)
	if err != nil {
		return err
	}
	defer conn.Close()
	if err := conn.SetDeadline(deadline(ctx)); err != nil {
		return err
	}
	if _, err := io.WriteString(conn, postgresSSLRequest); err != nil {
		return fmt.Errorf("send SSLRequest: %w", err)
	}
	reply := make([]byte, 1)
	if _, err := io.ReadFull(conn, reply); err != nil {
		return fmt.Errorf("read SSLRequest reply: %w", err)
	}
	if reply[0] != 'N' && reply[0] != 'S' {
		return fmt.Errorf("reply %q is not a PostgreSQL server response", reply[0])
	}
	return nil
}

func Redis(ctx context.Context, address string) error {
	network, target := "tcp", address
	if strings.HasPrefix(address, "/") {
		network, target = "unix", address
	}
	conn, err := dial(ctx, network, target)
	if err != nil {
		return err
	}
	defer conn.Close()
	if err := conn.SetDeadline(deadline(ctx)); err != nil {
		return err
	}
	if _, err := io.WriteString(conn, redisPingCommand); err != nil {
		return fmt.Errorf("send PING: %w", err)
	}
	line, err := bufio.NewReader(conn).ReadString('\n')
	if err != nil {
		return fmt.Errorf("read PING reply: %w", err)
	}
	if !strings.HasPrefix(line, "+PONG") {
		return fmt.Errorf("reply %q is not PONG", strings.TrimSpace(line))
	}
	return nil
}

func deadline(ctx context.Context) time.Time {
	if ctxDeadline, ok := ctx.Deadline(); ok {
		return ctxDeadline
	}
	return time.Now().Add(dialTimeout)
}

type Target struct {
	Kind    string
	Address string
}

func (t Target) String() string {
	return t.Kind + "://" + t.Address
}

func (t Target) Run(ctx context.Context) error {
	switch t.Kind {
	case "postgres":
		return PostgreSQL(ctx, t.Address)
	case "redis":
		return Redis(ctx, t.Address)
	}
	return errors.New("unknown probe kind " + t.Kind)
}

type Outcome struct {
	Target Target
	Err    error
}

func RunAll(ctx context.Context, targets []Target) []Outcome {
	outcomes := make([]Outcome, len(targets))
	var pending sync.WaitGroup
	pending.Add(len(targets))
	for i, target := range targets {
		go func(index int, t Target) {
			defer pending.Done()
			outcomes[index] = Outcome{Target: t, Err: t.Run(ctx)}
		}(i, target)
	}
	pending.Wait()
	return outcomes
}
