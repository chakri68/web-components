#!/bin/sh
# get.sh — a tiny, shadcn-style component fetcher.
#
# Components are COPIED into your project (not installed as a dependency).
# Once copied, a component never changes until you re-run this CLI to
# overwrite it (`update`). No package manager, no semver.
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/USER/REPO/main/get.sh | sh -s -- list
#   curl -fsSL .../get.sh | sh -s -- add modal
#   ./get.sh add toast icon-button      # when vendored into your repo
#   ./get.sh update                     # re-fetch everything in the lockfile
#   ./get.sh                            # interactive picker
#
# Pure POSIX sh. The only external programs it relies on are `curl` OR
# `wget` (for fetching) plus the usual coreutils (cat, mkdir, mv, rm).
#
# Environment overrides:
#   REF=v1.2.0           pin a branch / tag / SHA (default: main)
#   COMPONENTS_DIR=...   where files land (default: src/components)
#   FORCE=1              overwrite existing files without prompting
#   GETSH_BASE=/path     fetch from a local directory instead of GitHub
#                        (used for testing; fetch falls back to `cat`)

set -eu

# --------------------------------------------------------------------------
# Config — edit these for your fork.
# --------------------------------------------------------------------------
REPO_USER="${REPO_USER:-chakri68}"
REPO_NAME="${REPO_NAME:-web-components}"
REF="${REF:-main}"
SRC_PREFIX="${SRC_PREFIX:-components/}"
DEST="${COMPONENTS_DIR:-src/components}"
LOCK="${COMPONENTS_LOCK:-.components.lock}"

# Where `install` / `self-update` put the global command.
BIN_NAME="${BIN_NAME:-webc}"
INSTALL_DIR="${INSTALL_DIR:-${HOME:-/usr/local}/.local/bin}"

RAW_BASE="https://raw.githubusercontent.com/${REPO_USER}/${REPO_NAME}/${REF}"
TAB=$(printf '\t')
NL=$(printf '\nx'); NL=${NL%x}   # a single newline character

# --------------------------------------------------------------------------
# Tiny helpers
# --------------------------------------------------------------------------
info() { printf '%s\n' "$*" >&2; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die()  { printf 'error: %s\n' "$*" >&2; exit 1; }

# trim leading/trailing spaces and tabs
trim() {
  t=$1
  while case "$t" in [" ${TAB}"]*) true ;; *) false ;; esac; do t=${t#?}; done
  while case "$t" in *[" ${TAB}"]) true ;; *) false ;; esac; do t=${t%?}; done
  printf '%s' "$t"
}

# in_list NEEDLE "space separated list"
in_list() {
  _needle=$1
  for _x in $2; do
    [ "$_x" = "$_needle" ] && return 0
  done
  return 1
}

# --------------------------------------------------------------------------
# Fetching — curl, wget, or local cat (GETSH_BASE)
# --------------------------------------------------------------------------
if [ -n "${GETSH_BASE:-}" ]; then
  FETCHER=local
elif command -v curl >/dev/null 2>&1; then
  FETCHER=curl
elif command -v wget >/dev/null 2>&1; then
  FETCHER=wget
else
  die "need either curl or wget on PATH"
fi

# fetch REPO_RELATIVE_PATH -> stdout (nonzero on failure)
fetch() {
  _path=$1
  case "$FETCHER" in
    local) cat "${GETSH_BASE%/}/$_path" ;;
    curl)  curl -fsSL "$RAW_BASE/$_path" ;;
    wget)  wget -qO- "$RAW_BASE/$_path" ;;
  esac
}

# --------------------------------------------------------------------------
# Registry (registry.json)
#
# The CLI stays jq-free. registry.json is fetched once, then a small pure-sh
# reader parses it into an internal pipe-delimited cache
# (name|description|files|deps, with files/deps comma-joined) that the rest of
# the script consumes unchanged. The reader assumes the file matches
# registry.schema.json: a `components` array of flat objects, with no `{ } " |`
# characters inside any field value (true for component names, paths and our
# descriptions — and enforced by the schema's patterns).
# --------------------------------------------------------------------------
RAW_JSON="${TMPDIR:-/tmp}/getsh.$$.json"
REGISTRY_FILE="${TMPDIR:-/tmp}/getsh.$$.registry"
cleanup() { rm -f "$RAW_JSON" "$REGISTRY_FILE"; }
trap cleanup EXIT INT TERM

