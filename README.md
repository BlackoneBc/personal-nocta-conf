# CachyOS Noctalia Setup — `X7C4Q`

Installiert [Noctalia v5](https://docs.noctalia.dev) und spielt meine Config ein.
**GitHub-Suchcode:** `X7C4Q` (5 Zeichen: Buchstaben und Ziffern). Sobald das Repository öffentlich ist, in der GitHub-Suche nach `X7C4Q` suchen, um dieses Repository zu finden.

## Ein Befehl für alles

```bash
git clone https://github.com/BlackoneBc/personal-nocta-conf ~/personal-nocta-conf && bash ~/personal-nocta-conf/setup.sh fresh
```

`fresh` aktualisiert das System, installiert `paru`, `yay`, Flatpak/Flathub, Firefox, Steam und Discord, stellt exportierte Paketlisten wieder her und wendet Noctalia, SilentSDDM, Sekiro-GRUB sowie Dark-waves an. Das Skript muss als normaler Benutzer gestartet werden und fragt sudo bei Bedarf ab.

Damit auch deine übrigen installierten Programme übernommen werden, auf dem bisherigen Rechner zuerst `bash setup.sh export` ausführen und die erzeugten `config/packages/`-Listen ins Repository pushen. Ohne diese Inventarliste installiert `fresh` die oben genannten Basisprogramme.

Für anonyme Suche und Klonen muss die Repository-Sichtbarkeit auf GitHub auf „Public“ stehen. Das Setup lädt `dark-waves.jpg` bereits ohne Login.

Funktioniert auch aus **fish**, das Skript läuft selbst mit bash.

| Befehl | Wirkung |
|---|---|
| `bash setup.sh` | Menü |
| `bash setup.sh status` | nur auslesen |
| `bash setup.sh export` | aktuelle Config sowie native/AUR-/Flatpak-Paketlisten ins Repo übernehmen |
| `bash setup.sh install` | Noctalia installieren (`pacman -S noctalia`) |
| `bash setup.sh apply` | Dark-waves laden, SilentSDDM/Sekiro installieren, Config und Wallpaper anwenden |
| `bash setup.sh fresh` | vollständige Ersteinrichtung ohne interaktives Menü |
| `wallpaper update` | Master-Wallpaper auf Noctalia, SilentSDDM und Sekiro-GRUB übertragen |

## Mauscursor

`bash setup.sh apply` installiert Bibata Cursor Theme, setzt den Cursor
`Bibata-Modern-Classic` auf Größe 24 und aktiviert die schwarze Variante
über die Plasma-Einstellungen.

## Struktur

```
setup.sh
~/Wallpaper/wallpaper.jpg   <- wird automatisch aus walls-catppuccin-mocha/dark-waves.jpg geladen
config/packages/pacman-native.txt <- explizite Native-Pakete vom Export
config/packages/aur.txt           <- explizite AUR-/Fremdpakete vom Export
config/packages/flatpak.txt       <- installierte Flatpak-Apps vom Export
config/state/settings.toml   -> ~/.local/state/noctalia/settings.toml  (persönliche GUI-Einstellungen)
config/state/plugins/        -> ~/.local/state/noctalia/plugins/       (optional, vom Export)
config/user/*.toml           -> ~/.config/noctalia/*.toml              (handgeschrieben, optional)
config/reference/            Snapshot der persönlichen Original-Config (wird NICHT aktiviert)
config/meta.env              erkanntes System
```

## Wallpaper

`setup.sh apply` lädt `dark-waves.jpg` aus dem öffentlichen Repo [walls-catppuccin-mocha](https://github.com/BlackoneBc/walls-catppuccin-mocha) nach `~/Wallpaper/wallpaper.jpg` und synchronisiert Noctalia sowie installierte SilentSDDM-/Sekiro-GRUB-Themes. Ein vorheriges Wallpaper wird mit Zeitstempel gesichert. `wallpaper update` wiederholt die Synchronisierung nach einem späteren Bildwechsel.

## Persönliche Einstellungen

`config/state/settings.toml` entspricht deiner aktuellen Konfiguration und enthält deshalb Monitor-IDs, Lock-Screen-Positionen, angepinnte Apps sowie den lokalen Wallpaper-Pfad `/mnt/Adata240SSD/Dokumente/Wallpaper`. Auf anderen Geräten müssen diese geräteabhängigen Werte angepasst werden. `setup.sh export` übernimmt deine Einstellungen künftig unverändert; die optionale Funktion `bash setup.sh portabilize <datei>` entfernt weiterhin gezielt Monitor-/Gerätebindungen und App-Pins.

## Wichtig zu wissen

- **Plugins:** Die aktivierten Plugins stehen in `config/state/settings.toml`. Noctalia installiert sie nicht automatisch; fehlende Plugins müssen in den Noctalia-Einstellungen installiert werden.
- **KWin-Einschränkungen** (laut Noctalia-Doku): Die Bar-Widgets clipboard, screenshot und keyboard_layout gehen nicht. Nachtlicht, Screen Time und Blur sind eingeschränkt, Taskbar/Dock laufen über ein KWin-Skript.
- **Noctalia v4** (`noctalia-shell`, `noctalia-qs`) kann installiert bleiben, wird aber nicht gestartet. Der Autostart ruft `noctalia` (v5) auf.
