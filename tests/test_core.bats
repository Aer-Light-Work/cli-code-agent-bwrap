#!/usr/bin/env bats
# SPDX-License-Identifier: Apache-2.0
# Unit tests for sbx-lib.sh. No bwrap process is started: every sbx_run call
# uses --dry-run or --help.

setup() {
  SBX_NAME=qoder
  SBX_DISPLAY_NAME="Qoder CLI"
  SBX_BIN_CANDIDATES=()
  SBX_PATH_PROBES=()
  SBX_RW=()
  SBX_ENV=()
  SBX_INSTALL_HINT="test hint"
  SBX_FORCE_BIN=
  SBX_BIN_OVERRIDE=
  QODER_BIN=
  CLAUDE_BIN=
  CODEBUDDY_BIN=
  DSH_BIN=
  OMP_BIN=
  unset SBX_STATE_DIR SBX_HOME_OVERRIDE SBX_INSTALL_CMD SBX_INSTALL_ARGV SBX_SYS_EXTRA SBX_MASK
  unset SBX_DAEMON SBX_DAEMON_SUPPORT SBX_DAEMON_CMD SBX_DAEMON_SOCKET SBX_DAEMON_PORT
  unset SBX_DAEMON_READY SBX_DAEMON_ENV SBX_DAEMON_RUN_DIR SBX_STANDALONE_ARGS
  # shellcheck source=../sbx-lib.sh
  source "$BATS_TEST_DIRNAME/../sbx-lib.sh"
  TEST_TMP="$(mktemp -d)"
  FAKE="$TEST_TMP/fake-bin"
  printf '#!/bin/sh\nexit 0\n' > "$FAKE"
  chmod +x "$FAKE"
}

teardown() {
  rm -f "$HOME/.sbx-test-fake-bin"
  rm -rf "$TEST_TMP"
}

@test "sbx_expand expands tilde, relative and absolute paths" {
  run sbx_expand '~/sub/../file'
  [ "$status" -eq 0 ]
  [ "$output" = "$HOME/file" ]

  run sbx_expand 'fake/../other'
  [ "$status" -eq 0 ]
  [ "$output" = "$PWD/other" ]

  run sbx_expand '/usr/../etc'
  [ "$output" = "/etc" ]
}

@test "sbx_find_bin honours --bin with a tilde path" {
  cp "$FAKE" "$HOME/.sbx-test-fake-bin"
  SBX_FORCE_BIN='~/.sbx-test-fake-bin'
  run sbx_find_bin
  [ "$status" -eq 0 ]
  [ "$output" = "$HOME/.sbx-test-fake-bin" ]
}

@test "sbx_find_bin honours a relative --bin path" {
  cd "$TEST_TMP"
  SBX_FORCE_BIN='./fake-bin'
  run sbx_find_bin
  [ "$status" -eq 0 ]
  [ "$output" = "$TEST_TMP/fake-bin" ]
}

@test "sbx_find_bin honours the per-CLI binary override" {
  QODER_BIN="$FAKE"
  run sbx_find_bin
  [ "$status" -eq 0 ]
  [ "$output" = "$FAKE" ]
}

@test "sbx_find_bin honours SBX_BIN_OVERRIDE_NAME" {
  SBX_BIN_OVERRIDE_NAME="SBX_TEST_BIN"
  SBX_TEST_BIN="$FAKE"
  run sbx_find_bin
  [ "$status" -eq 0 ]
  [ "$output" = "$FAKE" ]
}

@test "sbx_find_bin normalizes hyphens in the override name" {
  SBX_NAME=qoder-cn
  QODER_CN_BIN="$FAKE"
  run sbx_find_bin
  [ "$status" -eq 0 ]
  [ "$output" = "$FAKE" ]
}

@test "sbx_find_bin probes candidates then PATH" {
  SBX_BIN_CANDIDATES=("$FAKE")
  run sbx_find_bin
  [ "$output" = "$FAKE" ]

  SBX_BIN_CANDIDATES=()
  SBX_PATH_PROBES=(sh)
  run sbx_find_bin
  [ "$status" -eq 0 ]
  [ "${output##*/}" = "sh" ]
}

@test "sbx_find_bin returns 1 when nothing matches" {
  run sbx_find_bin
  [ "$status" -eq 1 ]
}