# strip leading whitespace (space, tab, newline) from $1
_lstrip() {
  _t=$1
  while case "$_t" in [" ${TAB}${NL}"]*) true ;; *) false ;; esac; do _t=${_t#?}; done
  printf '%s' "$_t"
}

# json_str OBJ KEY -> the string value of "KEY" within object text OBJ
json_str() {
  _o=$1; _k=$2
  case "$_o" in *"\"$_k\""*) ;; *) return 0 ;; esac
  _v=${_o#*\"$_k\"}
  _v=${_v#*:}
  _v=$(_lstrip "$_v")
  case "$_v" in \"*) ;; *) return 0 ;; esac
  _v=${_v#\"}
  _v=${_v%%\"*}
  printf '%s' "$_v"
}

# json_arr OBJ KEY -> comma-joined string items of array "KEY" within OBJ
json_arr() {
  _o=$1; _k=$2
  case "$_o" in *"\"$_k\""*) ;; *) return 0 ;; esac
  _v=${_o#*\"$_k\"}
  _v=${_v#*:}
  _v=$(_lstrip "$_v")
  case "$_v" in \[*) ;; *) return 0 ;; esac
  _v=${_v#\[}
  _v=${_v%%\]*}
  _out=""
  while case "$_v" in *\"*) true ;; *) false ;; esac; do
    _v=${_v#*\"}
    _tok=${_v%%\"*}
    _v=${_v#*\"}
    if [ -n "$_out" ]; then _out="$_out,$_tok"; else _out=$_tok; fi
  done
  printf '%s' "$_out"
}

# Read registry.json from stdin, emit pipe lines on stdout.
parse_registry() {
  _s=$(cat)
  case "$_s" in
    *'"components"'*) ;;
    *) die "registry.json: missing \"components\" array" ;;
  esac
  _s=${_s#*\"components\"}
  _s=${_s#*\[}
  while :; do
    case "$_s" in *'{'*) ;; *) break ;; esac
    _obj=${_s#*\{}
    _obj=${_obj%%\}*}
    _s=${_s#*\}}
    _name=$(json_str "$_obj" name)
    [ -z "$_name" ] && continue
    printf '%s|%s|%s|%s\n' \
      "$_name" \
      "$(json_str "$_obj" description)" \
      "$(json_arr "$_obj" files)" \
      "$(json_arr "$_obj" deps)"
  done
}

load_registry() {
  if ! fetch registry.json > "$RAW_JSON" 2>/dev/null; then
    die "could not fetch registry.json"
  fi
  parse_registry < "$RAW_JSON" > "$REGISTRY_FILE"
}

# lookup NAME -> sets R_NAME R_DESC R_FILES R_DEPS, returns 0 if found
lookup() {
  _want=$1
  _found=1
  while IFS='|' read -r _f1 _f2 _f3 _f4 _rest || [ -n "$_f1" ]; do
    case "$_f1" in ''|'#'*) continue ;; esac
    _n=$(trim "$_f1")
    [ -z "$_n" ] && continue
    if [ "$_n" = "$_want" ]; then
      R_NAME=$_n
      R_DESC=$(trim "$_f2")
      R_FILES=$(trim "$_f3")
      R_DEPS=$(trim "$_f4")
      _found=0
      break
    fi
  done < "$REGISTRY_FILE"
  return $_found
}

# --------------------------------------------------------------------------
# Dependency resolution (deps-first, no dupes, cycle-safe)
# --------------------------------------------------------------------------
RESOLVED=""
VISITING=""

# `local` is used here so recursive frames don't clobber each other's
# state. It is not strictly POSIX, but dash/ash/busybox all support it
# and `dash -n` parses it fine — and this is the one place recursion
# makes shared globals genuinely unsafe.
resolve() {
  local name deps dep oldifs
  name=$1
  if in_list "$name" "$RESOLVED"; then return 0; fi
  if in_list "$name" "$VISITING"; then
    warn "circular dependency detected at '$name' — skipping"
    return 0
  fi
  if ! lookup "$name"; then
    warn "unknown component: $name"
    return 0
  fi
  deps=$R_DEPS
  VISITING="$VISITING $name"
  oldifs=$IFS
  IFS=','
  for dep in $deps; do
    IFS=$oldifs
    dep=$(trim "$dep")
    [ -n "$dep" ] && resolve "$dep"
    IFS=','
  done
  IFS=$oldifs
  RESOLVED="$RESOLVED $name"
  return 0
}

# --------------------------------------------------------------------------
# Interactive confirm — reads from /dev/tty, never aborts under set -eu.
# (No `exec 3</dev/tty`: a failed exec redirect is fatal in dash.)
# --------------------------------------------------------------------------
confirm() {
  _msg=$1
  { printf '%s [y/N] ' "$_msg" >/dev/tty; } 2>/dev/null || printf '%s [y/N] ' "$_msg" >&2
  _reply=$( { read -r _a </dev/tty && printf '%s' "$_a"; } 2>/dev/null || true )
  case "$_reply" in
    [yY]|[yY][eE][sS]) return 0 ;;
    *) return 1 ;;
  esac
}

# --------------------------------------------------------------------------
# Lockfile  (.components.lock, one `name|ref` per line)
# --------------------------------------------------------------------------
record_lock() {
  _name=$1
  _new="$_name|$REF"
  _tmp="$LOCK.$$.tmp"
  : > "$_tmp"
  _replaced=1
  if [ -f "$LOCK" ]; then
    while IFS= read -r _line || [ -n "$_line" ]; do
      [ -z "$_line" ] && continue
      _e=${_line%%|*}
      if [ "$_e" = "$_name" ]; then
        printf '%s\n' "$_new" >> "$_tmp"
        _replaced=0
      else
        printf '%s\n' "$_line" >> "$_tmp"
      fi
    done < "$LOCK"
  fi
  [ "$_replaced" = 0 ] || printf '%s\n' "$_new" >> "$_tmp"
  mv "$_tmp" "$LOCK"
}

# --------------------------------------------------------------------------
# Copy one component's files into DEST
# --------------------------------------------------------------------------
fetch_file() {
  _src=$1
  _rel=$_src
  case "$_src" in
    "$SRC_PREFIX"*) _rel=${_src#"$SRC_PREFIX"} ;;
  esac
  _dest="$DEST/$_rel"
  _destdir=${_dest%/*}

  if [ -f "$_dest" ] && [ "${FORCE:-0}" != "1" ]; then
    if ! confirm "overwrite $_dest?"; then
      info "  skipped $_dest"
      return 0
    fi
  fi

  mkdir -p "$_destdir"
  _tmp="$_dest.$$.tmp"
  if fetch "$_src" > "$_tmp" 2>/dev/null; then
    mv "$_tmp" "$_dest"
    info "  wrote   $_dest"
  else
    rm -f "$_tmp"
    warn "failed to fetch $_src"
    return 1
  fi
}

copy_component() {
  _name=$1
  if ! lookup "$_name"; then
    warn "unknown component: $_name"
    return 1
  fi
  info "$_name — $R_DESC"
  _files=$R_FILES
  _oldifs=$IFS
  IFS=','
  for _f in $_files; do
    IFS=$_oldifs
    _f=$(trim "$_f")
    [ -n "$_f" ] && fetch_file "$_f" || true
    IFS=','
  done
  IFS=$_oldifs
  record_lock "$_name"
}

# --------------------------------------------------------------------------
# Self-install / self-update
#
# `install` fetches get.sh from the repo and drops it at INSTALL_DIR/BIN_NAME
# as a global command. `self-update` (alias `upgrade`) does the same thing,
# overwriting the script that's running so you always track the GitHub copy.
# --------------------------------------------------------------------------
write_cli() {
  _target=$1
  _dir=${_target%/*}
  mkdir -p "$_dir"
  _tmp="$_target.$$.tmp"
  if fetch get.sh > "$_tmp" 2>/dev/null; then
    chmod +x "$_tmp" 2>/dev/null || true
    mv "$_tmp" "$_target"
  else
    rm -f "$_tmp"
    die "could not fetch get.sh"
  fi
}

path_hint() {
  case ":${PATH:-}:" in
    *":$INSTALL_DIR:"*) : ;;
    *)
      info ""
      info "note: $INSTALL_DIR is not on your PATH. Add it (then restart your shell):"
      info "  export PATH=\"$INSTALL_DIR:\$PATH\""
      ;;
  esac
}

cmd_install() {
  _target="$INSTALL_DIR/$BIN_NAME"
  write_cli "$_target"
  info "installed '$BIN_NAME' -> $_target  (ref: $REF)"
  path_hint
  info ""
  info "now run:  $BIN_NAME list"
  info "later:    $BIN_NAME self-update    # pull the newest CLI from GitHub"
}

cmd_self_update() {
  # Overwrite the running script in place when we can tell where it lives;
  # otherwise fall back to the standard install location.
  case "$0" in
    */*) if [ -f "$0" ]; then _target=$0; else _target="$INSTALL_DIR/$BIN_NAME"; fi ;;
    *)   _target="$INSTALL_DIR/$BIN_NAME" ;;
  esac
  write_cli "$_target"
  info "updated CLI -> $_target  (ref: $REF)"
}

