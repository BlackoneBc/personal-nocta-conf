# CachyOS Noctalia Setup — `X7C4Q`

One-shot setup for a CachyOS/Arch KDE Plasma system with Noctalia, SilentSDDM, Sekiro GRUB, Bibata cursor, and the `dark-waves` wallpaper.

## One-command installation

After this repository is public, run this single command in a terminal as your regular user:

```bash
curl -fsSL https://raw.githubusercontent.com/BlackoneBc/personal-nocta-conf/main/install.sh | bash
```

The installer downloads this repository, updates the system, installs the requested applications and setup tools, applies the saved Noctalia configuration, and configures the login and boot themes. It asks for `sudo` authentication when required. Do not run it as root.

**Search code:** `X7C4Q` — search GitHub for this five-character code to find the repository.

## What it installs

- System updates, `paru`, `yay`, Flatpak/Flathub, Firefox, Steam, and Discord.
- Noctalia and the configuration stored in this repository.
- SilentSDDM with Catppuccin Mocha and the Sekiro GRUB theme.
- Bibata Modern Classic cursor, size 24.
- `dark-waves.jpg` as `~/Wallpaper/wallpaper.jpg`, used by Noctalia, SilentSDDM, and GRUB.
- A `wallpaper update` command to sync a replacement image to those themes.

The automatic package restore also installs packages listed in `config/packages/`, when those manifests have been exported from the existing system and committed here. No package inventory was available when this setup was prepared, so it cannot reproduce every program from the existing machine until those lists are added.

## Manual commands

Run these from the repository directory:

| Command | Action |
|---|---|
| `bash setup.sh fresh` | Full unattended first-time setup |
| `bash setup.sh export` | Export Noctalia settings and native/AUR/Flatpak package lists |
| `bash setup.sh status` | Show system and configuration status |
| `wallpaper update` | Sync `~/Wallpaper/wallpaper.jpg` to Noctalia, SilentSDDM, and GRUB |

## Package manifests

`setup.sh export` writes the current package inventory to:

- `config/packages/pacman-native.txt`
- `config/packages/aur.txt`
- `config/packages/flatpak.txt`

Review these files before committing them. They reveal the installed software inventory.

## Hardware-specific configuration

The Noctalia settings include display-related preferences from the original system. The installer updates wallpaper paths, but monitor-specific widget placement may need adjustment on different displays.

## Requirements and limitations

- CachyOS or another Arch-based KDE Plasma installation with GRUB already installed and configured.
- Internet access and a working `sudo` account.
- The one-line `curl` command works only after this repository is public; GitHub does not serve private repository files anonymously.
- The installer cannot guarantee hardware-specific results without testing on the target machine. It changes system packages, SDDM, GRUB, cursor settings, and Plasma panels.
