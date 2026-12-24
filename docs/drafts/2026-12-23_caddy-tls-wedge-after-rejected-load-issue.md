# DRAFT, not filed (2026-12-23): caddyserver/caddy

For the owner's hand. Before filing: read master's `modules/caddytls/tls.go`
for the order of `certCache.SetOptions`, the certificate loaders and the
creation of `t.Automation` (unread on 2026-12-23: the fetch agent was
refused by its provider's usage limit), and file in the owner's voice.

## Title

A config load rejected during provisioning of the TLS app leaves the cert
cache's `GetConfigForCert` pointing at the half-provisioned app; the next
OCSP maintenance tick panics and leaks the cache's read lock, and every
TLS handshake hangs

## Body

Seen on v2.11.9 (certmagic v0.25.6) in production on 2026-12-15 and
reproduced with the release binary on a scratch loopback instance.

**Production.** At 15:13:23 a config load was rejected with HTTP 400
(`provision tls: loading certificates: ...`, a certificate file the service
user could not read). Every site kept serving. At 16:10:27, the next OCSP
tick of `tls.cache.maintenance`, Caddy logged a panic (nil pointer
dereference in `caddytls.(*TLS).getAutomationPolicyForName`, called under
`certmagic.(*Cache).updateOCSPStaples`). From then on every TLS handshake
hung for 1 h 47 min until the process was restarted; port 80 kept answering.

**Cause, read from the v2.11.9 source.**

1. `TLS.Provision` publishes the cache callback first:
   `certCache.SetOptions(cacheOpts)` with
   `GetConfigForCert: func(cert) { return t.getConfigForName(cert.Names[0]) }`
   (`modules/caddytls/tls.go:220`). The certificate loaders run after it and
   return their error from `Provision` (`tls.go:226-275`); `t.Automation` is
   created only afterwards (`tls.go:295-296`). A load that fails in a loader
   leaves the process-wide cache pointing at an app whose `Automation` is
   still nil.
2. `Cache.updateOCSPStaples` calls `certCache.getConfig(cert)` for every
   cached certificate (`maintain.go:306`), which reaches
   `getAutomationPolicyForName` and its `for _, ap := range t.Automation.Policies`
   (`tls.go:906`): nil dereference.
3. The panic unwinds `updateOCSPStaples` between `certCache.mu.RLock()` and
   its `RUnlock()`, which is not deferred. The read lock stays held. Readers
   still pass until a writer calls `Lock()`; from that writer on, every
   reader queues behind it.

**Reproduction** (scratch instance: admin on `127.0.0.1:39191`, one HTTPS
server on `127.0.0.1:39192` with a self-signed certificate loaded by the
`tls` app, `automation.ocsp_interval` 2 s):

1. `caddy run --config A.json`: a TLS handshake answers 200 (186 bytes).
2. `caddy reload --address 127.0.0.1:39191 --config B.json`, the same config
   with `certificates.load_files` naming a file that does not exist:
   rejected, `HTTP 400: loading config: loading new config: loading http app
   module: provision http: getting tls app: loading tls app module: provision
   tls: loading certificates: open /nonexistent/cert.pem: no such file or
   directory`.
3. One interval later the log holds, once per tick:
   `{"level":"error","logger":"tls.cache.maintenance","msg":"panic","error":"runtime error: invalid memory address or nil pointer dereference","stack":"...github.com/caddyserver/certmagic.(*Cache).updateOCSPStaples(...)...caddytls.(*TLS).getConfigForName..."}`
   followed by `started background certificate maintenance`. Handshakes
   still answer 200.
4. `caddy reload --address 127.0.0.1:39191 --config C.json` (a good config
   with one changed response body): the request never returns (10 s
   timeout). The next handshake returns nothing in 5 s.

**Expected.** A rejected load leaves the running configuration's cache
callback in place (publish it once provisioning succeeded, or restore the
previous options on failure), and the maintenance goroutine releases the
cache lock when a tick panics (a deferred `RUnlock`).

**Workaround in use here.** `admin off` and a unit restart instead of a
reload, so no in-process config load runs any more.
