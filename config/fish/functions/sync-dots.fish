function sync-dots --description "Sync portable KDE Plasma settings to the monochrome-plasma checkout"
    argparse 'r/repo=' -- $argv
    or return 1

    set -l REPO "$HOME/monochrome-plasma"
    if set -q _flag_repo
        set REPO $_flag_repo
    else if set -q MONOCHROME_REPO
        set REPO $MONOCHROME_REPO
    end
    set REPO (string replace -r '^~' "$HOME" -- $REPO)
    set -l failed 0

    if test -d "$REPO"; and not test -d "$REPO/.git"
        echo "warning: $REPO is not a git checkout; syncing anyway" >&2
    end
    mkdir -p "$REPO/config" "$REPO/local/share" "$REPO/system/sddm" "$REPO/system/grub" "$REPO/screenshots"
    or begin
        echo "error: cannot create repository directories under $REPO" >&2
        return 1
    end

    function __copy_file
        test -f "$argv[1]"; or return 0
        mkdir -p (dirname "$argv[2]"); or return 1
        cp -f "$argv[1]" "$argv[2]"; or return 1
    end

    function __copy_dir
        test -d "$argv[1]"; or return 0
        set -l destination_parent (dirname "$argv[2]")
        mkdir -p "$destination_parent"; or return 1
        set -l stage (mktemp -d "$destination_parent/.sync-dots.XXXXXX"); or return 1
        cp -a "$argv[1]" "$stage/content"
        or begin
            rm -rf "$stage"
            return 1
        end
        if test -e "$argv[2]"; or test -L "$argv[2]"
            mv "$argv[2]" "$stage/previous"
            or begin
                rm -rf "$stage"
                return 1
            end
        end
        mv "$stage/content" "$argv[2]"
        or begin
            if test -e "$stage/previous"; or test -L "$stage/previous"
                mv "$stage/previous" "$argv[2]"
                or begin
                    echo "error: could not restore $argv[2]; previous copy remains at $stage/previous" >&2
                    return 1
                end
            end
            rm -rf "$stage"
            return 1
        end
        rm -rf "$stage"
    end

    # Merge instead of replace for directories that may carry repo-only assets.
    function __merge_dir
        test -d "$argv[1]"; or return 0
        mkdir -p "$argv[2]"; or return 1
        cp -a "$argv[1]/." "$argv[2]/"; or return 1
    end

    # 1. Display settings. The panel layout and lockscreen are excluded because they
    #    often contain machine-specific wallpaper paths, resolutions, and widgets.
    for f in kdeglobals plasmashellrc kwinrc darklyrc kglobalshortcutsrc kcminputrc
        __copy_file "$HOME/.config/$f" "$REPO/config/$f"; or set failed 1
    end

    # Strip entries that only make sense on this machine, or belong to tiling
    # scripts that are no longer used, so a sync never re-adds them.
    if test -f "$REPO/config/kglobalshortcutsrc"
        sed -i -e '/^Polonium/d' -e '/^activate widget [0-9]*=/d' -e '/^\[ActivityManager\]/,/^$/d' -e '/^ActivityManager=/d' "$REPO/config/kglobalshortcutsrc"
        or set failed 1
    end
    if test -f "$REPO/config/kwinrc"
        sed -i -e '/^\[Script-polonium\]/,/^$/d' -e '/^poloniumEnabled=/d' -e '/^\[Tiling\]\[/,/^$/d' -e '/^\[Xwayland\]/,/^$/d' "$REPO/config/kwinrc"
        or set failed 1
    end
    __copy_file "$HOME/.config/kwinrulesrc" "$REPO/config/kwinrulesrc"; or set failed 1
    # Window rules can embed a home path in the wmclass; drop it so the repo stays portable.
    if test -f "$REPO/config/kwinrulesrc"
        sed -i -E 's# \(/home/[^)]*\)##' "$REPO/config/kwinrulesrc"; or set failed 1
    end
    __copy_dir "$HOME/.config/klassy" "$REPO/config/klassy"; or set failed 1
    __copy_file "$HOME/.config/gtk-3.0/settings.ini" "$REPO/config/gtk-3.0/settings.ini"; or set failed 1
    __copy_file "$HOME/.config/gtk-3.0/gtk.css" "$REPO/config/gtk-3.0/gtk.css"; or set failed 1
    __copy_file "$HOME/.config/gtk-3.0/colors.css" "$REPO/config/gtk-3.0/colors.css"; or set failed 1
    __copy_dir "$HOME/.config/gtk-3.0/assets" "$REPO/config/gtk-3.0/assets"; or set failed 1
    __copy_file "$HOME/.config/gtk-4.0/settings.ini" "$REPO/config/gtk-4.0/settings.ini"; or set failed 1
    __copy_file "$HOME/.config/gtk-4.0/gtk.css" "$REPO/config/gtk-4.0/gtk.css"; or set failed 1
    # GTK requires @import to be the first statement; normalize the order after sync.
    set -l gtk4_css "$REPO/config/gtk-4.0/gtk.css"
    if test -f "$gtk4_css"; and grep -q "@import 'colors.css'" "$gtk4_css"
        sed -i "/@import 'colors.css';/d" "$gtk4_css"; or set failed 1
        sed -i "1i @import 'colors.css';" "$gtk4_css"; or set failed 1
        sed -i '2{/^$/d}' "$gtk4_css"; or set failed 1
    end
    __copy_file "$HOME/.config/gtk-4.0/gtk-dark.css" "$REPO/config/gtk-4.0/gtk-dark.css"; or set failed 1
    __copy_file "$HOME/.config/gtk-4.0/colors.css" "$REPO/config/gtk-4.0/colors.css"; or set failed 1
    __copy_dir "$HOME/.config/gtk-4.0/assets" "$REPO/config/gtk-4.0/assets"; or set failed 1
    for f in "$REPO/config/gtk-3.0/settings.ini" "$REPO/config/gtk-4.0/settings.ini"
        if test -f "$f"
            sed -i '/^gtk-xft-dpi=/d' "$f"; or set failed 1
        end
    end

    # 2. Terminal & CLI. Store the Fastfetch path as a portable template.
    __copy_dir "$HOME/.config/kitty" "$REPO/config/kitty"; or set failed 1
    __copy_file "$HOME/.config/konsolerc" "$REPO/config/konsolerc"; or set failed 1
    __copy_file "$HOME/.config/starship.toml" "$REPO/config/starship.toml"; or set failed 1
    __copy_file "$HOME/.config/fish/config.fish" "$REPO/config/fish/config.fish"; or set failed 1
    __copy_dir "$HOME/.config/fish/functions" "$REPO/config/fish/functions"; or set failed 1
    # Personal helpers (GitHub account switchers, local database toggles) stay
    # local and never go in the repo.
    rm -f "$REPO/config/fish/functions/gh-kampus.fish" "$REPO/config/fish/functions/gh-me.fish" \
        "$REPO/config/fish/functions/db-on.fish" "$REPO/config/fish/functions/db-off.fish"
    __copy_dir "$HOME/.config/fastfetch" "$REPO/config/fastfetch"; or set failed 1
    set -l fastfetch_config "$REPO/config/fastfetch/config.jsonc"
    if test -f "$fastfetch_config"
        grep -Fq -- "$HOME" "$fastfetch_config"
        set -l home_path_match_status $status
        if test $home_path_match_status -eq 0
            set -l temp_config "$fastfetch_config.tmp"
            if string replace -a -- "$HOME" "__MONOCHROME_HOME__" < "$fastfetch_config" > "$temp_config"
                mv "$temp_config" "$fastfetch_config"
                or begin
                    rm -f "$temp_config"
                    set failed 1
                end
            else
                rm -f "$temp_config"
                set failed 1
            end
        else if test $home_path_match_status -gt 1
            set failed 1
        end
    end
    __copy_dir "$HOME/.config/cava" "$REPO/config/cava"; or set failed 1

    # 3. Custom Monochrome Plasma lockscreen and local theme assets.
    __copy_dir "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen" "$REPO/local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen"; or set failed 1
    __copy_dir "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop/contents/logout" "$REPO/local/share/plasma/shells/org.kde.plasma.desktop/contents/logout"; or set failed 1
    __copy_dir "$HOME/.local/share/icons/MonoPlasma" "$REPO/local/share/icons/MonoPlasma"; or set failed 1
    __copy_dir "$HOME/.local/share/themes/MonoPlasma" "$REPO/local/share/themes/MonoPlasma"; or set failed 1
    __copy_dir "$HOME/.local/share/plasma/look-and-feel/com.esra.monochrome-plasma" "$REPO/local/share/plasma/look-and-feel/com.esra.monochrome-plasma"; or set failed 1
    # Merge these instead of replacing them: the repo also bundles assets this
    # machine does not have (e.g. the classic wallpaper, Macmono color scheme),
    # and a sync must never delete them.
    __merge_dir "$HOME/.local/share/plasma/desktoptheme" "$REPO/local/share/plasma/desktoptheme"; or set failed 1
    __merge_dir "$HOME/.local/share/color-schemes" "$REPO/local/share/color-schemes"; or set failed 1
    __copy_dir "$HOME/.local/share/konsole" "$REPO/local/share/konsole"; or set failed 1
    __copy_dir "$HOME/.local/share/kxmlgui5/konsole" "$REPO/local/share/kxmlgui5/konsole"; or set failed 1
    # Keep the local Konsole menu override active across Konsole releases: KXMLGUI
    # only honors an override whose version is not older than the built-in one.
    for f in "$REPO/local/share/kxmlgui5/konsole/konsoleui.rc" "$REPO/local/share/kxmlgui5/konsole/sessionui.rc"
        if test -f "$f"
            sed -i -E 's/(<gui name="(konsole|session)" version=")[0-9]+(")/\19999\3/' "$f"; or set failed 1
        end
    end
    __copy_dir "$HOME/.local/share/kwin/scripts/krohnkite" "$REPO/local/share/kwin/scripts/krohnkite"; or set failed 1
    __merge_dir "$HOME/.local/share/monochrome-plasma" "$REPO/local/share/monochrome-plasma"; or set failed 1
    __copy_file "$HOME/.local/share/applications/com.anthropic.Claude.desktop" "$REPO/local/share/applications/com.anthropic.Claude.desktop"; or set failed 1

    # 4. SDDM & GRUB configs (when readable without root).
    __copy_dir "/etc/sddm.conf.d" "$REPO/system/sddm/sddm.conf.d"; or set failed 1
    __copy_file "/etc/default/grub" "$REPO/system/grub/grub"; or set failed 1

    # 5. Repository support files (created only if they do not already exist).
    touch "$REPO/screenshots/.gitkeep"; or set failed 1
    if not test -f "$REPO/.gitignore"
        printf '%s\n' '.DS_Store' '*.bak' '*~' '.env' '.env.*' '!.env.example' '*.pem' '*.key' '*.swp' > "$REPO/.gitignore"
        or set failed 1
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
        or set failed 1
    end

    functions -e __copy_file __copy_dir __merge_dir
    if test $failed -ne 0
        echo "Done with errors: some files could not be copied to $REPO" >&2
        return 1
    end
    echo "Done! Portable settings copied to $REPO"
end
