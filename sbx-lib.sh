#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# sbx-lib.sh — shared bwrap sandbox assembly for CLI wrappers.
# Wrapper scripts set SBX_* vars then call: sbx_run "$@"
#
# Required wrapper vars:
#   SBX_NAME            short id (qoder|claude|codebuddy)
#   SBX_BIN_CANDIDATES  array of absolute paths to probe
#   SBX_PATH_PROBES     array of command names to probe via PATH
#   SBX_RW              array of host paths (may use ~) bindable read-write
#   SBX_ENV             array of extra env var names to forward
#   SBX_INSTALL_HINT    text shown when binary not found
#   SBX_DISPLAY_NAME    human name
# Optional:
#   SBX_SYS_EXTRA       array of extra read-only system paths to expose
#   SBX_MASK            array of $HOME-relative paths masked by default
#                       (default: .ssh .gnupg .aws)
#   SBX_HOME_OVERRIDE   host dir backing the sandbox home overlay
# Daemon contract (all optional; daemon support is off unless a profile sets
# SBX_DAEMON_SUPPORT=1):
#   SBX_DAEMON_SUPPORT  1 if this profile offers a persistent daemon
#   SBX_DAEMON_CMD      argv array of the command the daemon runs
#   SBX_DAEMON_SOCKET   AF_UNIX socket relative to /sbxhome (default run/<name>.sock)
#   SBX_DAEMON_PORT     HTTP port; when set, --unshare-net is NOT added and the
#                       service must bind 127.0.0.1 only
#   SBX_DAEMON_READY    optional host-side readiness command (bash -c)
#   SBX_DAEMON_ENV      extra env var names forwarded to the daemon only
#   SBX_STANDALONE_ARGS extra argv used by the profile when daemon is disabled
# SBX_DAEMON=0 / --no-daemon opts out (default: daemon on for supported profiles).
#
# Privacy model: the sandbox root is NOT the host root. Only a minimal system
# view is mounted read-only (/usr /etc /opt and the merged-usr compatibility
# symlinks). The real home is invisible; $HOME inside the sandbox is /sbxhome,
# a persistent overlay dir on the host. Whitelisted host paths are bound into
# the overlay at matching relative locations, so auth/state/updates land in
# the real host dirs while everything else on the host stays unreadable.
# bwrap cannot create mountpoints on read-only bases, hence the overlay.

sbx_die() { printf '%s: %s\n' "$0" "$1" >&2; exit "${2:-1}"; }
sbx_note() { printf '%s\n' "$1" >&2; }

