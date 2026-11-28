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
  unset SBX_STATE_DIR SBX_HOME_OVERRIDE SBX_INSTALL_CMD SBX_INSTALL_ARGV SBX_SYS_EXTRA SBX_MASK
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
