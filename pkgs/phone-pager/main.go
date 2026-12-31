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
//	POST /mute           {"hours": N} — no ring until then
//	DELETE /mute         unmute
//	GET  /healthz        armed, reachable, open incidents, counters
//
// The rules live in pager.go (pure, clock-injected, pinned by tests);
// the transport lives in webphone.go. Every decision is one journal line
// prefixed "pager ".
package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"os"
	"os/signal"
	"regexp"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"time"
)

const (
	maxBodyBytes    = 8 << 10
	shutdownBudget  = 5 * time.Second
	heldLogInterval = 10 * time.Minute
	maxMuteHours    = 72
)

// version is stamped by the Nix build (-X main.version).
var version = "dev"

// labelPattern is what webphone accepts as a caller (its dialable set:
// digits, letters, + * #, at most 32 characters). The label IS the caller
// the phone shows, so it is validated here and again at the Nix side.
var (
	labelPattern = regexp.MustCompile(`^[A-Za-z0-9+*#]{1,32}$`)
	originShape  = regexp.MustCompile(`^https://[A-Za-z0-9.-]+(:[0-9]+)?$`)
)

type serverConfig struct {
	listen         string
	statePath      string
	secretFile     string
	webphoneOrigin string
	owner          string
	rules          Rules
	tick           time.Duration
	probeEvery     time.Duration
	callTimeout    time.Duration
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
	flags.DurationVar(&parsed.rules.RingFor, "ring-for", 45*time.Second, "how long one ring is left out before it is stood down")
	flags.DurationVar(&parsed.rules.Cooldown, "cooldown", 5*time.Minute, "least time between two rings")
	flags.DurationVar(&parsed.rules.RemindEvery, "remind-every", 30*time.Minute, "re-ring an incident that stays open, at this pace")
	flags.IntVar(&parsed.rules.MaxRingsPerHour, "max-rings-per-hour", 4, "hard cap on rings in any hour")
	flags.DurationVar(&parsed.tick, "tick", 15*time.Second, "decision interval")
	flags.DurationVar(&parsed.probeEvery, "probe-every", time.Minute, "how often webphone's /version is asked")
	flags.DurationVar(&parsed.callTimeout, "call-timeout", 10*time.Second, "budget of one call to webphone")
	if err := flags.Parse(arguments); err != nil {
		return parsed, err
	}
	if !strings.HasPrefix(parsed.listen, "127.0.0.1:") {
		return parsed, errors.New("-listen must be 127.0.0.1:<port>: the pager takes orders from this host only")
	}
	if parsed.statePath == "" {
		return parsed, errors.New("-state is required: an incident set that dies with the process would strand a ring")
	}
	if !originShape.MatchString(parsed.webphoneOrigin) {
		return parsed, errors.New("-webphone must be an https origin without a path: the ring carries the webhook secret")
	}
	if !ownerPattern.MatchString(parsed.owner) {
		return parsed, fmt.Errorf("-owner must be digits (an extension), got %q", parsed.owner)
	}
	if err := parsed.rules.validate(); err != nil {
		return parsed, err
	}
	if parsed.tick <= 0 || parsed.probeEvery <= 0 || parsed.callTimeout <= 0 {
		return parsed, errors.New("-tick, -probe-every and -call-timeout must be above zero")
	}
	return parsed, nil
}

// delivery is one action on its way to webphone. A drill waits for the
// verdict (done is non-nil); page and tick deliveries are fire-and-forget.
type delivery struct {
	action Action
	done   chan error
}

// reachability is what the probe learned about webphone, shared between
// the probe goroutine and the handlers.
type reachability struct {
	ok   atomic.Bool
	note atomic.Value // the version, or the error with its time
}

