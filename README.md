# Monochrome Plasma — KDE Plasma 6 Dotfiles

<p align="center">
  <a href="https://github.com/esrahmn/monochrome-plasma/actions/workflows/ci.yml"><img src="https://github.com/esrahmn/monochrome-plasma/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License: MIT"></a>
  <a href="https://github.com/esrahmn/monochrome-plasma/stargazers"><img src="https://img.shields.io/github/stars/esrahmn/monochrome-plasma?style=social" alt="Stars"></a>
  <a href="https://github.com/esrahmn/monochrome-plasma/graphs/contributors"><img src="https://img.shields.io/github/contributors/esrahmn/monochrome-plasma" alt="Contributors"></a>
</p>
<p align="center">
  <a href="https://github.com/esrahmn/monochrome-plasma/commits/master"><img src="https://img.shields.io/github/last-commit/esrahmn/monochrome-plasma" alt="Last commit"></a>
  <a href="https://github.com/esrahmn/monochrome-plasma"><img src="https://img.shields.io/github/repo-size/esrahmn/monochrome-plasma" alt="Repo size"></a>
  <img src="https://img.shields.io/badge/Maintenance-active-brightgreen" alt="Maintenance">
  <a href="https://github.com/esrahmn/monochrome-plasma/pulls"><img src="https://img.shields.io/badge/PRs-welcome-brightgreen" alt="PRs welcome"></a>
</p>
<p align="center">
  <img src="https://img.shields.io/badge/platform-Arch%20%2F%20CachyOS-1793d1?logo=archlinux&logoColor=white" alt="Platform">
  <img src="https://img.shields.io/badge/KDE-Plasma%206-1d99f3?logo=kde&logoColor=white" alt="KDE Plasma 6">
</p>

Minimal monochrome **KDE Plasma 6** setup for **CachyOS / Arch Linux**: custom lockscreen and logout screens, Klassy + Darkly, Monochrome icons, Bibata cursor, and a Fish + Starship + Fastfetch + Cava terminal.

| Lockscreen | Logout |
| :---: | :---: |
| ![Lockscreen](screenshots/lockscreen-preview.png) | ![Logout](screenshots/logout.png) |
| **Desktop** | **Fullscreen Preview** |
| ![Desktop](screenshots/desktop.png) | ![Fullscreen Preview](screenshots/fullscreenpreview.jpg) |

## Install

```bash
git clone https://github.com/esrahmn/monochrome-plasma.git
cd monochrome-plasma
./install.sh
```

A fresh CachyOS / Arch install with `sudo`, `git` and network access is enough. The installer adds the required packages from the official repos and AUR (bootstrapping `paru` when needed), uses Python's built-in `curses`, and needs no Qt/PySide dependency.

