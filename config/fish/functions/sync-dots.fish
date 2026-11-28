function sync-dots --description "Sync KDE Plasma monochrome dotfiles ke ~/monochrome-plasma"
    set -l REPO "$HOME/monochrome-plasma"
    mkdir -p "$REPO/config" "$REPO/local/share" "$REPO/system/sddm" "$REPO/system/grub" "$REPO/screenshots"

    function __copy_file
        if test -f "$argv[1]"
            mkdir -p (dirname "$argv[2]")
            cp -f "$argv[1]" "$argv[2]"
        end
    end

    function __copy_dir
        if test -d "$argv[1]"
            mkdir -p (dirname "$argv[2]")
            rm -rf "$argv[2]"
            cp -r "$argv[1]" "$argv[2]"
        end
    end

    # 1. Konfigurasi KDE Plasma, KWin, Klassy, & Darkly
    for f in kdeglobals plasma-org.kde.plasma.desktop-appletsrc plasmashellrc kwinrc klassyrc darklyrc kscreenlockerrc kglobalshortcutsrc kcminputrc konsolerc starship.toml
        __copy_file "$HOME/.config/$f" "$REPO/config/$f"
    end
    __copy_dir "$HOME/.config/klassy" "$REPO/config/klassy"

    # 2. Konfigurasi Terminal & CLI (Fish, Fastfetch, Cava)
    __copy_file "$HOME/.config/fish/config.fish" "$REPO/config/fish/config.fish"
    __copy_dir "$HOME/.config/fish/functions" "$REPO/config/fish/functions"
    __copy_dir "$HOME/.config/fastfetch" "$REPO/config/fastfetch"
    __copy_dir "$HOME/.config/cava" "$REPO/config/cava"

    # 3. Custom Liquid Glass Lockscreen & Aset Tema Lokal
    __copy_dir "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen" "$REPO/local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen"
    __copy_dir "$HOME/.local/share/icons/WhiteSur-dark" "$REPO/local/share/icons/WhiteSur-dark"
    __copy_dir "$HOME/.local/share/plasma/look-and-feel/Monochrome" "$REPO/local/share/plasma/look-and-feel/Monochrome"
    __copy_dir "$HOME/.local/share/plasma/desktoptheme" "$REPO/local/share/plasma/desktoptheme"
    __copy_dir "$HOME/.local/share/color-schemes" "$REPO/local/share/color-schemes"
    __copy_dir "$HOME/.local/share/konsole" "$REPO/local/share/konsole"

    # 4. Konfigurasi SDDM & GRUB (jika terbaca tanpa root)
    __copy_file "/usr/share/sddm/themes/MacSDDM/theme.conf" "$REPO/system/sddm/MacSDDM-theme.conf"
    __copy_dir "/etc/sddm.conf.d" "$REPO/system/sddm/sddm.conf.d"
    __copy_file "/etc/default/grub" "$REPO/system/grub/grub"

    # 5. File pendukung repo (hanya dibuat jika belum ada)
    touch "$REPO/screenshots/.gitkeep"
    if not test -f "$REPO/.gitignore"
        printf '%s\n' '.DS_Store' '*.bak' '*~' > "$REPO/.gitignore"
    end
    if not test -f "$REPO/README.md"
        printf '%s\n' \
            '# monochrome-plasma' \
            '' \
            'Minimalist monochrome KDE Plasma 6 dotfiles on CachyOS featuring custom Liquid Glass lockscreen, Klassy, Darkly, WhiteSur-dark monochrome icons, and Fish + Starship + Fastfetch setup.' \
            '' \
            '## Structure' \
            '- `config/` — KDE Plasma, KWin, Klassy, Darkly, Konsole, Fish, Starship, and Fastfetch configs' \
            '- `local/share/` — Custom Liquid Glass lockscreen QML (`org.kde.plasma.desktop`), monochrome icons, color schemes, and Plasma themes' \
            '- `system/` — MacSDDM and GRUB configurations' \
            '- `screenshots/` — Desktop and lockscreen previews' > "$REPO/README.md"
    end

    functions -e __copy_file __copy_dir
    echo "Selesai! Semua config berhasil disalin ke $REPO"
end