// app carries what the HTTP routes need. deliverNow hands one action to
// the delivery worker and waits for its verdict (the drill's path); the
// page route only enqueues.
type app struct {
	cfg        serverConfig
	pager      *Pager
	webphone   *Webphone
	reach      *reachability
	enqueue    func(delivery) bool
	deliverNow func(Action) error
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

	webphone := NewWebphone(cfg.webphoneOrigin, cfg.secretFile, cfg.callTimeout)
	pager, err := NewPager(cfg.rules, webphone.Armed)
	if err != nil {
		return err
	}
	warning, err := pager.Load(cfg.statePath)
	if err != nil {
		return fmt.Errorf("loading the state file %s: %w", cfg.statePath, err)
	}
	if warning != "" {
		log.Printf("pager state=reset reason=%q", warning)
	}

	// One worker delivers every action in order: a ring and its end are
	// never in flight together, whatever the handlers and the ticker do.
	deliveries := make(chan delivery, 64)
	var reach reachability
	var wg sync.WaitGroup
	enqueue := func(d delivery) bool {
		select {
		case deliveries <- d:
			return true
		case <-ctx.Done():
			return false
		}
	}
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
			}
		}
	}()
	wg.Add(1)
	go func() {
		defer wg.Done()
		probeReachable(ctx, webphone, cfg.probeEvery, &reach)
	}()

	ticker := time.NewTicker(cfg.tick)
	defer ticker.Stop()
	wg.Add(1)
	go func() {
		defer wg.Done()
		lastHeld := map[string]time.Time{}
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				now := time.Now().UTC()
				actions, held := pager.Tick(now)
				for _, action := range actions {
					log.Printf("pager decision=%s call_id=%s incident=%q label=%s", action.Kind, action.CallID, action.Incident.Key, action.Label)
					enqueue(delivery{action: action})
				}
				if held != nil {
					id := held.Incident.Key + " " + held.Reason
					if now.Sub(lastHeld[id]) >= heldLogInterval {
						lastHeld[id] = now
						log.Printf("pager decision=held reason=%s incident=%q label=%s (an incident is due and no ring went out)", held.Reason, held.Incident.Key, held.Incident.Label)
					}
				}
				if err := pager.Persist(cfg.statePath); err != nil {
					log.Printf("pager state=save-failed error=%v", err)
				}
			}
		}
	}()

	a := &app{
		cfg:      cfg,
		pager:    pager,
		webphone: webphone,
		reach:    &reach,
		enqueue:  enqueue,
		deliverNow: func(action Action) error {
			done := make(chan error, 1)
			if !enqueue(delivery{action: action, done: done}) {
				return errors.New("shutting down")
			}
			return <-done
		},
	}

	listener, err := net.Listen("tcp", cfg.listen)
	if err != nil {
		return fmt.Errorf("listen on %s: %w", cfg.listen, err)
	}
	log.Printf("pager listening on %s version=%s (webphone %s, owner %s, armed=%v, ring-for %s, cooldown %s, remind %s, cap %d/h)",
		cfg.listen, version, cfg.webphoneOrigin, cfg.owner, pager.Armed(), cfg.rules.RingFor, cfg.rules.Cooldown, cfg.rules.RemindEvery, cfg.rules.MaxRingsPerHour)
	for _, incident := range pager.OpenIncidents() {
		log.Printf("pager state=open incident=%q label=%s since=%s (carried over from the state file)", incident.Key, incident.Label, incident.FirstSeen.Format(time.RFC3339))
	}
	if !pager.Armed() {
		log.Printf("pager state=unarmed reason=the webhook secret is missing, empty or a PLACEHOLDER — page-tier incidents are recorded and journaled, none rings")
	}
	srv := &http.Server{
		Handler:           a.router(),
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       15 * time.Second,
		WriteTimeout:      15 * time.Second,
	}
	serveErr := make(chan error, 1)
	go func() { serveErr <- srv.Serve(listener) }()

	select {
	case err := <-serveErr:
		if err != nil && !errors.Is(err, http.ErrServerClosed) {
			return fmt.Errorf("serve: %w", err)
		}
	case <-ctx.Done():
	}
	shutdownCtx, cancel := context.WithTimeout(context.Background(), shutdownBudget)
	defer cancel()
	_ = srv.Shutdown(shutdownCtx)
	stop()
	wg.Wait()
	return pager.Persist(cfg.statePath)
}

