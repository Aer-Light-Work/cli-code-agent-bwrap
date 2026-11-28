#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# install.sh — install the full cli-sbx script set and symlink entry points.
set -euo pipefail

usage() {
  cat <<EOF
Usage: $0 [--prefix DIR] [--destdir DIR]
Installs scripts to DIR/lib/cli-sbx and command links to DIR/bin.
Default prefix: \$HOME/.local (or \$PREFIX from the environment).
Options:
  --prefix DIR    install under DIR instead (also accepts --prefix=DIR)
  --destdir DIR   staging root for package builds (also accepts DESTDIR=DIR)
  -h, --help      show this help
EOF
}

PREFIX="${PREFIX:-$HOME/.local}"
DESTDIR="${DESTDIR:-}"
while (($#)); do
  case $1 in
    --prefix) [[ -n ${2-} ]] || { printf '%s: --prefix needs a directory\n' "$0" >&2; exit 2; }; PREFIX=$2; shift;;
    --prefix=*) PREFIX=${1#*=};;
    --destdir) [[ -n ${2-} ]] || { printf '%s: --destdir needs a directory\n' "$0" >&2; exit 2; }; DESTDIR=$2; shift;;
    --destdir=*) DESTDIR=${1#*=};;
    -h|--help) usage; exit 0;;
    *) printf '%s: unknown option: %s\n' "$0" "$1" >&2; exit 2;;
  esac
  shift
done

[[ -n $PREFIX && $PREFIX != / ]] || { printf '%s: refuse to install into / or an empty prefix\n' "$0" >&2; exit 2; }

for dep in bash bwrap realpath readlink; do
  command -v "$dep" >/dev/null || { printf '%s: missing dependency: %s\n' "$0" "$dep" >&2; exit 1; }
done
((BASH_VERSINFO[0] >= 4)) || { printf '%s: bash 4+ required\n' "$0" >&2; exit 1; }
bv=$(bwrap --version 2>/dev/null | awk '{print $NF}')
case $bv in
  [0-9]*.[0-9]*)
    bmaj=${bv%%.*}; bmin=${bv#*.}; bmin=${bmin%%.*}
    [[ $bmaj -gt 0 || $bmin -ge 6 ]] || { printf '%s: bubblewrap >= 0.6 required (found %s)\n' "$0" "$bv" >&2; exit 1; }
    ;;
  *) printf '%s: cannot parse bubblewrap version: %s\n' "$0" "${bv:-unknown}" >&2; exit 1;;
esac

SRC_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
SCRIPTS=(sbx.sh sbx-lib.sh qoder-sbx.sh claude-sbx.sh codebuddy-sbx.sh)
PROFILES=(claude.sh codebuddy.sh qoder.sh pi.sh opencode.sh qoder-intl.sh kimi-code.sh zcode.sh gemini.sh dsh.sh omp.sh codex.sh aider.sh goose.sh amp.sh copilot.sh kiro.sh vibe.sh grok.sh mimo.sh)
for f in "${SCRIPTS[@]}" "${PROFILES[@]/#/profiles/}"; do
  [[ -f $SRC_DIR/$f ]] || { printf '%s: missing source file: %s\n' "$0" "$f" >&2; exit 1; }
done

libdir="${DESTDIR}${PREFIX}/lib/cli-sbx"
bindir="${DESTDIR}${PREFIX}/bin"
mkdir -p "$libdir/profiles" "$bindir"
for f in "${SCRIPTS[@]}"; do
  cp -f -- "$SRC_DIR/$f" "$libdir/$f"
  chmod 755 "$libdir/$f"
done
for f in "${PROFILES[@]}"; do
  cp -f -- "$SRC_DIR/profiles/$f" "$libdir/profiles/$f"
  chmod 644 "$libdir/profiles/$f"
done
# Commands in bin/ are symlinks into the installed directory: the scripts
# resolve their own location with readlink -f, so sbx-lib.sh stays reachable.
for pair in sbx:sbx.sh qoder-sbx:qoder-sbx.sh claude-sbx:claude-sbx.sh codebuddy-sbx:codebuddy-sbx.sh; do
  name=${pair%%:*}; script=${pair#*:}
  ln -sfn "../lib/cli-sbx/$script" "$bindir/$name"
done

printf 'Installed cli-sbx to %s\nCommand links in %s: sbx, qoder-sbx, claude-sbx, codebuddy-sbx\n' "$libdir" "$bindir"
case ":$PATH:" in
  *":${PREFIX}/bin:"*) ;;
  *) printf 'Add %s/bin to your PATH to use the short command names.\n' "$PREFIX" >&2;;
esac
