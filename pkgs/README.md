# Custom Packages

Custom Nix package definitions used across SystemNix. All packages are built via overlays in `overlays/` and exposed as flake outputs.

## Packages

| Package                                           | Language | Platform | Description                              |
| ------------------------------------------------- | -------- | -------- | ---------------------------------------- |
| [jscpd](#jscpd)                                   | Node.js  | All      | Copy/paste detector for source code      |
| [govalid](#govalid)                               | Go       | All      | Go validation code generator             |
| [aw-watcher-utilization](#aw-watcher-utilization) | Python   | All      | ActivityWatch system utilization watcher |
| [netwatch](#netwatch)                             | Rust     | Linux    | Real-time network diagnostics TUI        |
| [openaudible](#openaudible)                       | AppImage | Linux    | Audible audiobook manager                |
| [gortex](#gortex)                                 | Go       | Linux    | Code graph CLI with an MCP server        |

> **Note:** The following tools are provided via upstream flake input overlays — no local package file needed:
> dnsblockd, emeet-pixyd, monitor365, file-and-image-renamer, golangci-lint-auto-configure,
> mr-sync, erraudit, library-policy, buildflow, go-auto-upgrade, go-structure-linter,
> branching-flow, art-dupl, todo-list-ai.

---

### govalid

Go validation code generator — generates type-safe validators from struct tags.

- **Source:** `govalid.nix` (Go, fetched from GitHub)
- **Platform:** All platforms

### jscpd

Copy/paste detector for programming source code — finds duplicated code across 150+ languages. Used in the project devShell.

- **Source:** `jscpd.nix` (pnpm package, vendored lockfile in `jscpd-pnpm-lock.yaml`)
- **Platform:** All platforms
- **Install:** Available in devShell via `nix develop`

### aw-watcher-utilization

Monitors CPU, RAM, disk, network, and sensor usage, reporting to ActivityWatch. Fork build from [Alwinator/aw-watcher-utilization](https://github.com/Alwinator/aw-watcher-utilization) with modernized poetry build.

- **Source:** `aw-watcher-utilization.nix` (Python, fetched from GitHub)
- **Platform:** All platforms
- **Config:** `platforms/darwin/services/launchagents.nix` (macOS LaunchAgent)

### netwatch

Real-time network diagnostics TUI built in Rust. Shows connectivity, latency, DNS resolution, and port status.

- **Source:** `netwatch.nix` (Rust, fetched from nixpkgs)
- **Platform:** Linux only

### openaudible

Desktop application for managing Audible audiobooks. Wrapped AppImage.

- **Source:** `openaudible.nix` (AppImage, unfree)
- **Platform:** Linux only (x86_64)
- **Install:** Included in `platforms/common/packages/base.nix` for Linux

### gortex

Code-intelligence engine by [zzet/gortex](https://github.com/zzet/gortex): it indexes repositories into a queryable knowledge graph and serves it to the CLI and to MCP clients (`gortex mcp`). Packaged as the upstream release binary.

- **Source:** `gortex.nix` (static Go release binary from GitHub releases, Apache-2.0)
- **Platform:** Linux only (x86_64)
- **Install:** `environment.systemPackages` in `platforms/nixos/system/configuration.nix`
- **Rule:** never run `gortex install` or `gortex init` on this host; the Crush MCP is declared per project (`docs/agents/shell-devtools.md`)

## Adding a New Package

1. Create `pkgs/<name>.nix` (or `pkgs/<name>/` directory with `package.nix`)
2. Add an overlay in `overlays/shared.nix` (Linux-only packages inside its `isLinux` block) or `overlays/linux.nix` (flake-input packages)
3. Add it to the `packages` output in `flake/parts/packages.nix` (`inherit (pkgs) <name>`; Linux-only names go in the `isLinux` block)
4. Add to the appropriate overlay list (shared or Linux-only)
