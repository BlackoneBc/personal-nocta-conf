#!/usr/bin/env bash
# =============================================================================
#  Noctalia v5 Dotfiles – setup.sh   (getestet für: CachyOS/Arch + KDE Plasma/KWin)
#  Liest dein System aus, installiert Noctalia v5, spielt deine Config ein
#  und trägt den Autostart in Plasma ein. ENTER = Vorschlag übernehmen.
#
#  Nutzung:  bash setup.sh            interaktives Menü
#            bash setup.sh status     nur System/Config auslesen
#            bash setup.sh export     aktuelle Config ins Repo übernehmen
#            bash setup.sh install    nur Noctalia installieren
#            bash setup.sh apply      Config/Themes anwenden
#            bash setup.sh fresh      System aktualisieren + komplette Ersteinrichtung
#  (läuft auch aus fish, das Skript startet selbst mit bash)
# =============================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF="$REPO_DIR/config"
XDG_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
CFG_DIR="$XDG_CONFIG/noctalia"          # handgeschriebene *.toml
STATE_DIR="$XDG_STATE/noctalia"         # GUI-Einstellungen: settings.toml
AUTOSTART="$XDG_CONFIG/autostart/noctalia.desktop"
META="$CONF/meta.env"
TS="$(date +%Y%m%d-%H%M%S)"
DOCS_INSTALL="https://docs.noctalia.dev/noctalia/getting-started/installation/"
AUTO_MODE=0

C_G=$'\e[32m'; C_Y=$'\e[33m'; C_R=$'\e[31m'; C_B=$'\e[1m'; C_0=$'\e[0m'
log()  { printf '%s==>%s %s\n' "$C_G" "$C_0" "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '%s!!%s  %s\n' "$C_Y" "$C_0" "$*" >&2; }
die()  { printf '%sFehler:%s %s\n' "$C_R" "$C_0" "$*" >&2; exit 1; }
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
  if have flatpak; then
    flatpak list --app --columns=application | sort -u > "$package_dir/flatpak.txt"
  else
    : > "$package_dir/flatpak.txt"
  fi
  info "Paketlisten gespeichert: $package_dir"
}

restore_package_lists() {
  local package_dir="$CONF/packages"
  local -a native=() aur=() flatpaks=()

  if [[ ! -s $package_dir/pacman-native.txt || ! -s $package_dir/aur.txt || ! -s $package_dir/flatpak.txt ]]; then
    warn "Paketinventar fehlt oder ist unvollständig; nur die Basisprogramme werden installiert. Auf dem alten Rechner setup.sh export ausführen und die Listen pushen."
  fi

  if [[ -s $package_dir/pacman-native.txt ]]; then
    while IFS= read -r package; do
      [[ -n $package ]] || continue
      if pacman -Si "$package" >/dev/null 2>&1; then
        native+=("$package")
      else
        warn "Paket nicht in den synchronisierten Repositories gefunden: $package"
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
      die "Bibata Cursor Theme ist weder in den Repos noch über paru verfügbar."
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

  info "Mauscursor gesetzt: Bibata-Modern-Classic, Größe 24"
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
    die "Das multilib-Repository konnte nicht aktiviert werden."
}

install_aur_helpers() {
  if ! have paru; then
    local build_dir
    build_dir="$(mktemp -d)"
    git clone --depth 1 https://aur.archlinux.org/paru.git "$build_dir/paru"
    (cd "$build_dir/paru" && makepkg -si --noconfirm)
    rm -rf "$build_dir"
  fi

  if ! have yay; then
    paru -S --needed --noconfirm yay
  fi
}