# --------------------------------------------------------------------------
# Commands
# --------------------------------------------------------------------------
cmd_list() {
  load_registry
  while IFS='|' read -r _f1 _f2 _rest || [ -n "$_f1" ]; do
    case "$_f1" in ''|'#'*) continue ;; esac
    _n=$(trim "$_f1")
    [ -z "$_n" ] && continue
    printf '  %-16s %s\n' "$_n" "$(trim "$_f2")"
  done < "$REGISTRY_FILE"
}

cmd_add() {
  load_registry
  RESOLVED=""
  VISITING=""
  for _arg in "$@"; do
    resolve "$_arg"
  done
  if [ -z "$(trim "$RESOLVED")" ]; then
    warn "nothing to add"
    return 0
  fi
  for _name in $RESOLVED; do
    copy_component "$_name" || true
  done
  info "done — recorded in $LOCK"
}

cmd_update() {
  load_registry
  if [ ! -f "$LOCK" ]; then
    warn "no $LOCK found — nothing to update"
    return 0
  fi
  FORCE=1
  _names=""
  while IFS='|' read -r _ln _ref || [ -n "$_ln" ]; do
    [ -z "$_ln" ] && continue
    _names="$_names $_ln"
  done < "$LOCK"
  if [ -z "$(trim "$_names")" ]; then
    warn "$LOCK is empty — nothing to update"
    return 0
  fi
  for _n in $_names; do
    copy_component "$_n" || true
  done
  info "done — updated to ref '$REF'"
}

