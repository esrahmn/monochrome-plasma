function sync-dots --description "Sync portable KDE Plasma settings to ~/monochrome-plasma"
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
            set -l destination_parent (dirname "$argv[2]")
            mkdir -p "$destination_parent"
            set -l stage (mktemp -d "$destination_parent/.sync-dots.XXXXXX")
            cp -a "$argv[1]" "$stage/content"
            or begin
                rm -rf "$stage"
                return 1
            end
            if test -e "$argv[2]"; or test -L "$argv[2]"
                mv "$argv[2]" "$stage/previous"
            end
            mv "$stage/content" "$argv[2]"
            or begin
                if test -e "$stage/previous"
                    mv "$stage/previous" "$argv[2]"
                end
                rm -rf "$stage"
                return 1
            end
            rm -rf "$stage"
        end
    end

    # 1. Display settings. The panel layout and lockscreen are excluded because they
    #    often contain machine-specific wallpaper paths, resolutions, and widgets.
    for f in kdeglobals plasmashellrc kwinrc darklyrc kglobalshortcutsrc kcminputrc konsolerc starship.toml
        __copy_file "$HOME/.config/$f" "$REPO/config/$f"
    end

    # Strip entries that only make sense on this machine, or belong to tiling
    # scripts that are no longer used, so a sync never re-adds them.
    if test -f "$REPO/config/kglobalshortcutsrc"
        sed -i -e '/^Polonium/d' -e '/^activate widget [0-9]*=/d' -e '/^\[ActivityManager\]/,/^$/d' "$REPO/config/kglobalshortcutsrc"
    end
    if test -f "$REPO/config/kwinrc"
        sed -i -e '/^\[Script-polonium\]/,/^$/d' -e '/^poloniumEnabled=/d' -e '/^\[Tiling\]\[/,/^$/d' -e '/^\[Xwayland\]/,/^$/d' "$REPO/config/kwinrc"
    end
    __copy_file "$HOME/.config/kwinrulesrc" "$REPO/config/kwinrulesrc"
    __copy_dir "$HOME/.config/klassy" "$REPO/config/klassy"
    __copy_file "$HOME/.config/gtk-3.0/settings.ini" "$REPO/config/gtk-3.0/settings.ini"
    __copy_file "$HOME/.config/gtk-3.0/gtk.css" "$REPO/config/gtk-3.0/gtk.css"
    __copy_dir "$HOME/.config/gtk-3.0/assets" "$REPO/config/gtk-3.0/assets"
    __copy_file "$HOME/.config/gtk-4.0/settings.ini" "$REPO/config/gtk-4.0/settings.ini"
    __copy_file "$HOME/.config/gtk-4.0/gtk.css" "$REPO/config/gtk-4.0/gtk.css"
    __copy_dir "$HOME/.config/gtk-4.0/assets" "$REPO/config/gtk-4.0/assets"
    sed -i '/^gtk-xft-dpi=/d' "$REPO/config/gtk-3.0/settings.ini" "$REPO/config/gtk-4.0/settings.ini" 2>/dev/null

    # 2. Terminal & CLI. Store the Fastfetch path as a portable template.
    __copy_file "$HOME/.config/fish/config.fish" "$REPO/config/fish/config.fish"
    __copy_dir "$HOME/.config/fish/functions" "$REPO/config/fish/functions"
    # Personal helpers (GitHub account switchers) stay local and never go in the repo.
    rm -f "$REPO/config/fish/functions/gh-kampus.fish" "$REPO/config/fish/functions/gh-me.fish"
    __copy_dir "$HOME/.config/fastfetch" "$REPO/config/fastfetch"
    set -l fastfetch_config "$REPO/config/fastfetch/config.jsonc"
    if test -f "$fastfetch_config"
        set -l temp_config "$fastfetch_config.tmp"
        string replace -a -- "$HOME" "__MONOCHROME_HOME__" < "$fastfetch_config" > "$temp_config"
        mv "$temp_config" "$fastfetch_config"
    end
    __copy_dir "$HOME/.config/cava" "$REPO/config/cava"

    # 3. Custom Monochrome Plasma lockscreen and local theme assets.
    __copy_dir "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen" "$REPO/local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen"
    __copy_dir "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop/contents/logout" "$REPO/local/share/plasma/shells/org.kde.plasma.desktop/contents/logout"
    __copy_dir "$HOME/.local/share/icons/MonoPlasma" "$REPO/local/share/icons/MonoPlasma"
    __copy_dir "$HOME/.local/share/themes/MonoPlasma" "$REPO/local/share/themes/MonoPlasma"
    __copy_dir "$HOME/.local/share/plasma/look-and-feel/com.esra.monochrome-plasma" "$REPO/local/share/plasma/look-and-feel/com.esra.monochrome-plasma"
    __copy_dir "$HOME/.local/share/plasma/desktoptheme" "$REPO/local/share/plasma/desktoptheme"
    __copy_dir "$HOME/.local/share/color-schemes" "$REPO/local/share/color-schemes"
    __copy_dir "$HOME/.local/share/konsole" "$REPO/local/share/konsole"
    __copy_dir "$HOME/.local/share/kxmlgui5/konsole" "$REPO/local/share/kxmlgui5/konsole"
    __copy_dir "$HOME/.local/share/kwin/scripts/krohnkite" "$REPO/local/share/kwin/scripts/krohnkite"
    # Merge instead of replace: the repo also bundles assets this machine does not
    # have (e.g. the classic wallpaper), and a sync must never delete them.
    if test -d "$HOME/.local/share/monochrome-plasma"
        mkdir -p "$REPO/local/share/monochrome-plasma"
        cp -a "$HOME/.local/share/monochrome-plasma/." "$REPO/local/share/monochrome-plasma/"
    end
    __copy_file "$HOME/.local/share/applications/com.anthropic.Claude.desktop" "$REPO/local/share/applications/com.anthropic.Claude.desktop"

    # 4. SDDM & GRUB configs (when readable without root).
    __copy_dir "/etc/sddm.conf.d" "$REPO/system/sddm/sddm.conf.d"
    __copy_file "/etc/default/grub" "$REPO/system/grub/grub"

    # 5. Repository support files (created only if they do not already exist).
    touch "$REPO/screenshots/.gitkeep"
    if not test -f "$REPO/.gitignore"
        printf '%s\n' '.DS_Store' '*.bak' '*~' '.env' '.env.*' '!.env.example' '*.pem' '*.key' '*.swp' > "$REPO/.gitignore"
    end
    if not test -f "$REPO/README.md"
        printf '%s\n' \
            '# Monochrome Plasma' \
            '' \
            'Minimalist monochrome KDE Plasma 6 dotfiles for CachyOS and Arch Linux.' \
            '' \
            '## Structure' \
            '- `config/` — Portable KDE Plasma, GTK, terminal, and CLI configs' \
            '- `local/share/` — Monochrome Plasma lockscreen and logout QML, monochrome icons, GTK theme, color schemes, and Plasma themes' \
            '- `system/` — Optional SDDM and GRUB reference configs' \
            '- `screenshots/` — Desktop and lockscreen previews' > "$REPO/README.md"
    end

    functions -e __copy_file __copy_dir
    echo "Done! Portable settings copied to $REPO"
end