do_fresh_install() {
  detect_system
  [[ $FAMILY == arch ]] || die "Die automatische Ersteinrichtung ist nur für Arch-basierte Systeme vorgesehen."
  [[ $EUID -ne 0 ]] || die "Bitte als normaler Benutzer starten; sudo wird bei Bedarf abgefragt."
  AUTO_MODE=1

  log "Aktualisiere das gesamte System"
  sudo -v
  sudo pacman -Syu --noconfirm

  log "Aktiviere multilib und installiere Basiswerkzeuge sowie Anwendungen"
  enable_multilib
  sudo pacman -Syu --needed --noconfirm \
    base-devel curl git go kconfig python rust flatpak firefox steam sudo
  flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo

  log "Installiere paru und yay"
  install_aur_helpers
  paru -S --needed --noconfirm discord

  log "Stelle exportierte Programmlisten wieder her"
  restore_package_lists

  log "Installiere Noctalia, Themes und persönliche Konfiguration"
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
  cp -a "$src" "$dst"; render "$dst"; info "Aktiviert: $dst"
}

WALL_DIR="$HOME/Wallpaper"
WALL_FILE="$WALL_DIR/wallpaper.jpg"
WALLPAPER_URL="https://raw.githubusercontent.com/BlackoneBc/walls-catppuccin-mocha/master/dark-waves.jpg"

# Roh-URL einer Repo-Datei (aus dem git-Remote abgeleitet, überschreibbar mit NOCTALIA_RAW_BASE)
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

# Dark-waves aus dem Wallpaper-Repo nach ~/Wallpaper/wallpaper.jpg laden
fetch_wallpaper() {
  mkdir -p "$WALL_DIR"
  have curl || die "curl wird zum Herunterladen des Wallpapers benötigt."
  local tmp; tmp="$(mktemp "$WALL_DIR/.wallpaper.jpg.XXXXXX")"
  if ! curl -fsSL --retry 3 "$WALLPAPER_URL" -o "$tmp" || [[ ! -s $tmp ]]; then
    rm -f "$tmp"
    die "Wallpaper konnte nicht geladen werden: $WALLPAPER_URL"
  fi
  if [[ -f $WALL_FILE ]] && ! cmp -s "$tmp" "$WALL_FILE"; then
    cp -a "$WALL_FILE" "$WALL_FILE.bak-$TS"
  fi
  install -m 0644 "$tmp" "$WALL_FILE"
  rm -f "$tmp"
  info "Gespeichert: $WALL_FILE"
}

# Entfernt auf ausdrücklichen Aufruf Monitor-/Geräte-Bindungen und Pins.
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
  if timeout 15 noctalia config validate "$1" >/dev/null 2>&1; then info "Validierung OK: $1"
  else warn "Validierung meldet Probleme (oder Befehl nicht verfügbar). Selbst prüfen: noctalia config validate $1"; fi
}

