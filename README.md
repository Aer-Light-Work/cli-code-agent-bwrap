# cli-sbx — bwrap sandboxes for Qoder / Claude Code / CodeBuddy CLI

[简体中文](README.zh-CN.md)

Run AI coding CLIs (Qoder, Claude Code, CodeBuddy, Pi, OpenCode, Gemini, Kimi,
ZCode, DeepSeek Harness, Oh My Pi, ...) inside a least-privilege bubblewrap
(`bwrap`) sandbox on Linux, while keeping login state, persistent state, and
self-updates working.

> **Linux only.** macOS and Windows are not supported. The scripts require
> unprivileged user namespaces; use `--dry-run` to inspect a command line
> without executing it.

## Quick Start

```sh
git clone https://github.com/Aer-Light-Work/cli-code-agent-bwrap.git cli-sbx
cd cli-sbx
./install.sh                      # installs to ~/.local/bin by default
export PATH="$HOME/.local/bin:$PATH"
sbx claude --dry-run              # first example: print the bwrap command
sbx claude --continue             # normal use: args after flags go to the CLI
```

Prerequisites:

- Linux with **bubblewrap >= 0.6** (`bwrap`) and unprivileged user namespaces
  (`kernel.unprivileged_userns_clone` / `user.max_user_namespaces` must not be `0`)
- **bash 4+**
- GNU coreutils `realpath` and `readlink`

Alternative without installing: run the scripts directly from the clone, e.g.
`./sbx.sh codebuddy --dry-run` or `./claude-sbx.sh --help`.
To install elsewhere: `./install.sh --prefix /opt/cli-sbx` (or `PREFIX=... make install`).
`make uninstall` removes an installed copy.

## Files

| File | Purpose |
|---|---|
| `sbx.sh` | Unified dispatcher: `sbx.sh <profile> [flags] [CLI args...]` plus `sbx.sh daemon <cmd> [name]` (`claudecode` is an alias of `claude`) |
| `qoder-sbx.sh`, `claude-sbx.sh`, `codebuddy-sbx.sh` | Thin per-CLI configuration wrappers |
| `profiles/*.sh` | SBX_* data fragments; 11 profiles including `dsh` and `omp` |
| `sbx-lib.sh` | Shared library: flag parsing, reusable bwrap assembly, env forwarding, daemon runtime |
| `install.sh`, `Makefile` | Install/uninstall, test and lint targets |
| `tests/`, `.github/workflows/ci.yml` | bats-based tests and CI |
| `examples/` | Example wrapper and flag usage |

## Privacy model

- The sandbox is **not the whole filesystem**. Only a minimal read-only system
  view is mounted: `/usr`, `/etc`, `/opt` (when present) plus merged-usr
  compatibility entries (`/bin`, `/lib`, `/lib64`, ...), copied as symlinks when
  the host uses symlinks and read-only binds otherwise.
- The **real home is invisible**: host `/home`, `/root`, `/var` and other
  projects cannot be read. `/etc/machine-id` is masked with `/dev/null`; the
  systemd-resolved target of `/etc/resolv.conf` is mounted so DNS still works.
- Inside the sandbox, `$HOME` is `/sbxhome`, a persistent overlay on the host
  (by default `~/.local/share/cli-sbx/<cli>/home`). Only the allowlisted host
  paths below are bound read-write into their matching relative locations, so
  auth/state/updates land in the real host directories.
- Sensitive entries `~/.ssh`, `~/.gnupg`, `~/.aws` are masked by default;
  `--show ~/.ssh` exposes a real path read-only.
- Namespaces `user/pid/ipc/uts` are isolated. `--clearenv` is used and only an
  environment whitelist is forwarded. `--dev /dev --proc /proc --tmpfs /tmp
  --tmpfs /run --die-with-parent --new-session` are applied.
- **Networking is shared by default** (required for API calls and updates).
  `--no-net` is the network boundary; it will also break API calls and installs.

### Isolated state: `--state-dir DIR`

Use a separate persistent environment that never touches the real `~/.xxx`
directories. Settings, credentials and self-updates all live under `DIR/home`,
which also backs the `/sbxhome` overlay.

```sh
./claude-sbx.sh --state-dir ~/sbx/claude        # login state at ~/sbx/claude/home/.claude
./claude-sbx.sh --install --state-dir ~/sbx/claude
```

`SBX_STATE_DIR` is equivalent to `--state-dir`. It is mutually exclusive with
`SBX_HOME_OVERRIDE`.

### Installing the CLI inside the sandbox: `--install`

The official installer runs inside the same sandbox boundary (same filesystem
and network restrictions):

