# Personal Noctalia v5 Config (CachyOS + KDE Plasma / KWin)

Installiert [Noctalia v5](https://docs.noctalia.dev) und spielt meine Config ein.

## Ein Befehl für alles

```bash
git clone https://github.com/BlackoneBc/personal-nocta-conf ~/personal-nocta-conf && bash ~/personal-nocta-conf/setup.sh
```

Funktioniert auch aus **fish**, das Skript läuft selbst mit bash. Es liest zuerst das System aus (Distro, Desktop, Pakete, vorhandene Config, Monitore) und fragt dann, was passieren soll.

| Befehl | Wirkung |
|---|---|
| `bash setup.sh` | Menü |
| `bash setup.sh status` | nur auslesen |
| `bash setup.sh export` | aktuelle Config ins Repo übernehmen |
| `bash setup.sh install` | Noctalia installieren (`pacman -S noctalia`) |
| `bash setup.sh apply` | Config aktivieren + Plasma-Autostart |
| `wallpaper update` | Master-Wallpaper auf Noctalia, SilentSDDM und Sekiro-GRUB übertragen |

## Mauscursor

`bash setup.sh apply` installiert Bibata Cursor Theme, setzt den Cursor
`Bibata-Modern-Classic` auf Größe 24 und aktiviert die schwarze Variante
über die Plasma-Einstellungen.

## Struktur

```
setup.sh
Wallpaper.jpg                <- DEIN Bild hier ablegen (Repo-Wurzel); wird nach ~/Wallpaper/wallpaper.jpg geladen
config/state/settings.toml   -> ~/.local/state/noctalia/settings.toml  (persönliche GUI-Einstellungen)
config/state/plugins/        -> ~/.local/state/noctalia/plugins/       (optional, vom Export)
config/user/*.toml           -> ~/.config/noctalia/*.toml              (handgeschrieben, optional)
config/reference/            Snapshot der persönlichen Original-Config (wird NICHT aktiviert)
config/meta.env              erkanntes System
```

## Wallpaper

`setup.sh apply` lädt `Wallpaper.jpg` aus diesem Repo (GitHub-Raw-URL, aus dem git-Remote abgeleitet) nach `~/Wallpaper/wallpaper.jpg`. Klappt der Download nicht, wird die Datei aus dem lokalen Klon kopiert. Die aktuelle persönliche Config verwendet jedoch direkt `/mnt/Adata240SSD/Dokumente/Wallpaper`; passe diesen Pfad an, falls sich dein Wallpaper-Ordner ändert. `setup.sh export` kann dein aktuelles Wallpaper (wenn .jpg) als `Wallpaper.jpg` ins Repo kopieren.

## Persönliche Einstellungen

`config/state/settings.toml` entspricht deiner aktuellen Konfiguration und enthält deshalb Monitor-IDs, Lock-Screen-Positionen, angepinnte Apps sowie den lokalen Wallpaper-Pfad `/mnt/Adata240SSD/Dokumente/Wallpaper`. Auf anderen Geräten müssen diese geräteabhängigen Werte angepasst werden. `setup.sh export` übernimmt deine Einstellungen künftig unverändert; die optionale Funktion `bash setup.sh portabilize <datei>` entfernt weiterhin gezielt Monitor-/Gerätebindungen und App-Pins.

## Wichtig zu wissen

- **Plugins:** Die aktivierten Plugins stehen in `config/state/settings.toml`. Noctalia installiert sie nicht automatisch; fehlende Plugins müssen in den Noctalia-Einstellungen installiert werden.
- **KWin-Einschränkungen** (laut Noctalia-Doku): Die Bar-Widgets clipboard, screenshot und keyboard_layout gehen nicht. Nachtlicht, Screen Time und Blur sind eingeschränkt, Taskbar/Dock laufen über ein KWin-Skript.
- **Noctalia v4** (`noctalia-shell`, `noctalia-qs`) kann installiert bleiben, wird aber nicht gestartet. Der Autostart ruft `noctalia` (v5) auf.
