// Command phone-pager turns the page-tier alerts of gatus into a ring on
// the owner's phone, through webphone's wake lane (POST /hooks/ring, the
// ring-while-closed seam the Android shell consumes).
//
// Why it exists (2026-12-30 19:05 UTC to 2026-12-31 18:43 UTC): the mail
// stack on the pbx was down for 23 h 39 m and paged nobody. The monitor
// saw it (the "Mail IMAPS" check went UNHEALTHY one minute after the
// crash-loop began) and no alert was wired on it. Discord is a message
// among messages; this program places a call.
//
// Endpoints (loopback only):
//
//	POST /page/{label}   one fact from gatus (the custom-provider body)
//	POST /drill/{label}  a real ring now, the proof of the whole lane
//	POST /mute           {"hours": N} — no ring until then (0 = unmute)
//	DELETE /mute         unmute
//	GET  /healthz        armed, reachable, open incidents, counters
//
// The rules live in pager.go (pure, clock-injected, pinned by tests);
// the transport lives in webphone.go. Every decision is one journal line
// prefixed "pager ".
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"os/signal"
	"path"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"
)

const (
	maxBodyBytes       = 8 << 10
	shutdownBudget     = 5 * time.Second
	defaultRingVersion = "dev"
)

// labelPattern is what webphone accepts as a caller (its dialable set:
// digits, letters, + * #, at most 32 characters) — the label IS the caller
// the phone shows, so it is validated here and again at the Nix side.
var labelPattern = regexp.MustCompile(`^[A-Za-z0-9+*#]{1,32}$`)

// unreachable is the probe's verdict while the origin has not answered yet.
var errNotProbed = errors.New("not probed yet")

type serverConfig struct {
	listen          string
	statePath       string
	secretFile      string
	webphoneOrigin  string
	owner           string
	ringFor         time.Duration
	cooldown        time.Duration
	remindEvery     time.Duration
	maxRingsPerHour int
	tick            time.Duration
	probeEvery      time.Duration
	callTimeout     time.Duration
}

func parseConfig(arguments []string, output io.Writer) (serverConfig, error) {
	parsed := serverConfig{}
	flags := flag.NewFlagSet("phone-pager", flag.ContinueOnError)
	flags.SetOutput(output)
	flags.StringVar(&parsed.listen, "listen", "", "host:port to serve on, loopback only (required)")
	flags.StringVar(&parsed.statePath, "state", "", "file holding the open incidents and the ring ledger (required)")
	flags.StringVar(&parsed.secretFile, "secret-file", "", "the webphone webhook secret; absent, empty or a PLACEHOLDER leaves the pager unarmed")
	flags.StringVar(&parsed.webphoneOrigin, "webphone", "", "origin of webphone, https://host (required)")
	flags.StringVar(&parsed.owner, "owner", "1000", "the extension the ring wakes (digits)")
	flags.DurationVar(&parsed.ringFor, "ring-for", 45*time.Second, "how long one ring is left out before it is stood down")
	flags.DurationVar(&parsed.cooldown, "cooldown", 5*time.Minute, "least time between two rings")
	flags.DurationVar(&parsed.remindEvery, "remind-every", 30*time.Minute, "re-ring an incident that stays open, at this pace")
	flags.IntVar(&parsed.maxRingsPerHour, "max-rings-per-hour", 4, "hard cap on rings in any hour")
	flags.DurationVar(&parsed.tick, "tick", 15*time.Second, "decision interval")
	flags.DurationVar(&parsed.probeEvery, "probe-every", time.Minute, "how often webphone's /version is asked")
	flags.DurationVar(&parsed.callTimeout, "call-timeout", 10*time.Second, "budget of one call to webphone")
	if err := flags.Parse(arguments); err != nil {
		return parsed, err
	}
	if parsed.listen == "" || !strings.HasPrefix(parsed.listen, "127.0.0.1:") {
		return parsed, errors.New("-listen must be 127.0.0.1:<port>: the pager takes orders from this host only")
	}
	if parsed.statePath == "" {
		return parsed, errors.New("-state is required: an incident set that dies with the process would strand a ring")
	}
	if !strings.HasPrefix(parsed.webphoneOrigin, "https://") {
		return parsed, errors.New("-webphone must be an https origin: the ring carries the webhook secret")
	}
	if !regexp.MustCompile(`^[0-9]+$`).MatchString(parsed.owner) {
		return parsed, fmt.Errorf("-owner must be digits (an extension), got %q", parsed.owner)
	}
	return parsed, nil
}

