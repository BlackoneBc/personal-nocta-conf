#!/usr/bin/env bash
# =============================================================================
#  Noctalia v5 setup for CachyOS/Arch + KDE Plasma/KWin.
#  Detects the system, installs Noctalia, applies its configuration,
#  and configures Plasma autostart.
#
#  Usage:  bash setup.sh          interactive menu
#          bash setup.sh status   inspect system/configuration
#          bash setup.sh export   export current config and package lists
#          bash setup.sh install  install Noctalia
#          bash setup.sh apply    apply configuration and themes
#          bash setup.sh fresh    complete first-time setup
#  This script also works from fish; it runs under Bash.
# =============================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF="$REPO_DIR/config"
XDG_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
CFG_DIR="$XDG_CONFIG/noctalia"          # handgeschriebene *.toml
STATE_DIR="$XDG_STATE/noctalia"         # GUI settings: settings.toml
AUTOSTART="$XDG_CONFIG/autostart/noctalia.desktop"
META="$CONF/meta.env"
TS="$(date +%Y%m%d-%H%M%S)"
DOCS_INSTALL="https://docs.noctalia.dev/noctalia/getting-started/installation/"
AUTO_MODE=0

C_G=$'\e[32m'; C_Y=$'\e[33m'; C_R=$'\e[31m'; C_B=$'\e[1m'; C_0=$'\e[0m'
log()  { printf '%s==>%s %s\n' "$C_G" "$C_0" "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '%s!!%s  %s\n' "$C_Y" "$C_0" "$*" >&2; }
die()  { printf '%sError:%s %s\n' "$C_R" "$C_0" "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

ask() {  # ask "Frage" "default"
  if [[ $AUTO_MODE == 1 ]]; then printf '%s' "${2:-}"; return 0; fi
  local ans=""
  read -r -p "$1${2:+ [$2]}: " ans </dev/tty || true
  printf '%s' "${ans:-${2:-}}"
}
yesno() { local a; a="$(ask "$1 (j/n)" "${2:-j}")"; [[ $a =~ ^[jJyY] ]]; }

# ---------------------------------------------------------------- Erkennung --
DISTRO_ID=unknown; FAMILY=other; DESKTOP="${XDG_CURRENT_DESKTOP:-unknown}"; SESSION="${XDG_SESSION_TYPE:-unknown}"

detect_system() {
  if [[ -r /etc/os-release ]]; then
    DISTRO_ID="$(. /etc/os-release; echo "${ID:-unknown}")"
    local like; like="$(. /etc/os-release; echo "${ID_LIKE:-}")"
    case " $DISTRO_ID $like " in
      *" arch "*|*" cachyos "*|*" endeavouros "*|*" manjaro "*) FAMILY=arch ;;
      *" fedora "*) FAMILY=fedora ;;
      *" suse "*|*opensuse*) FAMILY=suse ;;
      *" nixos "*) FAMILY=nixos ;;
      *" debian "*|*" ubuntu "*) FAMILY=debian ;;
      *) FAMILY=other ;;
    esac
  fi
}
is_kde() { [[ ${DESKTOP,,} == *kde* ]]; }

pkg_ver() { if have pacman; then pacman -Q "$1" 2>/dev/null || true; fi; }

export_package_lists() {
  local package_dir="$CONF/packages"
  mkdir -p "$package_dir"
  pacman -Qqen | sort -u > "$package_dir/pacman-native.txt"
  pacman -Qqem | sort -u > "$package_dir/aur.txt"
  pacman -Qqe | sort -u > "$package_dir/pacman-explicit.txt"
  pacman -Qq > "$package_dir/pacman-all.txt"
  if have flatpak; then
    flatpak list --app --columns=application | sort -u > "$package_dir/flatpak.txt"
  else
    : > "$package_dir/flatpak.txt"
  fi
  {
    find "$HOME" -type f \( -iname '*.AppImage' -o -iname '*.appimage' \) -printf '%p\n' 2>/dev/null
  } | sort -u > "$package_dir/appimage.txt"
  info "Package lists saved: $package_dir"
}

export_kde_config() {
  local kde_dir="$CONF/kde"
  mkdir -p "$kde_dir/config" "$kde_dir/local-share" "$kde_dir/autostart" "$kde_dir/user-config"

  find "$XDG_CONFIG" -mindepth 1 -maxdepth 1 -type f -print0 2>/dev/null |
    while IFS= read -r -d '' file; do
      case "$(basename "$file")" in
        kde*|KDE*|kwin*|KWin*|kglobal*|kxkb*|kcminput*|khotkey*|kaccess*|kactivity*|kded*|ksmserver*|ksplash*|kiorc|breezerc|dolphin*|konsole*|plasma*|Plasma*|kscreen*|systemsettings*|powermanagement*|touchpad*|baloorc|katerc|kate*|gtk*|user-dirs*)
          cp -a "$file" "$kde_dir/config/"
          ;;
      esac
    done

  if [[ -d "$XDG_CONFIG/autostart" ]]; then
    cp -a "$XDG_CONFIG/autostart/." "$kde_dir/autostart/"
  fi

  if [[ -d "$HOME/.local/share/kscreen" ]]; then
    mkdir -p "$kde_dir/local-share/kscreen"
    cp -a "$HOME/.local/share/kscreen/." "$kde_dir/local-share/kscreen/"
  fi
  if [[ -d "$HOME/.local/share/konsole" ]]; then
    mkdir -p "$kde_dir/local-share/konsole"
    cp -a "$HOME/.local/share/konsole/." "$kde_dir/local-share/konsole/"
  fi

  if [[ -d "$HOME/.config/fish" ]]; then
    mkdir -p "$kde_dir/user-config/fish"
    cp -a "$HOME/.config/fish/." "$kde_dir/user-config/fish/"
  fi
  if [[ -d "$HOME/.config/systemd/user" ]]; then
    mkdir -p "$kde_dir/user-config/systemd"
    cp -a "$HOME/.config/systemd/user/." "$kde_dir/user-config/systemd/"
  fi

  info "KDE, monitor, autostart, shell and user-service settings saved: $kde_dir"
}

