# SPDX-License-Identifier: Apache-2.0
# copilot profile — SBX_* data sourced by sbx.sh before sbx-lib.sh.
# shellcheck disable=SC2034
SBX_NAME=copilot
SBX_DISPLAY_NAME="GitHub Copilot CLI"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/copilot            # npm user prefix
  ~/.copilot/bin/copilot          # native installer location
  /usr/local/bin/copilot
)
SBX_PATH_PROBES=(copilot)
# npm's user prefix and caches plus Copilot's own state dir are writable.
SBX_RW=(~/.copilot ~/.local/bin ~/.local/lib/node_modules ~/.npm/_cacache ~/.npm/_logs ~/.npm/_npx)
SBX_ENV=(COPILOT_API_KEY GH_TOKEN SBX_NPM_REGISTRY)
# SECURITY: npm install fetches from the public registry at install time; prefer
# installing on the host from a source you trust. Do NOT add --ignore-scripts:
# this package has postinstall / optional native dependencies that must run.
# Use an argv array so SBX_NPM_REGISTRY is one argument, never re-parsed.
SBX_INSTALL_ARGV=(npm install -g --prefix /sbxhome/.local)
if [[ -n ${SBX_NPM_REGISTRY:-} ]]; then
  if [[ $SBX_NPM_REGISTRY =~ ^[A-Za-z0-9._~:/?#@%+=,-]+$ ]]; then
    SBX_INSTALL_ARGV+=("--registry=$SBX_NPM_REGISTRY")
  else
    printf '%s: SBX_NPM_REGISTRY contains unsupported characters (use a URL or hostname)\n' "sbx.sh ${SBX_NAME}" >&2
    exit 2
  fi
fi
SBX_INSTALL_ARGV+=(@github/copilot)
SBX_INSTALL_HINT="GitHub Copilot CLI is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install it inside the sandbox (npm i -g --prefix /sbxhome/.local @github/copilot), or install on the host from a trusted source. Requires Node >= 22. Authenticate with '/login' (browser-based OAuth); KEY auth uses -e COPILOT_API_KEY / -e GH_TOKEN. Do NOT use --ignore-scripts: the npm package needs its postinstall / optional native deps. If your host ~/.npmrc sets ignore-scripts=true, pass '-e npm_config_ignore_scripts=false' when installing; set SBX_NPM_REGISTRY=<url> to use a mirror. NOTE: the state-directory layout (~/.copilot) has not been verified end to end here -- please confirm it on your host and report any missing path. This profile has no daemon support."