// delivery is one action on its way to webphone. A drill waits for the
// verdict (done is non-nil); page and tick deliveries are fire-and-forget.
type delivery struct {
	action Action
	done   chan error
}

func main() {
	cfg, err := parseConfig(os.Args[1:], os.Stderr)
	if err != nil {
		log.Fatalf("pager: %v", err)
	}
	if err := run(cfg); err != nil {
		log.Fatalf("pager: %v", err)
	}
}

func run(cfg serverConfig) error {
	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	rules := Rules{
		Cooldown:        cfg.cooldown,
		RemindEvery:     cfg.remindEvery,
		RingFor:         cfg.ringFor,
		MaxRingsPerHour: cfg.maxRingsPerHour,
	}
	webphone := NewWebphone(cfg.webphoneOrigin, cfg.secretFile, cfg.callTimeout)
	pager := NewPager(rules, webphone.Armed)
	if err := pager.Load(cfg.statePath); err != nil {
		return fmt.Errorf("loading state: %w", err)
	}

	// One worker delivers every action in order: a ring and its end are
	// never in flight together, whatever the handlers and the ticker do.
	deliveries := make(chan delivery, 64)
	var reachable atomic.Bool
	var reachableNote atomic.Value
	var wg sync.WaitGroup
	wg.Add(1)
	go func() {
		defer wg.Done()
		for {
			select {
			case <-ctx.Done():
				return
			case d := <-deliveries:
				err := deliver(ctx, pager, webphone, cfg, d.action)
				if d.done != nil {
					d.done <- err
					continue
				}
				if err != nil {
					log.Printf("pager delivery=failed kind=%s call_id=%s incident=%q error=%v (retried by the ticker)", d.action.Kind, d.action.CallID, d.action.Incident.Key, err)
				}
			}
		}
	}()

	probeReachable(ctx, webphone, cfg.probeEvery, &reachable, &reachableNote)

	ticker := time.NewTicker(cfg.tick)
	defer ticker.Stop()
	wg.Add(1)
	go func() {
		defer wg.Done()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				now := time.Now().UTC()
				for _, action := range pager.Tick(now) {
					log.Printf("pager decision=%s call_id=%s incident=%q label=%s", action.Kind, action.CallID, action.Incident.Key, action.Label)
					select {
					case deliveries <- delivery{action: action}:
					case <-ctx.Done():
						return
					}
				}
				pager.Persist(cfg.statePath)
			}
		}
	}()

	mux := http.NewServeMux()
	mux.HandleFunc("POST /page/{label}", func(w http.ResponseWriter, r *http.Request) {
		label := r.PathValue("label")
		if !labelPattern.MatchString(label) {
			http.Error(w, "label must be letters, digits or +*#, at most 32 characters", http.StatusBadRequest)
			return
		}
		event, err := decodeEvent(r)
		if err != nil {
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		event.Label = label
		now := time.Now().UTC()
		for _, action := range pager.Apply(event, now) {
			log.Printf("pager decision=%s call_id=%s incident=%q label=%s", action.Kind, action.CallID, action.Incident.Key, action.Label)
			deliveries <- delivery{action: action}
		}
		pager.Persist(cfg.statePath)
		// Acknowledged like the stack's ring hook answers the dialplan:
		// the sender (gatus) never waits on the phone.
		w.WriteHeader(http.StatusAccepted)
	})
	mux.HandleFunc("POST /drill/{label}", func(w http.ResponseWriter, r *http.Request) {
		label := r.PathValue("label")
		if !labelPattern.MatchString(label) {
			http.Error(w, "label must be letters, digits or +*#, at most 32 characters", http.StatusBadRequest)
			return
		}
		if !pager.Armed() {
			writeJSON(w, http.StatusConflict, map[string]any{"drill": "unarmed", "hint": "the webhook secret is missing or a PLACEHOLDER: paste it into the sops file and restart phone-pager.service"})
			return
		}
		callID := fmt.Sprintf("drill-%d", time.Now().Unix())
		incident := Incident{Key: "drill/" + label, Label: label, FirstSeen: time.Now().UTC()}
		done := make(chan error, 1)
		select {
		case deliveries <- delivery{action: Action{Kind: ActionRing, Label: label, CallID: callID, Incident: incident}, done: done}:
		case <-ctx.Done():
			http.Error(w, "shutting down", http.StatusServiceUnavailable)
			return
		}
		err := <-done
		if err != nil {
			writeJSON(w, http.StatusBadGateway, map[string]any{"drill": "failed", "call_id": callID, "error": err.Error()})
			return
		}
		log.Printf("pager decision=drill call_id=%s label=%s verdict=delivered", callID, label)
		writeJSON(w, http.StatusOK, map[string]any{"drill": "delivered", "call_id": callID, "ring_for_seconds": int(cfg.ringFor.Seconds())})
		// The drill rings like a page and is stood down the same way.
		go func() {
			<-time.After(cfg.ringFor)
			deliveries <- delivery{action: Action{Kind: ActionEnd, Label: label, CallID: callID, Incident: incident}}
		}()
	})
	mux.HandleFunc("POST /mute", func(w http.ResponseWriter, r *http.Request) {
		var body struct {
			Hours float64 `json:"hours"`
		}
		if err := decodeJSON(r, &body); err != nil {
			http.Error(w, "body must be {\"hours\": N}", http.StatusBadRequest)
			return
		}
		if body.Hours < 0 || body.Hours > 72 {
			http.Error(w, "hours must be between 0 and 72", http.StatusBadRequest)
			return
		}
		now := time.Now().UTC()
		pager.SetMutedUntil(now.Add(time.Duration(body.Hours * float64(time.Hour))), now)
		pager.Persist(cfg.statePath)
		log.Printf("pager decision=mute hours=%g", body.Hours)
		writeHealth(w, pager, webphone, cfg, &reachable, &reachableNote)
	})
	mux.HandleFunc("DELETE /mute", func(w http.ResponseWriter, r *http.Request) {
		pager.SetMutedUntil(time.Time{}, time.Now().UTC())
		pager.Persist(cfg.statePath)
		log.Printf("pager decision=unmute")
		writeHealth(w, pager, webphone, cfg, &reachable, &reachableNote)
	})
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) {
		writeHealth(w, pager, webphone, cfg, &reachable, &reachableNote)
	})
	mux.HandleFunc("GET /{$}", func(w http.ResponseWriter, _ *http.Request) {
		writeHealth(w, pager, webphone, cfg, &reachable, &reachableNote)
	})

	srv := &http.Server{
		Addr:              cfg.listen,
		Handler:           mux,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       15 * time.Second,
		WriteTimeout:      15 * time.Second,
	}
	serveErr := make(chan error, 1)
	go func() { serveErr <- srv.ListenAndServe() }()

	open := pager.OpenIncidents()
	log.Printf("pager listening on %s (webphone %s, owner %s, armed=%v, open incidents %d, ring-for %s, cooldown %s, remind %s, cap %d/h)",
		cfg.listen, cfg.webphoneOrigin, cfg.owner, pager.Armed(), len(open), cfg.ringFor, cfg.cooldown, cfg.remindEvery, cfg.maxRingsPerHour)
	for _, incident := range open {
		log.Printf("pager state=open incident=%q label=%s since=%s (carried over from the state file)", incident.Key, incident.Label, incident.FirstSeen.Format(time.RFC3339))
	}
	if !pager.Armed() {
		log.Printf("pager state=unarmed reason=the webhook secret is missing, empty or a PLACEHOLDER — page-tier incidents are recorded and journaled, none rings")
	}

	select {
	case err := <-serveErr:
		if err != nil && !errors.Is(err, http.ErrServerClosed) {
			return fmt.Errorf("listen: %w", err)
		}
	case <-ctx.Done():
	}
	shutdownCtx, cancel := context.WithTimeout(context.Background(), shutdownBudget)
	defer cancel()
	_ = srv.Shutdown(shutdownCtx)
	stop()
	wg.Wait()
	pager.Persist(cfg.statePath)
	return nil
}

