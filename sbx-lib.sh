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
  local envvar=SBX_BIN_OVERRIDE
  case $SBX_NAME in
    qoder) envvar=QODER_BIN;; claude) envvar=CLAUDE_BIN;; codebuddy) envvar=CODEBUDDY_BIN;;
  esac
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

sbx_run() {
  local -a cli_args=()
  local ws_mode=auto ws_dir="$PWD" ws_ro=0 keep_cwd=0 shell_mode=0 dry_run=0 no_net=0 install_mode=0
  local state_dir="${SBX_STATE_DIR:-}"
  local -a extra_rw=() raw_bind_src=() raw_bind_dest=() hides=() shows=() env_add=() sys_extra=()
  local force_bin="${SBX_FORCE_BIN:-}"
  local -a sysro=(/usr /etc /opt)
  if declare -p SBX_SYS_EXTRA >/dev/null 2>&1 && ((${#SBX_SYS_EXTRA[@]})); then
    sysro+=("${SBX_SYS_EXTRA[@]}")
  fi
  local -a mask=()
  if declare -p SBX_MASK >/dev/null 2>&1 && ((${#SBX_MASK[@]})); then
    mask=("${SBX_MASK[@]}")
  else
    mask=(.ssh .gnupg .aws)
  fi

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
  local -a sysro_all=("${sysro[@]}" "${sys_extra[@]}")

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

  local -a b=(bwrap
    --unshare-user --unshare-pid --unshare-ipc --unshare-uts
    --die-with-parent --new-session
    --clearenv
  )
  [[ $no_net == 1 ]] && b+=(--unshare-net)

  # --- minimal read-only system view -------------------------------------
  local -a mounted_prefixes=()
  local s is_extra d
  for s in "${sysro_all[@]}"; do
    s=$(sbx_expand "$s"); is_extra=0
    for d in "${sys_extra[@]}"; do [[ $(sbx_expand "$d") == "$s" ]] && is_extra=1; done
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
    local rc; rc=$(readlink -f /etc/resolv.conf)
    if [[ -n $rc && -e $rc && $rc != /etc/* ]]; then
      b+=(--ro-bind "$rc" "$rc" --ro-bind "$rc" /etc/resolv.conf)
    fi
  fi

  # --- private sandbox home at /sbxhome ----------------------------------
  b+=(--bind "$sbxhome_host" /sbxhome)
  mounted_prefixes+=(/sbxhome)

  sbx_visible() { local p=$1 pre; for pre in "${mounted_prefixes[@]}"; do
    [[ $p == "$pre" || $p == "$pre"/* ]] && return 0; done; return 1; }

  # whitelisted host paths -> matching relative spots under /sbxhome
  local entry p rel dest
  for entry in "${SBX_RW[@]}" "${extra_rw[@]}"; do
    p=$(sbx_expand "$entry")
    if [[ $p == "$HOME" || $p == "$HOME"/* ]]; then
      rel="${p#"$HOME"/}"; [[ $rel == "$p" ]] && rel="."
      dest="/sbxhome/$rel"; mkdir -p "$(dirname "$sbxhome_host/$rel")" 2>/dev/null || true
      if [[ -n $state_dir ]]; then
        # isolated mode: state lives in --state-dir, real home dirs stay untouched
        mkdir -p "$sbxhome_host/$rel" 2>/dev/null || true
      elif [[ -d $p ]]; then mkdir -p "$sbxhome_host/$rel" 2>/dev/null || true; b+=(--bind "$p" "$dest")
      elif [[ -f $p ]]; then touch "$sbxhome_host/$rel" 2>/dev/null || mkdir -p "$sbxhome_host/$rel" 2>/dev/null || true; b+=(--bind "$p" "$dest")
      else mkdir -p "$sbxhome_host/$rel" 2>/dev/null || true; fi   # absent: plain dir inside overlay
    else
      if [[ -d $p ]]; then b+=(--bind "$p" "$p"); mounted_prefixes+=("$p")
      else sbx_note "warning: skipping --allow-write $entry (missing or not a directory)"; fi
    fi
  done

  # --show: un-mask a default-masked entry and expose a real path read-only
  local m
  for entry in "${shows[@]}"; do
    p=$(sbx_expand "$entry")
    [[ $p == "$HOME"/* && -e $p ]] || { sbx_note "warning: --show $entry not in \$HOME or missing"; continue; }
    rel="${p#"$HOME"/}"
    for m in "${!mask[@]}"; do [[ ${mask[$m]} == "$rel" ]] && unset 'mask[m]'; done
    mkdir -p "$(dirname "$sbxhome_host/$rel")" 2>/dev/null || true
    if [[ -d $p ]]; then mkdir -p "$sbxhome_host/$rel" 2>/dev/null || true
    else touch "$sbxhome_host/$rel" 2>/dev/null || true; fi
    b+=(--ro-bind "$p" "$p" --ro-bind "$p" "/sbxhome/$rel")
    [[ -d $p ]] && mounted_prefixes+=("$p")
  done
  # --hide: mask with tmpfs (dirs) or an empty file (files)
  for entry in "${hides[@]}"; do
    p=$(sbx_expand "$entry")
    if [[ ! -e $p ]]; then sbx_note "warning: --hide $entry does not exist; ignored"; continue; fi
    if sbx_visible "$p"; then
      if [[ -f $p ]]; then b+=(--ro-bind /dev/null "$p"); else b+=(--tmpfs "$p"); fi
    else
      sbx_note "warning: --hide $entry is not visible in the sandbox; ignored"
      continue
    fi
    if [[ $p == "$HOME"/* ]]; then rel="${p#"$HOME"/}"; mkdir -p "$(dirname "$sbxhome_host/$rel")" 2>/dev/null || true
      if [[ -f $p ]]; then touch "$sbxhome_host/$rel" 2>/dev/null || true; b+=(--ro-bind /dev/null "/sbxhome/$rel")
      else mkdir -p "$sbxhome_host/$rel" 2>/dev/null || true; b+=(--tmpfs "/sbxhome/$rel"); fi
    fi
  done
  # default masks: only relevant when the home region is actually exposed
  for m in "${mask[@]}"; do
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
  local i
  for i in "${!raw_bind_src[@]}"; do
    local src dest2; src=$(sbx_expand "${raw_bind_src[$i]}")
    dest2="${raw_bind_dest[$i]}"; [[ $dest2 == "${raw_bind_src[$i]}" || -z $dest2 ]] && dest2="$src" || dest2=$(sbx_expand "$dest2")
    b+=(--bind "$src" "$dest2"); mounted_prefixes+=("$dest2")
  done

  # --- workspace ---------------------------------------------------------
  if [[ $ws_mode != off ]]; then
    local ws_abs; ws_abs=$(sbx_expand "$ws_dir")
    local -a wsopts=(--bind); [[ $ws_ro == 1 ]] && wsopts=(--ro-bind)
    b+=("${wsopts[@]}" "$ws_abs" /workspace)
    mounted_prefixes+=(/workspace)
    [[ $ws_abs != /workspace ]] && { b+=("${wsopts[@]}" "$ws_abs" "$ws_abs"); mounted_prefixes+=("$ws_abs"); }
  fi

  # --- executable path inside the sandbox --------------------------------
  local sbx_exec="$sbx_bin"
  if [[ $shell_mode == 0 && $install_mode == 0 ]]; then
    rel=""
    if [[ $sbx_bin == "$sbxhome_host"/* ]]; then
      rel="${sbx_bin#"$sbxhome_host"/}"
    elif [[ $sbx_bin == "$HOME"/* ]]; then
      rel="${sbx_bin#"$HOME"/}"
    fi
    if [[ -n $rel && -x "$sbxhome_host/$rel" ]]; then sbx_exec="/sbxhome/$rel"; fi
    if [[ $sbx_exec == "$sbx_bin" ]] && ! sbx_visible "$sbx_bin"; then
      b+=(--ro-bind "$sbx_bin" "$sbx_bin")   # self-contained binary (e.g. /qoderbin)
    fi
  fi

  # --- environment -------------------------------------------------------
  local -a keep=(USER LOGNAME TERM COLORTERM LANG PAGER EDITOR SHELL DISPLAY WAYLAND_DISPLAY
    http_proxy https_proxy no_proxy HTTP_PROXY HTTPS_PROXY NO_PROXY)
  keep+=(ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL ANTHROPIC_MODEL
    CLAUDE_CODE_OAUTH_TOKEN CLAUDE_CODE_USE_BEDROCK AWS_BEARER_TOKEN_BEDROCK CODEBUDDY_API_KEY)
  [[ ${#SBX_ENV[@]} -gt 0 ]] && keep+=("${SBX_ENV[@]}")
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
  for entry in "${env_add[@]}"; do
    if [[ $entry == *=* ]]; then b+=(--setenv "${entry%%=*}" "${entry#*=}")
    else v="$entry"; [[ -n ${!v+set} ]] && b+=(--setenv "$v" "${!v}"); fi
  done

  if [[ $ws_mode == off ]]; then
    # The host cwd is not visible in the sandbox in this mode.
    b+=(--chdir /sbxhome)
  elif [[ $keep_cwd == 1 ]]; then
    b+=(--chdir "$PWD")
  else
    b+=(--chdir /workspace)
  fi

  if [[ $install_mode == 1 ]]; then
    if declare -p SBX_INSTALL_ARGV >/dev/null 2>&1 && ((${#SBX_INSTALL_ARGV[@]})); then
      b+=(-- "${SBX_INSTALL_ARGV[@]}")
    else
      b+=(-- /bin/bash -c "$SBX_INSTALL_CMD")
    fi
  elif [[ $shell_mode == 1 ]]; then
    b+=(-- "${SHELL:-/bin/bash}" -i)
  else
    b+=(-- "$sbx_exec" "${cli_args[@]}")
  fi

  if [[ $dry_run == 1 ]]; then
    printf '%q ' "${b[@]}"; printf '\n'
    return 0
  fi
  "${b[@]}"
}