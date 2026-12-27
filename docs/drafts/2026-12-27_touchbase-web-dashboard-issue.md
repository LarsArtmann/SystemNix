# Filed 2026-12-27 01:44: LarsArtmann/touchbase#2

https://github.com/LarsArtmann/touchbase/issues/2 (open; the live body equals
the body below, 3655 bytes each). The owner asked why
`https://touchbase.home.lan/` answers nothing and then asked for the issue.

## Title

Add `touchbase web`: a read-only page, because touchbase.home.lan has nothing to serve

## Body

## Why

`https://touchbase.home.lan/` has nothing behind it: touchbase has no web mode. At `2777104` none of the commands serves a page (`cmd/touchbase/main.go:68` is the whole list: import, person, touchpoint, address, backup, budget, daemon), and `net/http` is imported by two test fakes only (`cmd/touchbase/fake_llm_test.go`, `internal/adapters/research/research_test.go`).

The state of the pipeline is readable only through `person-list`, `person-show`, `person-gate`, `tp-list` and `budget`, on the host that holds the database. That host is evo-x2 since generation 1091 (2026-12-26, `touchbase.service` in dry run), and SystemNix registers the service without a site for that reason: `vHost.layer = "none"` (`modules/nixos/services/touchbase.nix:366`; "No subdomain and no port: the daemon listens nowhere", `:172`).

The roadmap holds this as a deliberate exclusion, to be revisited "only on a real demand signal" (`ROADMAP.md:69`, `STACK.md:50`). This is one: the owner asked for the page on 2026-12-27.

## What exists to build on

- Every read is already a command over one `Runner` path: `person-list` (id, birthday, money signal, address state), `person-show` (the qualification record), `person-gate` (which facts hold, which are missing), `tp-list` (status and due date), `budget` (the month's token spend against `TOUCHBASE_AI_BUDGET_TOKENS`). The paths are `openPersonApp` and `openTouchpointApp` (`cmd/touchbase/main.go:184`, `:201`).
- The reads go through the go-cqrs-lite system on sqlite (`internal/app/deploy.go:10`), so a page would print what the commands print.
- The sibling has the shape. `bn web` (business-networking: `cmd/bn/web.go`, 152 lines, and `internal/webui`) serves a read-only dashboard on loopback by default (`--addr 127.0.0.1:7337`, `:56`), refuses a non-loopback address without `--allow-lan` (`:77`) and takes an optional `--token` (`:64`). SystemNix serves it as a protected vHost, oauth2-proxy in front (`vHost.layer = "protected"`, `modules/nixos/services/business-networking.nix:189`).

## Design

**A `touchbase web` command in the shape of `bn web`.** It changes nothing by itself: every write stays a CLI command (`address-record`, `address-verify`, `person-cadence`, `tp-cancel`, `person-suppress`), the way the roadmap keeps sending a human act.

- [ ] `touchbase web [--addr 127.0.0.1:<port>] [--allow-lan] [--token <token>]`, one page per read command: people, touchpoints, one person's gate verdict, budget
- [ ] each page renders from the same functions its command prints from; no form and no POST on any page
- [ ] `--allow-lan` guards a non-loopback `--addr`, as `cmd/bn/web.go:77` does
- [ ] decide the stack: the standard library (`net/http`, `html/template`, as `bn web` does) or cqrs-htmx, which `STACK.md:50` excludes today
- [ ] decide what a page shows off loopback: the database holds names, birthdays and postal addresses, so the subdomain's sign-in is settled in SystemNix (a protected vHost, as `bn.<domain>` is) before the page leaves loopback
- [ ] the site itself (vHost, DNS, tile, Gatus check, the port in `lib/ports.nix`) is one change in SystemNix, after the command exists

## To verify

- `touchbase web` answers 200 on its loopback address, and a non-loopback `--addr` without `--allow-lan` exits non-zero
- every row on every page equals the output of its command on the same database
- a POST to any page is 405
- with the daemon stopped, `touchbase db-backup` before and after a page was served gives two equal files
- `go test ./...` is green and `go.mod` carries no new module unless the stack decision names one

💘 Generated with Crush

Assisted-by: Crush:glm-5.4