@test "--help prints usage without starting bwrap" {
  run sbx_run --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage:"* ]]
}

@test "--no-workspace dry-run chdirs to /sbxhome" {
  run sbx_run --no-workspace --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--chdir /sbxhome"* ]]
  [[ "$output" != *"/workspace"* ]]
}

@test "plain dry-run still chdirs to /workspace" {
  run sbx_run --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--chdir /workspace"* ]]
}

@test "--bin with a tilde path appears resolved in dry-run" {
  cp "$FAKE" "$HOME/.sbx-test-fake-bin"
  run sbx_run --bin '~/.sbx-test-fake-bin' --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"$HOME/.sbx-test-fake-bin"* ]]
}

@test "--bind keeps colons in SRC when DEST is absolute" {
  run sbx_run --bind "$TEST_TMP/a:b:/mnt/target" --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--bind $TEST_TMP/a:b /mnt/target"* ]]
}

@test "--bind defaults DEST to SRC" {
  run sbx_run --bind "$TEST_TMP/source" --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--bind $TEST_TMP/source $TEST_TMP/source"* ]]
}

@test "--no-net adds --unshare-net" {
  run sbx_run --no-net --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--unshare-net"* ]]
}

@test "SBX_ENV forwards a named variable into the sandbox" {
  SBX_ENV=(ANTHROPIC_API_KEY)
  export ANTHROPIC_API_KEY=unit-test-key
  run sbx_run --dry-run
  unset ANTHROPIC_API_KEY
  [ "$status" -eq 0 ]
  [[ "$output" == *"--setenv ANTHROPIC_API_KEY unit-test-key"* ]]
}

@test "vendor API keys are not forwarded unless declared in SBX_ENV" {
  export ANTHROPIC_API_KEY=unit-test-key
  run sbx_run --dry-run
  unset ANTHROPIC_API_KEY
  [ "$status" -eq 0 ]
  [[ "$output" != *"--setenv ANTHROPIC_API_KEY"* ]]
}

@test "--state-dir uses DIR/home as the overlay" {
  run sbx_run --state-dir "$TEST_TMP/state" --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"$TEST_TMP/state/home"* ]]
}

@test "install argv array is used verbatim" {
  SBX_INSTALL_ARGV=(echo safe install)
  run sbx_run --install --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"-- echo safe install"* ]]
}

@test "install fails clearly without an installer" {
  run sbx_run --install --dry-run
  [ "$status" -eq 2 ]
  [[ "$output" == *"no supported in-sandbox installer"* ]]
}

@test "dsh profile declares the full daemon contract" {
  # shellcheck source=/dev/null
  source "$BATS_TEST_DIRNAME/../profiles/dsh.sh"
  [ "$SBX_NAME" = dsh ]
  [ "$SBX_DISPLAY_NAME" = "DeepSeek Harness" ]
  [ "${#SBX_BIN_CANDIDATES[@]}" -gt 0 ]
  [ "${#SBX_PATH_PROBES[@]}" -gt 0 ]
  [ "${#SBX_RW[@]}" -gt 0 ]
  [[ " ${SBX_ENV[*]} " == *" DEEPSEEK_API_KEY "* ]]
  [ "$SBX_DAEMON_SUPPORT" = 1 ]
  [ "$SBX_DAEMON_PORT" = 3080 ]
  [ "$SBX_DAEMON_SOCKET" = run/dsh.sock ]
  [ "${#SBX_DAEMON_CMD[@]}" -gt 0 ]
  [[ "${SBX_DAEMON_CMD[*]}" == *"127.0.0.1"* ]]
  [[ "$SBX_INSTALL_HINT" == *"http://127.0.0.1:3080"* ]]
}

@test "omp profile declares agent state, env and npm installer" {
  # shellcheck source=/dev/null
  source "$BATS_TEST_DIRNAME/../profiles/omp.sh"
  [ "$SBX_NAME" = omp ]
  [ "$SBX_DISPLAY_NAME" = "Oh My Pi" ]
  [ "${#SBX_BIN_CANDIDATES[@]}" -gt 0 ]
  [ "${#SBX_PATH_PROBES[@]}" -gt 0 ]
  [[ " ${SBX_RW[*]} " == *" $HOME/.omp/agent "* ]]
  [[ " ${SBX_ENV[*]} " == *" OPENAI_API_KEY "* ]]
  [ "${SBX_DAEMON_SUPPORT:-0}" = 0 ]
  [[ "${SBX_INSTALL_ARGV[*]}" == *"@oh-my-pi/pi-coding-agent"* ]]
}