sbx_expand() { # ~/path or relative path -> normalized absolute path
  local p="$1"
  [[ $p == "~"* ]] && p="${HOME}${p:1}"
  [[ $p == /* ]] || p="$PWD/$p"
  realpath -m "$p"
}

# Split SRC[:DEST] for --bind. The rightmost colon whose right-hand side is
# an absolute path wins, so ':' inside SRC keeps working when DEST is
# absolute. Results are passed back via these two internal globals.
sbx_bind_split() {
  local spec=$1 tail
  SBX_BIND_SPEC_SRC=$spec
  SBX_BIND_SPEC_DEST=
  [[ $spec == *:* ]] || return 0
  tail=${spec##*:}
  if [[ $tail == /* ]]; then
    SBX_BIND_SPEC_SRC=${spec%:*}
    SBX_BIND_SPEC_DEST=$tail
  else
    tail=${spec#*:}
    if [[ $tail == /* ]]; then
      SBX_BIND_SPEC_SRC=${spec%%:*}
      SBX_BIND_SPEC_DEST=$tail
    fi
  fi
}

# Portable-enough check for unprivileged user namespaces. Distros expose
# different sysctls; missing sysctls are treated as "unknown, let bwrap try".
sbx_userns_available() {
  local f v
  for f in /proc/sys/kernel/unprivileged_userns_clone /proc/sys/user/max_user_namespaces; do
    [[ -r $f ]] || continue
    v=$(<"$f") || continue
    [[ $v == 0 ]] && return 1
  done
  return 0
}

sbx_usage() {
  cat <<EOF
Usage: ${0##*/} [script flags] [CLI args...]
Sandboxes ${SBX_DISPLAY_NAME} with bwrap. Script flags are parsed until the
first unknown argument or '--'; everything after that is passed through to ${SBX_DISPLAY_NAME}.

  -w, --workspace [DIR]  bind DIR (default: \$PWD) to /workspace and its original
                         path, both read-write; --chdir /workspace
      --workspace=DIR    same
      --no-workspace     do not mount /workspace
      --keep-cwd         mount /workspace but stay at the original path
      --ro               mount workspace read-only
      --state-dir DIR    keep all CLI state (config/auth/updates) under DIR
                         instead of the real home; isolated persistent home
  -r, --allow-write PATH additionally bind a host path read-write
      --allow-write=PATH
      --bind SRC[:DEST]  raw read-write bind (DEST defaults to SRC; use an
                         absolute DEST if SRC itself contains ':')
      --sys PATH         expose an extra system path read-only (repeatable)
      --hide PATH        mask a visible path with tmpfs/empty file (repeatable)
      --show PATH        expose a masked real path read-only (e.g. ~/.ssh)
  -e, --env VAR[=VAL]    forward/set an env var (repeatable)
      --bin PATH         force the CLI binary to use
      --install          run the CLI's installer inside the sandbox
      --shell            run a debug shell inside the sandbox instead of the CLI
      --no-daemon        opt out of the persistent daemon (foreground run);
                         no-op for profiles without daemon support
      --dry-run          print the bwrap command line and exit
  -h, --help             this help
Anything else (including --version, --help meant for the CLI after '--')
goes to ${SBX_DISPLAY_NAME} unchanged.

System view (read-only): /usr /etc /opt plus merged-usr links (/bin /lib ...).
The host home is not visible; sandbox \$HOME is a private overlay at /sbxhome.
EOF
}

sbx_find_bin() {
  local c resolved
  if [[ -n ${SBX_FORCE_BIN:-} ]]; then
    resolved=$(sbx_expand "$SBX_FORCE_BIN")
    if [[ -x $resolved ]]; then printf '%s' "$resolved"; return 0; fi
    sbx_die "--bin path not executable: $SBX_FORCE_BIN (resolved: $resolved)" 127
  fi
  local envvar="${SBX_BIN_OVERRIDE_NAME:-${SBX_NAME^^}_BIN}"
  envvar="${envvar//-/_}"
  local ev="${!envvar:-}"
  if [[ -n $ev ]]; then
    resolved=$(sbx_expand "$ev")
    if [[ -x $resolved ]]; then printf '%s' "$resolved"; return 0; fi
    sbx_die "$envvar not executable: $ev (resolved: $resolved)" 127
  fi
  for c in "${SBX_BIN_CANDIDATES[@]}"; do
    c=$(sbx_expand "$c")
    [[ -x $c ]] && { printf '%s' "$c"; return 0; }
  done
  for c in "${SBX_PATH_PROBES[@]}"; do
    local p; p=$(PATH="$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin" command -v "$c" 2>/dev/null) || true
    [[ -n $p ]] && { printf '%s' "$p"; return 0; }
  done
  return 1
}

# --- reusable bwrap argument assembly ---------------------------------------
# All SBX_BA_* inputs below are reset by sbx_ba_defaults(). Callers override
# what they need, then sbx_build_bwrap_args() fills SBX_BWRAP_ARGS with every
# bwrap argument EXCEPT the final `-- executable ...` part. sbx_run and the
# daemon launcher share this function so their sandbox boundaries stay in sync.
sbx_ba_defaults() {
  SBX_BA_SYS_EXTRA=()
  if declare -p SBX_SYS_EXTRA >/dev/null 2>&1 && ((${#SBX_SYS_EXTRA[@]})); then
    SBX_BA_SYS_EXTRA=("${SBX_SYS_EXTRA[@]}")
  fi
  SBX_BA_SYSRO_ALL=(/usr /etc /opt "${SBX_BA_SYS_EXTRA[@]}")
  SBX_BA_MASK=()
  if declare -p SBX_MASK >/dev/null 2>&1 && ((${#SBX_MASK[@]})); then
    SBX_BA_MASK=("${SBX_MASK[@]}")
  else
    SBX_BA_MASK=(.ssh .gnupg .aws)
  fi
  SBX_BA_NO_NET=0
  SBX_BA_DIE_WITH_PARENT=1
  SBX_BA_EXTRA_RW=()
  SBX_BA_RAW_BIND_SRC=()
  SBX_BA_RAW_BIND_DEST=()
  SBX_BA_HIDES=()
  SBX_BA_SHOWS=()
  SBX_BA_ENV_ADD=()
  SBX_BA_EXTRA_ENV_NAMES=()
  SBX_BA_WS_MODE=auto
  SBX_BA_WS_DIR="$PWD"
  SBX_BA_WS_RO=0
  SBX_BA_KEEP_CWD=0
  SBX_BA_SBXBIN=""
  SBX_BA_EXEC=""
  SBX_BA_STATE_DIR=""
  SBX_BA_HOME_HOST=""
  SBX_BWRAP_ARGS=()
}

sbx_build_bwrap_args() {
  local -a b=()
  local s d is_extra entry p rel m i src dest2 rc
  local -a mounted_prefixes=()

  b+=(bwrap
    --unshare-user --unshare-pid --unshare-ipc --unshare-uts
  )
  [[ ${SBX_BA_DIE_WITH_PARENT:-1} == 1 ]] && b+=(--die-with-parent)
  b+=(--new-session --clearenv)
  [[ ${SBX_BA_NO_NET:-0} == 1 ]] && b+=(--unshare-net)

  # --- minimal read-only system view -------------------------------------
  for s in "${SBX_BA_SYSRO_ALL[@]}"; do
    s=$(sbx_expand "$s"); is_extra=0
    for d in "${SBX_BA_SYS_EXTRA[@]}"; do [[ $(sbx_expand "$d") == "$s" ]] && is_extra=1; done
    if [[ -d $s ]]; then b+=(--ro-bind "$s" "$s"); mounted_prefixes+=("$s")
    elif [[ $is_extra == 1 ]]; then sbx_note "warning: --sys $s is not a directory; skipped"; fi
  done
  # merged-usr compatibility: symlink if the host uses symlinks, else bind dir
  for d in /bin /sbin /lib /lib64 /lib32 /libx32; do
    if [[ -L $d ]]; then b+=(--symlink "$(readlink "$d")" "$d"); mounted_prefixes+=("$d")
    elif [[ -d $d ]]; then b+=(--ro-bind "$d" "$d"); mounted_prefixes+=("$d"); fi
  done
  b+=(--dev /dev --proc /proc --tmpfs /tmp --tmpfs /run)

  # resolv.conf may point into /run (systemd-resolved) which we tmpfs'd;
  # expose the resolved target so DNS keeps working.
  if [[ -L /etc/resolv.conf ]]; then
    rc=$(readlink -f /etc/resolv.conf)
    if [[ -n $rc && -e $rc && $rc != /etc/* ]]; then
      b+=(--ro-bind "$rc" "$rc" --ro-bind "$rc" /etc/resolv.conf)
    fi
  fi

  # --- private sandbox home at /sbxhome ----------------------------------
  b+=(--bind "$SBX_BA_HOME_HOST" /sbxhome)
  mounted_prefixes+=(/sbxhome)

  sbx_visible() { local pv=$1 pre; for pre in "${mounted_prefixes[@]}"; do
    [[ $pv == "$pre" || $pv == "$pre"/* ]] && return 0; done; return 1; }

  # whitelisted host paths -> matching relative spots under /sbxhome
  for entry in "${SBX_RW[@]}" "${SBX_BA_EXTRA_RW[@]}"; do
    p=$(sbx_expand "$entry")
    if [[ $p == "$HOME" || $p == "$HOME"/* ]]; then
      rel="${p#"$HOME"/}"; [[ $rel == "$p" ]] && rel="."
      dest="/sbxhome/$rel"; mkdir -p "$(dirname "$SBX_BA_HOME_HOST/$rel")" 2>/dev/null || true
      if [[ -n $SBX_BA_STATE_DIR ]]; then
        # isolated mode: state lives in --state-dir, real home dirs stay untouched
        mkdir -p "$SBX_BA_HOME_HOST/$rel" 2>/dev/null || true
      elif [[ -d $p ]]; then mkdir -p "$SBX_BA_HOME_HOST/$rel" 2>/dev/null || true; b+=(--bind "$p" "$dest")
      elif [[ -f $p ]]; then touch "$SBX_BA_HOME_HOST/$rel" 2>/dev/null || mkdir -p "$SBX_BA_HOME_HOST/$rel" 2>/dev/null || true; b+=(--bind "$p" "$dest")
      else mkdir -p "$SBX_BA_HOME_HOST/$rel" 2>/dev/null || true; fi   # absent: plain dir inside overlay
    else
      if [[ -d $p ]]; then b+=(--bind "$p" "$p"); mounted_prefixes+=("$p")
      else sbx_note "warning: skipping --allow-write $entry (missing or not a directory)"; fi
    fi
  done

  # --show: un-mask a default-masked entry and expose a real path read-only
  for entry in "${SBX_BA_SHOWS[@]}"; do
    p=$(sbx_expand "$entry")
    [[ $p == "$HOME"/* && -e $p ]] || { sbx_note "warning: --show $entry not in \$HOME or missing"; continue; }
    rel="${p#"$HOME"/}"
    for m in "${!SBX_BA_MASK[@]}"; do [[ ${SBX_BA_MASK[$m]} == "$rel" ]] && unset 'SBX_BA_MASK[m]'; done
    mkdir -p "$(dirname "$SBX_BA_HOME_HOST/$rel")" 2>/dev/null || true
    if [[ -d $p ]]; then mkdir -p "$SBX_BA_HOME_HOST/$rel" 2>/dev/null || true
    else touch "$SBX_BA_HOME_HOST/$rel" 2>/dev/null || true; fi
    b+=(--ro-bind "$p" "$p" --ro-bind "$p" "/sbxhome/$rel")
    [[ -d $p ]] && mounted_prefixes+=("$p")
  done
  # --hide: mask with tmpfs (dirs) or an empty file (files)
  for entry in "${SBX_BA_HIDES[@]}"; do
    p=$(sbx_expand "$entry")
    if [[ ! -e $p ]]; then sbx_note "warning: --hide $entry does not exist; ignored"; continue; fi
    if sbx_visible "$p"; then
      if [[ -f $p ]]; then b+=(--ro-bind /dev/null "$p"); else b+=(--tmpfs "$p"); fi
    else
      sbx_note "warning: --hide $entry is not visible in the sandbox; ignored"
      continue
    fi
    if [[ $p == "$HOME"/* ]]; then rel="${p#"$HOME"/}"; mkdir -p "$(dirname "$SBX_BA_HOME_HOST/$rel")" 2>/dev/null || true
      if [[ -f $p ]]; then touch "$SBX_BA_HOME_HOST/$rel" 2>/dev/null || true; b+=(--ro-bind /dev/null "/sbxhome/$rel")
      else mkdir -p "$SBX_BA_HOME_HOST/$rel" 2>/dev/null || true; b+=(--tmpfs "/sbxhome/$rel"); fi
    fi
  done
  # default masks: only relevant when the home region is actually exposed
  for m in "${SBX_BA_MASK[@]}"; do
    p="$HOME/$m"
    if sbx_visible "$p" && [[ -e $p ]]; then
      [[ -f $p ]] && b+=(--ro-bind /dev/null "$p") || b+=(--tmpfs "$p")
    fi
  done
  # /etc/machine-id is a stable host identifier; keep it out of reach
  if sbx_visible /etc/machine-id && [[ -e /etc/machine-id ]]; then
    b+=(--ro-bind /dev/null /etc/machine-id)
  fi

  # raw binds
  for i in "${!SBX_BA_RAW_BIND_SRC[@]}"; do
    src=$(sbx_expand "${SBX_BA_RAW_BIND_SRC[$i]}")
    dest2="${SBX_BA_RAW_BIND_DEST[$i]}"
    [[ $dest2 == "${SBX_BA_RAW_BIND_SRC[$i]}" || -z $dest2 ]] && dest2="$src" || dest2=$(sbx_expand "$dest2")
    b+=(--bind "$src" "$dest2"); mounted_prefixes+=("$dest2")
  done

  # --- workspace ---------------------------------------------------------
  if [[ ${SBX_BA_WS_MODE:-auto} != off ]]; then
    local ws_abs; ws_abs=$(sbx_expand "$SBX_BA_WS_DIR")
    local -a wsopts=(--bind); [[ ${SBX_BA_WS_RO:-0} == 1 ]] && wsopts=(--ro-bind)
    b+=("${wsopts[@]}" "$ws_abs" /workspace)
    mounted_prefixes+=(/workspace)
    [[ $ws_abs != /workspace ]] && { b+=("${wsopts[@]}" "$ws_abs" "$ws_abs"); mounted_prefixes+=("$ws_abs"); }
  fi

  # --- executable path inside the sandbox --------------------------------
  # Empty SBX_BA_SBXBIN means the caller supplies its own `-- cmd ...` tail
  # (that is the case for the daemon launcher, which runs SBX_DAEMON_CMD).
  if [[ -n ${SBX_BA_SBXBIN:-} ]]; then
    local sbx_exec="$SBX_BA_SBXBIN" rel=""
    if [[ $sbx_exec == "$SBX_BA_HOME_HOST"/* ]]; then
      rel="${sbx_exec#"$SBX_BA_HOME_HOST"/}"
    elif [[ $sbx_exec == "$HOME"/* ]]; then
      rel="${sbx_exec#"$HOME"/}"
    fi
    if [[ -n $rel && -x "$SBX_BA_HOME_HOST/$rel" ]]; then sbx_exec="/sbxhome/$rel"; fi
    SBX_BA_EXEC="$sbx_exec"
    if [[ $sbx_exec == "$SBX_BA_SBXBIN" ]] && ! sbx_visible "$SBX_BA_SBXBIN"; then
      b+=(--ro-bind "$SBX_BA_SBXBIN" "$SBX_BA_SBXBIN")   # self-contained binary
    fi
  else
    SBX_BA_EXEC=""
  fi

  # --- environment -------------------------------------------------------
  local -a keep=(USER LOGNAME TERM COLORTERM LANG PAGER EDITOR SHELL DISPLAY WAYLAND_DISPLAY
    http_proxy https_proxy no_proxy HTTP_PROXY HTTPS_PROXY NO_PROXY)
  [[ ${#SBX_ENV[@]} -gt 0 ]] && keep+=("${SBX_ENV[@]}")
  [[ ${#SBX_BA_EXTRA_ENV_NAMES[@]} -gt 0 ]] && keep+=("${SBX_BA_EXTRA_ENV_NAMES[@]}")
  local v
  for v in "${keep[@]}"; do
    [[ -n ${!v+set} ]] && b+=(--setenv "$v" "${!v}")
  done
  b+=(--setenv HOME /sbxhome
     --setenv PATH "/sbxhome/.local/bin:/usr/local/bin:/usr/bin:/bin"
     --setenv TMPDIR /sbxhome/tmp
     --setenv XDG_CONFIG_HOME /sbxhome/.config
     --setenv XDG_CACHE_HOME /sbxhome/.cache
     --setenv XDG_DATA_HOME /sbxhome/.local/share
     --setenv XDG_STATE_HOME /sbxhome/.local/state
     --setenv SBX_SANDBOX "$SBX_NAME")
  for entry in "${SBX_BA_ENV_ADD[@]}"; do
    if [[ $entry == *=* ]]; then b+=(--setenv "${entry%%=*}" "${entry#*=}")
    else v="$entry"; [[ -n ${!v+set} ]] && b+=(--setenv "$v" "${!v}"); fi
  done

  if [[ ${SBX_BA_WS_MODE:-auto} == off ]]; then
    # The host cwd is not visible in the sandbox in this mode.
    b+=(--chdir /sbxhome)
  elif [[ ${SBX_BA_KEEP_CWD:-0} == 1 ]]; then
    b+=(--chdir "$PWD")
  else
    b+=(--chdir /workspace)
  fi

  SBX_BWRAP_ARGS=("${b[@]}")
}

sbx_run() {
  local -a cli_args=()
  local ws_mode=auto ws_dir="$PWD" ws_ro=0 keep_cwd=0 shell_mode=0 dry_run=0 no_net=0 install_mode=0
  local state_dir="${SBX_STATE_DIR:-}"
  local -a extra_rw=() raw_bind_src=() raw_bind_dest=() hides=() shows=() env_add=() sys_extra=()
  local force_bin="${SBX_FORCE_BIN:-}"
  local daemon_optout=0

  while (($#)); do
    case $1 in
      --) shift; cli_args+=("$@"); break;;
      -w|--workspace) ws_mode=custom; [[ ${2-} && $2 != -* ]] && { ws_dir="$2"; shift; } || true;;
      --workspace=*) ws_mode=custom; ws_dir="${1#*=}";;
      --no-workspace) ws_mode=off;;
      --keep-cwd) keep_cwd=1;;
      --ro) ws_ro=1;;
      --no-net) no_net=1;;
      --state-dir) [[ -n ${2-} ]] || sbx_die "$1 needs a path"; state_dir="$2"; shift;;
      --state-dir=*) state_dir="${1#*=}";;
      --install) install_mode=1;;
      --no-daemon) daemon_optout=1;;
      -r|--allow-write) [[ -n ${2-} ]] || sbx_die "$1 needs a path"; extra_rw+=("$2"); shift;;
      --allow-write=*) extra_rw+=("${1#*=}");;
      --bind) [[ -n ${2-} ]] || sbx_die "$1 needs SRC[:DEST]"; sbx_bind_split "$2"; raw_bind_src+=("$SBX_BIND_SPEC_SRC"); raw_bind_dest+=("$SBX_BIND_SPEC_DEST"); shift;;
      --bind=*) sbx_bind_split "${1#*=}"; raw_bind_src+=("$SBX_BIND_SPEC_SRC"); raw_bind_dest+=("$SBX_BIND_SPEC_DEST");;
      --sys) [[ -n ${2-} ]] || sbx_die "$1 needs a path"; sys_extra+=("$2"); shift;;
      --sys=*) sys_extra+=("${1#*=}");;
      --hide) [[ -n ${2-} ]] || sbx_die "$1 needs a path"; hides+=("$2"); shift;;
      --show) [[ -n ${2-} ]] || sbx_die "$1 needs a path"; shows+=("$2"); shift;;
      -e|--env) [[ -n ${2-} ]] || sbx_die "$1 needs VAR[=VAL]"; env_add+=("$2"); shift;;
      --env=*) env_add+=("${1#*=}");;
      --bin) [[ -n ${2-} ]] || sbx_die "$1 needs a path"; force_bin="$2"; shift;;
      --bin=*) force_bin="${1#*=}";;
      --shell) shell_mode=1;;
      --dry-run) dry_run=1;;
      -h|--help) sbx_usage; return 0;;
      *) cli_args+=("$@"); break;;
    esac
    shift
  done
  SBX_FORCE_BIN="$force_bin"
  if [[ $daemon_optout == 1 ]]; then
    # Profiles are sourced before sbx_run, so also set it here for callers
    # that source sbx-lib.sh directly (sbx.sh pre-scans the flag as well).
    SBX_DAEMON=0
    export SBX_DAEMON
  fi

  command -v bwrap >/dev/null || sbx_die "bwrap (bubblewrap) not found; install bubblewrap" 127
  sbx_userns_available || sbx_die "unprivileged user namespaces appear disabled (kernel.unprivileged_userns_clone or user.max_user_namespaces = 0)"

  if [[ -n $state_dir ]]; then
    state_dir=$(sbx_expand "$state_dir")
    [[ -n ${SBX_HOME_OVERRIDE:-} ]] && sbx_die "--state-dir and SBX_HOME_OVERRIDE are mutually exclusive"
    local -a sd_cands=() c
    local cabs
    for c in "${SBX_BIN_CANDIDATES[@]}"; do
      cabs=$(sbx_expand "$c")
      [[ $cabs == "$HOME"/* ]] && sd_cands+=("$state_dir/home/${cabs#"$HOME"/}")
    done
    for c in "${SBX_PATH_PROBES[@]}"; do sd_cands+=("$state_dir/home/.local/bin/$c"); done
    SBX_BIN_CANDIDATES=("${sd_cands[@]}" "${SBX_BIN_CANDIDATES[@]}")
  fi
  if [[ $install_mode == 1 ]]; then
    local has_install=0
    [[ -n ${SBX_INSTALL_CMD:-} ]] && has_install=1
    declare -p SBX_INSTALL_ARGV >/dev/null 2>&1 && ((${#SBX_INSTALL_ARGV[@]})) && has_install=1
    ((has_install)) || sbx_die "${SBX_DISPLAY_NAME:-$SBX_NAME} has no supported in-sandbox installer; install it on the host, then rerun" 2
  fi

  local sbx_bin=""
  if [[ $shell_mode == 1 || $install_mode == 1 ]]; then :
  elif sbx_bin=$(sbx_find_bin); then :
  elif [[ ${SBX_DAEMON_SUPPORT:-0} == 1 ]]; then sbx_bin=""   # npx-based service: no local binary needed
  elif [[ $dry_run == 1 ]]; then sbx_bin="<not-installed:$SBX_NAME>"
  else
    sbx_note "${SBX_DISPLAY_NAME:-$SBX_NAME} binary not found. ${SBX_INSTALL_HINT:-}"
    exit 127
  fi

  local sbxhome_host
  if [[ -n $state_dir ]]; then sbxhome_host="$state_dir/home"
  else sbxhome_host="${SBX_HOME_OVERRIDE:-$HOME/.local/share/cli-sbx/$SBX_NAME/home}"; fi
  mkdir -p "$sbxhome_host"/{.local/bin,.local/share,.cache,.config,.local/state,tmp} 2>/dev/null || true
  if ! touch "$sbxhome_host/.sbx_write_test" 2>/dev/null; then
    sbx_note "warning: sandbox home overlay $sbxhome_host is not writable (nested sandbox?).
  - Files the CLI writes at its \$HOME root will fail.
  - Absent whitelisted dirs (e.g. ~/.claude before first run) won't persist.
  - Existing whitelisted host dirs and the workspace mount work normally.
  Set SBX_HOME_OVERRIDE to a writable location if needed."
  else
    rm -f "$sbxhome_host/.sbx_write_test"
  fi

  # --- assembly (shared with the daemon launcher) -------------------------
  sbx_ba_defaults
  SBX_BA_STATE_DIR="$state_dir"
  SBX_BA_HOME_HOST="$sbxhome_host"
  SBX_BA_NO_NET=$no_net
  SBX_BA_EXTRA_RW=("${extra_rw[@]}")
  SBX_BA_RAW_BIND_SRC=("${raw_bind_src[@]}")
  SBX_BA_RAW_BIND_DEST=("${raw_bind_dest[@]}")
  SBX_BA_HIDES=("${hides[@]}")
  SBX_BA_SHOWS=("${shows[@]}")
  SBX_BA_ENV_ADD=("${env_add[@]}")
  SBX_BA_WS_MODE=$ws_mode
  SBX_BA_WS_DIR="$ws_dir"
  SBX_BA_WS_RO=$ws_ro
  SBX_BA_KEEP_CWD=$keep_cwd
  SBX_BA_SBXBIN="$sbx_bin"
  if sbx_daemon_enabled; then
    # A daemon-backed profile runs as a persistent service: it must outlive
    # the launching shell. Profiles without daemon support are untouched.
    SBX_BA_DIE_WITH_PARENT=0
    SBX_BA_EXTRA_ENV_NAMES+=(SBX_DAEMON)
  fi
  sbx_build_bwrap_args
  local -a b=("${SBX_BWRAP_ARGS[@]}")
  local sbx_exec="$SBX_BA_EXEC"

  # Standalone args supplied by a daemon-capable profile when opted out.
  if [[ ${SBX_DAEMON_SUPPORT:-0} == 1 ]] && ! sbx_daemon_enabled \
     && [[ -n $sbx_exec ]] && declare -p SBX_STANDALONE_ARGS >/dev/null 2>&1; then
    cli_args=("${SBX_STANDALONE_ARGS[@]}" "${cli_args[@]}")
  fi

  if [[ $install_mode == 1 ]]; then
    if declare -p SBX_INSTALL_ARGV >/dev/null 2>&1 && ((${#SBX_INSTALL_ARGV[@]})); then
      b+=(-- "${SBX_INSTALL_ARGV[@]}")
    else
      b+=(-- /bin/bash -c "$SBX_INSTALL_CMD")
    fi
  elif [[ $shell_mode == 1 ]]; then
    b+=(-- "${SHELL:-/bin/bash}" -i)
  elif [[ ${SBX_DAEMON_SUPPORT:-0} == 1 && -z $sbx_exec ]] \
       && declare -p SBX_DAEMON_CMD >/dev/null 2>&1; then
    # A daemon-capable WebUI may have no local binary (npx runs it on demand).
    b+=(-- "${SBX_DAEMON_CMD[@]}" "${cli_args[@]}")
  else
    b+=(-- "$sbx_exec" "${cli_args[@]}")
  fi

  if [[ $dry_run == 1 ]]; then
    printf '%q ' "${b[@]}"; printf '\n'
    return 0
  fi
  # Default-on for daemon-capable profiles: ensure the persistent service is
  # up instead of running a short-lived foreground sandbox. --no-daemon /
  # SBX_DAEMON=0 skips this and runs the normal foreground path above.
  if sbx_daemon_enabled && [[ $install_mode == 0 && $shell_mode == 0 ]]; then
    sbx_daemon_ensure
    return $?
  fi
  "${b[@]}"
}

# --- daemon runtime ---------------------------------------------------------
# The AF_UNIX socket lives INSIDE /sbxhome (the shared persistent overlay), so
# it is visible to every client sandbox regardless of user/PID/IPC namespace:
# sockets need mount visibility, not a shared network namespace. The pidfile
# and log stay on the host in a sibling run/ dir; both are mode 600.
sbx_daemon_dirs() {
  local home
  if [[ -n ${SBX_STATE_DIR:-} ]]; then
    home="$(sbx_expand "$SBX_STATE_DIR")/home"
    SBX_DAEMON_RUN_HOST="$(sbx_expand "$SBX_STATE_DIR")/run"
  else
    home="$(sbx_expand "${SBX_HOME_OVERRIDE:-$HOME/.local/share/cli-sbx/$SBX_NAME/home}")"
    SBX_DAEMON_RUN_HOST="$HOME/.local/share/cli-sbx/$SBX_NAME/run"
  fi
  SBX_DAEMON_HOME_HOST="$home"
  # Explicit override (also used by tests) wins over the derived location.
  [[ -n ${SBX_DAEMON_RUN_DIR:-} ]] && SBX_DAEMON_RUN_HOST="$(sbx_expand "$SBX_DAEMON_RUN_DIR")"
  SBX_DAEMON_SOCKET_REL="${SBX_DAEMON_SOCKET:-run/$SBX_NAME.sock}"
  SBX_DAEMON_SOCKET_REL="${SBX_DAEMON_SOCKET_REL#/}"
  SBX_DAEMON_SOCKET_HOST="$SBX_DAEMON_HOME_HOST/$SBX_DAEMON_SOCKET_REL"
  SBX_DAEMON_PIDFILE="$SBX_DAEMON_RUN_HOST/$SBX_NAME.pid"
  SBX_DAEMON_LOGFILE="$SBX_DAEMON_RUN_HOST/$SBX_NAME.log"
}

sbx_daemon_enabled() {
  [[ ${SBX_DAEMON:-1} == 1 && ${SBX_DAEMON_SUPPORT:-0} == 1 ]]
}

sbx_daemon_pid() {
  sbx_daemon_dirs
  [[ -f $SBX_DAEMON_PIDFILE ]] || return 1
  local pid; pid=$(<"$SBX_DAEMON_PIDFILE")
  [[ $pid =~ ^[0-9]+$ ]] || return 1
  printf '%s' "$pid"
}

sbx_daemon_alive() {
  local pid; pid=$(sbx_daemon_pid) || return 1
  kill -0 "$pid" 2>/dev/null || return 1
  return 0
}

sbx_daemon_ready() {
  sbx_daemon_dirs
  # An explicit readiness probe takes precedence (and need not check the pid,
  # which lets tests use a mock command instead of a real sandbox).
  if [[ -n ${SBX_DAEMON_READY:-} ]]; then
    bash -c "$SBX_DAEMON_READY" >/dev/null 2>&1
    return $?
  fi
  local pid; pid=$(sbx_daemon_pid) || return 1
  kill -0 "$pid" 2>/dev/null || return 1
  if [[ -n ${SBX_DAEMON_PORT:-} ]]; then
    (exec 3<>"/dev/tcp/127.0.0.1/$SBX_DAEMON_PORT") 2>/dev/null || return 1
  else
    [[ -S $SBX_DAEMON_SOCKET_HOST ]] || return 1
  fi
  return 0
}

sbx_daemon_status() {
  sbx_daemon_dirs
  local pid; pid=$(sbx_daemon_pid) || { printf '%s: daemon not running (no pidfile)\n' "$SBX_NAME"; return 3; }
  if ! kill -0 "$pid" 2>/dev/null; then
    printf '%s: daemon pid %s is stale\n' "$SBX_NAME" "$pid"; return 3
  fi
  if sbx_daemon_ready; then
    printf '%s: daemon running (pid %s), socket %s\n' "$SBX_NAME" "$pid" "$SBX_DAEMON_SOCKET_HOST"
    [[ -n ${SBX_DAEMON_PORT:-} ]] && printf '%s: HTTP http://127.0.0.1:%s\n' "$SBX_NAME" "$SBX_DAEMON_PORT"
    return 0
  fi
  printf '%s: daemon pid %s alive but not ready\n' "$SBX_NAME" "$pid"; return 4
}

sbx_daemon_start() {
  [[ ${SBX_DAEMON_SUPPORT:-0} == 1 ]] || { sbx_note "$SBX_NAME has no daemon support"; return 1; }
  declare -p SBX_DAEMON_CMD >/dev/null 2>&1 || { sbx_note "$SBX_NAME has no SBX_DAEMON_CMD"; return 1; }
  ((${#SBX_DAEMON_CMD[@]})) || { sbx_note "$SBX_NAME has an empty SBX_DAEMON_CMD"; return 1; }
  sbx_daemon_dirs
  if sbx_daemon_alive; then
    sbx_note "$SBX_NAME daemon already running (pid $(sbx_daemon_pid))"
    return 0
  fi
  mkdir -p "$SBX_DAEMON_RUN_HOST" "$(dirname "$SBX_DAEMON_SOCKET_HOST")" 2>/dev/null || true
  chmod 700 "$SBX_DAEMON_RUN_HOST" "$(dirname "$SBX_DAEMON_SOCKET_HOST")" 2>/dev/null || true

  sbx_ba_defaults
  SBX_BA_HOME_HOST="$SBX_DAEMON_HOME_HOST"
  SBX_BA_WS_MODE=off          # no workspace writes by default for daemons
  SBX_BA_SBXBIN=""            # the daemon supplies its own `-- cmd ...` tail
  SBX_BA_DIE_WITH_PARENT=0    # the whole point: survive the launching shell
  SBX_BA_EXTRA_ENV_NAMES=(SBX_DAEMON)
  if declare -p SBX_DAEMON_ENV >/dev/null 2>&1; then
    SBX_BA_EXTRA_ENV_NAMES+=("${SBX_DAEMON_ENV[@]}")
  fi
  sbx_build_bwrap_args
  local -a b=("${SBX_BWRAP_ARGS[@]}" -- "${SBX_DAEMON_CMD[@]}")
  # HTTP daemons must be reachable from the host browser, so never unshare net.
  # (sbx_ba_defaults sets SBX_BA_NO_NET=0; strip defensively for custom setups.)
  if [[ -n ${SBX_DAEMON_PORT:-} ]]; then
    local -a netfree=() arg
    for arg in "${b[@]}"; do [[ $arg == --unshare-net ]] || netfree+=("$arg"); done
    b=("${netfree[@]}")
  fi

  # umask 077 keeps the AF_UNIX socket private; exec keeps $! equal to bwrap's pid.
  ( umask 077; exec "${b[@]}" >>"$SBX_DAEMON_LOGFILE" 2>&1 ) &
  local pid=$!
  (umask 077; printf '%s\n' "$pid" > "$SBX_DAEMON_PIDFILE")
  chmod 600 "$SBX_DAEMON_PIDFILE" 2>/dev/null || true
  disown "$pid" 2>/dev/null || true

  local i
  for ((i=0; i<50; i++)); do
    [[ -e $SBX_DAEMON_SOCKET_HOST ]] && chmod 600 "$SBX_DAEMON_SOCKET_HOST" 2>/dev/null || true
    if sbx_daemon_ready; then
      sbx_note "$SBX_NAME daemon started (pid $pid)"
      return 0
    fi
    if ! kill -0 "$pid" 2>/dev/null; then
      sbx_note "$SBX_NAME daemon exited during startup (see $SBX_DAEMON_LOGFILE)"
      rm -f "$SBX_DAEMON_PIDFILE"
      return 1
    fi
    sleep 0.1
  done
  sbx_note "$SBX_NAME daemon did not become ready (see $SBX_DAEMON_LOGFILE)"
  return 1
}

sbx_daemon_stop() {
  sbx_daemon_dirs
  local pid; pid=$(sbx_daemon_pid) || { sbx_note "$SBX_NAME daemon not running"; return 0; }
  if kill -0 "$pid" 2>/dev/null; then
    kill "$pid" 2>/dev/null || true
    local i
    for ((i=0; i<20; i++)); do
      kill -0 "$pid" 2>/dev/null || break
      sleep 0.1
    done
  fi
  rm -f "$SBX_DAEMON_PIDFILE" "$SBX_DAEMON_SOCKET_HOST"
  sbx_note "$SBX_NAME daemon stopped"
  return 0
}

sbx_daemon_ensure() {
  sbx_daemon_ready && return 0
  sbx_daemon_start
}