# ------------------------------------------------------------------- Status --
do_status() {
  detect_system
  log "Systemcheck"
  info "Distro:        $DISTRO_ID (Familie: $FAMILY)"
  info "Desktop:       $DESKTOP  | Session: $SESSION"
  info "Noctalia v5:   $(pkg_ver noctalia | grep . || echo 'nicht per pacman installiert')"
  local v4; v4="$( { pkg_ver noctalia-shell; pkg_ver noctalia-qs; } | grep . || true)"
  [[ -n $v4 ]] && info "Noctalia v4:   $(echo $v4)  (alt, kann parallel installiert bleiben)"
  info "Läuft gerade:  $(pgrep -x noctalia >/dev/null 2>&1 && echo ja || echo nein)"
  info "Wallpaper:     $([[ -f $WALL_FILE ]] && echo "$WALL_FILE" || echo 'noch nicht geladen')"
  info "Autostart:     $([[ -f $AUTOSTART ]] && echo "$AUTOSTART" || echo 'nicht eingerichtet')"
  log "Deine aktuelle Config"
  info "GUI-Einstellungen: $([[ -f $STATE_DIR/settings.toml ]] && echo "$STATE_DIR/settings.toml" || echo 'keine settings.toml')"
  local f; for f in "$CFG_DIR"/*.toml; do [[ -f $f ]] && info "Handgeschrieben:   $f"; done
  log "Config im Repo"
  find "$CONF" -type f ! -name .gitkeep 2>/dev/null | sed "s|$CONF/|    |" || true
  return 0
}

# ------------------------------------------------------------------- Export --
do_export() {
  detect_system
  export_package_lists
  [[ -f $STATE_DIR/settings.toml ]] || die "Keine $STATE_DIR/settings.toml gefunden. Ändere etwas in den Noctalia-Einstellungen, dann existiert sie."
  log "Lese Noctalia-Config aus"
  mkdir -p "$CONF/state" "$CONF/user"
  cp -a "$STATE_DIR/settings.toml" "$CONF/state/settings.toml"
  info "GUI-Einstellungen -> config/state/settings.toml"

  # aktuelles Wallpaper als Wallpaper.jpg ins Repo übernehmen
  local wp; wp="$(awk '/^[ \t]*\[wallpaper\.default\]/{f=1;next} /^[ \t]*\[/{f=0} f && /path[ \t]*=/{gsub(/^[^"]*"|"[ \t]*$/,"");print;exit}' "$CONF/state/settings.toml")"
  if [[ -f $wp && ${wp,,} =~ \.jpe?g$ ]]; then
    yesno "Aktuelles Wallpaper ($wp) als Wallpaper.jpg ins Repo kopieren?" j && { cp -a "$wp" "$REPO_DIR/Wallpaper.jpg"; info "Wallpaper -> Wallpaper.jpg"; }
  elif [[ -n $wp ]]; then
    warn "Wallpaper '$wp' ist keine .jpg oder nicht vorhanden – bitte selbst als Wallpaper.jpg ins Repo legen."
  fi
  mkdir -p "$CONF/reference"
  cp -a "$CONF/state/settings.toml" "$CONF/reference/settings.original.toml"
  info "Persönliche Config unverändert übernommen; Snapshot: config/reference/settings.original.toml"

  local f n=0
  for f in "$CFG_DIR"/*.toml; do
    [[ -f $f ]] && { cp -a "$f" "$CONF/user/"; info "Handgeschrieben -> config/user/$(basename "$f")"; n=$((n+1)); }
  done
  (( n )) || info "Keine handgeschriebenen *.toml in $CFG_DIR (nur GUI-Config)."

  if [[ -d $STATE_DIR/plugins ]] && [[ -n "$(ls -A "$STATE_DIR/plugins" 2>/dev/null)" ]]; then
    info "Plugins gefunden: $(ls "$STATE_DIR/plugins" | tr '\n' ' ')"
    if yesno "Installierte Plugin-Dateien mit ins Repo übernehmen?" j; then
      copy_tree "$STATE_DIR/plugins" "$CONF/state/plugins"; info "Plugins -> config/state/plugins"
    fi
  fi

  templatize "$CONF"
  cat > "$META" <<META_EOF
# automatisch von setup.sh erzeugt
EXPORTED_AT="$(date -Iseconds)"
EXPORT_HOST="$(hostname)"
DISTRO_ID="$DISTRO_ID"
FAMILY="$FAMILY"
DESKTOP="$DESKTOP"
NOCTALIA_PKG="$(pkg_ver noctalia)"
META_EOF

  log "Datenschutz-Check (bevor du auf GitHub pushst!)"
  grep -rniE '^[[:space:]]*(api_?key|token|secret|password|passwd|latitude|longitude|lat|lon|city|address)[[:space:]]*=' \
    "$CONF" --include='*.toml' 2>/dev/null | head -n 15 | sed 's/^/    /' \
    && warn "Obige Zeilen prüfen." || info "Nichts Auffälliges gefunden (Standort ist auf auto_locate gestellt, keine feste Stadt)."

  echo
  info "Fertig. Jetzt:  cd '$REPO_DIR' && git add -A && git commit -m 'Noctalia config' && git push"
}

# ------------------------------------------------------------------ Install --
do_install() {
  detect_system
  if have noctalia; then
    info "Noctalia ist schon installiert ($(pkg_ver noctalia | grep . || echo 'ohne pacman'))."
    yesno "Trotzdem neu installieren/aktualisieren?" n || return 0
  fi
  log "Installiere Noctalia v5 (Distro: $DISTRO_ID / $FAMILY)"
  case "$FAMILY" in
    arch)
      if pacman -Si noctalia >/dev/null 2>&1; then
        sudo pacman -S --needed --noconfirm noctalia
      else
        local helper=""; have paru && helper=paru; have yay && helper=${helper:-yay}
        [[ -n $helper ]] || die "Paket 'noctalia' nicht in den Repos und kein AUR-Helper (yay/paru) da."
        warn "Nicht in den Repos – nehme das AUR-Paket noctalia-git (Entwicklungsstand)."
        "$helper" -S --needed --noconfirm noctalia-git
      fi ;;
    fedora)
      warn "Laut Doku: COPR lionheartp/Hyprland, Paket noctalia-git (Community-Repo)."
      yesno "COPR aktivieren und installieren?" j || return 0
      sudo dnf copr enable lionheartp/Hyprland
      sudo dnf install noctalia-git ;;
    *)
      warn "Für $DISTRO_ID kein automatischer Weg. Anleitung: $DOCS_INSTALL"
      return 0 ;;
  esac
  [[ -n "$(pkg_ver noctalia-shell)" ]] && info "Hinweis: Noctalia v4 (noctalia-shell) ist noch installiert – stört nicht, startet aber nicht von selbst."
  info "Optionale Abhängigkeiten zeigt pacman oben an (z.B. für einzelne Widgets)."
}

# -------------------------------------------------------------------- Apply --
add_autostart() {
  if [[ -f $AUTOSTART ]]; then info "Autostart existiert schon: $AUTOSTART"; return; fi
  mkdir -p "$(dirname "$AUTOSTART")"
  cat > "$AUTOSTART" <<'DESK'
[Desktop Entry]
Type=Application
Name=Noctalia
Comment=Noctalia Shell
Exec=noctalia
X-KDE-autostart-after=panel
DESK
  info "Autostart angelegt: $AUTOSTART"
}

kwin_notes() {
  cat <<'NOTE'
    Hinweis zu KDE/KWin (laut Noctalia-Doku). Diese Teile deiner Config laufen unter KWin nicht oder nur eingeschränkt:
      - Bar-Widgets "clipboard", "screenshot", "keyboard_layout" (fehlende Wayland-Protokolle)
      - Nachtlicht von Noctalia (nutze Plasmas "Night Color"), Screen Time, Blur
      - Taskbar/Dock laufen über ein KWin-Skript und sind weniger stabil
NOTE
}

disable_plasma_panels() {
  if ! is_kde; then
    return 0
  fi

  local applet_config="${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc"
  if [[ -f "$applet_config" ]]; then
    cp -a "$applet_config" "$applet_config.bak-$TS"
  fi

  if command -v qdbus6 >/dev/null 2>&1; then
    if ! timeout 15 qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \
      'for (const panel of panels()) { panel.remove(); }' >/dev/null 2>&1; then
      warn "Plasma-Panels konnten nicht entfernt werden (Plasma läuft vermutlich nicht)."
      return 0
    fi
  elif command -v qdbus >/dev/null 2>&1; then
    if ! timeout 15 qdbus org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \
      'for (const panel of panels()) { panel.remove(); }' >/dev/null 2>&1; then
      warn "Plasma-Panels konnten nicht entfernt werden (Plasma läuft vermutlich nicht)."
      return 0
    fi
  else
    warn "qdbus fehlt; Plasma-Panels wurden nicht entfernt."
    return 0
  fi

  info "Plasma-Panels entfernt; plasmashell bleibt für KDE-Funktionen installiert"
}

install_wallpaper() {
  local tmp
  tmp="$(mktemp)"
  cat > "$tmp" <<'WALLPAPERUPDATE'
#!/usr/bin/env bash
set -euo pipefail

case "${1:-update}" in
  update) ;;
  *) printf 'Verwendung: wallpaper update\n' >&2; exit 2 ;;
esac

master="$HOME/Wallpaper/wallpaper.jpg"
noctalia_state="${XDG_STATE_HOME:-$HOME/.local/state}/noctalia/settings.toml"
grub_theme="/usr/share/grub/themes/Sekiro"
sddm_theme="/usr/share/sddm/themes/silent"

die() { printf 'Fehler: %s\n' "$*" >&2; exit 1; }

[[ -f "$master" ]] || die "Master-Datei fehlt: $master"

mkdir -p "$HOME/Wallpaper"

if [[ -f "$noctalia_state" ]]; then
  python3 - "$noctalia_state" "$HOME/Wallpaper" "$master" <<'PY'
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
            or section == "[[wallpaper.favorite]]"
        )
    ):
        line = f'{key.group(1)}path = "{wallpaper_file}"'
    output.append(line)

config.write_text("\n".join(output) + "\n")
PY
  echo "Aktualisiert: Noctalia"
fi

if [[ -d "$sddm_theme" ]]; then
  sudo mkdir -p "$sddm_theme/backgrounds"
  sudo install -m 0644 "$master" "$sddm_theme/backgrounds/wallpaper.jpg"

  theme_conf="$sddm_theme/theme.conf"
  if [[ -f "$theme_conf" ]]; then
    sudo cp -f "$theme_conf" "$theme_conf.bak-$(date +%Y%m%d-%H%M%S)"
    sudo sed -i \
      -e 's/^background[[:space:]]*=.*/background = wallpaper.jpg/' \
      -e 's/^use-background-color[[:space:]]*=.*/use-background-color = false/' \
      "$theme_conf"
  fi
  echo "Aktualisiert: SilentSDDM"
fi

if [[ -d "$grub_theme" ]]; then
  sudo install -m 0644 "$master" "$grub_theme/wallpaper.jpg"
  if [[ -f "$grub_theme/theme.txt" ]]; then
    sudo sed -i 's#^desktop-image:.*#desktop-image: "wallpaper.jpg"#' "$grub_theme/theme.txt"
  fi

  if command -v update-grub >/dev/null 2>&1; then
    sudo update-grub
  elif command -v grub-mkconfig >/dev/null 2>&1; then
    if [[ -d /sys/firmware/efi ]]; then
      cfg="/boot/grub/grub.cfg"
      sudo mkdir -p "$(dirname "$cfg")"
      sudo grub-mkconfig -o "$cfg"
    else
      sudo grub-mkconfig -o /boot/grub/grub.cfg
    fi
  else
    die "GRUB konnte nicht neu erzeugt werden: grub-mkconfig/update-grub fehlt"
  fi
  echo "Aktualisiert: Sekiro GRUB"
fi

echo "Fertig: $master"
WALLPAPERUPDATE

  sudo install -m 0755 "$tmp" /usr/local/bin/wallpaper
  rm -f "$tmp"
  info "Wallpaper-Befehl installiert: wallpaper update"
}

