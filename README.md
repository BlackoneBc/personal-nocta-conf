# CachyOS Noctalia Setup — `X7C4Q`

One-shot setup for a CachyOS/Arch KDE Plasma system with Noctalia, SilentSDDM, grub2-themes, Bibata cursor, and the `dark-waves` wallpaper.

## One-command installation

After this repository is public, run this single command in a terminal as your regular user:

```bash
curl -fsSL https://raw.githubusercontent.com/BlackoneBc/personal-nocta-conf/main/install.sh | bash
```

The installer downloads this repository, updates the system, installs the requested applications and setup tools, applies the saved Noctalia configuration, and configures the login and boot themes. It asks for `sudo` authentication when required. Do not run it as root.

**Search code:** `X7C4Q` — search GitHub for this five-character code to find the repository.

## What it installs

- System updates, `paru`, `yay`, Flatpak/Flathub, Firefox, Steam, and Discord.
- `pacman` installs official repository packages; `paru` and `yay` are installed for AUR packages.
- Detects an existing `rustup` installation and avoids installing the conflicting `rust` package.
- Noctalia and the configuration stored in this repository.
- Includes the latest exported Noctalia desktop widgets and per-monitor bar settings for the three-display layout.
- SilentSDDM with Catppuccin Mocha and Tela from [grub2-themes](https://github.com/vinceliuice/grub2-themes), using `dark-waves` as the GRUB background at 2560×1440.
- Configures SDDM to identify the LG monitor by EDID, use its preferred native mode as the only active greeter display, and turn off the other outputs. This affects the login screen only, not the Plasma display layout. If exactly one LG display cannot be identified, it leaves the display layout unchanged.
- If another display manager is enabled (such as CachyOS's Plasma Login), the installer disables it and enables SDDM; the change takes effect after reboot.
- Bibata Modern Classic cursor, size 24.
- Masks and stops `plasma-plasmashell.service` for the current user so Plasma's desktop shell does not start at login. KWin and KDE system settings remain installed.
- The complete Catppuccin Mocha wallpaper collection in `~/Wallpaper/catppuccin-mocha` (about 415 MB, including Git LFS assets).
- `dark-waves.jpg` as the initial wallpaper, shared by Noctalia, SilentSDDM, and GRUB.
- `wallpaper list`, `wallpaper set <image-name>`, and `wallpaper update` to manage and sync wallpapers across all three.

The automatic package restore also installs packages listed in `config/packages/`, when those manifests have been exported from the existing system and committed here. No package inventory was available when this setup was prepared, so it cannot reproduce every program from the existing machine until those lists are added.

## Manual commands

Run these from the repository directory:

| Command | Action |
|---|---|
| `bash setup.sh fresh` | Full unattended first-time setup |
| `bash setup.sh export` | Export Noctalia and selected KDE settings, plus native/AUR/Flatpak package lists |
| `bash setup.sh status` | Show system and configuration status |
| `wallpaper list [search]` | List wallpapers in the cloned Catppuccin collection |
| `wallpaper set <image-name>` | Set a collection image in Noctalia, SilentSDDM, and GRUB |
| `wallpaper update` | Reapply the active wallpaper to Noctalia, SilentSDDM, and GRUB |

Examples:

```bash
wallpaper list
wallpaper set dark-waves.jpg
wallpaper set mountain
```

## Package manifests

`setup.sh export` writes the current package inventory to:

- `config/packages/pacman-native.txt`
- `config/packages/aur.txt`
- `config/packages/flatpak.txt`

The export also saves selected KDE settings (including shortcuts, themes, cursor, keyboard layout, monitor profiles, and Plasma layout) under `config/kde/`. `bash setup.sh apply` restores those files and creates timestamped backups of any existing files.

Review exported files before committing them. They reveal installed software, desktop layout, and personal file paths.

## Create or refresh the recreation snapshot

Run this once on the current machine while the KDE session is active:

```bash
git clone https://github.com/BlackoneBc/personal-nocta-conf.git /tmp/personal-nocta-conf && cd /tmp/personal-nocta-conf && bash setup.sh export && git add -A && git commit -m "Refresh system configuration" && git push
```

This exports:

- native and AUR package manifests
- the complete pacman package inventory
- Flatpak application IDs
- AppImage paths
- selected KDE, KWin, KScreen, Konsole, Fish, autostart, and user-systemd settings
- the active Noctalia GUI settings and custom Noctalia TOML files

On a new CachyOS/KDE machine, run the original one-line installer:

```bash
curl -fsSL https://raw.githubusercontent.com/BlackoneBc/personal-nocta-conf/main/install.sh | bash
```

The installer restores package lists, themes, KDE settings, monitor profiles, Noctalia settings, autostart entries, and user systemd units. It cannot automatically copy private application databases, browser profiles, wallet data, credentials, or proprietary AppImage binaries. Copy those separately and review exported files before pushing to a public repository.

## Hardware-specific configuration

The Noctalia settings include display-related preferences from the original system. The installer updates wallpaper paths, but monitor-specific widget placement may need adjustment on different displays.

## Requirements and limitations

- CachyOS or another Arch-based KDE Plasma installation with GRUB already installed and configured.
- Internet access and a working `sudo` account.
- The one-line `curl` command works only after this repository is public; GitHub does not serve private repository files anonymously.
- The installer cannot guarantee hardware-specific results without testing on the target machine. It changes system packages, SDDM, GRUB, cursor settings, and the Plasma Shell user service.

To re-enable the Plasma desktop shell, run `systemctl --user unmask --now plasma-plasmashell.service` in the logged-in Plasma user session.
