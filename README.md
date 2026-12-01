# Monochrome Plasma

Minimalist monochrome **KDE Plasma 6** dotfiles for **CachyOS / Arch Linux** featuring a custom **Monochrome Plasma** lockscreen and logout screen (Liquid Glass style), **Klassy**, **Darkly**, **Monochrome Plasma** icons, **Bibata-Modern-Classic** cursor, and a **Fish + Starship + Fastfetch + Cava** terminal setup.

## Online Installation Guide

For the complete walkthrough—including prerequisites, installer modes, optional components, dry-run behavior, and backups—see the [full Installation Guide](https://monoplas-gi4nmnje.manus.space/#install). The instructions in this README remain available as a quick-start reference.

## Screenshots

| Lockscreen | Logout |
| :---: | :---: |
| ![Lockscreen](screenshots/lockscreen-preview.png) | ![Logout](screenshots/logout.png) |
| **Desktop** | **Fullscreen Preview** |
| ![Desktop](screenshots/desktop.png) | ![Fullscreen Preview](screenshots/fullscreenpreview.jpg) |

## Requirements

Install the desktop packages before applying their configurations:

```bash
# Official repositories
sudo pacman -S --needed python plasma-desktop konsole fish starship fastfetch cava qt6-shadertools milou

# AUR packages (window style & cursor)
paru -S --needed klassy darkly-bin bibata-cursor-theme-bin
```

The **Monochrome Plasma** GTK theme is bundled in `local/share/themes/MonoPlasma` and installed by `./install.sh`; no separate GTK theme build is required.

The configs use **Inter** and **JetBrainsMono Nerd Font**; install those fonts if you want the same typography. The installer uses Python's built-in `curses` module, so it needs no PySide6 or Qt GUI dependency.

## Installation

```bash
git clone https://github.com/esrahmn/monochrome-plasma.git
cd monochrome-plasma
./install.sh
```

In an interactive terminal, `./install.sh` opens the curses TUI installer where you can move with `↑/↓`, toggle components with `Space`, switch **Dry run** (`D`) or **Verbose** (`V`), and press `Enter` to apply. Use `./install.sh --cli` for plain terminal output, or `./install.sh --dry-run` for a non-interactive simulation. Pass `--include-layout`, `--include-sddm`, or `--include-krohnkite` to pre-select those optional components in the TUI (or include them in CLI mode).

The desktop layout is a separate optional choice because it replaces the current panel, widgets, and application favorites. It is not included in the general Plasma/GTK selection. The layout preview config was made at 1536×864, so users with a different screen size may need to adjust panel positions. It no longer points to the repository owner's wallpaper or custom icon; wallpaper and icon choices remain under the user's control.

Existing user configs selected for replacement are backed up to `~/.backup-monochrome-plasma-<timestamp>/` before installation. If the optional SDDM component replaces system files, their backups are stored under the same folder's `system/` subdirectory. The SDDM component installs the complete MacSDDM theme before enabling it, so the login screen never points at a missing theme. GRUB settings and the `outer-wilds-grub-theme` files are included for manual use only; the installer never edits `/etc/default/grub`, regenerates `grub.cfg`, or touches the bootloader.

## Testing (Dry Run)

Run the installer in preview mode to check the selected components and destination paths without applying changes:

```bash
./install.sh --dry-run
```

Dry run shows a concise target count for each selected component by default. Add `--verbose` to see every target path and metadata:

```bash
./install.sh --dry-run --verbose
```

Dry run does not create backups, call `sudo`, write configuration files, or restart Plasma. You can also toggle **Dry run** directly inside the TUI installer.

## Components

- `config/` — KDE Plasma, KWin, Klassy, GTK, Konsole, Fish, Starship, Fastfetch, and Cava configs
- `local/share/` — Monochrome Plasma lockscreen and logout QML, icons, GTK theme, color schemes, Plasma themes, Konsole profiles, and the Krohnkite KWin script
- `system/` — complete MacSDDM login theme, `outer-wilds-grub-theme`, and reference configurations
- `screenshots/` — Desktop, fullscreen, lockscreen, and logout previews
- `install.sh` — Curses TUI & CLI installer

### Lockscreen and logout

The Monochrome Plasma lock screen is a **Plasma shell override**, not a `Plasma/LookAndFeel` package. `install.sh` writes it to `~/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen`. KScreenLocker loads that shell package, selected by `[Greeter] Theme` in `kscreenlockerrc`; Monochrome Plasma sets it to `org.kde.plasma.desktop`.

The logout screen uses Plasma's shell `contents/logout`. `install.sh` copies the custom logout QML (`Logout.qml` and `LogoutControls.qml`) tracked in the repo into `~/.local/share/plasma/shells/org.kde.plasma.desktop/contents/logout`, matching the lockscreen clock, OpenRunde typography, user avatar, and floating translucent glass action orbs.

The lockscreen preferences file (`config/kscreenlockerrc`) is kept for reference and is not automatically applied. This avoids replacing each user's lock-screen wallpaper and timing preferences with settings tied to one particular machine.

### SDDM login theme

The optional SDDM component installs the full `system/sddm/themes/MacSDDM` tree to `/usr/share/sddm/themes/MacSDDM` and then writes `/etc/sddm.conf.d/90-macsddm.conf`. This makes the theme self-contained: the configuration is never installed unless the matching theme files are available. The existing theme directory is backed up before replacement.

### GRUB boot theme

`system/grub/themes/outer-wilds-grub-theme` contains the theme files used by the reference `system/grub/grub` configuration. The installer deliberately does **not** copy these files, edit `/etc/default/grub`, or run `grub-mkconfig`, because a bad bootloader change can make a system unbootable. If you want to use the theme, install it manually after backing up `/etc/default/grub` and `/boot/grub/grub.cfg`.

### Krohnkite tiling script

`local/share/kwin/scripts/krohnkite` holds the complete Krohnkite KWin tiling script (29 files: `contents/code/script.js`, `contents/config/main.xml`, `contents/ui/`, locales, and icons). It is its own optional component in the installer, listed after **SDDM Login Theme**.

- Select it with `Space` in the TUI, `A` to select all, or pass `--include-krohnkite` in CLI mode. It is **off by default**.
- The installer copies it to `~/.local/share/kwin/scripts/krohnkite` (backed up first if it already exists).
- After installing, enable it in **System Settings → Window Management → KWin Scripts → Krohnkite**, then log out or restart KWin.
- `fish sync-dots` copies the directory back to `$REPO/local/share/kwin/scripts/krohnkite` for version control.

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
- **MacSDDM** login theme by Magenta, MIT licensed, from [MagentaFNS/MacSDDM](https://github.com/MagentaFNS/MacSDDM).
- **Outer Wilds GRUB theme** by [Terofale](https://github.com/Terofale/outer-wilds-grub-theme); the upstream repository does not declare a license.
