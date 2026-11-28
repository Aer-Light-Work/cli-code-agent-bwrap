# SPDX-License-Identifier: Apache-2.0
# kimi-code profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=kimi-code
SBX_DISPLAY_NAME="Kimi Code"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/kimi                 # legacy short name
  ~/.local/bin/kimi-code            # native installer entry
  /usr/local/bin/kimi-code /usr/bin/kimi-code
)
SBX_PATH_PROBES=(kimi-code kimi)
SBX_RW=(~/.kimi-code ~/.local/bin ~/.config/kimi-code)
SBX_ENV=(MOONSHOT_API_KEY OPENAI_API_KEY)
# SECURITY: pipe-to-bash runs remote code. The official script verifies a
# checksum; download to a file first so a failed curl never executes an empty
# script. Prefer a binary you trust on the host.
# shellcheck disable=SC2016
SBX_INSTALL_ARGV=(
  /bin/bash -c
  'set -euo pipefail; curl -fsSL -m 300 https://code.kimi.com/kimi-code/install.sh -o "$0"; bash "$0"'
  /sbxhome/tmp/kimi-code-install.sh
)
SBX_INSTALL_HINT="Kimi Code is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox via the official native installer (https://code.kimi.com/kimi-code/install.sh), which verifies a checksum. The script is downloaded to a file before execution. No Node.js is required. If you have the legacy Python version, migrate with its migrate command first."