install_visual_themes() {
  [[ $FAMILY == arch ]] || die "Automatische SilentSDDM-/GRUB-Installation ist nur für Arch-basierte Systeme vorgesehen."
  have git || die "git wird zum Herunterladen der Themes benötigt."
  have kwriteconfig6 || die "kwriteconfig6 fehlt; SDDM-Konfiguration kann nicht sicher gesetzt werden."
  [[ -f /etc/default/grub ]] || die "/etc/default/grub fehlt; GRUB-Theme wird nicht installiert."
  have grub-mkconfig || die "grub-mkconfig fehlt; GRUB-Theme kann nicht aktiviert werden."
  [[ -f /boot/grub/grub.cfg ]] ||
    die "Keine vorhandene GRUB-Konfiguration unter /boot/grub/grub.cfg. GRUB im CachyOS-Installer als Bootloader auswählen, dann erneut ausführen."

  local tmp sddm_dir grub_dir sddm_conf
  tmp="$(mktemp -d)"
  sddm_dir="/usr/share/sddm/themes/silent"
  grub_dir="/usr/share/grub/themes/Sekiro"
  sddm_conf="/etc/sddm.conf"

  sudo pacman -S --needed --noconfirm sddm qt6-svg qt6-virtualkeyboard qt6-multimedia-ffmpeg qt6-imageformats grub
  git clone --depth 1 https://github.com/uiriansan/SilentSDDM.git "$tmp/SilentSDDM"
  git clone --depth 1 https://github.com/BlackoneBc/sekiro_grub_theme.git "$tmp/sekiro_grub_theme"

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
  sudo systemctl enable sddm.service

  if [[ -d $grub_dir ]]; then
    sudo mv "$grub_dir" "$grub_dir.bak-$TS"
  fi
  sudo install -d "$grub_dir"
  sudo cp -a "$tmp/sekiro_grub_theme/Sekiro/." "$grub_dir/"
  sudo cp -a /etc/default/grub "/etc/default/grub.bak-$TS"
  sudo sed -i \
    -e '/^GRUB_THEME=/d' \
    -e '/^GRUB_TERMINAL_OUTPUT=/d' \
    /etc/default/grub
  printf 'GRUB_THEME="%s/theme.txt"\nGRUB_TERMINAL_OUTPUT="gfxterm"\n' "$grub_dir" |
    sudo tee -a /etc/default/grub >/dev/null

  rm -rf "$tmp"
  info "SilentSDDM (Catppuccin Mocha) und Sekiro-GRUB installiert"
}

