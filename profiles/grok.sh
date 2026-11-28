# SPDX-License-Identifier: Apache-2.0
# grok profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=grok
SBX_DISPLAY_NAME="Grok Build"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/grok              # official installer default
  ~/.grok/bin/grok               # alternate installer location
  /usr/local/bin/grok /usr/bin/grok
)
SBX_PATH_PROBES=(grok)
# Only Grok Build's own state dir and the user binary prefix are writable.
SBX_RW=(~/.grok ~/.local/bin)
SBX_ENV=(XAI_API_KEY)
# SECURITY: pipe-to-bash runs remote code. Download to a file first so a failed
# curl never executes an empty script. Prefer --bin with a binary you trust.
# shellcheck disable=SC2016
SBX_INSTALL_ARGV=(
  /bin/bash -c
  'set -euo pipefail; curl -fsSL -m 300 https://x.ai/cli/install.sh -o "$0"; bash "$0"'
  /sbxhome/tmp/grok-install.sh
)
SBX_INSTALL_HINT="Grok Build is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox via the official script (https://x.ai/cli/install.sh), downloaded to /sbxhome/tmp/grok-install.sh before execution; or install on the host from a trusted source. Requires a SuperGrok or X Premium Plus subscription and is still in beta. Use 'grok -p' for headless prompts. The official installer drops a native binary into ~/.local/bin (already bound here). Inject credentials with -e XAI_API_KEY or run the browser/device-code login. Grok Build has its own closed-source execution sandbox; treat this bwrap wrapper as the outer boundary and do not rely on the inner sandbox. This profile has no daemon support."
