# SPDX-License-Identifier: Apache-2.0
# aider profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=aider
SBX_DISPLAY_NAME="Aider"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/aider              # official installer / uv tool install
  /usr/local/bin/aider /usr/bin/aider
)
SBX_PATH_PROBES=(aider)
# Aider config plus uv's installer/runtime locations; only these subdirs are
# writable, so the private sandbox overlay is never bound back into the host.
SBX_RW=(~/.aider.conf.yml ~/.local/bin ~/.local/share/uv ~/.cache/uv ~/.config/uv)
SBX_ENV=(OPENAI_API_KEY GEMINI_API_KEY DEEPSEEK_API_KEY AIDER_MODEL UV_NO_MODIFY_PATH INSTALLER_NO_MODIFY_PATH UV_DISABLE_UPDATE AIDER_NO_CHECK_UPDATE)
# Installer/update toggles default off in the sandbox: keep host shell rc files
# untouched and do not let the installer or Aider phone home for self-updates.
export UV_NO_MODIFY_PATH="${UV_NO_MODIFY_PATH:-1}"
export INSTALLER_NO_MODIFY_PATH="${INSTALLER_NO_MODIFY_PATH:-1}"
export UV_DISABLE_UPDATE="${UV_DISABLE_UPDATE:-1}"
export AIDER_NO_CHECK_UPDATE="${AIDER_NO_CHECK_UPDATE:-1}"
# SECURITY: pipe-to-bash runs remote code. Download to a file first so a failed
# curl never executes an empty script. Prefer --bin with a binary you trust.
# shellcheck disable=SC2016
SBX_INSTALL_ARGV=(
  /bin/sh -c
  'set -eu; curl -fsSL -m 300 https://aider.chat/install.sh -o "$0"; sh "$0"'
  /sbxhome/tmp/aider-install.sh
)
SBX_INSTALL_HINT="Aider is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox via the official script (https://aider.chat/install.sh), downloaded to /sbxhome/tmp/aider-install.sh before execution; or install on the host from a trusted source. Aider is BYOK: there is no hosted login state, inject a provider key with -e OPENAI_API_KEY / GEMINI_API_KEY / DEEPSEEK_API_KEY. The installer uses uv to fetch Python, so it needs network access (you can also --no-net later for offline runs). UV_NO_MODIFY_PATH / INSTALLER_NO_MODIFY_PATH / UV_DISABLE_UPDATE / AIDER_NO_CHECK_UPDATE default to 1 and are forwarded to keep shell rc files and self-updates out of the sandbox. For automatic git commits, pass '-e GIT_AUTHOR_NAME=... -e GIT_AUTHOR_EMAIL=...' or '--bind ~/.gitconfig' so Aider can read your identity."
