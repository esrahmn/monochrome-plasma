# monochrome-plasma

Minimalist monochrome **KDE Plasma 6** dotfiles on **CachyOS** featuring a custom **Liquid Glass** lockscreen, **Klassy**, **Darkly**, custom **WhiteSur-Monochrome** icons, **Bibata-Modern-Classic** cursor, and a **Fish + Starship + Fastfetch + Cava** terminal setup.

## Screenshots

| Desktop | Liquid Glass Lockscreen |
| :---: | :---: |
| ![Desktop](screenshots/desktop.png) | ![Lockscreen](screenshots/lockscreen.png) |

## Prerequisites

Install the required packages on CachyOS / Arch Linux before running the installer:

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

> **Note:** `gum` is used as the default interactive installer UI and will be installed automatically if not present on your system.

## Installation

1. Clone this repository:

```bash
git clone https://github.com/esrahmn/monochrome-plasma.git
cd monochrome-plasma
```

2. Run the interactive installer:

```bash
chmod +x install.sh
./install.sh
```

3. Use `Space` to toggle components and `Enter` to apply. Existing configs are automatically backed up to `~/.backup-monochrome-plasma-<timestamp>/`.

## Cursor & GTK Theme

- **Cursor:** **Bibata-Modern-Classic** (black with white outline, rounded edges), applied through `config/kcminputrc` (Plasma) and `config/gtk-3.0/settings.ini` + `config/gtk-4.0/settings.ini` (GTK apps).
- **GTK Theme:** `WhiteSur-Dark-grey` configured in `config/gtk-3.0/settings.ini` and `config/gtk-4.0/settings.ini`.

## Structure

- `config/` — KDE Plasma, KWin, Klassy, Darkly, GTK, Konsole, Fish, Starship, Fastfetch, and Cava configs
- `local/share/` — Custom Liquid Glass lockscreen QML (`org.kde.plasma.desktop`), `WhiteSur-Monochrome` icons, color schemes, and Plasma themes
- `system/` — MacSDDM and GRUB configurations
- `screenshots/` — Desktop and lockscreen previews
- `install.sh` — Interactive `gum`-based dotfiles installer

## Syncing Updates

To sync local changes back into this repository:

```fish
sync-dots
cd ~/monochrome-plasma
git add .
git commit -m "update configs"
git push
```