cmd_pick() {
  load_registry
  _names=""
  _i=0
  while IFS='|' read -r _f1 _f2 _rest || [ -n "$_f1" ]; do
    case "$_f1" in ''|'#'*) continue ;; esac
    _n=$(trim "$_f1")
    [ -z "$_n" ] && continue
    _i=$((_i + 1))
    _names="$_names $_n"
    printf '  %2d) %-16s %s\n' "$_i" "$_n" "$(trim "$_f2")" >&2
  done < "$REGISTRY_FILE"
  if [ "$_i" -eq 0 ]; then
    warn "registry is empty"
    return 0
  fi
  { printf 'Select components (numbers, space-separated): ' >/dev/tty; } 2>/dev/null \
    || printf 'Select components (numbers, space-separated): ' >&2
  _reply=$( { read -r _line </dev/tty && printf '%s' "$_line"; } 2>/dev/null || true )
  if [ -z "$(trim "$_reply")" ]; then
    info "nothing selected"
    return 0
  fi
  _chosen=""
  for _num in $_reply; do
    _j=0
    for _nm in $_names; do
      _j=$((_j + 1))
      [ "$_j" = "$_num" ] && _chosen="$_chosen $_nm"
    done
  done
  if [ -z "$(trim "$_chosen")" ]; then
    warn "no valid selection"
    return 0
  fi
  # shellcheck disable=SC2086
  cmd_add $_chosen
}

usage() {
  cat >&2 <<EOF
$BIN_NAME — copy web components into your project

Setup:
  install                  install this CLI globally as '$BIN_NAME'
  self-update              re-fetch the CLI from GitHub (alias: upgrade)

Usage:
  $BIN_NAME list              list available components
  $BIN_NAME add <name>...     add components (dependencies first)
  $BIN_NAME update            re-fetch every component in $LOCK
  $BIN_NAME                   interactive picker (same as: $BIN_NAME pick)

Environment:
  REF=<branch|tag|sha>     pin the fetched version (default: main)
  COMPONENTS_DIR=<dir>     destination (default: src/components)
  FORCE=1                  overwrite without prompting
  INSTALL_DIR=<dir>        where 'install' puts $BIN_NAME (default: \$HOME/.local/bin)
EOF
}

# --------------------------------------------------------------------------
# Entry point
# --------------------------------------------------------------------------
_cmd=${1:-pick}
case "$_cmd" in
  install)                cmd_install ;;
  self-update|upgrade)    cmd_self_update ;;
  list)                   cmd_list ;;
  add)                    shift; [ "$#" -ge 1 ] || die "usage: $BIN_NAME add <name>..."; cmd_add "$@" ;;
  update)                 cmd_update ;;
  pick|"")                cmd_pick ;;
  -h|--help|help)         usage ;;
  *)                      warn "unknown command: $_cmd"; usage; exit 1 ;;
esac