For the showcase and automatic installer guide, visit the [showcase](https://esrahmn.github.io/monochrome-plasma/).

## Contents

- [Install](#install)
- [Installer](#installer)
- [Components](#components)
- [Notes](#notes)
- [Syncing Updates](#syncing-updates)
- [Credits](#credits)
- [Star History](#star-history)

To copy files and install dependencies yourself without running `install.sh`, follow the [Manual Installation Guide](https://esrahmn.github.io/monochrome-plasma/manual-install.html).

## Installer

In a terminal, `./install.sh` opens the TUI: `↑/↓` move, `Space` toggle, `D` dry run, `V` verbose, `A` select all, `Enter` apply, `R` reload KWin/Plasma after a live install, `Q` quit.

```bash
./install.sh --dry-run          # preview, writes nothing
./install.sh --cli              # plain terminal output
./install.sh --all              # every component, default wallpaper
./install.sh --reload           # reload after a successful live install
```

- Optional components: `--include-sddm`, `--include-krohnkite`, `--include-grub`; the desktop layout is on by default.
- `--wallpaper-classic` selects the original PNG; `A` and `--all` keep the newer default JPG.
- Without an interactive terminal the installer stays in dry-run mode; add `--cli` for a non-interactive live install.
- Dry run creates no backups, writes no files, calls no `sudo`, and does not restart Plasma. Add `--verbose` to list every target.

## Components

| Component | What it does |
| --- | --- |
| **Plasma + KWin + GTK + Klassy** | Color schemes, window styles, shortcuts, cursor, GTK-3/4, Chrome as default browser |
| **Desktop Layout** | Panels, docks, pinned apps and wallpaper; replaces your current layout (backed up first) |
| **Lockscreen & logout** | Plasma shell override with custom QML; only the `[Greeter] Theme` key is merged into `kscreenlockerrc` |
| **Themes** | Monochrome icons, GTK theme, color schemes, Plasma desktop theme and Look-and-Feel |
| **Terminal & CLI** | Konsole profiles + menu bar, Fish, Starship, Fastfetch, Cava |
| **SDDM Login Theme** (opt-in) | Complete MacSDDM theme + `/etc/sddm.conf.d`; skipped with an error if `sddm` is missing |
| **GRUB Boot Theme** (opt-in) | Outer Wilds theme, `GRUB_THEME` merge, `grub-mkconfig`; skipped with an error without GRUB |
| **Krohnkite Tiling** (opt-in) | KWin tiling script; enable it in System Settings → Window Management → KWin Scripts |

Existing files are backed up to `~/.backup-monochrome-plasma-<timestamp>/`; system files go under `system/`. GRUB and SDDM are only touched when selected, and neither package is installed automatically. GRUB restores its backups if `grub-mkconfig` fails.

## Notes

- The layout targets a 1536×864 screen; other resolutions may need panel tweaks.
- The installer fills in your home path and Plasma activity id.
- Log out or reboot after installing so plasmashell saves the new layout instead of overwriting it on exit.
- Pinned apps (Dolphin, Chrome, Spotify, Discord, VS Code, Steam, Claude) are installed when available; unavailable ones are skipped and their pins removed.
- Review GRUB changes with a dry run first — a bad bootloader configuration can make the system unbootable.

## Syncing Updates

`sync-dots` copies portable settings into `~/monochrome-plasma` (or `sync-dots --repo <path>` / `MONOCHROME_REPO`). It skips machine-specific panel and lockscreen state, normalizes the Fastfetch home path, and merges color schemes and Plasma themes instead of replacing them. It exits non-zero if a copy fails.

```fish
sync-dots
cd ~/monochrome-plasma
git status
git add .
git commit -m "update configs"
git push
```

Review `git status` and the diff before committing.

## Credits

| Project | Author | License | Link |
| --- | --- | --- | --- |
| DedSec splash | [Aida Jelly](https://github.com/Mortal-Jelly) <img src="https://github.com/Mortal-Jelly.png?size=64" width="32" height="32" style="border-radius:50%" alt="Aida Jelly"> | GPLv3 | [DedSec_Splash](https://github.com/Mortal-Jelly/DedSec_Splash) |
| MonoPlasma (WhiteSur-kde fork) | [Vince Liuice](https://github.com/vinceliuice) <img src="https://github.com/vinceliuice.png?size=64" width="32" height="32" style="border-radius:50%" alt="Vince Liuice"> | GPLv3 | [WhiteSur-kde](https://github.com/vinceliuice/WhiteSur-kde) |
| MacSDDM login theme | [MagentaFNS](https://github.com/MagentaFNS) <img src="https://github.com/MagentaFNS.png?size=64" width="32" height="32" style="border-radius:50%" alt="MagentaFNS"> | MIT | [MacSDDM](https://github.com/MagentaFNS/MacSDDM) |
| Outer Wilds GRUB theme | [Terofale](https://github.com/Terofale) <img src="https://github.com/Terofale.png?size=64" width="32" height="32" style="border-radius:50%" alt="Terofale"> | No license declared | [outer-wilds-grub-theme](https://github.com/Terofale/outer-wilds-grub-theme) |

### Contributors

<a href="https://github.com/esrahmn/monochrome-plasma/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=esrahmn/monochrome-plasma" alt="Contributors" />
</a>

## Star History

[![Star History Chart](https://api.star-history.com/svg?repos=esrahmn/monochrome-plasma&type=Date)](https://star-history.com/#esrahmn/monochrome-plasma&Date)
