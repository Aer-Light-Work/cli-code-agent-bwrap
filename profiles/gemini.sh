# SPDX-License-Identifier: Apache-2.0
# gemini profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=gemini
SBX_DISPLAY_NAME="Gemini CLI"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/gemini
  /usr/local/bin/gemini /usr/bin/gemini
)
SBX_PATH_PROBES=(gemini)
# Only npm's user-prefix targets, caches and Gemini's own state dir are writable.
SBX_RW=(~/.gemini ~/.local/bin ~/.local/lib/node_modules ~/.npm/_cacache ~/.npm/_logs ~/.npm/_npx)
SBX_ENV=(GEMINI_API_KEY GOOGLE_API_KEY SBX_NPM_REGISTRY)
# SECURITY: npm install fetches from the public registry at install time; prefer
# installing on the host from a source you trust. Deliberately NO --allow-scripts:
# optional native deps degrade gracefully, keeping the supply-chain surface
# minimal. Use an argv array so SBX_NPM_REGISTRY is one argument, never re-parsed.
SBX_INSTALL_ARGV=(npm install -g --prefix /sbxhome/.local)
if [[ -n ${SBX_NPM_REGISTRY:-} ]]; then
  if [[ $SBX_NPM_REGISTRY =~ ^[A-Za-z0-9._~:/?#@%+=,-]+$ ]]; then
    SBX_INSTALL_ARGV+=("--registry=$SBX_NPM_REGISTRY")
  else
    printf '%s: SBX_NPM_REGISTRY contains unsupported characters (use a URL or hostname)\n' "sbx.sh ${SBX_NAME}" >&2
    exit 2
  fi
fi
SBX_INSTALL_ARGV+=(@google/gemini-cli)
SBX_INSTALL_HINT="Gemini CLI is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox (npm i -g --prefix /sbxhome/.local @google/gemini-cli), or (outside):
  npm i -g @google/gemini-cli
Requires Node >= 20. --allow-scripts is intentionally NOT used: optional native deps degrade gracefully and the supply-chain surface stays minimal. Set SBX_NPM_REGISTRY=<url> to use a mirror.
Do NOT pass --sandbox to gemini inside this sandbox: it would try to nest Docker/Podman and fail. Disable auto-update with \"general\": {\"enableAutoUpdate\": false} in ~/.gemini/settings.json."
