#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Preferred: `bats tests/*.bats`. When bats is unavailable, this minimal
# runner executes the same @test blocks (setup/teardown/run/status/output).
set -uo pipefail

HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
export BATS_TEST_DIRNAME="$HERE"

if command -v bats >/dev/null 2>&1; then
  exec bats "$HERE"/*.bats
fi
printf 'bats not found; using built-in minimal runner\n'

# output/status in run() are consumed by the generated test functions below.
# shellcheck disable=SC2034
run() {
  local rc=0
  output=$("$@" 2>&1) || rc=$?
  status=$rc
}
# shellcheck enable=SC2034
setup() { :; }
teardown() { :; }

pass=0
fail=0
shopt -s nullglob
for file in "$HERE"/*.bats; do
  gen=$(mktemp)
  awk '
    /^@test[[:space:]]+"/ {
      name = $0
      sub(/^@test[[:space:]]+"/, "", name)
      sub(/".*$/, "", name)
      n++
      printf "TEST_NAMES[%d]=\"%s\"\n", n, name
      printf "test_%d() {\n", n
      next
    }
    { print }
  ' "$file" > "$gen"
  unset TEST_NAMES
  # shellcheck disable=SC1090
  source "$gen"
  if declare -p TEST_NAMES >/dev/null 2>&1; then
    for i in "${!TEST_NAMES[@]}"; do
      if ( setup; "test_$i"; rc=$?; teardown; exit "$rc" ); then
        printf 'ok %d - %s\n' "$i" "${TEST_NAMES[$i]}"
        pass=$((pass + 1))
      else
        printf 'not ok %d - %s\n' "$i" "${TEST_NAMES[$i]}"
        fail=$((fail + 1))
      fi
    done
  fi
  rm -f "$gen"
done
printf '%d passed, %d failed\n' "$pass" "$fail"
((fail == 0))