// deliver performs one action and records its verdict in the pager.
func deliver(ctx context.Context, pager *Pager, webphone *Webphone, cfg serverConfig, action Action) error {
	callCtx, cancel := context.WithTimeout(ctx, cfg.callTimeout)
	defer cancel()
	state := "ring"
	if action.Kind == ActionEnd {
		state = "end"
	}
	verdict, err := webphone.Ring(callCtx, cfg.owner, action.Label, action.CallID, state)
	now := time.Now().UTC()
	pager.Delivered(action, verdict, err, now)
	if err != nil {
		return err
	}
	if action.Kind == ActionRing {
		log.Printf("pager delivery=ok kind=ring call_id=%s incident=%q label=%s webphone=%q", action.CallID, action.Incident.Key, action.Label, verdict)
	}
	return nil
}

// probeReachable keeps one shared flag: did webphone's /version answer in
// time. A lane that cannot reach webphone rings nothing, so the gatus
// self-check reads this flag and pages Discord about it.
func probeReachable(ctx context.Context, webphone *Webphone, every time.Duration, reachable *atomic.Bool, note *atomic.Value) {
	probe := func() {
		probeCtx, cancel := context.WithTimeout(ctx, 10*time.Second)
		defer cancel()
		version, err := webphone.Reach(probeCtx)
		if err != nil {
			reachable.Store(false)
			note.Store(fmt.Sprintf("%s: %v", time.Now().UTC().Format(time.RFC3339), err))
			return
		}
		reachable.Store(true)
		note.Store(version)
	}
	probe()
	ticker := time.NewTicker(every)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			probe()
		}
	}
}

