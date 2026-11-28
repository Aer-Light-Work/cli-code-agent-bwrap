# SPDX-License-Identifier: Apache-2.0
# opencode profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=opencode
SBX_DISPLAY_NAME="OpenCode v2"
SBX_BIN_CANDIDATES=(
  ~/.opencode/bin/opencode          # v2 standalone entry
  ~/.opencode/bin/opencode2         # v2 versioned entry
  ~/.local/bin/opencode
  ~/.local/bin/opencode2
  /usr/local/bin/opencode /usr/bin/opencode
)
SBX_PATH_PROBES=(opencode opencode2)
# Only OpenCode's own state dirs and npm's user-prefix targets are writable.
SBX_RW=(~/.opencode ~/.config/opencode ~/.local/share/opencode ~/.cache/opencode ~/.local/state/opencode ~/.local/bin ~/.local/lib/node_modules)
SBX_ENV=(OPENAI_API_KEY GEMINI_API_KEY OPENROUTER_API_KEY GROQ_API_KEY)
# SECURITY: pipe-to-bash runs remote code. Download to a file first so a failed
# curl never executes an empty script, and pass --no-modify-path so the installer
# cannot write shell rc files. Prefer a binary you trust on the host.
# shellcheck disable=SC2016
SBX_INSTALL_ARGV=(
  /bin/bash -c
  'set -euo pipefail; curl -fsSL -m 300 https://opencode.ai/v2/install -o "$0"; bash "$0" --no-modify-path'
  /sbxhome/tmp/opencode-install.sh
)
SBX_INSTALL_HINT="OpenCode v2 is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox via the official script (https://opencode.ai/v2/install), downloaded to a file and run with --no-modify-path so shell rc files are untouched. Prefer a binary you trust on the host.
Inside the sandbox pass --standalone to the CLI to disable the background service: this sandbox has no daemon support. Set \"autoupdate\": false in ~/.config/opencode/opencode.json to avoid surprise updates."
