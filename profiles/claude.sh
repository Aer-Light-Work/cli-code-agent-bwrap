# SPDX-License-Identifier: Apache-2.0
# claude profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=claude
SBX_DISPLAY_NAME="Claude Code"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/claude                # native installer / user prefix
  ~/.claude/local/claude             # legacy local install
  /usr/bin/claude /usr/local/bin/claude
)
SBX_PATH_PROBES=(claude)
# Only the subdirs the native updater needs are exposed read-write; binding
# all of ~/.local would also expose this project's overlay at
# ~/.local/share/cli-sbx back into the sandbox.
SBX_RW=(~/.claude ~/.claude.json ~/.local/bin ~/.local/share/claude ~/.local/state/claude ~/.config/claude)
SBX_ENV=(ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL ANTHROPIC_MODEL CLAUDE_CODE_OAUTH_TOKEN CLAUDE_CODE_USE_BEDROCK AWS_BEARER_TOKEN_BEDROCK SBX_NPM_REGISTRY)
# SECURITY: --install fetches packages from the public npm registry at install
# time; a compromised registry, package or TLS path could deliver malicious
# code. Prefer installing on the host from a source you trust; --install is
# provided for convenience.
# Use an argv array instead of a shell string: SBX_NPM_REGISTRY is passed as a
# single argument, never re-parsed by bash -c.
# --allow-scripts is required on npm 11+ (e.g. npm 12): newer npm blocks the
# package's postinstall by default (allowScripts allow-list), which downloads
# the platform-native binary. Without it the CLI fails at runtime with
# "claude native binary not installed". Older npm ignores this flag safely.
SBX_INSTALL_ARGV=(npm install -g --prefix /sbxhome/.local --allow-scripts=@anthropic-ai/claude-code)
if [[ -n ${SBX_NPM_REGISTRY:-} ]]; then
  if [[ $SBX_NPM_REGISTRY =~ ^[A-Za-z0-9._~:/?#@%+=,-]+$ ]]; then
    SBX_INSTALL_ARGV+=("--registry=$SBX_NPM_REGISTRY")
  else
    printf '%s: SBX_NPM_REGISTRY contains unsupported characters (use a URL or hostname)\n' "sbx.sh ${SBX_NAME}" >&2
    exit 2
  fi
fi
SBX_INSTALL_ARGV+=(@anthropic-ai/claude-code)
SBX_INSTALL_HINT="Claude Code is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox (npm i -g --prefix /sbxhome/.local @anthropic-ai/claude-code), or (outside):
  npm i -g @anthropic-ai/claude-code
Set SBX_NPM_REGISTRY=<url> to use a mirror.
Note: --install fetches packages from the npm registry (supply-chain risk)."
