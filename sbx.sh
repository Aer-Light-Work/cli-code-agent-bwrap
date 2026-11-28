#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# sbx.sh — unified entry: sbx.sh <profile> [script flags] [CLI args...]
set -euo pipefail
SBX_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

sbx_usage() {
  cat <<EOF
sbx.sh — bwrap sandboxes for AI coding CLIs
  sbx.sh --list             list available profiles
  sbx.sh qoder       [flags] [args] (qoderclicn)
  sbx.sh claude      [flags] [args] (Claude Code)
  sbx.sh claudecode  [flags] [args] (alias of claude)
  sbx.sh codebuddy   [flags] [args] (CodeBuddy CLI)
Per-script flags are parsed until the first unknown argument; the rest is
passed through to the CLI. Run a wrapper with -h for the full flag list.
EOF
}

if [[ $# -lt 1 ]]; then
  printf 'usage: %s <qoder|claude|claudecode|codebuddy|--list> [flags] [CLI args...]\n' "$0" >&2
  exit 2
fi

case $1 in
  -h|--help|help) sbx_usage;;
  --list|list)
    shopt -s nullglob
    for f in "$SBX_DIR"/profiles/*.sh; do
      name=${f##*/}
      printf '%s\n' "${name%.sh}"
    done
    ;;
  *)
    name=$1
    [[ $name == claudecode ]] && name=claude
    profile="$SBX_DIR/profiles/$name.sh"
    if [[ ! $name =~ ^[A-Za-z0-9_-]+$ || ! -f $profile ]]; then
      printf '%s: unknown CLI "%s" (expected qoder|claude|claudecode|codebuddy; use --list for available profiles)\n' "$0" "$1" >&2
      exit 2
    fi
    # shellcheck source=/dev/null
    source "$profile"
    # shellcheck source=sbx-lib.sh
    source "$SBX_DIR/sbx-lib.sh"
    sbx_run "${@:2}"
    ;;
esac
