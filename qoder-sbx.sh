#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# qoder-sbx.sh — run Qoder CLI (qoderclicn) inside a bwrap sandbox.
set -euo pipefail
SBX_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
SBX_NAME=qoder
SBX_DISPLAY_NAME="Qoder CLI"
SBX_BIN_CANDIDATES=(
  "$HOME/.qodersec/bin/qoderclicn"   # self-update target
)
SBX_PATH_PROBES=(qoderclicn qoder)
SBX_RW=(~/.qoder-cn ~/.qodersec ~/.cache/qoder-cn-updater)
SBX_ENV=()
SBX_INSTALL_HINT="Install Qoder CN first, or point --bin / \$QODER_BIN at an existing qoderclicn binary (typically ~/.qodersec/bin/qoderclicn, or discoverable on PATH)."
# shellcheck source=sbx-lib.sh
source "$SBX_DIR/sbx-lib.sh"
sbx_run "$@"