do_apply() {
  detect_system; local ref="$CONF/state/settings.toml"
  [[ -f $ref ]] || die "config/state/settings.toml fehlt im Repo."
  if pgrep -x noctalia >/dev/null 2>&1; then
    warn "Noctalia läuft. Beim Beenden kann es die Einstellungen überschreiben."
    yesno "Noctalia jetzt beenden?" j && { pkill -x noctalia || true; sleep 1; }
  fi

  log "Wallpaper"
  fetch_wallpaper
  install_wallpaper

  log "Mauscursor"
  apply_bibata_cursor

  log "Greeter- und GRUB-Themes"
  install_visual_themes

  log "Aktiviere Config"
  install_path "$ref" "$STATE_DIR/settings.toml"
  local f
  for f in "$CONF"/user/*.toml; do
    [[ -f $f ]] || continue
    install_path "$f" "$CFG_DIR/$(basename "$f")"
  done
  [[ -d $CONF/state/plugins ]] && install_path "$CONF/state/plugins" "$STATE_DIR/plugins"
  validate_cfg "$STATE_DIR/settings.toml"
  /usr/local/bin/wallpaper update
  disable_plasma_panels

  if is_kde; then
    yesno "Noctalia automatisch beim Plasma-Login starten?" j && add_autostart
    kwin_notes
  else
    warn "Kein KDE erkannt – Autostart in deinem Compositor selbst eintragen (Befehl: noctalia)."
  fi
  log "Fertig. Zum Testen: Terminal öffnen und 'noctalia' starten (oder abmelden/anmelden)."
}

# --------------------------------------------------------------------- Main --
menu() {
  do_status; echo
  cat <<MENU
${C_B}Was möchtest du tun?${C_0}
  1) Meine aktuelle Config auslesen & ins Repo übernehmen  (Hauptrechner)
  2) Noctalia installieren & Config aktivieren              (neuer Rechner)
  3) Nur Noctalia installieren
  4) Nur Config aktivieren + Autostart
  5) Vollständige Ersteinrichtung (System, Apps, Themes, Config)
  q) Beenden
MENU
  case "$(ask "Auswahl" 2)" in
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
  portabilize) portabilize "${2:?Datei angeben}" ;;
  menu|"") menu ;;
  *) die "Unbekannter Befehl '$1' (status|export|install|apply|fresh)" ;;
esac
