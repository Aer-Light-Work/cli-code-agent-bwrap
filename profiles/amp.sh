# SPDX-License-Identifier: Apache-2.0
# amp profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=amp
SBX_DISPLAY_NAME="Amp"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/amp                # official installer default
  ~/.amp/bin/amp                  # alternate installer location
  /usr/local/bin/amp
)
SBX_PATH_PROBES=(amp)
# Amp writes its state under ~/.amp and config under ~/.config/amp; the
# installer drops the entry point into ~/.local/bin.
SBX_RW=(~/.amp ~/.config/amp ~/.local/bin)
SBX_ENV=(AMP_API_KEY)
# SECURITY: pipe-to-bash runs remote code. Download to a file first so a failed
# curl never executes an empty script. Prefer --bin with a binary you trust.
# shellcheck disable=SC2016
SBX_INSTALL_ARGV=(
  /bin/bash -c
  'set -euo pipefail; curl -fsSL -m 300 https://ampcode.com/install.sh -o "$0"; bash "$0"'
  /sbxhome/tmp/amp-install.sh
)
SBX_INSTALL_HINT="Amp is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox via the official installer (https://ampcode.com/install.sh), downloaded to /sbxhome/tmp/amp-install.sh before execution; or install on the host from a trusted source. The official installer is recommended over the npm package (npm is not the vendor's preferred path). The installer writes ~/.amp and ~/.local/bin, both of which are already bound read-write here; inject credentials with -e AMP_API_KEY. Amp self-updates from within the tool, which the sandbox may block: upgrade manually on the host instead. This profile has no daemon support."