@test "DSH_BIN overrides the dsh binary" {
  # shellcheck source=/dev/null
  source "$BATS_TEST_DIRNAME/../profiles/dsh.sh"
  DSH_BIN="$FAKE"
  run sbx_find_bin
  [ "$status" -eq 0 ]
  [ "$output" = "$FAKE" ]
}

@test "OMP_BIN overrides the omp binary" {
  # shellcheck source=/dev/null
  source "$BATS_TEST_DIRNAME/../profiles/omp.sh"
  OMP_BIN="$FAKE"
  run sbx_find_bin
  [ "$status" -eq 0 ]
  [ "$output" = "$FAKE" ]
}

@test "sbx_daemon_enabled gates on SBX_DAEMON and SBX_DAEMON_SUPPORT" {
  SBX_DAEMON_SUPPORT=1
  run sbx_daemon_enabled
  [ "$status" -eq 0 ]
  SBX_DAEMON=0
  run sbx_daemon_enabled
  [ "$status" -eq 1 ]
  SBX_DAEMON=1
  SBX_DAEMON_SUPPORT=0
  run sbx_daemon_enabled
  [ "$status" -eq 1 ]
}

@test "daemon-capable dry-run drops --die-with-parent by default" {
  SBX_DAEMON_SUPPORT=1
  run sbx_run --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--unshare-user"* ]]
  [[ "$output" != *"--die-with-parent"* ]]
}

@test "--no-daemon restores --die-with-parent for daemon-capable profiles" {
  SBX_DAEMON_SUPPORT=1
  run sbx_run --no-daemon --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--die-with-parent"* ]]
}

@test "SBX_DAEMON=0 restores --die-with-parent for daemon-capable profiles" {
  SBX_DAEMON_SUPPORT=1
  SBX_DAEMON=0
  run sbx_run --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--die-with-parent"* ]]
}

@test "profiles without daemon support keep --die-with-parent" {
  SBX_DAEMON_SUPPORT=0
  run sbx_run --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"--die-with-parent"* ]]
}

@test "mock bwrap: daemon start writes a 600 pidfile and stop removes it" {
  SBX_NAME=dsh
  SBX_DAEMON_SUPPORT=1
  SBX_DAEMON_CMD=(npx @deepseek-ai/dsh web --host 127.0.0.1 --port 3080)
  SBX_DAEMON_PORT=3080
  SBX_DAEMON_SOCKET=run/dsh.sock
  SBX_DAEMON_READY=true
  SBX_DAEMON_RUN_DIR="$TEST_TMP/daemon-run"
  SBX_HOME_OVERRIDE="$TEST_TMP/daemon-home"
  local mockdir="$TEST_TMP/mockbin"
  mkdir -p "$mockdir"
  cat > "$mockdir/bwrap" <<'EOS'
#!/bin/sh
printf '%s\n' "$@" > "$MOCK_ARGS_FILE"
exit 0
EOS
  chmod +x "$mockdir/bwrap"
  export MOCK_ARGS_FILE="$TEST_TMP/bwrap.args"
  PATH="$mockdir:$PATH"
  run sbx_daemon_start
  [ "$status" -eq 0 ]
  [ -f "$TEST_TMP/daemon-run/dsh.pid" ]
  [ "$(stat -c %a "$TEST_TMP/daemon-run/dsh.pid")" = 600 ]
  # HTTP daemons keep namespace isolation but drop both lifetime/net flags.
  grep -qx -- '--unshare-user' "$MOCK_ARGS_FILE"
  grep -qx -- '--unshare-pid' "$MOCK_ARGS_FILE"
  if grep -qx -- '--die-with-parent' "$MOCK_ARGS_FILE"; then return 1; fi
  if grep -qx -- '--unshare-net' "$MOCK_ARGS_FILE"; then return 1; fi
  grep -qx -- 'npx' "$MOCK_ARGS_FILE"
  grep -qx -- '3080' "$MOCK_ARGS_FILE"
  run sbx_daemon_stop
  [ "$status" -eq 0 ]
  [ ! -f "$TEST_TMP/daemon-run/dsh.pid" ]
}
