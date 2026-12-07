# shellcheck shell=bash
# fisio install — install downloaded installers (.deb, .rpm, .AppImage, flatpak, snap, Arch).

fisio::install::help() {
  cat <<EOF
${C_BOLD}fisio install${C_RESET} — install apps from files you downloaded

Looks for installers in ${FISIO_DOWNLOADS_DIR/#$HOME/\~} (and its Installers/ subfolder from
${C_BOLD}fisio tidy${C_RESET}), then installs each one the right way for its format:

  ${C_TEAL}.deb${C_RESET}            apt install ./file.deb  (pulls in dependencies)
  ${C_TEAL}.rpm${C_RESET}            dnf / zypper, or alien on Ubuntu/Debian
  ${C_TEAL}.pkg.tar.zst${C_RESET}    pacman -U  (Arch, Manjaro, EndeavourOS)
  ${C_TEAL}.AppImage${C_RESET}       moved to ${FISIO_APPIMAGE_DIR/#$HOME/\~}, made executable,
                  and added to the app menu with its icon
  ${C_TEAL}.flatpakref${C_RESET}     flatpak install --from
  ${C_TEAL}.flatpak${C_RESET}        flatpak install --bundle
  ${C_TEAL}.snap${C_RESET}           snap install --dangerous (adds --classic when needed)

${C_BOLD}USAGE${C_RESET}
  fisio install              Pick an installer from a list (newest first)
  fisio install <FILE>...    Install specific files
  fisio install --list       Only list the installers found

${C_BOLD}OPTIONS${C_RESET}
  -l, --list                 List installers without installing
  -n, --dry-run              Only show the commands that would run
  -y, --yes                  Skip confirmations (sudo still asks for your password)
  -h, --help                 Show this help

${C_BOLD}EXAMPLES${C_RESET}
  fisio install
  fisio install ~/Downloads/code_1.96_amd64.deb
  fisio install Obsidian-1.7.7.AppImage
EOF
}

# Installer kind from the file name; fails if it is not an installer.
fisio::install::kind() {
  case "${1,,}" in
    *.deb) echo deb ;;
    *.rpm) echo rpm ;;
    *.pkg.tar.zst | *.pkg.tar.xz) echo arch ;;
    *.appimage) echo appimage ;;
    *.flatpakref) echo flatpakref ;;
    *.flatpak) echo flatpak ;;
    *.snap) echo snap ;;
    *) return 1 ;;
  esac
}

# Installers in Downloads, newest first, one path per line.
# Installer/ is the folder name older fisio versions sorted into.
fisio::install::find() {
  local d=$FISIO_DOWNLOADS_DIR
  find "$d" "$d/Installers" "$d/Installer" -maxdepth 1 -type f \( -iname '*.deb' -o -iname '*.rpm' \
    -o -name '*.pkg.tar.zst' -o -name '*.pkg.tar.xz' -o -iname '*.appimage' \
    -o -iname '*.flatpakref' -o -iname '*.flatpak' -o -iname '*.snap' \) \
    -printf '%T@\t%p\n' 2>/dev/null | sort -rn | cut -f2-
}

