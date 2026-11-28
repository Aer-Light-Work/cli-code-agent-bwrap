#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Minimal example wrapper: copy this file and adapt the SBX_* variables.
# Contract: see sbx-lib.sh lines 4-17 and CONTRIBUTING.md.
# The SBX_* variables are consumed by sbx-lib.sh after sourcing, and the
# library path is resolved at runtime, so static analysis cannot see either.
# shellcheck disable=SC2034,SC1091
set -euo pipefail
SBX_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
LIB_DIR="$(cd "$SBX_DIR/.." && pwd)"

SBX_NAME=demo
SBX_DISPLAY_NAME="Demo CLI"
SBX_BIN_CANDIDATES=(
  "$HOME/.local/bin/demo"          # user-prefix install
)
SBX_PATH_PROBES=(bash)              # replace with the real CLI command name
SBX_RW=(~/.config/demo)             # only the subdirs the CLI needs
SBX_ENV=()                          # extra env var names to forward
SBX_INSTALL_HINT="Install Demo CLI first, or use --bin / \$DEMO_BIN."

# shellcheck source=../sbx-lib.sh
source "$LIB_DIR/sbx-lib.sh"
sbx_run "$@"