func writeHealth(w http.ResponseWriter, pager *Pager, webphone *Webphone, cfg serverConfig, reachable *atomic.Bool, note *atomic.Value) {
	health := pager.Health()
	health.Webphone = cfg.webphoneOrigin
	health.WebphoneReachable = reachable.Load()
	if v, ok := note.Load().(string); ok {
		if reachable.Load() {
			health.WebphoneVersion = v
		} else {
			health.WebphoneError = v
		}
	}
	health.Version = version
	writeJSON(w, http.StatusOK, health)
}

func writeJSON(w http.ResponseWriter, status int, body any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	enc := jsonNewEncoder(w)
	_ = enc.Encode(body)
}

func decodeEvent(r *http.Request) (Event, error) {
	body, err := io.ReadAll(io.LimitReader(r.Body, maxBodyBytes))
	if err != nil {
		return Event{}, fmt.Errorf("read body: %w", err)
	}
	return ParseEvent(body)
}

func decodeJSON(r *http.Request, target any) error {
	body, err := io.ReadAll(io.LimitReader(r.Body, maxBodyBytes))
	if err != nil {
		return err
	}
	return jsonUnmarshal(body, target)
}

// ensure the imports used by both files resolve even when a helper moves.
var (
	_ = path.Base
	_ = strconv.Itoa
	_ = os.Getenv
)
