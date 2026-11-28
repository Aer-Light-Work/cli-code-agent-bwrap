# SPDX-License-Identifier: Apache-2.0
# zcode profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=zcode
SBX_DISPLAY_NAME="ZCode (Zhipu)"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/zcode
  /usr/local/bin/zcode /usr/bin/zcode
)
SBX_PATH_PROBES=(zcode)
# Only npm's user-prefix targets, caches and ZCode's own state dir are writable.
SBX_RW=(~/.zcode ~/.local/bin ~/.local/lib/node_modules ~/.npm/_cacache ~/.npm/_logs ~/.npm/_npx)
SBX_ENV=(ZHIPU_API_KEY OPENAI_API_KEY SBX_NPM_REGISTRY)
# SECURITY: npm install fetches from the public registry at install time; prefer
# installing on the host from a source you trust. Use an argv array so
# SBX_NPM_REGISTRY is one argument, never re-parsed by bash -c.
SBX_INSTALL_ARGV=(npm install -g --prefix /sbxhome/.local)
if [[ -n ${SBX_NPM_REGISTRY:-} ]]; then
  if [[ $SBX_NPM_REGISTRY =~ ^[A-Za-z0-9._~:/?#@%+=,-]+$ ]]; then
    SBX_INSTALL_ARGV+=("--registry=$SBX_NPM_REGISTRY")
  else
    printf '%s: SBX_NPM_REGISTRY contains unsupported characters (use a URL or hostname)\n' "sbx.sh ${SBX_NAME}" >&2
    exit 2
  fi
fi
SBX_INSTALL_ARGV+=(@zhipu/zcode)
SBX_INSTALL_HINT="ZCode is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox (npm i -g --prefix /sbxhome/.local @zhipu/zcode), or (outside):
  npm i -g @zhipu/zcode
Set SBX_NPM_REGISTRY=<url> to use a mirror. NAME COLLISION WARNING: an unrelated community tool named Z-Code also exists; this profile targets the official Zhipu CLI (@zhipu/zcode), not that project. Configure the API key with 'zcode config set api-key' inside the sandbox."
