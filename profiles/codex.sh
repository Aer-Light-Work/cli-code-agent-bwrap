# SPDX-License-Identifier: Apache-2.0
# codex profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=codex
SBX_DISPLAY_NAME="OpenAI Codex CLI"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/codex                # native installer / npm user prefix
  /usr/local/bin/codex /usr/bin/codex
)
SBX_PATH_PROBES=(codex)
# Only Codex's own state dirs and npm's user prefix are writable; binding all
# of ~/.local would also expose this project's private overlay back into the
# sandbox. CODEX_INSTALL_DIR / CODEX_HOME are deliberately NOT forwarded: they
# normally hold host absolute paths that are invisible inside the sandbox.
SBX_RW=(~/.codex ~/.config/codex ~/.local/bin ~/.local/lib/node_modules)
SBX_ENV=(OPENAI_API_KEY OPENAI_BASE_URL)
# Non-interactive by default so a lost TTY cannot hang automation; forwarded
# through SBX_ENV, never concatenated into a shell string.
export CODEX_NON_INTERACTIVE="${CODEX_NON_INTERACTIVE:-1}"
SBX_ENV+=(CODEX_NON_INTERACTIVE)
# SECURITY: pipe-to-bash runs remote code. Download to a file first so a failed
# curl never executes an empty script. Prefer --bin with a binary you trust.
# shellcheck disable=SC2016
SBX_INSTALL_ARGV=(
  /bin/sh -c
  'set -eu; curl -fsSL -m 300 https://chatgpt.com/codex/install.sh -o "$0"; sh "$0"'
  /sbxhome/tmp/codex-install.sh
)
SBX_INSTALL_HINT="Codex CLI is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox via the official script (https://chatgpt.com/codex/install.sh), downloaded to /sbxhome/tmp/codex-install.sh before execution; or install on the host from a trusted source. If you use a ChatGPT subscription login, run 'unset OPENAI_API_KEY' first: a leftover API key in the environment overrides the subscription auth. When installing from npm the package MUST be '@openai/codex' (not 'codex'). Outside a git repository pass '--skip-git-repo-check'. This profile has no daemon support; to keep a Codex daemon/self-updater from starting inside the sandbox, set features.daemon_auto_start=false in ~/.codex/config.toml on the host."