// router builds the HTTP surface over one pager. It is a method so the
// tests drive the real handlers over a stand-in webphone.
func (a *app) router() http.Handler {
	mux := http.NewServeMux()
	pager := a.pager
	mux.HandleFunc("POST /page/{label}", func(w http.ResponseWriter, r *http.Request) {
		label := r.PathValue("label")
		if !labelPattern.MatchString(label) {
			http.Error(w, "label must be letters, digits or +*#, at most 32 characters", http.StatusBadRequest)
			return
		}
		body, err := io.ReadAll(io.LimitReader(r.Body, maxBodyBytes))
		if err != nil {
			http.Error(w, "read body: "+err.Error(), http.StatusBadRequest)
			return
		}
		event, err := ParseEvent(body)
		if err != nil {
			log.Printf("pager event=rejected error=%v body=%q", err, strings.TrimSpace(string(body)))
			http.Error(w, err.Error(), http.StatusBadRequest)
			return
		}
		event.Label = label
		now := time.Now().UTC()
		actions := pager.Apply(event, now)
		log.Printf("pager event=%s incident=%q label=%s open=%d armed=%v actions=%d", strings.ToLower(event.State), event.Key(), label, len(pager.OpenIncidents()), pager.Armed(), len(actions))
		for _, action := range actions {
			log.Printf("pager decision=%s call_id=%s incident=%q label=%s", action.Kind, action.CallID, event.Key(), label)
			a.enqueue(delivery{action: action})
		}
		if err := pager.Persist(a.cfg.statePath); err != nil {
			log.Printf("pager state=save-failed error=%v", err)
		}
		// Acknowledged the way the stack's ring hook answers the
		// dialplan: the sender (gatus) never waits on the phone.
		w.WriteHeader(http.StatusAccepted)
	})
	mux.HandleFunc("POST /drill/{label}", func(w http.ResponseWriter, r *http.Request) {
		label := r.PathValue("label")
		if !labelPattern.MatchString(label) {
			http.Error(w, "label must be letters, digits or +*#, at most 32 characters", http.StatusBadRequest)
			return
		}
		if !pager.Armed() {
			writeJSON(w, http.StatusConflict, map[string]any{
				"drill": "unarmed",
				"hint":  "the webhook secret is missing or a PLACEHOLDER: paste it into the sops file and restart phone-pager.service",
			})
			return
		}
		callID := fmt.Sprintf("drill-%d", time.Now().Unix())
		incident := Incident{Key: "drill/" + label, Label: label}
		ring := Action{Kind: ActionRing, Label: label, CallID: callID, Incident: incident}
		if err := a.deliverNow(ring); err != nil {
			log.Printf("pager decision=drill call_id=%s label=%s verdict=failed error=%v", callID, label, err)
			writeJSON(w, http.StatusBadGateway, map[string]any{"drill": "failed", "call_id": callID, "error": err.Error()})
			return
		}
		log.Printf("pager decision=drill call_id=%s label=%s verdict=delivered", callID, label)
		writeJSON(w, http.StatusOK, map[string]any{
			"drill":            "delivered",
			"call_id":          callID,
			"ring_for_seconds": int(a.cfg.rules.RingFor.Seconds()),
			"note":             "webphone took the ring; only the phone ringing proves the rest of the lane",
		})
		// The drill rings like a page and is stood down the same way.
		go func() {
			time.Sleep(a.cfg.rules.RingFor)
			a.enqueue(delivery{action: Action{Kind: ActionEnd, Label: label, CallID: callID, Incident: incident}})
		}()
	})
	mux.HandleFunc("POST /mute", func(w http.ResponseWriter, r *http.Request) {
		var body struct {
			Hours float64 `json:"hours"`
		}
		if err := json.NewDecoder(io.LimitReader(r.Body, maxBodyBytes)).Decode(&body); err != nil || body.Hours < 0 || body.Hours > maxMuteHours {
			http.Error(w, fmt.Sprintf("body must be {\"hours\": N} with N between 0 and %d", maxMuteHours), http.StatusBadRequest)
			return
		}
		until := time.Time{}
		if body.Hours > 0 {
			until = time.Now().UTC().Add(time.Duration(body.Hours * float64(time.Hour)))
		}
		pager.SetMutedUntil(until, time.Now().UTC())
		if err := pager.Persist(a.cfg.statePath); err != nil {
			log.Printf("pager state=save-failed error=%v", err)
		}
		log.Printf("pager decision=mute hours=%g until=%s", body.Hours, until.Format(time.RFC3339))
		writeHealth(w, a)
	})
	mux.HandleFunc("DELETE /mute", func(w http.ResponseWriter, _ *http.Request) {
		pager.SetMutedUntil(time.Time{}, time.Now().UTC())
		if err := pager.Persist(a.cfg.statePath); err != nil {
			log.Printf("pager state=save-failed error=%v", err)
		}
		log.Printf("pager decision=unmute")
		writeHealth(w, a)
	})
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) {
		writeHealth(w, a)
	})
	mux.HandleFunc("GET /{$}", func(w http.ResponseWriter, _ *http.Request) {
		writeHealth(w, a)
	})
	return mux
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
	pager.Delivered(action, verdict, err, time.Now().UTC())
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
func probeReachable(ctx context.Context, webphone *Webphone, every time.Duration, reach *reachability) {
	probe := func() {
		probeCtx, cancel := context.WithTimeout(ctx, 10*time.Second)
		defer cancel()
		version, err := webphone.Reach(probeCtx)
		if err != nil {
			reach.ok.Store(false)
			reach.note.Store(fmt.Sprintf("%s: %v", time.Now().UTC().Format(time.RFC3339), err))
			return
		}
		reach.ok.Store(true)
		reach.note.Store(version)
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

func writeHealth(w http.ResponseWriter, a *app) {
	health := a.pager.Health()
	health.Version = version
	health.Webphone = a.cfg.webphoneOrigin
	health.WebphoneReachable = a.reach.ok.Load()
	if note, ok := a.reach.note.Load().(string); ok {
		if health.WebphoneReachable {
			health.WebphoneVersion = note
		} else {
			health.WebphoneError = note
		}
	} else {
		health.WebphoneError = "webphone was not probed yet"
	}
	writeJSON(w, http.StatusOK, health)
}

func writeJSON(w http.ResponseWriter, status int, body any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(body)
}
