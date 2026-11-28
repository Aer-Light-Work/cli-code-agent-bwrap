#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# sbx.sh — unified entry: sbx.sh <qoder|claude|codebuddy> [script flags] [CLI args...]
set -euo pipefail
SBX_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
if [[ $# -lt 1 ]]; then
  printf 'usage: %s <qoder|claude|claudecode|codebuddy> [flags] [CLI args...]\n' "$0" >&2
  exit 2
fi
case $1 in
  qoder)            exec bash "$SBX_DIR/qoder-sbx.sh" "${@:2}";;
  claude|claudecode) exec bash "$SBX_DIR/claude-sbx.sh" "${@:2}";;
  codebuddy)        exec bash "$SBX_DIR/codebuddy-sbx.sh" "${@:2}";;
  -h|--help|help)
    cat <<EOF
sbx.sh — bwrap sandboxes for AI coding CLIs
  sbx.sh qoder       [flags] [args] (qoderclicn)
  sbx.sh claude      [flags] [args] (Claude Code)
  sbx.sh claudecode  [flags] [args] (alias of claude)
  sbx.sh codebuddy   [flags] [args] (CodeBuddy CLI)
Per-script flags are parsed until the first unknown argument; the rest is
passed through to the CLI. Run a wrapper with -h for the full flag list.
EOF
    ;;
  *) printf '%s: unknown CLI "%s" (expected qoder|claude|claudecode|codebuddy)\n' "$0" "$1" >&2; exit 2;;
esac