restore_package_lists() {
  local package_dir="$CONF/packages"
  local -a native=() aur=() flatpaks=()

  if [[ ! -s $package_dir/pacman-native.txt || ! -s $package_dir/aur.txt || ! -s $package_dir/flatpak.txt ]]; then
    warn "Package inventory is missing or incomplete; only the base applications will be installed. Run setup.sh export on the existing system and commit the generated lists."
  fi

  if [[ -s $package_dir/pacman-native.txt ]]; then
    while IFS= read -r package; do
      [[ -n $package ]] || continue
      if pacman -Si "$package" >/dev/null 2>&1; then
        native+=("$package")
      else
        warn "Package not found in the enabled repositories: $package"
      fi
    done < "$package_dir/pacman-native.txt"
    ((${#native[@]} == 0)) || sudo pacman -S --needed --noconfirm "${native[@]}"
  fi

  if [[ -s $package_dir/aur.txt ]]; then
    mapfile -t aur < "$package_dir/aur.txt"
    ((${#aur[@]} == 0)) || paru -S --needed --noconfirm "${aur[@]}"
  fi

  if [[ -s $package_dir/flatpak.txt ]]; then
    mapfile -t flatpaks < "$package_dir/flatpak.txt"
    ((${#flatpaks[@]} == 0)) || flatpak install --user --noninteractive flathub "${flatpaks[@]}"
  fi

  if [[ -s $package_dir/appimage.txt ]]; then
    warn "AppImage paths were recorded, but binaries are not copied by the package export:"
    sed 's/^/    /' "$package_dir/appimage.txt"
  fi
}

apply_bibata_cursor() {
  if [[ $FAMILY == arch ]]; then
    if pacman -Si bibata-cursor-theme-bin >/dev/null 2>&1; then
      sudo pacman -S --needed --noconfirm bibata-cursor-theme-bin
    elif pacman -Si bibata-cursor-theme >/dev/null 2>&1; then
      sudo pacman -S --needed --noconfirm bibata-cursor-theme
    elif have paru; then
      paru -S --needed --noconfirm bibata-cursor-theme-bin
    else
      die "Bibata Cursor Theme was not found in the repositories or AUR."
    fi
  fi

  mkdir -p "$XDG_CONFIG"
  kwriteconfig6 --file kcminputrc --group Mouse --key cursorTheme 'Bibata-Modern-Classic'
  kwriteconfig6 --file kcminputrc --group Mouse --key cursorSize 24
  kwriteconfig6 --file kcminputrc --group 'KDE' --key LookAndFeelPackage ''

  if command -v plasma-apply-cursortheme >/dev/null 2>&1; then
    plasma-apply-cursortheme Bibata-Modern-Classic
  fi

  if [[ -d "$HOME/.icons/Bibata-Modern-Classic" ]]; then
    ln -sfn "$HOME/.icons/Bibata-Modern-Classic" "$HOME/.icons/default"
  fi

  info "Cursor configured: Bibata-Modern-Classic, size 24"
}

enable_multilib() {
  if ! grep -q '^\[multilib\]' /etc/pacman.conf; then
    if grep -q '^#\[multilib\]' /etc/pacman.conf; then
      sudo sed -i '/^#\[multilib\]/,/^#Include = \/etc\/pacman.d\/mirrorlist/s/^#//' /etc/pacman.conf
    else
      printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' |
        sudo tee -a /etc/pacman.conf >/dev/null
    fi
  fi
  grep -q '^\[multilib\]' /etc/pacman.conf ||
    die "Could not enable the multilib repository."
}

install_aur_helpers() {
  if ! have paru; then
    local build_dir
    build_dir="$(mktemp -d)"
    git clone --depth 1 https://aur.archlinux.org/paru.git "$build_dir/paru"
    if pacman -Q rustup >/dev/null 2>&1; then
      have rustup || die "The rustup package is installed, but the rustup command is unavailable."
      if ! rustup toolchain list | grep -q '^stable-'; then
        rustup toolchain install stable --profile minimal
      fi
      (cd "$build_dir/paru" && RUSTUP_TOOLCHAIN=stable makepkg -si --noconfirm)
    else
      (cd "$build_dir/paru" && makepkg -si --noconfirm)
    fi
    rm -rf "$build_dir"
  fi

  if ! have yay; then
    paru -S --needed --noconfirm yay
  fi
}

do_fresh_install() {
  detect_system
  [[ $FAMILY == arch ]] || die "Automatic first-time setup is supported only on Arch-based systems."
  [[ $EUID -ne 0 ]] || die "Run this installer as a regular user; it will request sudo when needed."
  AUTO_MODE=1

  log "Updating the system"
  sudo -v
  sudo pacman -Syu --noconfirm

  log "Enabling multilib and installing base tools and applications"
  enable_multilib
  local -a base_packages=(
    base-devel curl git git-lfs go kconfig python flatpak firefox steam sudo
  )
  if pacman -Q rustup >/dev/null 2>&1; then
    info "Detected rustup; skipping the conflicting rust package."
  else
    base_packages+=(rust)
  fi
  sudo pacman -Syu --needed --noconfirm "${base_packages[@]}"
  flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo

  log "Installing paru and yay"
  install_aur_helpers
  paru -S --needed --noconfirm discord

  log "Restoring exported application lists"
  restore_package_lists

  log "Installing Noctalia, themes, and personal configuration"
  do_install
  do_apply
}

render() {
  local status=0
  grep -rIlF "__HOME__" "$1" 2>/dev/null | xargs -r sed -i "s|__HOME__|$HOME|g" || status=$?
  if ((status == 1)); then return 0; fi
  return "$status"
}

templatize() {
  local status=0
  grep -rIlF -- "$HOME" "$1" 2>/dev/null | xargs -r sed -i "s|$HOME|__HOME__|g" || status=$?
  if ((status == 1)); then return 0; fi
  return "$status"
}

copy_tree() {  # copy_tree src dst
  rm -rf "$2"; mkdir -p "$2"; cp -a "$1"/. "$2"/
}

install_path() {  # install_path src dst  (Backup + Kopie + Pfade einsetzen)
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  if [[ -e $dst || -L $dst ]]; then mv "$dst" "$dst.bak-$TS"; info "Backup: $dst.bak-$TS"; fi
  cp -a "$src" "$dst"; render "$dst"; info "Applied: $dst"
}

WALL_DIR="$HOME/Wallpaper"
WALL_FILE="$WALL_DIR/wallpaper.jpg"
WALLPAPER_LIBRARY="$WALL_DIR/catppuccin-mocha"
WALLPAPER_URL="https://raw.githubusercontent.com/BlackoneBc/walls-catppuccin-mocha/master/dark-waves.jpg"

# Build a raw URL from the git remote (override with NOCTALIA_RAW_BASE).
raw_url() {
  if [[ -n ${NOCTALIA_RAW_BASE:-} ]]; then echo "${NOCTALIA_RAW_BASE%/}/$1"; return 0; fi
  have git || return 0
  local remote slug branch
  remote="$(git -C "$REPO_DIR" remote get-url origin 2>/dev/null)" || return 0
  slug="$(sed -E 's#^(git@github\.com:|ssh://git@github\.com/|https?://github\.com/)##; s#\.git$##' <<<"$remote")"
  [[ $slug =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || return 0
  branch="$(git -C "$REPO_DIR" symbolic-ref --short HEAD 2>/dev/null)" || branch=""
  [[ -n $branch ]] || branch=main
  echo "https://raw.githubusercontent.com/$slug/$branch/$1"
}

clone_wallpaper_library() {
  mkdir -p "$WALL_DIR"
  if ! have git-lfs; then
    sudo pacman -S --needed --noconfirm git-lfs
  fi

  if [[ -d "$WALLPAPER_LIBRARY/.git" ]]; then
    git -C "$WALLPAPER_LIBRARY" lfs install --local &&
      git -C "$WALLPAPER_LIBRARY" lfs pull ||
      die "Could not download the wallpaper library's Git LFS files."
    info "Wallpaper library ready: $WALLPAPER_LIBRARY"
    return 0
  fi
  [[ ! -e "$WALLPAPER_LIBRARY" ]] ||
    die "Wallpaper library path exists but is not a git checkout: $WALLPAPER_LIBRARY"

  local tmp
  tmp="$(mktemp -d)"
  if ! git clone --depth 1 https://github.com/BlackoneBc/walls-catppuccin-mocha.git "$tmp/catppuccin-mocha"; then
    rm -rf -- "$tmp"
    die "Could not clone the Catppuccin wallpaper library."
  fi
  if ! git -C "$tmp/catppuccin-mocha" lfs install --local ||
    ! git -C "$tmp/catppuccin-mocha" lfs pull; then
    rm -rf -- "$tmp"
    die "Could not download the wallpaper library's Git LFS files."
  fi
  mv "$tmp/catppuccin-mocha" "$WALLPAPER_LIBRARY"
  rmdir "$tmp"
  info "Wallpaper library cloned to: $WALLPAPER_LIBRARY"
}

# Download dark-waves to ~/Wallpaper/wallpaper.jpg on a fresh setup.
fetch_wallpaper() {
  mkdir -p "$WALL_DIR"
  if [[ -s "$WALL_DIR/.current-wallpaper" ]]; then
    local selected_ext
    read -r selected_ext < "$WALL_DIR/.current-wallpaper"
    [[ -f "$WALL_DIR/wallpaper.$selected_ext" ]] ||
      die "The selected wallpaper is missing: $WALL_DIR/wallpaper.$selected_ext"
    info "Keeping selected wallpaper: $WALL_DIR/wallpaper.$selected_ext"
    return 0
  fi
  [[ -f $WALL_FILE ]] && { info "Keeping existing wallpaper: $WALL_FILE"; return 0; }
  if [[ -f "$WALLPAPER_LIBRARY/dark-waves.jpg" ]]; then
    install -m 0644 "$WALLPAPER_LIBRARY/dark-waves.jpg" "$WALL_FILE"
    info "Saved wallpaper: $WALL_FILE"
    return 0
  fi
  have curl || die "curl is required to download the wallpaper."
  local tmp; tmp="$(mktemp "$WALL_DIR/.wallpaper.jpg.XXXXXX")"
  if ! curl -fsSL --retry 3 "$WALLPAPER_URL" -o "$tmp" || [[ ! -s $tmp ]]; then
    rm -f "$tmp"
    die "Could not download the wallpaper: $WALLPAPER_URL"
  fi
  install -m 0644 "$tmp" "$WALL_FILE"
  rm -f "$tmp"
  info "Saved wallpaper: $WALL_FILE"
}

# Remove monitor/device bindings and pinned apps when explicitly requested.
portabilize() {
  local f="$1" tmp; tmp="$(mktemp)"
  awk '
    function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
    /^[ \t]*\[/ && !inarr {
      cur = trim($0)
      skip = (cur ~ /^\[(desktop_widgets|lockscreen_widgets)/ || cur ~ /^\[wallpaper\.monitor/ || cur ~ /^\[battery\.device/)
    }
    skip { next }
    inarr { if ($0 ~ /^[ \t]*\][ \t]*$/) inarr = 0; next }
    cur == "[shell.launcher]" && $0 ~ /^[ \t]*pinned[ \t]*=/ {
      print "    pinned = [ ]"
      if ($0 !~ /\]/) inarr = 1
      next
    }
    $0 ~ /^[ \t]*monitors[ \t]*=/ { next }
    cur == "[wallpaper]" && $0 ~ /^[ \t]*directory[ \t]*=/ { print "directory = \"__HOME__/Wallpaper\""; next }
    (cur == "[wallpaper.default]" || cur == "[wallpaper.last]") && $0 ~ /^[ \t]*path[ \t]*=/ { print "    path = \"__HOME__/Wallpaper/wallpaper.jpg\""; next }
    { print }
  ' "$f" > "$tmp"
  cat -s "$tmp" > "$f"; rm -f "$tmp"
}

validate_cfg() {
  have noctalia || return 0
  if timeout 15 noctalia config validate "$1" >/dev/null 2>&1; then info "Configuration validated: $1"
  else warn "Configuration validation reported an issue (or the command is unavailable). Check manually: noctalia config validate $1"; fi
}

# ------------------------------------------------------------------- Status --
do_status() {
  detect_system
  log "System status"
  info "Distribution:  $DISTRO_ID (family: $FAMILY)"
  info "Desktop:       $DESKTOP  | Session: $SESSION"
  info "Noctalia v5:   $(pkg_ver noctalia | grep . || echo 'not installed through pacman')"
  local v4; v4="$( { pkg_ver noctalia-shell; pkg_ver noctalia-qs; } | grep . || true)"
  [[ -n $v4 ]] && info "Noctalia v4:   $(echo $v4) (legacy version; can remain installed)"
  info "Running:       $(pgrep -x noctalia >/dev/null 2>&1 && echo yes || echo no)"
  info "Wallpaper:     $([[ -f $WALL_FILE ]] && echo "$WALL_FILE" || echo 'not downloaded')"
  info "Autostart:     $([[ -f $AUTOSTART ]] && echo "$AUTOSTART" || echo 'not configured')"
  log "Current configuration"
  info "GUI settings:  $([[ -f $STATE_DIR/settings.toml ]] && echo "$STATE_DIR/settings.toml" || echo 'settings.toml not found')"
  local f; for f in "$CFG_DIR"/*.toml; do [[ -f $f ]] && info "Custom config: $f"; done
  log "Repository configuration"
  find "$CONF" -type f ! -name .gitkeep 2>/dev/null | sed "s|$CONF/|    |" || true
  return 0
}

# ------------------------------------------------------------------- Export --
do_export() {
  detect_system
  export_package_lists
  export_kde_config
  [[ -f $STATE_DIR/settings.toml ]] || die "No $STATE_DIR/settings.toml found. Change a Noctalia setting first to create it."
  log "Exporting Noctalia configuration"
  mkdir -p "$CONF/state" "$CONF/user"
  cp -a "$STATE_DIR/settings.toml" "$CONF/state/settings.toml"
  info "GUI settings -> config/state/settings.toml"

  # Offer to copy the current wallpaper into the repository.
  local wp; wp="$(awk '/^[ \t]*\[wallpaper\.default\]/{f=1;next} /^[ \t]*\[/{f=0} f && /path[ \t]*=/{gsub(/^[^"]*"|"[ \t]*$/,"");print;exit}' "$CONF/state/settings.toml")"
  if [[ -f $wp && ${wp,,} =~ \.jpe?g$ ]]; then
    yesno "Copy the current wallpaper ($wp) into the repository as Wallpaper.jpg?" j && { cp -a "$wp" "$REPO_DIR/Wallpaper.jpg"; info "Wallpaper -> Wallpaper.jpg"; }
  elif [[ -n $wp ]]; then
    warn "Wallpaper '$wp' is not a JPEG or does not exist. Add a JPEG named Wallpaper.jpg to the repository manually."
  fi
  mkdir -p "$CONF/reference"
  cp -a "$CONF/state/settings.toml" "$CONF/reference/settings.original.toml"
  info "Personal configuration copied unchanged; snapshot: config/reference/settings.original.toml"

  local f n=0
  for f in "$CFG_DIR"/*.toml; do
    [[ -f $f ]] && { cp -a "$f" "$CONF/user/"; info "Custom config -> config/user/$(basename "$f")"; n=$((n+1)); }
  done
  (( n )) || info "No custom *.toml files found in $CFG_DIR (GUI settings only)."

  if [[ -d $STATE_DIR/plugins ]] && [[ -n "$(ls -A "$STATE_DIR/plugins" 2>/dev/null)" ]]; then
    info "Plugins found: $(ls "$STATE_DIR/plugins" | tr '\n' ' ')"
    if yesno "Copy the installed plugin files into the repository?" j; then
      copy_tree "$STATE_DIR/plugins" "$CONF/state/plugins"; info "Plugins -> config/state/plugins"
    fi
  fi

  templatize "$CONF"
  cat > "$META" <<META_EOF
# Automatically generated by setup.sh
EXPORTED_AT="$(date -Iseconds)"
EXPORT_HOST="$(hostname)"
DISTRO_ID="$DISTRO_ID"
FAMILY="$FAMILY"
DESKTOP="$DESKTOP"
NOCTALIA_PKG="$(pkg_ver noctalia)"
META_EOF

  log "Privacy check before pushing to GitHub"
  grep -rniE '^[[:space:]]*(api_?key|token|secret|password|passwd|latitude|longitude|lat|lon|city|address)[[:space:]]*=' \
    "$CONF" --include='*.toml' 2>/dev/null | head -n 15 | sed 's/^/    /' \
    && warn "Review the lines above." || info "No obvious sensitive values found (location is set to auto_locate)."

  echo
  info "Export complete. Review the changes, then commit and push them to GitHub."
}

# ------------------------------------------------------------------ Install --
do_install() {
  detect_system
  if have noctalia; then
    info "Noctalia is already installed ($(pkg_ver noctalia | grep . || echo 'not managed by pacman'))."
    yesno "Reinstall or upgrade it anyway?" n || return 0
  fi
  log "Installing Noctalia v5 (distribution: $DISTRO_ID / $FAMILY)"
  case "$FAMILY" in
    arch)
      if pacman -Si noctalia >/dev/null 2>&1; then
        sudo pacman -S --needed --noconfirm noctalia
      else
        local helper=""; have paru && helper=paru; have yay && helper=${helper:-yay}
        [[ -n $helper ]] || die "Package 'noctalia' is not in the repositories and no AUR helper (yay/paru) is installed."
        warn "Package is not in the repositories; installing the development package noctalia-git from AUR."
        "$helper" -S --needed --noconfirm noctalia-git
      fi ;;
    fedora)
      warn "Documentation suggests the lionheartp/Hyprland COPR and its noctalia-git package."
      yesno "Enable the COPR and install Noctalia?" j || return 0
      sudo dnf copr enable lionheartp/Hyprland
      sudo dnf install noctalia-git ;;
    *)
      warn "No automatic installation method for $DISTRO_ID. See: $DOCS_INSTALL"
      return 0 ;;
  esac
  [[ -n "$(pkg_ver noctalia-shell)" ]] && info "Noctalia v4 (noctalia-shell) remains installed but will not start automatically."
  info "pacman lists optional dependencies above (for example, dependencies for individual widgets)."
}

# -------------------------------------------------------------------- Apply --
add_autostart() {
  if [[ -f $AUTOSTART ]]; then info "Autostart already exists: $AUTOSTART"; return; fi
  mkdir -p "$(dirname "$AUTOSTART")"
  cat > "$AUTOSTART" <<'DESK'
[Desktop Entry]
Type=Application
Name=Noctalia
Comment=Noctalia Shell
Exec=noctalia
DESK
  info "Created autostart entry: $AUTOSTART"
}

kwin_notes() {
  cat <<'NOTE'
    KDE/KWin limitations (per Noctalia documentation). These configuration features are unavailable or limited under KWin:
      - Bar-Widgets "clipboard", "screenshot", "keyboard_layout" (fehlende Wayland-Protokolle)
      - Noctalia night light (use Plasma Night Color), Screen Time, and blur
      - Taskbar/Dock run through a KWin script and may be less stable
NOTE
}

disable_plasmashell() {
  if ! is_kde; then
    return 0
  fi

  systemctl --user mask --now plasma-plasmashell.service
  systemctl --user is-enabled --quiet plasma-plasmashell.service &&
    die "plasmashell is still enabled; the user service was not masked."
  info "Masked and stopped plasma-plasmashell.service for this user. KWin and KDE settings remain installed."
}

install_wallpaper() {
  local tmp
  tmp="$(mktemp)"
  cat > "$tmp" <<'WALLPAPERUPDATE'
#!/usr/bin/env bash
set -euo pipefail

wallpaper_dir="$HOME/Wallpaper"
library="$wallpaper_dir/catppuccin-mocha"
current_ext_file="$wallpaper_dir/.current-wallpaper"
noctalia_state="${XDG_STATE_HOME:-$HOME/.local/state}/noctalia/settings.toml"
grub_theme="/boot/grub/themes/tela"
sddm_theme="/usr/share/sddm/themes/silent"

die() { printf 'Error: %s\n' "$*" >&2; exit 1; }

active_ext=jpg
if [[ -s "$current_ext_file" ]]; then
  read -r active_ext < "$current_ext_file"
fi
case "$active_ext" in
  jpg|png) ;;
  *) die "Invalid active wallpaper format in $current_ext_file" ;;
esac
active_image="$wallpaper_dir/wallpaper.$active_ext"

sync_wallpaper() {
  [[ -f "$active_image" ]] || die "Active wallpaper not found: $active_image"

  if [[ -f "$noctalia_state" ]]; then
    python3 - "$noctalia_state" "$wallpaper_dir" "$active_image" <<'PY'
import re
import sys
from pathlib import Path

config = Path(sys.argv[1])
wallpaper_dir = sys.argv[2]
wallpaper_file = sys.argv[3]
section = ""
output = []

for line in config.read_text().splitlines():
    header = re.match(r"^\s*(\[{1,2}.*\]{1,2})\s*$", line)
    if header:
        section = header.group(1).strip()

    key = re.match(r"^(\s*)([\w-]+)\s*=\s*.*$", line)
    if key and section == "[wallpaper]" and key.group(2) == "directory":
        line = f'{key.group(1)}directory = "{wallpaper_dir}"'
    elif (
        key
        and key.group(2) == "path"
        and (
            section in ("[wallpaper.default]", "[wallpaper.last]")
            or section.startswith("[wallpaper.monitors.")
        )
    ):
        line = f'{key.group(1)}path = "{wallpaper_file}"'
    output.append(line)

config.write_text("\n".join(output) + "\n")
PY
    echo "Updated Noctalia wallpaper."
  fi

  if [[ -d "$sddm_theme" ]]; then
    sudo mkdir -p "$sddm_theme/backgrounds"
    for ext in jpg png; do
      [[ $ext == "$active_ext" ]] || sudo rm -f "$sddm_theme/backgrounds/wallpaper.$ext"
    done
    sudo install -m 0644 "$active_image" "$sddm_theme/backgrounds/wallpaper.$active_ext"

    theme_conf="$sddm_theme/theme.conf"
    if [[ -f "$theme_conf" ]]; then
      sudo sed -i \
        -e "s/^background[[:space:]]*=.*/background = wallpaper.$active_ext/" \
        -e 's/^use-background-color[[:space:]]*=.*/use-background-color = false/' \
        "$theme_conf"
      sudo python3 - "$theme_conf" "wallpaper.$active_ext" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
background = sys.argv[2]
section = ""
output = []
for line in path.read_text().splitlines():
    stripped = line.strip()
    if stripped.startswith("[") and stripped.endswith("]"):
        section = stripped
    if (
        section in ("[LockScreen]", "[LoginScreen]", "[General]")
        and "=" in stripped
        and stripped.split("=", 1)[0].strip() == "background"
    ):
        indent = line[: len(line) - len(line.lstrip())]
        line = f'{indent}background = "{background}"'
    elif section in ("[LockScreen]", "[LoginScreen]") and stripped.startswith("use-background-color") and "=" in stripped:
        indent = line[: len(line) - len(line.lstrip())]
        line = f"{indent}use-background-color = false"
    output.append(line)
path.write_text("\n".join(output) + "\n")
PY
    fi
    echo "Updated SilentSDDM wallpaper."
  fi

  if [[ -d "$grub_theme" ]]; then
    local grub_wallpaper_tmp
    grub_wallpaper_tmp="$(mktemp --suffix=.jpg)"
    if command -v magick >/dev/null 2>&1; then
      magick "$active_image" -auto-orient -resize '2560x1440^' -gravity center -extent 2560x1440 "$grub_wallpaper_tmp"
    elif command -v convert >/dev/null 2>&1; then
      convert "$active_image" -auto-orient -resize '2560x1440^' -gravity center -extent 2560x1440 "$grub_wallpaper_tmp"
    else
      rm -f "$grub_wallpaper_tmp"
      die "ImageMagick is required to prepare the GRUB wallpaper."
    fi
    sudo install -m 0644 "$grub_wallpaper_tmp" "$grub_theme/background.jpg"
    rm -f "$grub_wallpaper_tmp"

    if command -v update-grub >/dev/null 2>&1; then
      sudo update-grub
    elif command -v grub-mkconfig >/dev/null 2>&1; then
      cfg="/boot/grub/grub.cfg"
      sudo grub-mkconfig -o "$cfg"
    else
      die "Could not regenerate GRUB configuration: grub-mkconfig/update-grub is missing."
    fi
    echo "Updated GRUB theme wallpaper."
  fi

  echo "Wallpaper update complete: $active_image"
}

list_wallpapers() {
  [[ -d "$library" ]] || die "Wallpaper library not found: $library"
  if (($#)); then
    find "$library" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) -printf '%f\n' |
      sort -fu | grep -iF -- "$1" || true
  else
    find "$library" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \) -printf '%f\n' |
      sort -fu
  fi
}

set_wallpaper() {
  local selection="${1:-}" pattern ext target_ext
  [[ -n $selection ]] || die "Usage: wallpaper set <image-name>"
  [[ $selection =~ ^[[:alnum:]_.\ -]+$ ]] || die "Use an image filename without directories or shell patterns."
  [[ -d "$library" ]] || die "Wallpaper library not found: $library"

  case "${selection,,}" in
    *.jpg|*.jpeg|*.png) pattern="$selection" ;;
    *) pattern="${selection}.jpg" ;;
  esac
  local -a matches=()
  if [[ ${selection,,} == *.jpg || ${selection,,} == *.jpeg || ${selection,,} == *.png ]]; then
    mapfile -d '' -t matches < <(find "$library" -type f -iname "$pattern" -print0)
  else
    mapfile -d '' -t matches < <(
      find "$library" -type f \( \
        -iname "${selection}.jpg" -o -iname "${selection}.jpeg" -o -iname "${selection}.png" \
      \) -print0
    )
  fi
  ((${#matches[@]} > 0)) || die "No matching JPG/PNG wallpaper found: $selection"
  if ((${#matches[@]} > 1)); then
    printf 'More than one wallpaper matches "%s":\n' "$selection" >&2
    printf '  %s\n' "${matches[@]##*/}" >&2
    die "Use the complete image filename."
  fi

  ext="${matches[0]##*.}"
  case "${ext,,}" in
    jpg|jpeg) target_ext=jpg ;;
    png) target_ext=png ;;
    *) die "Unsupported image format: $ext" ;;
  esac
  install -m 0644 "${matches[0]}" "$wallpaper_dir/wallpaper.$target_ext"
  for ext in jpg png; do
    [[ $ext == "$target_ext" ]] || rm -f "$wallpaper_dir/wallpaper.$ext"
  done
  printf '%s\n' "$target_ext" > "$current_ext_file.tmp"
  mv "$current_ext_file.tmp" "$current_ext_file"
  active_ext="$target_ext"
  active_image="$wallpaper_dir/wallpaper.$active_ext"
  sync_wallpaper
}

case "${1:-update}" in
  update)
    (($# <= 1)) || die "Usage: wallpaper update"
    sync_wallpaper ;;
  list)
    (($# <= 2)) || die "Usage: wallpaper list [search]"
    list_wallpapers "${2:-}" ;;
  set)
    (($# == 2)) || die "Usage: wallpaper set <image-name>"
    set_wallpaper "$2" ;;
  *)
    die "Usage: wallpaper {update|list [search]|set <image-name>}" ;;
esac
WALLPAPERUPDATE

  sudo install -m 0755 "$tmp" /usr/local/bin/wallpaper
  rm -f "$tmp"
  info "Installed commands: wallpaper list, wallpaper set <image-name>, wallpaper update"
}

install_visual_themes() {
  [[ $FAMILY == arch ]] || die "Automatic SilentSDDM/GRUB setup is supported only on Arch-based systems."
  have git || die "git is required to download the themes."
  have kwriteconfig6 || die "kwriteconfig6 is missing; cannot safely configure SDDM."
  [[ -f /etc/default/grub ]] || die "/etc/default/grub is missing; cannot install the GRUB theme."
  have grub-mkconfig || die "grub-mkconfig is missing; cannot activate the GRUB theme."
  [[ -f /boot/grub/grub.cfg ]] ||
    die "No existing GRUB configuration at /boot/grub/grub.cfg. Select GRUB as the bootloader in the CachyOS installer, then rerun setup."

  local tmp sddm_dir grub_dir sddm_conf
  tmp="$(mktemp -d)"
  sddm_dir="/usr/share/sddm/themes/silent"
  grub_dir="/boot/grub/themes/tela"
  sddm_conf="/etc/sddm.conf"

  sudo pacman -S --needed --noconfirm sddm qt6-svg qt6-virtualkeyboard qt6-multimedia-ffmpeg qt6-imageformats grub imagemagick
  git clone --depth 1 https://github.com/uiriansan/SilentSDDM.git "$tmp/SilentSDDM"
  git clone --depth 1 https://github.com/vinceliuice/grub2-themes.git "$tmp/grub2-themes"

  if [[ -d $sddm_dir ]]; then
    sudo cp -a "$sddm_dir" "$sddm_dir.bak-$TS"
  fi
  sudo install -d "$sddm_dir"
  tar -C "$tmp/SilentSDDM" --exclude=.git -cf - . | sudo tar -C "$sddm_dir" -xf -
  sudo install -m 0644 "$tmp/SilentSDDM/configs/catppuccin-mocha.conf" "$sddm_dir/theme.conf"
  sudo install -d /usr/share/fonts/silent-sddm
  sudo cp -a "$tmp/SilentSDDM/fonts/redhat" "$tmp/SilentSDDM/fonts/redhat-vf" /usr/share/fonts/silent-sddm/

  if [[ -f $sddm_conf ]]; then
    sudo cp -a "$sddm_conf" "$sddm_conf.bak-$TS"
  fi
  sudo kwriteconfig6 --file "$sddm_conf" --group General --key InputMethod qtvirtualkeyboard
  sudo kwriteconfig6 --file "$sddm_conf" --group General --key GreeterEnvironment \
    "QML2_IMPORT_PATH=$sddm_dir/components/,QT_IM_MODULE=qtvirtualkeyboard"
  sudo kwriteconfig6 --file "$sddm_conf" --group Theme --key Current silent
  sudo mkdir -p /etc/sddm.conf.d
  cat <<'SDDM_CONF' | sudo tee /etc/sddm.conf.d/99-personal.conf >/dev/null
[General]
DisplayServer=x11

[Theme]
Current=silent

[X11]
DisplayCommand=/usr/local/bin/sddm-display-setup
SDDM_CONF
  sudo install -m 0755 "$REPO_DIR/scripts/sddm-display-setup.py" /usr/local/bin/sddm-display-setup
  sudo kwriteconfig6 --file "$sddm_conf" --group X11 --key DisplayCommand /usr/local/bin/sddm-display-setup
  if [[ -L /etc/systemd/system/display-manager.service ]]; then
    local current_dm
    current_dm="$(basename "$(readlink -f /etc/systemd/system/display-manager.service)")"
    if [[ $current_dm != sddm.service ]]; then
      info "Replacing the current display manager ($current_dm) with SDDM."
      sudo systemctl disable "$current_dm"
    fi
  fi
  sudo systemctl enable sddm.service

  local theme_assets="$tmp/grub-theme"
  local active_wallpaper="$WALL_FILE"
  mkdir -p "$theme_assets"
  if [[ -s "$WALL_DIR/.current-wallpaper" ]]; then
    local active_ext
    read -r active_ext < "$WALL_DIR/.current-wallpaper"
    [[ $active_ext == jpg || $active_ext == png ]] || die "Invalid active wallpaper format: $active_ext"
    active_wallpaper="$WALL_DIR/wallpaper.$active_ext"
  fi
  [[ -f $active_wallpaper ]] || die "Active wallpaper not found: $active_wallpaper"
  cp -a "$tmp/grub2-themes/common/"*.pf2 "$theme_assets/"
  cp "$tmp/grub2-themes/config/theme-2k.txt" "$theme_assets/theme.txt"
  cp -a "$tmp/grub2-themes/assets/assets-color/icons-2k" "$theme_assets/icons"
  cp -a "$tmp/grub2-themes/assets/assets-select/select-2k/"*.png "$theme_assets/"
  cp "$tmp/grub2-themes/assets/info-2k.png" "$theme_assets/info.png"
  if command -v magick >/dev/null 2>&1; then
    magick "$active_wallpaper" -auto-orient -resize '2560x1440^' -gravity center -extent 2560x1440 "$theme_assets/background.jpg"
  else
    convert "$active_wallpaper" -auto-orient -resize '2560x1440^' -gravity center -extent 2560x1440 "$theme_assets/background.jpg"
  fi
  sudo install -d "$grub_dir"
  tar -C "$theme_assets" -cf - . | sudo tar -C "$grub_dir" --no-same-owner -xf -
  sudo cp -a /etc/default/grub "/etc/default/grub.bak-$TS"
  sudo sed -i \
    -e '/^GRUB_THEME=/d' \
    -e '/^GRUB_BACKGROUND=/d' \
    -e '/^GRUB_GFXMODE=/d' \
    -e '/^GRUB_TERMINAL_OUTPUT=/d' \
    /etc/default/grub
  printf 'GRUB_THEME="%s/theme.txt"\nGRUB_GFXMODE="2560x1440,auto"\nGRUB_TERMINAL_OUTPUT="gfxterm"\n' "$grub_dir" |
    sudo tee -a /etc/default/grub >/dev/null

  sudo grub-mkconfig -o /boot/grub/grub.cfg
  rm -rf "$tmp"
  info "Installed SilentSDDM (Catppuccin Mocha) and grub2-themes (Tela, 2560x1440)."
}

do_apply() {
  detect_system; local ref="$CONF/state/settings.toml"
  [[ -f $ref ]] || die "config/state/settings.toml is missing from the repository."
  if pgrep -x noctalia >/dev/null 2>&1; then
    warn "Noctalia is running and may overwrite the settings when it exits."
    yesno "Stop Noctalia now?" j && { pkill -x noctalia || true; sleep 1; }
  fi

  log "Wallpaper"
  clone_wallpaper_library
  fetch_wallpaper
  install_wallpaper

  log "Cursor"
  apply_bibata_cursor

  log "Login and GRUB themes"
  install_visual_themes

  log "Applying configuration"
  install_path "$ref" "$STATE_DIR/settings.toml"
  if [[ -d "$CONF/kde" ]]; then
    local kde_file
    for kde_file in "$CONF"/kde/*; do
      [[ -f $kde_file ]] || continue
      install_path "$kde_file" "$XDG_CONFIG/$(basename "$kde_file")"
    done
    if [[ -d "$CONF/kde/config" ]]; then
      for kde_file in "$CONF"/kde/config/*; do
        [[ -f $kde_file ]] || continue
        install_path "$kde_file" "$XDG_CONFIG/$(basename "$kde_file")"
      done
    fi
    if [[ -d "$CONF/kde/autostart" ]]; then
      mkdir -p "$XDG_CONFIG/autostart"
      cp -a "$CONF/kde/autostart/." "$XDG_CONFIG/autostart/"
      info "Applied autostart entries"
    fi
    if [[ -d "$CONF/kde/local-share/kscreen" ]]; then
      mkdir -p "$HOME/.local/share/kscreen"
      cp -a "$CONF/kde/local-share/kscreen/." "$HOME/.local/share/kscreen/"
      info "Applied KScreen monitor profiles"
    fi
    if [[ -d "$CONF/kde/local-share/konsole" ]]; then
      mkdir -p "$HOME/.local/share/konsole"
      cp -a "$CONF/kde/local-share/konsole/." "$HOME/.local/share/konsole/"
      info "Applied Konsole profiles"
    fi
    if [[ -d "$CONF/kde/user-config/fish" ]]; then
      mkdir -p "$HOME/.config/fish"
      cp -a "$CONF/kde/user-config/fish/." "$HOME/.config/fish/"
      info "Applied Fish configuration"
    fi
    if [[ -d "$CONF/kde/user-config/systemd" ]]; then
      mkdir -p "$HOME/.config/systemd/user"
      cp -a "$CONF/kde/user-config/systemd/." "$HOME/.config/systemd/user/"
      systemctl --user daemon-reload
      info "Applied user systemd units"
    fi
  fi
  local f
  for f in "$CONF"/user/*.toml; do
    [[ -f $f ]] || continue
    install_path "$f" "$CFG_DIR/$(basename "$f")"
  done
  [[ -d $CONF/state/plugins ]] && install_path "$CONF/state/plugins" "$STATE_DIR/plugins"
  validate_cfg "$STATE_DIR/settings.toml"
  /usr/local/bin/wallpaper update
  disable_plasmashell

  if is_kde; then
    yesno "Start Noctalia automatically at Plasma login?" j && add_autostart
    kwin_notes
  else
    warn "KDE was not detected. Configure your compositor to start Noctalia (command: noctalia)."
  fi
  log "Setup complete. Start Noctalia with 'noctalia' or sign out and back in."
}

# --------------------------------------------------------------------- Main --
menu() {
  do_status; echo
  cat <<MENU
${C_B}Choose an action:${C_0}
  1) Export current configuration and package lists (existing system)
  2) Install Noctalia and apply configuration
  3) Install Noctalia only
  4) Apply configuration and autostart
  5) Full first-time setup (system, apps, themes, configuration)
  q) Quit
MENU
  case "$(ask "Selection" 5)" in
    1) do_export ;;
    2) do_install; do_apply ;;
    3) do_install ;;
    4) do_apply ;;
    5) do_fresh_install ;;
    *) exit 0 ;;
  esac
}

case "${1:-menu}" in
  status)  do_status ;;
  export)  do_export ;;
  install) do_install ;;
  apply)   do_apply ;;
  fresh)   do_fresh_install ;;
  portabilize) portabilize "${2:?Specify a file}" ;;
  menu|"") menu ;;
  *) die "Unknown command '$1' (status|export|install|apply|fresh)" ;;
esac