| CLI | Command run in the sandbox |
|---|---|
| claude | `npm install -g --prefix /sbxhome/.local @anthropic-ai/claude-code` |
| codebuddy | `npm install -g --prefix /sbxhome/.local [--registry=...] @tencent-ai/codebuddy-code` |
| qoder | Official script `curl -fsSL https://qoder.cn/install \| bash` (on the host); inside the sandbox `--install` downloads it to `/sbxhome/tmp/qoder-install.sh` first, then runs `bash /sbxhome/tmp/qoder-install.sh --quiet --force` |

Default mode writes to the allowlisted real directories; with `--state-dir`
everything lands in the state directory. npm registries (Claude and CodeBuddy)
are passed as a single argv item after validation; Qoder's official installer
resolves code at install time — see [Security notes](#security-notes).

Slow or failing npm downloads? Point the install at a mirror:

```sh
SBX_NPM_REGISTRY=https://registry.npmmirror.com ./claude-sbx.sh --install
```

`SBX_NPM_REGISTRY` works for both Claude and CodeBuddy. As a generic trick for
any npm install, pass `-e npm_config_registry=<url>` to the wrapper; it is
forwarded into the sandbox and applies to every npm install there:

```sh
./claude-sbx.sh -e npm_config_registry=https://registry.npmmirror.com --install
```

### Read-write allowlist

Only these host subdirectories are bound read-write (not the entire `~/.local`
or `~/.npm`):

| CLI | Read-write paths | Update path |
|---|---|---|
| qoder | `~/.qoder-cn`, `~/.qodersec`, `~/.cache/qoder-cn-updater`, `~/.local/bin` | official installer writes the versioned binary under `~/.qoder-cn/bin` and the `qoderclicn` entry link in `~/.local/bin`; self-update writes `~/.qodersec/bin` |
| claude | `~/.claude`, `~/.claude.json`, `~/.local/bin`, `~/.local/share/claude`, `~/.local/state/claude`, `~/.config/claude` | native installer / `claude update` writes `~/.local/bin` and `~/.local/share/claude` |
| codebuddy | `~/.codebuddy`, `~/.local/bin`, `~/.local/lib/node_modules`, `~/.npm/_cacache`, `~/.npm/_logs`, `~/.npm/_npx`, `~/.config/codebuddy` | user-prefix `npm i -g --prefix ~/.local` |
| dsh | `~/.dsh`, `~/.local/bin`, `~/.local/lib/node_modules`, `~/.npm/_cacache`, `~/.npm/_logs`, `~/.npm/_npx` | `npx @deepseek-ai/dsh` on demand (no `--install`) |
| omp | `~/.omp/agent`, `~/.local/bin`, `~/.local/lib/node_modules`, `~/.npm/_cacache`, `~/.npm/_logs`, `~/.npm/_npx` | `npm i -g --prefix ~/.local @oh-my-pi/pi-coding-agent` |

In `--state-dir` mode these map to `DIR/home/<relative path>`; the real host
directories are not bound.

## Persistent daemons (`sbx daemon`)

Some tools are long-running services rather than interactive CLIs. A daemon
capable profile can keep one sandbox alive across invocations. The AF_UNIX
socket is placed at `/sbxhome/run/<name>.sock`, i.e. **inside the shared
persistent overlay**. All client sandboxes map the same overlay to `/sbxhome`,
so they can reach the socket across user/PID/IPC namespace boundaries — a
socket needs mount visibility, not a shared network namespace.

Daemons are **on by default** for profiles that declare support; opt out with
`--no-daemon` or `SBX_DAEMON=0` (the flag wins over the env var). Profiles
without daemon support ignore both. The daemon sandbox keeps the same
user/pid/ipc/uts namespaces and minimal mount view; only its lifetime is
extended (no `--die-with-parent`), and it gets no workspace writes or
`--allow-write` by default.

```sh
sbx daemon list                 # profiles with daemon support (currently: dsh)
sbx daemon start dsh            # start (or reuse) the persistent service
sbx daemon status dsh           # pid + socket / port readiness
sbx daemon restart dsh
sbx daemon stop dsh
sbx daemon stop --all           # stop every running daemon
sbx dsh                         # the same daemon-backed profile
sbx dsh --no-daemon             # foreground run, exits with the parent
```

HTTP daemons (`SBX_DAEMON_PORT` set) deliberately do **not** use
`--unshare-net`, so a host browser can reach the loopback port. They must bind
`127.0.0.1` only — never `0.0.0.0`. Pidfiles and logs live under
`~/.local/share/cli-sbx/<name>/run/` with mode 600; the socket lives only in
`/sbxhome`.

> **Important:** with `--state-dir DIR` (or `SBX_STATE_DIR`) you must pass the
> **same** `DIR` to the daemon and to every client. Otherwise they back
> `/sbxhome` with different host directories and the socket is not visible.

### DeepSeek Harness (`dsh`)

Pure WebUI, not an interactive CLI. `npx` runs the package on demand, so there
is nothing to `--install`:

```sh
export DEEPSEEK_API_KEY=...
sbx daemon start dsh            # then open http://127.0.0.1:3080
```

### Oh My Pi (`omp`)

An independent coding agent in the Pi family. The `omp` binary ships in
`@oh-my-pi/pi-coding-agent` (the `oh-my-pi` package is a separate enhancement
framework) and uses the Bun runtime. State lives in `~/.omp/agent` (only that
subtree is writable). It has no built-in permission system, so bwrap is the
only boundary — prefer `--ro` for the workspace.

```sh
sbx omp --install               # npm i -g --prefix /sbxhome/.local @oh-my-pi/pi-coding-agent
sbx omp --ro -- --help
```

## Usage

Script flags are parsed until the first unknown argument or `--`; everything
after that is passed through to the CLI unchanged. The current directory is
mounted at `/workspace` read-write and used as the sandbox cwd by default.

```sh
./qoder-sbx.sh                              # interactive mode; cwd -> /workspace
./qoder-sbx.sh -- -p "explain this repo"    # explicit separator
./claude-sbx.sh --continue                  # unknown flag -> passed to claude
./sbx.sh codebuddy --ro                     # mount cwd read-only
./qoder-sbx.sh -w ~/projects/demo           # mount a specific directory at /workspace
./qoder-sbx.sh -r ~/notes                   # extra read-write host path
./qoder-sbx.sh --show ~/.ssh                # expose a masked real path read-only
./qoder-sbx.sh --sys /sys                   # extra read-only system path
./qoder-sbx.sh --bind ~/src:/mnt/src        # raw read-write bind to a different target
./qoder-sbx.sh --shell                      # debug shell inside the sandbox
./qoder-sbx.sh --dry-run                    # print the bwrap command line only
```

Flags: `-w|--workspace [DIR]`, `--workspace=DIR`, `--no-workspace`, `--keep-cwd`,
`--ro`, `--no-net`, `--state-dir DIR`, `--install`, `--no-daemon`,
`-r|--allow-write PATH`, `--bind SRC[:DEST]`, `--sys PATH`, `--hide PATH`,
`--show PATH`, `-e|--env VAR[=VAL]`, `--bin PATH`, `--shell`, `--dry-run`,
`-h|--help`.

`--bind SRC[:DEST]` defaults `DEST` to `SRC`. With an absolute `DEST`, a colon
in `SRC` is preserved; a relative `DEST` cannot be distinguished from a colon
inside `SRC`, so use absolute destinations when the source contains `:`.

With `--no-workspace`, `/workspace` is not mounted and the sandbox cwd is
`/sbxhome` (the host cwd is invisible in that mode).

## Configuration reference

| Variable | Default | Meaning |
|---|---|---|
| `--bin PATH` / `SBX_FORCE_BIN` | unset | Highest-priority binary path; supports `~` and relative paths |
| `QODER_BIN`, `CLAUDE_BIN`, `CODEBUDDY_BIN`, `DSH_BIN`, `OMP_BIN` | unset | Per-CLI binary override; supports `~` and relative paths |
| `SBX_BIN_OVERRIDE` | unset | Generic override used by custom wrappers without a CLI-specific variable |
| `SBX_NAME`, `SBX_DISPLAY_NAME` | set by wrapper | Wrapper id and human-readable name |
| `SBX_BIN_CANDIDATES`, `SBX_PATH_PROBES` | set by wrapper | Probe order: candidate paths, then PATH commands |
| `SBX_RW`, `SBX_ENV` | set by wrapper | Allowlisted read-write paths / extra forwarded env var names |
| `SBX_INSTALL_HINT` | set by wrapper | Hint shown when the binary is missing |
| `SBX_INSTALL_CMD`, `SBX_INSTALL_ARGV` | set by wrapper | Installer string (`bash -c`) or argv array (preferred) |
| `SBX_STATE_DIR` | unset | Equivalent to `--state-dir` |
| `SBX_HOME_OVERRIDE` | `~/.local/share/cli-sbx/<cli>/home` | Host dir backing `/sbxhome`; incompatible with `--state-dir` |
| `SBX_SYS_EXTRA` | unset | Extra read-only system paths |
| `SBX_MASK` | `.ssh .gnupg .aws` | `$HOME`-relative paths masked by default |
| `SBX_NPM_REGISTRY` | unset | npm registry URL/hostname used by npm-based installers |
| `SBX_DAEMON` | `1` | Set to `0` to opt out of the daemon; `--no-daemon` takes precedence |
| `SBX_DAEMON_SUPPORT` | `0` | Profile flag; only `1` profiles expose daemon behavior |
| `SBX_DAEMON_CMD` | profile | argv array run by the daemon (e.g. `npx @deepseek-ai/dsh web ...`) |
| `SBX_DAEMON_SOCKET` | `run/<name>.sock` | Socket path relative to `/sbxhome` |
| `SBX_DAEMON_PORT` | unset | HTTP port; disables `--unshare-net` so the host can reach loopback |
| `SBX_DAEMON_READY` | unset | Optional host-side readiness command (`bash -c`) |
| `SBX_DAEMON_ENV` | unset | Extra env names forwarded to the daemon only |
| `SBX_DAEMON_RUN_DIR` | `~/.local/share/cli-sbx/<name>/run` | Host dir for pidfile/log (mode 600) |
| `SBX_DIR` | script directory | Internal: resolved from `BASH_SOURCE` so wrappers find `sbx-lib.sh` |

Environment forwarding: after `--clearenv`, the scripts forward a fixed
whitelist (USER/TERM/LANG, proxies, and the API variables listed below) plus
names added with `-e` or `SBX_ENV`.

## Security notes

- **Secrets are forwarded by default.** `ANTHROPIC_API_KEY`,
  `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_BASE_URL`, `ANTHROPIC_MODEL`,
  `CLAUDE_CODE_OAUTH_TOKEN`, `CLAUDE_CODE_USE_BEDROCK`,
  `AWS_BEARER_TOKEN_BEDROCK`, `CODEBUDDY_API_KEY` and proxy variables are
  whitelisted, so **code running inside the sandbox can read them**. The
  filesystem boundary is not a secret boundary. Use `--no-net` only if you
  accept that API calls will fail.
- **Supply-chain risk:** Claude's `--install` resolves packages from the npm
  registry; a compromised registry, package or TLS path could deliver malicious
  code. Prefer installing on the host from a source you trust and inspecting
  what you run. Qoder's `--install` likewise downloads and executes the official
  installer from `https://qoder.cn/install` (which redirects to
  `static.qoder.com.cn`); a compromised host or TLS path could deliver malicious
  code. Use `--bin` / `$QODER_BIN` with a trusted binary if you prefer not to run
  a remote script.
- **Daemons extend lifetime, not privilege.** The daemon sandbox keeps the
  user/pid/ipc/uts namespaces and the minimal read-only system view; it just
  drops `--die-with-parent` and gets no workspace by default. HTTP daemons
  share the host network so the browser can reach loopback — they must bind
  `127.0.0.1` only. Pidfiles/log are mode 600 and the socket exists only in
  `/sbxhome`. Need to cut a daemon off from the network entirely? Stop it and
  use `--no-daemon --no-net` in the foreground.
- **Unofficial project:** this is an independent tool, not affiliated with or
  endorsed by the vendors of Qoder, Claude Code or CodeBuddy. All trademarks
  belong to their respective owners; names are used descriptively only. See
  `NOTICE`. No warranty is provided (Apache-2.0).
- The user namespace check reads `kernel.unprivileged_userns_clone` and
  `user.max_user_namespaces` where available; if a distribution exposes
  neither, bwrap is allowed to try and will report its own error.

## Troubleshooting

- `bwrap: Can't find source path ...`: a bind source is missing; absent home
  allowlist paths normally become plain directories inside the overlay.
- Warning that the overlay is not writable: you are likely inside a nested
  sandbox; use `SBX_HOME_OVERRIDE` or `--state-dir` with a writable location.
- A CLI writes to an absolute host home path: the real home is invisible by
  design; use `-r` or `--state-dir`.
- Need one real home file (`~/.npmrc`, `~/.gitconfig`): use
  `--show ~/.npmrc` (read-only) or `-r` (read-write).
- `--install` fails with `--no-net`, or `curl`/`npm` is missing from the
  read-only system view.

## Contributing and license

See [CONTRIBUTING.md](CONTRIBUTING.md) for the `SBX_*` wrapper contract and
development workflow. Licensed under Apache-2.0; see [LICENSE](LICENSE) and
[NOTICE](NOTICE).