# Install command for one file, printed one argument per line.
# Fails (with a message) when this system cannot install that format.
fisio::install::command() {
  local f=$1 kind
  kind=$(fisio::install::kind "$f") || { fisio::error "Not a known installer: ${f##*/}"; return 1; }
  case "$kind" in
    deb)
      fisio::has apt-get || { fisio::error ".deb needs apt (Ubuntu, Debian, Mint, Pop!_OS)."; return 1; }
      printf '%s\n' sudo apt-get install -y "$f" ;;
    rpm)
      if fisio::has dnf; then printf '%s\n' sudo dnf install -y "$f"
      elif fisio::has zypper; then printf '%s\n' sudo zypper --non-interactive install "$f"
      elif fisio::has alien; then printf '%s\n' sudo alien -i --scripts "$f"
      elif fisio::has apt-get; then
        fisio::error ".rpm is a Fedora/openSUSE format. On this system it must be converted with alien first."
        fisio::hint "  Install alien: sudo apt install alien — or look for a .deb / Flatpak of this app."
        return 1
      else fisio::error ".rpm needs dnf, zypper, or alien."; return 1; fi ;;
    arch)
      fisio::has pacman || { fisio::error "${f##*/} is an Arch Linux package; it needs pacman."; return 1; }
      printf '%s\n' sudo pacman -U --noconfirm "$f" ;;
    flatpakref | flatpak)
      fisio::has flatpak || { fisio::error "Flatpak is not installed. Install it: sudo apt install flatpak"; return 1; }
      if [[ "$kind" == flatpakref ]]; then printf '%s\n' flatpak install -y --from "$f"
      else printf '%s\n' flatpak install -y --bundle "$f"; fi ;;
    snap)
      fisio::has snap || { fisio::error "snapd is not installed. Install it: sudo apt install snapd"; return 1; }
      local -a cmd=(sudo snap install --dangerous)
      # A local snap cannot ask the store; read confinement from its metadata.
      snap info --verbose "$f" 2>/dev/null | grep -q '^confinement:[[:space:]]*classic' && cmd+=(--classic)
      printf '%s\n' "${cmd[@]}" "$f" ;;
    appimage) printf '%s\n' fisio::install::appimage "$f" ;;
  esac
}

# File name safe for paths and the Exec line: "My App 1.2.AppImage" → "My-App-1.2.AppImage"
fisio::install::_safe_name() {
  local n=${1//[^A-Za-z0-9._-]/-}
  printf '%s' "${n%.[Aa]pp[Ii]mage}.AppImage"
}

# Rewrite the AppImage's .desktop file to point at the installed AppImage.
fisio::install::_desktop_entry() {
  local src=$1 app=$2 icon=$3
  awk -v exe="\"$app\"" -v icon="$icon" '
    /^\[Desktop Entry\]/ { print; print "X-Fisio-AppImage=" substr(exe, 2, length(exe) - 2); next }
    /^X-Fisio-AppImage=/ { next }
    /^Exec=/ { sub(/^Exec=[^ ]*/, "Exec=" exe) }
    /^TryExec=/ { next }
    /^Icon=/ && icon != "" { $0 = "Icon=" icon }
    /^X-AppImage-/ { next }
    { print }' "$src"
}

# .AppImage → ~/Applications, chmod +x, menu entry + icon.
fisio::install::appimage() {
  local f=$1 name stem dest tmp desk icon_src icon="" apps
  apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
  name=$(fisio::install::_safe_name "${f##*/}")
  stem=${name%.AppImage}
  dest="$FISIO_APPIMAGE_DIR/$name"

  # .ikon is the existing on-disk icon folder; menu entries already point into it.
  mkdir -p "$FISIO_APPIMAGE_DIR" "$apps" "$FISIO_APPIMAGE_DIR/.ikon" || return 1
  if [[ "$(realpath -- "$f")" != "$(realpath -m -- "$dest")" ]]; then
    mv -f -- "$f" "$dest" || return 1
  fi
  chmod +x -- "$dest" || return 1

  # Extract the .desktop file and icon from the AppImage (no FUSE needed).
  tmp=$(mktemp -d)
  (cd "$tmp" && "$dest" --appimage-extract '*.desktop' && "$dest" --appimage-extract '.DirIcon') >/dev/null 2>&1
  desk=$(find "$tmp/squashfs-root" -maxdepth 1 -name '*.desktop' -print -quit 2>/dev/null)
  icon_src="$tmp/squashfs-root/.DirIcon"
  if [[ -L "$icon_src" ]]; then  # .DirIcon is usually a symlink to an icon inside the image
    (cd "$tmp" && "$dest" --appimage-extract "$(readlink "$icon_src")") >/dev/null 2>&1
    icon_src=$(realpath -q -- "$icon_src")
  fi
  # Name the entry after the bundled .desktop so a new version replaces the old one.
  local id=$stem old
  [[ -n "$desk" ]] && id=$(basename -- "$desk" .desktop)
  if [[ -f "$icon_src" ]]; then
    local ext=png
    head -c 256 -- "$icon_src" | grep -qi '<svg\|<?xml' && ext=svg
    icon="$FISIO_APPIMAGE_DIR/.ikon/$id.$ext"
    cp -f -- "$icon_src" "$icon"
  fi

  local entry="$apps/fisio-$id.desktop"
  old=$(sed -n 's/^X-Fisio-AppImage=//p' "$entry" 2>/dev/null | head -1)
  if [[ -n "$old" && "$old" != "$dest" && -f "$old" ]]; then
    fisio::trash "$old" && fisio::info "Moved the old version (${old##*/}) to Trash."
  fi
  if [[ -n "$desk" ]]; then
    fisio::install::_desktop_entry "$desk" "$dest" "$icon" >"$entry"
  else
    printf '[Desktop Entry]\nX-Fisio-AppImage=%s\nType=Application\nName=%s\nExec="%s" %%U\nIcon=%s\nCategories=Utility;\nTerminal=false\n' \
      "$dest" "${stem//-/ }" "$dest" "${icon:-application-x-executable}" >"$entry"
  fi
  rm -rf -- "$tmp"
  chmod +x -- "$entry"
  fisio::has update-desktop-database && update-desktop-database -q "$apps" 2>/dev/null
  INSTALL_APP_NAME=$(sed -n 's/^Name=//p' "$entry" | head -1)
  INSTALL_APP_PATH=$dest

  # Type 2 AppImages need libfuse2 to run; say so before the user gets confused.
  if ! ldconfig -p 2>/dev/null | grep -q 'libfuse\.so\.2'; then
    fisio::warn "libfuse2 is not installed; some AppImages will not run without it."
    fisio::hint "  Install it: sudo apt install libfuse2t64   (Ubuntu 22.04: libfuse2)"
  fi
}

fisio::install::_label() {
  case "$1" in
    deb) printf '%s' "Debian/Ubuntu package" ;;
    rpm) printf '%s' "Fedora/openSUSE package" ;;
    arch) printf '%s' "Arch Linux package" ;;
    appimage) printf '%s' "AppImage (portable)" ;;
    flatpakref) printf '%s' "Flatpak (reference)" ;;
    flatpak) printf '%s' "Flatpak (bundle)" ;;
    snap) printf '%s' "Snap" ;;
  esac
}

