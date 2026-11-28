# SPDX-License-Identifier: Apache-2.0
# pi profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=pi
SBX_DISPLAY_NAME="Pi"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/pi                 # npm user-prefix / manual install
  ~/.pi/agent/bin/pi              # Pi agent-local install
  /usr/local/bin/pi /usr/bin/pi
)
SBX_PATH_PROBES=(pi)
# Only npm's user-prefix targets, caches and Pi's own state dir are exposed
# read-write (not all of ~/.local), so the private overlay is never bound back.
SBX_RW=(~/.pi/agent ~/.local/bin ~/.local/lib/node_modules ~/.npm/_cacache ~/.npm/_logs ~/.npm/_npx)
SBX_ENV=(OPENAI_API_KEY GEMINI_API_KEY GROQ_API_KEY OPENROUTER_API_KEY SBX_NPM_REGISTRY)
# SECURITY: npm install fetches from the public registry at install time; prefer
# installing on the host from a source you trust. --ignore-scripts follows the
# official supply-chain guidance: postinstall scripts are not executed.
# Use an argv array: SBX_NPM_REGISTRY is one argument, never re-parsed by bash -c.
SBX_INSTALL_ARGV=(npm install -g --prefix /sbxhome/.local --ignore-scripts)
if [[ -n ${SBX_NPM_REGISTRY:-} ]]; then
  if [[ $SBX_NPM_REGISTRY =~ ^[A-Za-z0-9._~:/?#@%+=,-]+$ ]]; then
    SBX_INSTALL_ARGV+=("--registry=$SBX_NPM_REGISTRY")
  else
    printf '%s: SBX_NPM_REGISTRY contains unsupported characters (use a URL or hostname)\n' "sbx.sh ${SBX_NAME}" >&2
    exit 2
  fi
fi
SBX_INSTALL_ARGV+=(@earendil-works/pi-coding-agent)
SBX_INSTALL_HINT="Pi is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox (npm i -g --prefix /sbxhome/.local --ignore-scripts @earendil-works/pi-coding-agent), or (outside):
  npm i -g @earendil-works/pi-coding-agent
Requires Node >= 22.19. --ignore-scripts is intentional (official supply-chain advice): postinstall scripts are not run. Set SBX_NPM_REGISTRY=<url> to use a mirror.
Do NOT use Pi's official curl installer: it apt/sudo-installs Node and writes shell rc files. Pi has no built-in permission system, so bwrap is the only boundary; prefer --ro for the workspace. Pi needs no daemon."
