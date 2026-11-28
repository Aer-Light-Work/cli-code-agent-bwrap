# SPDX-License-Identifier: Apache-2.0
# codebuddy profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=codebuddy
SBX_DISPLAY_NAME="CodeBuddy CLI"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/codebuddy             # user-prefix npm global
  /usr/bin/codebuddy /usr/local/bin/codebuddy
)
SBX_PATH_PROBES=(codebuddy)
# Only npm's user-prefix targets and cache are exposed read-write (not all of
# ~/.local or ~/.npm), so the private sandbox overlay is never bound back in.
SBX_RW=(~/.codebuddy ~/.local/bin ~/.local/lib/node_modules ~/.npm/_cacache ~/.npm/_logs ~/.npm/_npx ~/.config/codebuddy)
SBX_ENV=(CODEBUDDY_API_KEY SBX_NPM_REGISTRY)
# Use an argv array instead of a shell string: SBX_NPM_REGISTRY is passed as a
# single argument, never re-parsed by bash -c.
SBX_INSTALL_ARGV=(npm install -g --prefix /sbxhome/.local)
if [[ -n ${SBX_NPM_REGISTRY:-} ]]; then
  if [[ $SBX_NPM_REGISTRY =~ ^[A-Za-z0-9._~:/?#@%+=,-]+$ ]]; then
    SBX_INSTALL_ARGV+=("--registry=$SBX_NPM_REGISTRY")
  else
    printf '%s: SBX_NPM_REGISTRY contains unsupported characters (use a URL or hostname)\n' "sbx.sh ${SBX_NAME}" >&2
    exit 2
  fi
fi
SBX_INSTALL_ARGV+=(@tencent-ai/codebuddy-code)
SBX_INSTALL_HINT="CodeBuddy CLI is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox, or (outside):
  npm i -g --prefix ~/.local @tencent-ai/codebuddy-code
Set SBX_NPM_REGISTRY to a URL/hostname (letters, digits and URL-safe punctuation) to use a mirror."
