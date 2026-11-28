# SPDX-License-Identifier: Apache-2.0
# kiro profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=kiro
SBX_DISPLAY_NAME="Kiro CLI"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/kiro-cli            # official installer binary
  ~/.local/bin/kiro                # short-name alias
  /usr/local/bin/kiro-cli
)
SBX_PATH_PROBES=(kiro-cli kiro)
# Kiro's own state dir and the user binary prefix are writable.
SBX_RW=(~/.kiro ~/.local/bin)
SBX_ENV=(AWS_PROFILE)
# SECURITY: pipe-to-bash runs remote code. Download to a file first so a failed
# curl never executes an empty script. Prefer --bin with a binary you trust.
# shellcheck disable=SC2016
SBX_INSTALL_ARGV=(
  /bin/bash -c
  'set -euo pipefail; curl -fsSL -m 300 https://cli.kiro.dev/install -o "$0"; bash "$0"'
  /sbxhome/tmp/kiro-install.sh
)
SBX_INSTALL_HINT="Kiro CLI is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox via the official installer (https://cli.kiro.dev/install), downloaded to /sbxhome/tmp/kiro-install.sh before execution; or install on the host from a trusted source. The official binary needs glibc >= 2.34; on older distributions use a musl build instead. After installing, make sure ~/.local/bin is on PATH (the sandbox sets it by default, and --bin also works). AWS authentication supports several login methods; select a profile with -e AWS_PROFILE (and -e AWS_REGION if needed). Kiro CLI shares ~/.kiro with the Kiro IDE, so configurations are visible to both. This profile has no daemon support."
