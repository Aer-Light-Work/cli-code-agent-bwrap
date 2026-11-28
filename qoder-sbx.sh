#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# qoder-sbx.sh — run Qoder CLI (qoderclicn) inside a bwrap sandbox.
set -euo pipefail
SBX_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
SBX_NAME=qoder
SBX_DISPLAY_NAME="Qoder CLI"
SBX_BIN_CANDIDATES=(
  "$HOME/.local/bin/qoderclicn"               # official installer entry symlink
  "$HOME/.qoder-cn/bin/qoderclicn/qoderclicn" # official versioned binary
  "$HOME/.qodersec/bin/qoderclicn"            # legacy self-update target
)
SBX_PATH_PROBES=(qoderclicn qoder)
SBX_RW=(~/.qoder-cn ~/.qodersec ~/.cache/qoder-cn-updater ~/.local/bin)
SBX_ENV=()
# SECURITY: pipe-to-bash executes remote code. --install is only a convenience
# entry point; prefer --bin / $QODER_BIN with a binary you trust. Downloading to
# a file first avoids executing an empty script if curl fails.
# shellcheck disable=SC2016
SBX_INSTALL_ARGV=(
  /bin/bash -c
  'set -euo pipefail; curl -fsSL --connect-timeout 30 --max-time 300 https://qoder.cn/install -o "$0"; bash "$0" --quiet --force'
  /sbxhome/tmp/qoder-install.sh
)
SBX_INSTALL_HINT="Qoder CLI is not installed. Run '${0##*/} --install' to install it inside the sandbox via the official script (https://qoder.cn/install), or point --bin / \$QODER_BIN at a trusted qoderclicn binary (e.g. ~/.local/bin/qoderclicn). Note: the official installer is pipe-to-bash (supply-chain risk)."
# shellcheck source=sbx-lib.sh
source "$SBX_DIR/sbx-lib.sh"
sbx_run "$@"
