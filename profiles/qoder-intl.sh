# SPDX-License-Identifier: Apache-2.0
# qoder-intl profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=qoder-intl
SBX_DISPLAY_NAME="Qoder CLI (International)"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/qodercli             # official installer entry
  ~/.qoder/bin/qodercli             # international versioned binary
  ~/.qodersec/bin/qodercli          # legacy self-update target
)
SBX_PATH_PROBES=(qodercli qoder)
# International edition uses ~/.qoder (NOT ~/.qoder-cn used by the CN one).
SBX_RW=(~/.qoder ~/.local/bin ~/.cache/qoder-updater)
SBX_ENV=()
# The official installer writes shell rc files by default; QODER_NO_RC=1 keeps
# the host rc files untouched. export here + SBX_ENV forwards it into the
# sandbox instead of concatenating it into a shell string.
export QODER_NO_RC="${QODER_NO_RC:-1}"
SBX_ENV+=(QODER_NO_RC)
# SECURITY: pipe-to-bash runs remote code. Download to a file first so a failed
# curl never executes an empty script. Prefer --bin / $QODER_INTL_BIN with a
# binary you trust.
# shellcheck disable=SC2016
SBX_INSTALL_ARGV=(
  /bin/bash -c
  'set -euo pipefail; curl -fsSL -m 300 https://qoder.com/install -o "$0"; bash "$0" --quiet --force'
  /sbxhome/tmp/qoder-intl-install.sh
)
SBX_INSTALL_HINT="Qoder CLI (International) is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox via the official script (https://qoder.com/install), or point --bin / \$QODER_INTL_BIN at a trusted qodercli binary. The script is downloaded to a file before execution. QODER_NO_RC=1 is forwarded automatically to prevent shell rc writes. The international edition and the CN edition are separate binaries with separate accounts - they are not interchangeable. Note: the official installer is pipe-to-bash (supply-chain risk)."
