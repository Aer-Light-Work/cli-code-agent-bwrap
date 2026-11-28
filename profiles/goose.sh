# SPDX-License-Identifier: Apache-2.0
# goose profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=goose
SBX_DISPLAY_NAME="Goose CLI"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/goose              # user-local install
  /usr/local/bin/goose /usr/bin/goose
)
SBX_PATH_PROBES=(goose)
# Only Goose's own state dirs and the user binary prefix are writable.
SBX_RW=(~/.config/goose ~/.local/state/goose ~/.local/share/goose ~/.local/bin)
SBX_ENV=(CONFIGURE GOOSE_DISABLE_KEYRING GOOSE_PROVIDER GOOSE_MODEL OPENAI_API_KEY GEMINI_API_KEY GOOGLE_API_KEY)
# Skip the first-run interactive setup (no TTY in automation) and avoid the OS
# keyring, which is unavailable in the sandbox; exported here and forwarded via
# SBX_ENV instead of being spliced into a shell command string.
export CONFIGURE="${CONFIGURE:-false}"
export GOOSE_DISABLE_KEYRING="${GOOSE_DISABLE_KEYRING:-1}"
# SECURITY: pipe-to-bash runs remote code. Download to a file first so a failed
# curl never executes an empty script. Prefer --bin with a binary you trust.
# shellcheck disable=SC2016
SBX_INSTALL_ARGV=(
  /bin/bash -c
  'set -euo pipefail; curl -fsSL -m 300 https://github.com/aaif-goose/goose/releases/download/stable/download_cli.sh -o "$0"; bash "$0"'
  /sbxhome/tmp/goose-install.sh
)
SBX_INSTALL_HINT="Goose CLI is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox via the official downloader (https://github.com/aaif-goose/goose/releases/download/stable/download_cli.sh), downloaded to /sbxhome/tmp/goose-install.sh before execution; or install on the host from a trusted source. The OS keyring / D-Bus is unavailable in the sandbox, so GOOSE_DISABLE_KEYRING=1 is forwarded by default to use file-based secret storage (plaintext file, mode 600 inside /sbxhome). CONFIGURE=false disables the interactive first-run wizard; pick a provider with GOOSE_PROVIDER / GOOSE_MODEL and inject secrets with -e OPENAI_API_KEY / GEMINI_API_KEY / GOOGLE_API_KEY. This profile has no daemon support."
