# SPDX-License-Identifier: Apache-2.0
# omp profile — Oh My Pi: an independent coding agent in the Pi family.
# shellcheck disable=SC2034
SBX_NAME=omp
SBX_DISPLAY_NAME="Oh My Pi"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/omp
  ~/.local/bin/oh-my-pi
  /usr/local/bin/omp /usr/bin/omp
)
SBX_PATH_PROBES=(omp oh-my-pi)
# Only the agent state dir plus npm's user-prefix targets and caches are writable.
SBX_RW=(~/.omp/agent ~/.local/bin ~/.local/lib/node_modules ~/.npm/_cacache ~/.npm/_logs ~/.npm/_npx)
SBX_ENV=(OPENAI_API_KEY GEMINI_API_KEY GROQ_API_KEY OPENROUTER_API_KEY SBX_NPM_REGISTRY)
# SECURITY: npm install fetches from the public registry at install time; prefer
# installing on the host from a source you trust. The `omp` binary ships in
# @oh-my-pi/pi-coding-agent (the `oh-my-pi` package is a separate enhancement
# framework). Use an argv array so SBX_NPM_REGISTRY is one argument, never
# re-parsed by bash -c.
SBX_INSTALL_ARGV=(npm install -g --prefix /sbxhome/.local --ignore-scripts)
if [[ -n ${SBX_NPM_REGISTRY:-} ]]; then
  if [[ $SBX_NPM_REGISTRY =~ ^[A-Za-z0-9._~:/?#@%+=,-]+$ ]]; then
    SBX_INSTALL_ARGV+=("--registry=$SBX_NPM_REGISTRY")
  else
    printf '%s: SBX_NPM_REGISTRY contains unsupported characters (use a URL or hostname)\n' "sbx.sh ${SBX_NAME}" >&2
    exit 2
  fi
fi
SBX_INSTALL_ARGV+=(@oh-my-pi/pi-coding-agent)
SBX_INSTALL_HINT="Oh My Pi is not installed. Run 'sbx.sh ${SBX_NAME} --install' to install the 'omp' binary inside the sandbox (npm i -g --prefix /sbxhome/.local --ignore-scripts @oh-my-pi/pi-coding-agent), or (outside) 'bun install -g @oh-my-pi/pi-coding-agent' / 'curl -fsSL https://omp.sh/install | sh'. The omp executable uses the Bun runtime, so install bun into ~/.local/bin first. State lives in ~/.omp/agent (only that subtree is exposed read-write). Oh My Pi is an independent tool from Pi: it has no built-in permission system, so bwrap is the only boundary -- prefer --ro for the workspace. Set SBX_NPM_REGISTRY=<url> to use a mirror. Do NOT pass sandboxing flags to omp inside this sandbox."