# Name and version from package metadata, when the tool is available.
fisio::install::_meta() {
  local f=$1
  # shellcheck disable=SC2016  # ${Package} is dpkg-deb format, not a bash variable
  case "$(fisio::install::kind "$f")" in
    deb) fisio::has dpkg-deb && dpkg-deb -W --showformat='${Package} ${Version}' -- "$f" 2>/dev/null ;;
    rpm) fisio::has rpm && rpm -qp --qf '%{NAME} %{VERSION}' -- "$f" 2>/dev/null ;;
    flatpakref) sed -n 's/^Title=//p' "$f" 2>/dev/null | head -1 ;;
  esac
}

fisio::install::one() {
  local f=$1 kind meta now age
  local -a cmd=()
  [[ -f "$f" ]] || { fisio::error "File not found: $f"; return 1; }
  f=$(realpath -- "$f")
  kind=$(fisio::install::kind "$f") || { fisio::error "Not a known installer: ${f##*/}"; return 1; }
  mapfile -t cmd < <(fisio::install::command "$f") && (( ${#cmd[@]} )) || return 1

  meta=$(fisio::install::_meta "$f")
  now=$(date +%s)
  age=$(fisio::duration $((now - $(stat -c %Y -- "$f"))))
  printf '  %s%s%s\n' "$C_BOLD" "${f##*/}" "$C_RESET"
  printf '  %s%s · %s · downloaded %s ago%s\n' "$C_GRAY" "$(fisio::install::_label "$kind")" \
    "$(fisio::human_bytes "$(stat -c %s -- "$f")")" "$age" "$C_RESET"
  [[ -n "$meta" ]] && printf '  %s%s%s\n' "$C_GRAY" "$meta" "$C_RESET"
  if [[ "${cmd[0]}" == fisio::* ]]; then
    printf '  %s› move to %s, add an app menu entry%s\n\n' "$C_TEAL" "${FISIO_APPIMAGE_DIR/#$HOME/\~}" "$C_RESET"
  else
    printf '  %s› %s%s\n\n' "$C_TEAL" "${cmd[*]/#$HOME/\~}" "$C_RESET"
  fi

  (( ${I_DRY:-0} )) && return 0
  fisio::confirm "Install now?" y || { fisio::info "Cancelled."; return 0; }
  if [[ "${cmd[0]}" == sudo ]] && ! fisio::is_tty && [[ "$(id -u)" != 0 ]]; then
    fisio::error "Needs sudo and a terminal to enter your password."; return 1
  fi
  [[ "$(id -u)" == 0 && "${cmd[0]}" == sudo ]] && cmd=("${cmd[@]:1}")

  INSTALL_APP_NAME="" INSTALL_APP_PATH=""
  if ! "${cmd[@]}"; then
    echo
    fisio::error "Install failed (see the messages above). The file was not changed."
    return 1
  fi
  echo
  if [[ "$kind" == appimage ]]; then
    fisio::ok "${INSTALL_APP_NAME:-The app} is installed and in your app menu."
    fisio::hint "  File: ${INSTALL_APP_PATH/#$HOME/\~}"
    return 0
  fi
  fisio::ok "Installed.${meta:+ Look for \"${meta%% *}\" in your app menu.}"
  if fisio::confirm "Move the installer to Trash?" n; then
    fisio::trash "$f" && fisio::ok "Moved the installer to Trash."
  fi
}

fisio::install::list_items() {
  local f kind now name
  now=$(date +%s)
  while IFS= read -r f; do
    kind=$(fisio::install::kind "$f") || continue
    name=${f##*/}
    (( ${#name} > 46 )) && name="${name:0:45}…"
    printf '%-11s %-46s %9s  %s\t%s\n' "$kind" "$name" \
      "$(fisio::human_bytes "$(stat -c %s -- "$f")")" "$(fisio::duration $((now - $(stat -c %Y -- "$f"))))" "$f"
  done < <(fisio::install::find)
}

fisio::cmd::install() {
  local list=0
  local -a files=()
  I_DRY=0
  while (( $# )); do
    case "$1" in
      -l | --list) list=1 ;;
      -n | --dry-run) I_DRY=1 ;;
      -h | --help) fisio::install::help; return ;;
      -*) fisio::die "Unknown option: $1 (see 'fisio install --help')" ;;
      *)
        # Bare file name: look in Downloads.
        if [[ ! -e "$1" && "$1" != */* ]]; then
          local g
          for g in "$FISIO_DOWNLOADS_DIR/$1" "$FISIO_DOWNLOADS_DIR/Installers/$1" "$FISIO_DOWNLOADS_DIR/Installer/$1"; do
            [[ -e "$g" ]] && { set -- "$g" "${@:2}"; break; }
          done
        fi
        files+=("$1") ;;
    esac
    shift
  done

  fisio::ui::header "install" "${FISIO_DOWNLOADS_DIR/#$HOME/\~}"

  if (( ${#files[@]} == 0 )); then
    local -a items=()
    mapfile -t items < <(fisio::install::list_items)
    if (( ${#items[@]} == 0 )); then
      fisio::ok "No installers in your Downloads folder."
      fisio::hint "Known formats: .deb .rpm .pkg.tar.zst .AppImage .flatpak .flatpakref .snap"
      echo
      return 0
    fi
    if (( list )) || ! fisio::is_tty; then
      local it
      for it in "${items[@]}"; do printf '  %s›%s %s\n' "$C_TEAL" "$C_RESET" "${it%%$'\t'*}"; done
      echo
      return 0
    fi
    local pick
    pick=$(fisio::ui::choose "Which one to install?" -- "${items[@]}") || { fisio::info "Cancelled."; return 0; }
    files=("$pick")
    echo
  fi

  local f rc=0
  for f in "${files[@]}"; do
    fisio::install::one "$f" || rc=1
    echo
  done
  return "$rc"
}
