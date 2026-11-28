# SPDX-License-Identifier: Apache-2.0
# mimo profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=mimo
SBX_DISPLAY_NAME="MiMo Code"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/mimo              # official installer / npm user prefix
  ~/.local/bin/mimocode          # alternate entry name
  /usr/local/bin/mimo /usr/bin/mimo
)
SBX_PATH_PROBES=(mimo mimocode)
# MiMo Code is based on OpenCode: config under ~/.config/mimocode and npm's
# user prefix/caches are writable, but never the whole ~/.local or ~/.cache.
SBX_RW=(~/.config/mimocode ~/.local/bin ~/.local/lib/node_modules ~/.npm/_cacache ~/.npm/_logs ~/.npm/_npx)
SBX_ENV=(OPENAI_API_KEY GEMINI_API_KEY DEEPSEEK_API_KEY)
# SECURITY: pipe-to-bash runs remote code. Download to a file first so a failed
# curl never executes an empty script. Prefer --bin with a binary you trust.
# shellcheck disable=SC2016
SBX_INSTALL_ARGV=(
  /bin/bash -c
  'set -euo pipefail; curl -fsSL -m 300 https://mimo.xiaomi.com/install -o "$0"; bash "$0"'
  /sbxhome/tmp/mimo-install.sh
)
SBX_INSTALL_HINT="MiMo Code is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox via the official script (https://mimo.xiaomi.com/install), downloaded to /sbxhome/tmp/mimo-install.sh before execution; or install on the host from a trusted source (npm i -g @mimo-ai/cli, Node >= 18). MiMo Code is Xiaomi's MiMo-based fork of OpenCode (MIT). OAuth login requires an account with balance or a Token Plan. Windows support is unstable; POSIX systems are recommended. Inject provider keys with -e OPENAI_API_KEY / GEMINI_API_KEY / DEEPSEEK_API_KEY. This profile has no daemon support."
