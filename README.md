# monochrome-plasma

Minimalist monochrome KDE Plasma 6 dotfiles on CachyOS featuring custom Liquid Glass lockscreen, Klassy, Darkly, custom WhiteSur-Monochrome icons, and Fish + Starship + Fastfetch setup.

## Structure
- `config/` — KDE Plasma, KWin, Klassy, Darkly, Konsole, Fish, Starship, and Fastfetch configs
- `local/share/` — Custom Liquid Glass lockscreen QML (`org.kde.plasma.desktop`), monochrome icons, color schemes, and Plasma themes
- `system/` — MacSDDM and GRUB configurations
- `screenshots/` — Desktop and lockscreen previews

## Cursor
Cursor theme is **Bibata-Modern-Classic** (black with white outline, rounded edges). The theme itself is not bundled in this repo; install it from the AUR:

```
paru -S bibata-cursor-theme-bin
```

It is applied through `config/kcminputrc` (Plasma) and `config/gtk-3.0/settings.ini` + `config/gtk-4.0/settings.ini` (GTK apps). GTK settings also set the `WhiteSur-Dark-grey` GTK theme, which comes from [WhiteSur-gtk-theme](https://github.com/vinceliuice/WhiteSur-gtk-theme) (`./install.sh -c Dark -t grey -l`).
