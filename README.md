# Monochrome Plasma

Minimalist monochrome **KDE Plasma 6** dotfiles for **CachyOS / Arch Linux** featuring a custom **Monochrome Plasma** lockscreen and logout screen (Liquid Glass style), **Klassy**, **Darkly**, **Monochrome Plasma** icons, **Bibata-Modern-Classic** cursor, and a **Fish + Starship + Fastfetch + Cava** terminal setup.

## Online Installation Guide

For the complete walkthrough—including prerequisites, installer modes, optional components, dry-run behavior, and backups—see the [full Installation Guide](https://monoplas-gi4nmnje.manus.space/#install). The instructions in this README remain available as a quick-start reference.

## Screenshots

| Desktop | Monochrome Plasma Lockscreen |
| :---: | :---: |
| ![Desktop](screenshots/desktop.png) | ![Lockscreen](screenshots/lockscreen.png) |

| Monochrome Plasma Logout | Fullscreen Preview |
| :---: | :---: |
| ![Logout](screenshots/logout.png) | ![Fullscreen Preview](screenshots/fullscreenpreview.jpg) |

## Requirements

Install the desktop packages before applying their configurations:

```bash
# Official repositories
sudo pacman -S --needed plasma-desktop konsole fish starship fastfetch cava qt6-shadertools

# AUR packages (window style & cursor)
paru -S --needed klassy darkly-bin bibata-cursor-theme-bin
```

The **Monochrome Plasma** GTK theme is bundled in `local/share/themes/MonoPlasma` and installed by `./install.sh`; no separate GTK theme build is required.

The configs use **Inter** and **JetBrainsMono Nerd Font**; install those fonts if you want the same typography. `pyside6` powers the native Qt6/QML GUI installer and is installed automatically when missing on a pacman-based system (unless running in `--cli` or `--dry-run` mode).

## Installation

```bash
git clone https://github.com/esrahmn/monochrome-plasma.git
cd monochrome-plasma
./install.sh
```

In a Wayland/X11 session, `./install.sh` opens the native Qt6/QML GUI installer where you can toggle components (`Space` / click), switch **Dry run** (`D`) or **Verbose** (`V`), and click **Apply setup**. Use `./install.sh --cli` to run directly in the terminal (pass `--include-layout` or `--include-sddm` to opt into those optional components).

The desktop layout is a separate optional choice because it replaces the current panel, widgets, and application favorites. It is not included in the general Plasma/GTK selection. The layout preview config was made at 1536×864, so users with a different screen size may need to adjust panel positions. It no longer points to the repository owner's wallpaper or custom icon; wallpaper and icon choices remain under the user's control.

Existing user configs selected for replacement are backed up to `~/.backup-monochrome-plasma-<timestamp>/` before installation. If the optional SDDM component replaces system files, their backups are stored under the same folder's `system/` subdirectory. GRUB settings are included as a reference only and are never installed by this script.

## Testing (Dry Run)

Run the installer in preview mode to check the selected components and destination paths without applying changes:

```bash
./install.sh --dry-run
```

Dry run shows a concise target count for each selected component by default. Add `--verbose` to see every target path and metadata:

```bash
./install.sh --dry-run --verbose
```

Dry run does not install `pyside6`, create backups, call `sudo`, write configuration files, or restart Plasma. You can also toggle **Dry run** directly inside the GUI installer.

## Components

- `config/` — KDE Plasma, KWin, Klassy, GTK, Konsole, Fish, Starship, Fastfetch, and Cava configs
- `local/share/` — Monochrome Plasma lockscreen and logout QML, icons, GTK theme, color schemes, and Plasma themes
- `system/` — MacSDDM and GRUB reference configurations
- `screenshots/` — Desktop, fullscreen, lockscreen, and logout previews
- `install.sh` — Hybrid Qt6/QML GUI & CLI installer

### Lockscreen and logout

The Monochrome Plasma lock screen is a **Plasma shell override**, not a `Plasma/LookAndFeel` package. `install.sh` writes it to `~/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen`. KScreenLocker loads that shell package, selected by `[Greeter] Theme` in `kscreenlockerrc`; Monochrome Plasma sets it to `org.kde.plasma.desktop`.

The logout screen uses Plasma's shell `contents/logout`. `install.sh` copies the custom logout QML (`Logout.qml` and `LogoutControls.qml`) tracked in the repo into `~/.local/share/plasma/shells/org.kde.plasma.desktop/contents/logout`, matching the lockscreen clock, OpenRunde typography, user avatar, and floating translucent glass action orbs.

The lockscreen preferences file (`config/kscreenlockerrc`) is kept for reference and is not automatically applied. This avoids replacing each user's lock-screen wallpaper and timing preferences with settings tied to one particular machine.

## Syncing Updates

The Fish function `sync-dots` copies portable settings into `~/monochrome-plasma`. It intentionally skips the desktop panel layout and lockscreen preferences because those may contain machine-specific state. It also normalizes the Fastfetch home path and syncs the icon theme to the same directory the installer reads.

```fish
sync-dots
cd ~/monochrome-plasma
git status
git add .
git commit -m "update configs"
git push
```

Review `git status` and the diff before committing so that personal settings or credentials are not published accidentally.

## Credits

- **DedSec** splash screen (`local/share/plasma/look-and-feel/DedSec`) by [Aida Jelly](https://github.com/Mortal-Jelly/DedSec_Splash), licensed GPLv3. Included unmodified except for its duplicate preview GIF.
- **MonoPlasma** Plasma style is a monochrome fork of [WhiteSur-kde](https://github.com/vinceliuice/WhiteSur-kde) by Vince Liuice, licensed GPLv3.
