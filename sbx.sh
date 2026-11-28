#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# sbx.sh — unified entry: sbx.sh <profile> [script flags] [CLI args...]
set -euo pipefail
SBX_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

sbx_usage() {
  cat <<EOF
sbx.sh — bwrap sandboxes for AI coding CLIs
  sbx.sh --list                       list available profiles
  sbx.sh daemon <cmd> [name]          manage persistent daemons (see: sbx.sh daemon --help)
  sbx.sh qoder       [flags] [args]   (qoderclicn)
  sbx.sh claude      [flags] [args]   (Claude Code)
  sbx.sh claudecode  [flags] [args]   (alias of claude)
  sbx.sh codebuddy   [flags] [args]   (CodeBuddy CLI)
  sbx.sh dsh         [flags] [args]   (DeepSeek Harness WebUI, daemon-backed)
  sbx.sh omp         [flags] [args]   (Oh My Pi)
Per-script flags are parsed until the first unknown argument; the rest is
passed through to the CLI. Run a wrapper with -h for the full flag list.
EOF
}

sbx_usage_daemon() {
  cat <<EOF
Usage: sbx.sh daemon <command> [name]
Commands:
  start [name]     start (or reuse) the persistent daemon for a profile
  stop [name]      stop the daemon and remove its pidfile/socket
                   'stop --all' stops every running daemon
  status [name]    show pid / socket / port readiness
  restart [name]   stop then start
  list             list profiles with SBX_DAEMON_SUPPORT=1
  --help, -h       this help
If [name] is omitted, the command applies to every daemon-capable profile
('stop' applies to every running daemon). Daemons are on by default; opt out
with --no-daemon or SBX_DAEMON=0. With --state-dir, pass the SAME state dir to
the daemon and to every client: the AF_UNIX socket lives inside that overlay.
WebUI daemons bind 127.0.0.1 only.
EOF
}

sbx_daemon_list_profiles() {
  local f name
  shopt -s nullglob
  for f in "$SBX_DIR"/profiles/*.sh; do
    name=${f##*/}; name=${name%.sh}
    if (
      # shellcheck source=/dev/null
      source "$f"
      [[ ${SBX_DAEMON_SUPPORT:-0} == 1 ]]
    ); then
      printf '%s\n' "$name"
    fi
  done
}

sbx_daemon_dispatch() {
  local action=$1 name=$2
  [[ $name == claudecode ]] && name=claude
  local profile="$SBX_DIR/profiles/$name.sh"
  if [[ ! $name =~ ^[A-Za-z0-9_-]+$ || ! -f $profile ]]; then
    printf '%s: unknown CLI "%s" (use --list for available profiles)\n' "$0" "$name" >&2
    return 2
  fi
  # shellcheck source=/dev/null
  source "$profile"
  # shellcheck source=sbx-lib.sh
  source "$SBX_DIR/sbx-lib.sh"
  case $action in
    start)   sbx_daemon_start;;
    stop)    sbx_daemon_stop;;
    status)  sbx_daemon_status;;
    restart) sbx_daemon_stop; sbx_daemon_start;;
    *) printf '%s: unknown daemon action "%s"\n' "$0" "$action" >&2; return 2;;
  esac
}

sbx_daemon_each() {
  local action=$1 name rc=0
  while IFS= read -r name; do
    [[ -n $name ]] || continue
    sbx_daemon_dispatch "$action" "$name" || rc=1
  done < <(sbx_daemon_list_profiles)
  return "$rc"
}

sbx_daemon_cli() {
  local sub="${1:-}"
  (($#)) && shift
  case $sub in
    -h|--help|help) sbx_usage_daemon;;
    list) sbx_daemon_list_profiles;;
    stop)
      if [[ ${1:-} == --all ]]; then
        shift
        if (($#)); then
          printf '%s: daemon stop --all takes no profile name\n' "$0" >&2
          exit 2
        fi
        sbx_daemon_each stop
      elif (($#)); then
        sbx_daemon_dispatch stop "$1"
      else
        sbx_daemon_each stop
      fi
      ;;
    start|status|restart)
      if (($#)); then sbx_daemon_dispatch "$sub" "$1"
      else sbx_daemon_each "$sub"; fi
      ;;
    "") sbx_usage_daemon; exit 2;;
    *) printf '%s: unknown daemon command "%s"\n' "$0" "$sub" >&2; sbx_usage_daemon >&2; exit 2;;
  esac
}

if [[ $# -lt 1 ]]; then
  printf 'usage: %s <qoder|claude|claudecode|codebuddy|dsh|omp|daemon|--list> [flags] [CLI args...]\n' "$0" >&2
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
  daemon) sbx_daemon_cli "${@:2}";;
  *)
    name=$1
    [[ $name == claudecode ]] && name=claude
    profile="$SBX_DIR/profiles/$name.sh"
    if [[ ! $name =~ ^[A-Za-z0-9_-]+$ || ! -f $profile ]]; then
      printf '%s: unknown CLI "%s" (use --list for available profiles)\n' "$0" "$1" >&2
      exit 2
    fi
    # --no-daemon is also parsed by sbx_run; pre-scan it here so profile
    # conditions (e.g. SBX_STANDALONE_ARGS) see SBX_DAEMON at source time.
    for a in "${@:2}"; do
      [[ $a == --no-daemon ]] && { SBX_DAEMON=0; export SBX_DAEMON; break; }
    done
    # shellcheck source=/dev/null
    source "$profile"
    # shellcheck source=sbx-lib.sh
    source "$SBX_DIR/sbx-lib.sh"
    sbx_run "${@:2}"
    ;;
esac
