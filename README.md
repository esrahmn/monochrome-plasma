# Monochrome Plasma — KDE Plasma 6 Dotfiles

Minimalist monochrome **KDE Plasma 6** dotfiles for **CachyOS / Arch Linux** featuring a custom **Monochrome Plasma** lockscreen and logout screen (Liquid Glass style), **Klassy**, **Darkly**, **Monochrome Plasma** icons, **Bibata-Modern-Classic** cursor, and a **Fish + Starship + Fastfetch + Cava** terminal setup.

**Keywords:** KDE Plasma 6, dotfiles, Arch Linux, CachyOS, monochrome theme, KWin, Klassy, Darkly, SDDM theme, GRUB theme, Fish, Starship, Fastfetch, Cava.

## Online Installation Guide

For the complete walkthrough—including prerequisites, installer modes, optional components, dry-run behavior, and backups—see the [full Installation Guide](https://monoplas-gi4nmnje.manus.space/#install). The instructions in this README remain available as a quick-start reference.

## Screenshots

| Lockscreen | Logout |
| :---: | :---: |
| ![Lockscreen](screenshots/lockscreen-preview.png) | ![Logout](screenshots/logout.png) |
| **Desktop** | **Fullscreen Preview** |
| ![Desktop](screenshots/desktop.png) | ![Fullscreen Preview](screenshots/fullscreenpreview.jpg) |

## Requirements

None beyond a fresh **CachyOS / Arch Linux** installation with `sudo`, `git`, and network access. `./install.sh` installs every required package itself (official repositories via `pacman`, AUR via `paru`/`yay`, bootstrapping `paru` if no helper is present), including **Klassy**, **Darkly**, **Bibata-Modern-Classic** cursor, **Inter**, and **JetBrainsMono Nerd Font**. The **Monochrome Plasma** GTK theme is bundled in `local/share/themes/MonoPlasma` and installed by `./install.sh`; no separate GTK theme build is required.

The installer uses Python's built-in `curses` module, so it needs no PySide6 or Qt GUI dependency. Python itself is installed by the installer if it is missing.

## Installation

```bash
git clone https://github.com/esrahmn/monochrome-plasma.git
cd monochrome-plasma
./install.sh
```

In an interactive terminal, `./install.sh` opens the curses TUI installer where you can move with `↑/↓`, toggle components with `Space`, switch **Dry run** (`D`) or **Verbose** (`V`), and press `Enter` to apply. `A` selects every component, including SDDM, GRUB and Krohnkite, but keeps the default wallpaper; the classic wallpaper stays an explicit opt-in. After a live install, `R` reloads KWin/Plasma; CLI mode accepts `--reload` to do the same automatically after a successful install. Use `./install.sh --cli` for plain terminal output, or `./install.sh --dry-run` for a non-interactive simulation. When run without an interactive terminal (for example through a pipe), the installer automatically stays in dry-run mode; add `--cli` to apply changes non-interactively. Pass `--all` (or `--include-sddm`, `--include-krohnkite`, `--include-grub`) to select the optional components; `--all` also keeps the default wallpaper. Use `--wallpaper-classic` to install the original wallpaper instead of the new default.

The desktop layout is its own component (selected by default) because it replaces panels, widgets, and pinned apps (existing files are backed up first). Untick it to keep your own layout.

- Made for a 1536×864 screen; other resolutions may need panel adjustments.
- The installer fills in this machine's home path and Plasma activity id.
- Reboot after installing instead of only logging out: plasmashell saves its running layout on exit, and a normal logout can overwrite the freshly installed panel layout.
- Ships the owner's wallpaper + launcher icon in `local/share/monochrome-plasma/` and installs them to `~/.local/share/monochrome-plasma/`.
- Also installs the pinned taskbar apps (Dolphin, Chrome, Spotify, Discord, VS Code, Steam, Claude Desktop). Apps your repos don't offer (Steam without `multilib`, Claude Desktop outside CachyOS) are skipped with a message, and their pins are removed from the taskbar instead of leaving dead icons.
- The Plasma component sets Google Chrome as the default browser (via `kdeglobals`). If you untick the layout, install Chrome yourself or change the default browser.

Existing user configs selected for replacement are backed up to `~/.backup-monochrome-plasma-<timestamp>/` before installation. If the optional SDDM component replaces system files, their backups are stored under the same folder's `system/` subdirectory. The SDDM component installs the complete MacSDDM theme before enabling it, so the login screen never points at a missing theme. The bootloader is only touched by the optional GRUB component described below, which is off by default.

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

- `config/` — KDE Plasma, KWin, Klassy, GTK, Konsole, Fish, Starship, Fastfetch, Cava, and KWin window rules configs
- `local/share/` — lockscreen/logout QML, icons, GTK theme, color schemes, Plasma themes, Konsole profiles and menu bar (`kxmlgui5`, version pinned high so Konsole updates do not reset it), Krohnkite script, bundled wallpaper + launcher icon
- `system/` — complete MacSDDM login theme, `outer-wilds-grub-theme`, and reference configurations (GRUB is applied by the optional installer group)
- `screenshots/` — Desktop, fullscreen, lockscreen, and logout previews
- `install.sh` — Curses TUI & CLI installer

### Lockscreen and logout

The Monochrome Plasma lock screen is a **Plasma shell override**, not a `Plasma/LookAndFeel` package. `install.sh` writes it to `~/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen`. KScreenLocker loads that shell package, selected by `[Greeter] Theme` in `kscreenlockerrc`; Monochrome Plasma sets it to `org.kde.plasma.desktop`.

The logout screen uses Plasma's shell `contents/logout`. `install.sh` copies the custom logout QML (`Logout.qml` and `LogoutControls.qml`) tracked in the repo into `~/.local/share/plasma/shells/org.kde.plasma.desktop/contents/logout`, matching the lockscreen clock, OpenRunde typography, user avatar, and floating translucent glass action orbs.

`install.sh` merges only the `[Greeter] Theme` entry from `config/kscreenlockerrc` into the existing `~/.config/kscreenlockerrc`, so each user's lock-screen wallpaper and timing preferences stay untouched.

### SDDM login theme

The optional SDDM component installs the full `system/sddm/themes/MacSDDM` tree to `/usr/share/sddm/themes/MacSDDM` and then writes `/etc/sddm.conf.d/90-macsddm.conf`. This makes the theme self-contained: the configuration is never installed unless the matching theme files are available. The existing theme directory is backed up before replacement. SDDM itself is not installed by the script; if the `sddm` binary is missing, the component is skipped and the installer exits non-zero instead of silently pretending it was applied.

### GRUB boot theme

The optional **GRUB Boot Theme** component (off by default) copies `system/grub/themes/outer-wilds-grub-theme` to `/boot/grub/themes/outer-wilds-grub-theme`, merges the theme-related keys (`GRUB_THEME`, `GRUB_GFXMODE`, `GRUB_GFXPAYLOAD_LINUX`) from `system/grub/grub` into `/etc/default/grub`, and runs `grub-mkconfig -o /boot/grub/grub.cfg`. The theme directory, `/etc/default/grub` and `/boot/grub/grub.cfg` are backed up to `~/.backup-monochrome-plasma-<timestamp>/system/...` first, and restored automatically if `grub-mkconfig` fails. Because a bad bootloader change can make a system unbootable, review the dry-run output before enabling it. GRUB itself is not installed by the script: if `grub-mkconfig` or `/etc/default/grub` is missing, the component is skipped and the installer exits non-zero.

### Krohnkite tiling script

`local/share/kwin/scripts/krohnkite` holds the complete Krohnkite KWin tiling script (29 files: `contents/code/script.js`, `contents/config/main.xml`, `contents/ui/`, locales, and icons). It is its own optional component in the installer, listed after **SDDM Login Theme**.

- Select it with `Space` in the TUI, `A` to select all, or pass `--include-krohnkite` in CLI mode. It is **off by default** and listed after **GRUB Boot Theme** in the TUI.
- The installer copies it to `~/.local/share/kwin/scripts/krohnkite` (backed up first if it already exists).
- After installing, enable it in **System Settings → Window Management → KWin Scripts → Krohnkite**, then log out or restart KWin.
- `fish sync-dots` copies the directory back to `$REPO/local/share/kwin/scripts/krohnkite` for version control.

## Syncing Updates

The Fish function `sync-dots` copies portable settings into the repo checkout: `~/monochrome-plasma` by default, or the path given with `sync-dots --repo <path>` / `MONOCHROME_REPO`. It intentionally skips the desktop panel layout and lockscreen preferences because those may contain machine-specific state. It syncs KWin window rules (`kwinrulesrc`), normalizes the Fastfetch home path, copies the bundled wallpaper + launcher icon so the repo stays in sync, and merges color schemes and Plasma themes instead of replacing them so repo-only assets are never deleted. It exits non-zero and prints an error if any file could not be copied.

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
