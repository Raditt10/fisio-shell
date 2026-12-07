# shellcheck shell=bash
# fisio — defaults and user config loading.
# shellcheck disable=SC2034  # variables are used by other modules

fisio::config::defaults() {
  # --- check ---
  : "${FISIO_WARN_CPU:=85}"
  : "${FISIO_WARN_MEM:=85}"
  : "${FISIO_WARN_SWAP:=60}"
  : "${FISIO_WARN_DISK:=90}"
  : "${FISIO_WARN_TEMP:=80}"
  : "${FISIO_WARN_BATTERY:=20}"

  # --- clean ---
  : "${FISIO_JOURNAL_KEEP:=7d}"
  : "${FISIO_NODE_MODULES_DAYS:=30}"

  # --- project ---
  if [[ -z "${FISIO_PROJECT_DIRS+x}" ]]; then
    FISIO_PROJECT_DIRS=(
      "$HOME/projects" "$HOME/Projects" "$HOME/code" "$HOME/dev"
      "$HOME/src" "$HOME/work" "$HOME/Documents" "$HOME/Desktop" "$HOME/go/src"
    )
  elif [[ "$(declare -p FISIO_PROJECT_DIRS 2>/dev/null)" != "declare -a"* ]]; then
    # Accept the string form from the environment: "dir1:dir2"
    # shellcheck disable=SC2128
    local _dirs=$FISIO_PROJECT_DIRS
    IFS=: read -r -a FISIO_PROJECT_DIRS <<<"$_dirs"
  fi
  : "${FISIO_PROJECT_DEPTH:=4}"
  : "${FISIO_EDITOR:=${VISUAL:-${EDITOR:-}}}"

  # --- tidy ---
  : "${FISIO_DOWNLOADS_DIR:=$(fisio::config::downloads_dir)}"
  : "${FISIO_TIDY_MIN_AGE_MIN:=2}"
  : "${FISIO_TIDY_OLD_DAYS:=30}"

  # --- install ---
  : "${FISIO_APPIMAGE_DIR:=$HOME/Applications}"
}

fisio::config::downloads_dir() {
  local d=""
  if fisio::has xdg-user-dir; then d=$(xdg-user-dir DOWNLOAD 2>/dev/null); fi
  [[ -n "$d" && "$d" != "$HOME" && -d "$d" ]] || d="$HOME/Downloads"
  printf '%s' "$d"
}

fisio::config::load() {
  if [[ -f "$FISIO_CONFIG_FILE" ]]; then
    # shellcheck source=/dev/null
    source "$FISIO_CONFIG_FILE"
  fi
  fisio::config::defaults
}

fisio::config::template() {
  cat <<'EOF'
# fisio configuration — this file is sourced as a bash script.
# Remove the '#' to override a default.

# ── check ──────────────────────────────────────────────────────────────
# Warning thresholds (percent / °C)
# FISIO_WARN_CPU=85
# FISIO_WARN_MEM=85
# FISIO_WARN_SWAP=60
# FISIO_WARN_DISK=90
# FISIO_WARN_TEMP=80
# FISIO_WARN_BATTERY=20

# ── clean ──────────────────────────────────────────────────────────────
# Keep journal logs this long (journalctl --vacuum-time format)
# FISIO_JOURNAL_KEEP=7d
# node_modules untouched for N days count as forgotten
# FISIO_NODE_MODULES_DAYS=30

# ── project ────────────────────────────────────────────────────────────
# Folders scanned for projects. Easiest: fisio config project
# FISIO_PROJECT_DIRS=("$HOME/projects" "$HOME/code" "$HOME/go/src")
# Scan depth
# FISIO_PROJECT_DEPTH=4
# Editor for `fisio project --open` (default: $VISUAL / $EDITOR / code)
# FISIO_EDITOR=code

# ── tidy ───────────────────────────────────────────────────────────────
# Folder to tidy
# FISIO_DOWNLOADS_DIR="$HOME/Downloads"
# Skip files younger than N minutes (may still be downloading)
# FISIO_TIDY_MIN_AGE_MIN=2
# Age limit for "old" files in `fisio tidy --old`
# FISIO_TIDY_OLD_DAYS=30

# ── install ────────────────────────────────────────────────────────────
# Where AppImages are stored after install
# FISIO_APPIMAGE_DIR="$HOME/Applications"
EOF
}

# ---------------------------------------------------------------------------
# Project folders: set interactively, not by editing the file.
# ---------------------------------------------------------------------------

