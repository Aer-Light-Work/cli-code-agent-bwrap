# Contributing

This project is intentionally small: a shared engine (`sbx-lib.sh`) plus thin
per-CLI configuration wrappers. Please keep new wrappers thin — do not copy the
engine into a wrapper.

## Adding a wrapper

A wrapper is a short bash script that sets the `SBX_*` contract below, sources
`sbx-lib.sh`, and calls `sbx_run "$@"`. The canonical contract is documented at
the top of `sbx-lib.sh` (lines 4–17).

```sh
#!/usr/bin/env bash
set -euo pipefail
SBX_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

SBX_NAME=mycli                       # short id
SBX_DISPLAY_NAME="My CLI"            # shown in help and errors
SBX_BIN_CANDIDATES=(                 # absolute paths or ~/ paths, probed in order
  "$HOME/.local/bin/mycli"
)
SBX_PATH_PROBES=(mycli)              # command names looked up on PATH
SBX_RW=(~/.config/mycli)             # host paths bound read-write into /sbxhome
SBX_ENV=()                           # extra env var *names* to forward
SBX_INSTALL_HINT="Install My CLI first, or use --bin / \$MYCLI_BIN."

source "$SBX_DIR/sbx-lib.sh"
sbx_run "$@"
```

Required variables: `SBX_NAME`, `SBX_BIN_CANDIDATES`, `SBX_PATH_PROBES`,
`SBX_RW`, `SBX_ENV`, `SBX_INSTALL_HINT`, `SBX_DISPLAY_NAME`.

Optional variables:

| Variable | Default | Purpose |
|---|---|---|
| `SBX_SYS_EXTRA` | unset | Extra read-only system paths |
| `SBX_MASK` | `.ssh .gnupg .aws` | `$HOME`-relative paths masked by default |
| `SBX_HOME_OVERRIDE` | `~/.local/share/cli-sbx/<name>/home` | Host dir backing `/sbxhome` |
| `SBX_INSTALL_CMD` | unset | Installer string executed with `bash -c` inside the sandbox |
| `SBX_INSTALL_ARGV` | unset | Preferred: installer as an argv array (no shell re-parsing) |

Binary precedence is `--bin` (`SBX_FORCE_BIN`) > `<NAME>_BIN` (uppercase) >
`SBX_BIN_OVERRIDE` for custom names > `SBX_BIN_CANDIDATES` > `SBX_PATH_PROBES`.
`--bin` and the override variables accept `~` and relative paths; they are
normalized with `realpath -m`.

Keep the read-write allowlist minimal and never bind the project's own overlay
directory (`~/.local/share/cli-sbx`) back into the sandbox. If an installer
needs a registry or similar input, pass it as a single validated argv element.

If the new CLI should be reachable through the unified dispatcher, add one line
to the `case` in `sbx.sh` and update both READMEs' usage tables.

## Development workflow

```sh
bash -n sbx-lib.sh sbx.sh *-sbx.sh install.sh   # syntax
make lint                                      # shellcheck if installed
make test                                      # bats tests (fallback runner without bats)
./qoder-sbx.sh --no-workspace --dry-run         # smoke test, no bwrap execution
```

Tests live in `tests/*.bats`. They exercise `sbx_expand`, `sbx_find_bin`, flag
parsing and `--dry-run` output without actually starting bwrap, but they do
require `bwrap` on `PATH` (the engine checks for it even in dry-run mode).

Please include a test for any new flag or wrapper-visible behavior, keep both
READMEs in sync, and add `SPDX-License-Identifier: Apache-2.0` to new scripts.
By contributing you agree that your contribution is licensed under Apache-2.0;
see `LICENSE` and `NOTICE`.
