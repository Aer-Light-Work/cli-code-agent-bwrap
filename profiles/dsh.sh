# SPDX-License-Identifier: Apache-2.0
# dsh profile — DeepSeek Harness: a pure WebUI served by a persistent daemon.
# shellcheck disable=SC2034
SBX_NAME=dsh
SBX_DISPLAY_NAME="DeepSeek Harness"
SBX_BIN_CANDIDATES=(
  ~/.local/bin/dsh
  /usr/local/bin/dsh /usr/bin/dsh
)
SBX_PATH_PROBES=(dsh)
# Only npm's user-prefix targets, caches and dsh's own state dir are writable.
SBX_RW=(~/.dsh ~/.local/bin ~/.local/lib/node_modules ~/.npm/_cacache ~/.npm/_logs ~/.npm/_npx)
SBX_ENV=(DEEPSEEK_API_KEY)

# Persistent daemon: the AF_UNIX socket lives in /sbxhome/run/dsh.sock (inside
# the shared overlay, so all client sandboxes can see it) and the WebUI is
# bound to loopback only. The host browser reaches 127.0.0.1:3080 directly,
# which is why an HTTP daemon must NOT be started with --unshare-net.
SBX_DAEMON_SUPPORT=1
SBX_DAEMON_CMD=(npx @deepseek-ai/dsh web --host 127.0.0.1 --port 3080)
SBX_DAEMON_PORT=3080
SBX_DAEMON_SOCKET=run/dsh.sock
SBX_DAEMON_ENV=(DEEPSEEK_API_KEY)
# Foreground opt-out (--no-daemon / SBX_DAEMON=0): run the same WebUI in the
# current sandbox so it exits with the parent.
if [[ ${SBX_DAEMON:-1} == 0 ]]; then
  SBX_STANDALONE_ARGS=(web --host 127.0.0.1 --port 3080)
fi

# npx runs the package on demand; there is nothing to install into the sandbox.
# No SBX_INSTALL_ARGV is defined on purpose --install is a no-op error here.
SBX_INSTALL_HINT="DeepSeek Harness is a pure WebUI, not an interactive CLI. Start 'sbx daemon start dsh' and open http://127.0.0.1:3080 in your browser (loopback only). Use 'sbx dsh --no-daemon' for a foreground run that stops when you exit. The daemon fetches the package with 'npx @deepseek-ai/dsh' and needs DEEPSEEK_API_KEY plus network access. If you use --state-dir, pass the SAME directory to the daemon and all clients, otherwise their /sbxhome overlays (and the socket) differ. Set DSH_BIN=/path/to/dsh to use a local binary instead."