# "~/code", "code/", "My\ Projects" → absolute path without a trailing slash.
fisio::config::_abs() {
  local d=$1
  d=${d#[\"\']} d=${d%[\"\']}  # quotes from pasting
  d=${d//\\ / }                # spaces escaped by Tab completion
  # shellcheck disable=SC2088  # literal "~" typed by the user
  [[ "$d" == "~" || "$d" == "~/"* ]] && d="$HOME${d:1}"
  realpath -m -- "$d"
}

# Typed folder doesn't exist: guess what was meant, print an existing path or fail.
#   "media/radit/Data/p" → "/media/radit/Data/p"   (missing leading slash)
#   "/media/Data/p"      → "/media/radit/Data/p"   (one folder skipped, e.g. the username)
fisio::config::_resolve_dir() {
  local in=$1 d cur="" part
  local -a parts m
  d=$(fisio::config::_abs "$in")
  [[ -d "$d" ]] && { printf '%s' "$d"; return 0; }
  [[ "$in" != [/~.]* && -d "/$in" ]] && { realpath -m -- "/$in"; return 0; }
  IFS=/ read -r -a parts <<<"${d#/}"
  for part in "${parts[@]}"; do
    if [[ -d "$cur/$part" ]]; then cur+="/$part"; continue; fi
    m=()
    for d in "$cur"/*/"$part"; do [[ -d "$d" ]] && m+=("$d"); done
    (( ${#m[@]} == 1 )) || return 1  # none, or more than one candidate
    cur=${m[0]}
  done
  printf '%s' "$cur"
}

# fisio::config::set_project_dirs <dir>...
# Replace FISIO_PROJECT_DIRS in the config file. All folders must exist, otherwise
# nothing is saved. Other settings in the file are left untouched.
fisio::config::set_project_dirs() {
  local d q line="FISIO_PROJECT_DIRS=(" tmp
  local -a dirs=()
  local -A seen=()
  for d in "$@"; do
    d=$(fisio::config::_resolve_dir "$d") || {
      fisio::error "Folder does not exist: $(fisio::config::_abs "$d" | sed "s|^$HOME|~|")"
      return 1
    }
    [[ -n "${seen[$d]:-}" ]] && continue
    seen[$d]=1 dirs+=("$d")
    # Store relative to $HOME so the file stays valid if the username changes.
    # shellcheck disable=SC2016  # literal "$HOME" written to the file
    if [[ "$d" == "$HOME" ]]; then q='"$HOME"'
    elif [[ "$d" == "$HOME"/* ]]; then printf -v q '"$HOME"/%q' "${d#"$HOME"/}"
    else printf -v q '%q' "$d"; fi
    line+=" $q"
  done
  (( ${#dirs[@]} )) || { fisio::error "Give at least one project folder."; return 1; }
  line+=" )"

  mkdir -p "$(dirname "$FISIO_CONFIG_FILE")" || return 1
  [[ -f "$FISIO_CONFIG_FILE" ]] || fisio::config::template >"$FISIO_CONFIG_FILE"
  tmp="$FISIO_CONFIG_FILE.tmp.$$"
  # Drop the old value (incl. multi-line arrays), write the new one in the project section.
  LINE=$line awk '
    skip { if (/\)/) skip = 0; next }
    /^[[:space:]]*FISIO_PROJECT_DIRS=/ { if (/=\(/ && !/\)/) skip = 1; next }
    { print }
    !done && /^#[[:space:]]*FISIO_PROJECT_DIRS=/ { print ENVIRON["LINE"]; done = 1 }
    END { if (!done) print ENVIRON["LINE"] }' "$FISIO_CONFIG_FILE" >"$tmp"
  if ! bash -n "$tmp" 2>/dev/null; then
    rm -f -- "$tmp"
    fisio::error "Save failed: result is not valid bash. File left unchanged."
    return 1
  fi
  mv -f -- "$tmp" "$FISIO_CONFIG_FILE"
  FISIO_PROJECT_DIRS=("${dirs[@]}")
}

# fisio config project [DIR...] — without arguments: interactive prompt.
fisio::config::project_dirs_cmd() {
  local -a dirs=("$@")
  local d reply n
  if (( ${#dirs[@]} == 0 )); then
    fisio::is_tty || fisio::die "Needs a terminal. Without one: fisio config project <DIR>..."
    fisio::ui::header "config" "project folders"
    printf '  %sCurrently scanned:%s\n' "$C_GRAY" "$C_RESET"
    for d in "${FISIO_PROJECT_DIRS[@]}"; do
      if [[ -d "$d" ]]; then printf '    %s✔%s %s\n' "$C_GREEN" "$C_RESET" "${d/#$HOME/\~}"
      else printf '    %s○ %s (missing)%s\n' "$C_GRAY" "${d/#$HOME/\~}" "$C_RESET"; fi
    done
    printf '\n  %sWhere are your projects?%s\n' "$C_BOLD" "$C_RESET"
    printf '  %sOne folder per line · Tab to complete · empty line to finish%s\n\n' "$C_GRAY" "$C_RESET"
    while read -e -r -p "  › " reply </dev/tty && [[ -n "$reply" ]]; do
      if d=$(fisio::config::_resolve_dir "$reply"); then
        dirs+=("$d")
        printf '    %s✔ %s%s\n' "$C_GREEN" "${d/#$HOME/\~}" "$C_RESET" >&2
      else
        d=$(fisio::config::_abs "$reply")
        fisio::warn "Folder does not exist: ${d/#$HOME/\~} (skipped)"
        fisio::hint "  Type the start of a path and press Tab, e.g. /media/<Tab>"
      fi
    done
    echo
    (( ${#dirs[@]} )) || { fisio::hint "Nothing changed."; return 0; }
  fi
  fisio::config::set_project_dirs "${dirs[@]}" || return 1
  fisio::ok "Saved to ${FISIO_CONFIG_FILE/#$HOME/\~}"
  for d in "${FISIO_PROJECT_DIRS[@]}"; do printf '    %s›%s %s\n' "$C_TEAL" "$C_RESET" "${d/#$HOME/\~}" >&2; done
  n=$(fisio::ui::spin "Scanning projects…" fisio::project::list_cached 1 | wc -l)
  fisio::ok "Found $n projects. Jump to one with: fp  (or fisio project)"
}
