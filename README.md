# monochrome-plasma

Minimalist monochrome **KDE Plasma 6** dotfiles for **CachyOS / Arch Linux** featuring a custom **Liquid Glass** lockscreen, **Klassy**, **Darkly**, **WhiteSur-Monochrome** icons, **Bibata-Modern-Classic** cursor, and a **Fish + Starship + Fastfetch + Cava** terminal setup.

## Screenshots

| Desktop | Liquid Glass Lockscreen |
| :---: | :---: |
| ![Desktop](https://private-us-east-1.manuscdn.com/sessionFile/YVsx61000f3vxbJO6LN0WQ/sandbox/oqPfaIOBRAfcVIKwa3GEEk-images_1795863772427_na1fn_L3RtcC9tb25vY2hyb21lLXBsYXNtYS1kcnktcnVuL3NjcmVlbnNob3RzL2Rlc2t0b3A.png?Policy=eyJTdGF0ZW1lbnQiOlt7IlJlc291cmNlIjoiaHR0cHM6Ly9wcml2YXRlLXVzLWVhc3QtMS5tYW51c2Nkbi5jb20vc2Vzc2lvbkZpbGUvWVZzeDYxMDAwZjN2eGJKTzZMTjBXUS9zYW5kYm94L29xUGZhSU9CUkFmY1ZJS3dhM0dFRWstaW1hZ2VzXzE3OTU4NjM3NzI0MjdfbmExZm5fTDNSdGNDOXRiMjV2WTJoeWIyMWxMWEJzWVhOdFlTMWtjbmt0Y25WdUwzTmpjbVZsYm5Ob2IzUnpMMlJsYzJ0MGIzQS5wbmciLCJDb25kaXRpb24iOnsiRGF0ZUxlc3NUaGFuIjp7IkFXUzpFcG9jaFRpbWUiOjE3OTcyOTI4MDB9fX1dfQ__&Key-Pair-Id=K2QY5QTL8JSY6C&Signature=MEQCIHTSVW~8HNNrofzAhfEKv0WCN-0YFO1VpGjboqEXUgBOAiAJExamPWCFwcxXcC9yJyK~CxS06WtbW8Y156eGmLr72Q__) | ![Lockscreen](https://private-us-east-1.manuscdn.com/sessionFile/YVsx61000f3vxbJO6LN0WQ/sandbox/oqPfaIOBRAfcVIKwa3GEEk-images_1795863772427_na1fn_L3RtcC9tb25vY2hyb21lLXBsYXNtYS1kcnktcnVuL3NjcmVlbnNob3RzL2xvY2tzY3JlZW4.png?Policy=eyJTdGF0ZW1lbnQiOlt7IlJlc291cmNlIjoiaHR0cHM6Ly9wcml2YXRlLXVzLWVhc3QtMS5tYW51c2Nkbi5jb20vc2Vzc2lvbkZpbGUvWVZzeDYxMDAwZjN2eGJKTzZMTjBXUS9zYW5kYm94L29xUGZhSU9CUkFmY1ZJS3dhM0dFRWstaW1hZ2VzXzE3OTU4NjM3NzI0MjdfbmExZm5fTDNSdGNDOXRiMjV2WTJoeWIyMWxMWEJzWVhOdFlTMWtjbmt0Y25WdUwzTmpjbVZsYm5Ob2IzUnpMMnh2WTJ0elkzSmxaVzQucG5nIiwiQ29uZGl0aW9uIjp7IkRhdGVMZXNzVGhhbiI6eyJBV1M6RXBvY2hUaW1lIjoxNzk3MjkyODAwfX19XX0_&Key-Pair-Id=K2QY5QTL8JSY6C&Signature=MEUCIQDBH3QZ9XbcFmlnfr4pDwoPBfOIT40ez3U2OngHJMlq9QIgKAaO9hvQJp89XT0lcYoRQczq3pChO0D9InlKmYnxi4A_) |

## Requirements

Install the desktop packages before applying their configurations:

```bash
# Official repositories
sudo pacman -S --needed plasma-desktop konsole fish starship fastfetch cava qt6-shadertools

# AUR packages (window style & cursor)
paru -S --needed klassy darkly-bin bibata-cursor-theme-bin
```

Install the **WhiteSur-Dark-grey** GTK theme from [WhiteSur-gtk-theme](https://github.com/vinceliuice/WhiteSur-gtk-theme):

```bash
git clone https://github.com/vinceliuice/WhiteSur-gtk-theme.git --depth=1
cd WhiteSur-gtk-theme
./install.sh -c Dark -t grey -l
```

The configs use **Inter** and **JetBrainsMono Nerd Font**; install those fonts if you want the same typography. `gum` is the installer's interactive UI and is installed automatically when missing on a pacman-based system.

## Installation

```bash
git clone https://github.com/esrahmn/monochrome-plasma.git
cd monochrome-plasma
./install.sh --dry-run
./install.sh
```

Run `./install.sh --dry-run` first to preview the selected components and destination paths. It does not install `gum`, create backups, call `sudo`, write configuration files, or restart Plasma. If `gum` is already installed, the preview uses its component picker; otherwise, it asks for component numbers in the terminal. Run `./install.sh` to apply the selected components for real.

Use `Space` to toggle components and `Enter` to apply. The desktop layout is a separate optional choice because it replaces the current panel, widgets, and application favorites. It is not included in the general Plasma/GTK selection. The layout preview config was made at 1536×864, so users with a different screen size may need to adjust panel positions. It no longer points to the repository owner's wallpaper or custom icon; wallpaper and icon choices remain under the user's control.

Existing user configs selected for replacement are backed up to `~/.backup-monochrome-plasma-<timestamp>/` before installation. If the optional SDDM component replaces system files, their backups are stored under the same folder's `system/` subdirectory. GRUB settings are included as a reference only and are never installed by this script.

## Components

- `config/` — KDE Plasma, KWin, Klassy, GTK, Konsole, Fish, Starship, Fastfetch, and Cava configs
- `local/share/` — Liquid Glass lockscreen QML, WhiteSur-Monochrome icons, color schemes, and Plasma themes
- `system/` — MacSDDM and GRUB reference configurations
- `screenshots/` — Desktop and lockscreen previews
- `install.sh` — Interactive `gum`-based installer

The lockscreen preferences file (`config/kscreenlockerrc`) is kept for reference and is not automatically applied. This avoids replacing each user's lock-screen preferences with settings tied to one particular machine or an optional theme they may not have installed.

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
