# SPDX-License-Identifier: Apache-2.0
# vibe profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=vibe
SBX_DISPLAY_NAME="Mistral Vibe"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/vibe               # uv tool / user prefix
  /usr/local/bin/vibe
)
SBX_PATH_PROBES=(vibe)
# Vibe's own state plus uv's installer/runtime locations; only these subdirs
# are exposed read-write so the private overlay is never bound back to the host.
SBX_RW=(~/.vibe ~/.local/bin ~/.local/share/uv ~/.cache/uv ~/.config/uv)
SBX_ENV=(MISTRAL_API_KEY VIBE_NO_TELEMETRY)
# Telemetry off by default; exported here and forwarded through SBX_ENV rather
# than being concatenated into a shell command string.
export VIBE_NO_TELEMETRY="${VIBE_NO_TELEMETRY:-1}"
# SECURITY: pipe-to-bash runs remote code. Download to a file first so a failed
# curl never executes an empty script. Prefer --bin with a binary you trust.
# shellcheck disable=SC2016
SBX_INSTALL_ARGV=(
  /bin/bash -c
  'set -euo pipefail; curl -fsSL -m 300 https://mistral.ai/vibe/install.sh -o "$0"; bash "$0"'
  /sbxhome/tmp/vibe-install.sh
)
SBX_INSTALL_HINT="Mistral Vibe is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox via the official script (https://mistral.ai/vibe/install.sh), downloaded to /sbxhome/tmp/vibe-install.sh before execution; or install on the host from a trusted source. Requires Python 3.12+ (the vendor recommends 3.14; use a GIL-enabled build). The OS keyring and D-Bus are unavailable in the sandbox: store your key in ~/.vibe/.env (inside the sandbox overlay) or inject it with -e MISTRAL_API_KEY. VIBE_NO_TELEMETRY=1 is forwarded by default; you can also set enable_telemetry=false in Vibe's config. This profile has no daemon support."
