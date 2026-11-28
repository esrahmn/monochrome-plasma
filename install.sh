#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.backup-monochrome-plasma-$(date +%Y%m%d-%H%M%S)"
HAS_BACKUP=false
HAS_SKIPPED=false
DRY_RUN=false
VERBOSE=false
DRY_RUN_TOTAL=0
DRY_RUN_EXISTING=0
DRY_RUN_NEW=0
DRY_RUN_PATHS=()

usage() {
    printf 'Usage: %s [--dry-run] [--verbose] [--help]\n' "${0##*/}"
    printf '  --dry-run  Preview selected components without changing the system.\n'
    printf '  --verbose  Show individual paths with --dry-run.\n'
    printf '  --help     Show this help message.\n'
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --dry-run)
            DRY_RUN=true
            ;;
        --verbose)
            VERBOSE=true
            ;;
        --help|-h)
            usage
            exit 0
            ;;
        *)
            usage >&2
            exit 2
            ;;
    esac
    shift
done

if [ "$VERBOSE" = true ] && [ "$DRY_RUN" = false ]; then
    printf 'Error: --verbose can only be used with --dry-run.\n' >&2
    exit 2
fi

# Install gum automatically if it is not already available.
ensure_gum() {
    if command -v gum >/dev/null 2>&1; then
        return 0
    fi

    if command -v pacman >/dev/null 2>&1; then
        sudo -v
        if ! sudo pacman -S --noconfirm --needed gum >/dev/null 2>&1; then
            echo "Error: Failed to install gum with pacman. Check your repository configuration or install gum manually with 'sudo pacman -S --needed gum', then run the installer again." >&2
            exit 1
        fi
    else
        echo "Error: gum is not installed and the pacman package manager is unavailable."
        exit 1
    fi
}

if [ "$DRY_RUN" = false ]; then
    ensure_gum
fi

# Monochrome color theme for gum.
export GUM_CHOOSE_CURSOR_FOREGROUND="#FFFFFF"
export GUM_CHOOSE_SELECTED_FOREGROUND="#FFFFFF"
export GUM_CHOOSE_HEADER_FOREGROUND="#C4C4C4"
export GUM_CHOOSE_ITEM_FOREGROUND="#B3B3B3"
export GUM_CONFIRM_SELECTED_BACKGROUND="#FFFFFF"
export GUM_CONFIRM_SELECTED_FOREGROUND="#000000"
export GUM_CONFIRM_UNSELECTED_BACKGROUND="#1A1A1A"
export GUM_CONFIRM_UNSELECTED_FOREGROUND="#CCCCCC"
export GUM_SPIN_SPINNER_FOREGROUND="#FFFFFF"

backup_target() {
    local target="$1"
    if [ -e "$target" ] || [ -L "$target" ]; then
        if [ "$HAS_BACKUP" = false ]; then
            mkdir -p "$BACKUP_DIR"
        fi
        local rel="${target#"$HOME"/}"
        mkdir -p "$BACKUP_DIR/$(dirname "$rel")"
        cp -a "$target" "$BACKUP_DIR/$rel"
        HAS_BACKUP=true
    fi
}

backup_system_target() {
    local target="$1"
    if [ -e "$target" ] || [ -L "$target" ]; then
        if [ "$HAS_BACKUP" = false ]; then
            mkdir -p "$BACKUP_DIR"
        fi
        local rel="${target#/}"
        mkdir -p "$BACKUP_DIR/system/$(dirname "$rel")"
        sudo cp -a "$target" "$BACKUP_DIR/system/$rel"
        HAS_BACKUP=true
    fi
}

copy_config_item() {
    local src="$1"
    local dst="$2"
    if [ -e "$src" ] || [ -L "$src" ]; then
        local parent
        parent="$(dirname "$dst")"
        mkdir -p "$parent"
        local stage
        stage="$(mktemp -d "$parent/.monochrome-plasma.XXXXXX")"
        if ! cp -a "$src" "$stage/item"; then
            rm -rf "$stage"
            return 1
        fi
        backup_target "$dst"
        rm -rf "$dst"
        mv "$stage/item" "$dst"
        rmdir "$stage"
    fi
}

install_config_files() {
    local title="$1"
    shift
    local item
    mkdir -p "$HOME/.config"
    for item in "$@"; do
        if [ -e "$REPO_DIR/config/$item" ] || [ -L "$REPO_DIR/config/$item" ]; then
            backup_target "$HOME/.config/$item"
        fi
    done

    local stage
    stage="$(mktemp -d "$HOME/.config/.monochrome-plasma.XXXXXX")"
    for item in "$@"; do
        if [ -e "$REPO_DIR/config/$item" ] || [ -L "$REPO_DIR/config/$item" ]; then
            if ! cp -a "$REPO_DIR/config/$item" "$stage/$item"; then
                rm -rf "$stage"
                return 1
            fi
        fi
    done

    gum spin --spinner dot --title "$title" -- bash -c '
        destination="$1"
        staged="$2"
        shift 2
        for item in "$@"; do
            if [ -e "$staged/$item" ] || [ -L "$staged/$item" ]; then
                mkdir -p "$destination/$(dirname "$item")"
                rm -rf "$destination/$item"
                mv "$staged/$item" "$destination/$item"
            fi
        done
        rm -rf "$staged"
    ' _ "$HOME/.config" "$stage" "$@"
}

component_labels() {
    printf '%s\n' \
        "Plasma + KWin + GTK + Klassy" \
        "Desktop Layout (replaces panels and favorites)" \
        "Liquid Glass Lockscreen" \
        "Icons + Colors + Plasma Themes" \
        "Terminal & CLI (Fish / Starship / Fastfetch / Cava)" \
        "SDDM Login Theme (requires sudo)"
}

choose_components_without_gum() {
    local number=0
    local selection
    local index
    local -a indices=()

    printf 'Select components to preview (enter numbers separated by spaces or commas):\n' >&2
    while IFS= read -r label; do
        number=$((number + 1))
        printf '  %d) %s\n' "$number" "$label" >&2
    done < <(component_labels)
    printf 'Selection: ' >&2
    IFS= read -r selection || true
    IFS=', ' read -r -a indices <<< "$selection"

    for index in "${indices[@]}"; do
        case "$index" in
            1) printf '%s\n' "Plasma + KWin + GTK + Klassy" ;;
            2) printf '%s\n' "Desktop Layout (replaces panels and favorites)" ;;
            3) printf '%s\n' "Liquid Glass Lockscreen" ;;
            4) printf '%s\n' "Icons + Colors + Plasma Themes" ;;
            5) printf '%s\n' "Terminal & CLI (Fish / Starship / Fastfetch / Cava)" ;;
            6) printf '%s\n' "SDDM Login Theme (requires sudo)" ;;
            "") ;;
            *)
                printf 'Invalid selection: %s\n' "$index" >&2
                return 2
                ;;
        esac
    done
}

is_selected() {
    printf '%s\n' "$CHOICES" | grep -Fqx -- "$1"
}

dry_run_begin_component() {
    DRY_RUN_TOTAL=0
    DRY_RUN_EXISTING=0
    DRY_RUN_NEW=0
    DRY_RUN_PATHS=()
}

dry_run_target() {
    local source="$1"
    local target="$2"
    local state
    if [ -e "$target" ] || [ -L "$target" ]; then
        state="already exists; will be backed up before replacement"
        DRY_RUN_EXISTING=$((DRY_RUN_EXISTING + 1))
    else
        state="will be created"
        DRY_RUN_NEW=$((DRY_RUN_NEW + 1))
    fi
    DRY_RUN_TOTAL=$((DRY_RUN_TOTAL + 1))
    DRY_RUN_PATHS+=("$source -> $target ($state)")
}

dry_run_config_files() {
    local item
    for item in "$@"; do
        if [ -e "$REPO_DIR/config/$item" ] || [ -L "$REPO_DIR/config/$item" ]; then
            dry_run_target "$REPO_DIR/config/$item" "$HOME/.config/$item"
        fi
    done
}

dry_run_print_component() {
    local label="$1"
    local target_word="targets"
    local path
    if [ "$DRY_RUN_TOTAL" -eq 1 ]; then
        target_word="target"
    fi
    printf '  - %s: %d %s (%d to back up, %d new)\n' \
        "$label" "$DRY_RUN_TOTAL" "$target_word" "$DRY_RUN_EXISTING" "$DRY_RUN_NEW"
    if [ "$VERBOSE" = true ]; then
        for path in "${DRY_RUN_PATHS[@]}"; do
            printf '      - %s\n' "$path"
        done
    fi
}

print_dry_run() {
    printf '\nDRY RUN — no changes will be made.\n'
    printf 'Selected components:\n'

    if is_selected "Plasma + KWin + GTK + Klassy"; then
        dry_run_begin_component
        dry_run_config_files kdeglobals plasmashellrc kwinrc darklyrc kglobalshortcutsrc kcminputrc klassy gtk-3.0 gtk-4.0
        dry_run_print_component "Plasma, KWin, Klassy & GTK"
    fi
    if is_selected "Desktop Layout (replaces panels and favorites)"; then
        dry_run_begin_component
        dry_run_config_files plasma-org.kde.plasma.desktop-appletsrc
        dry_run_print_component "Desktop layout"
    fi
    if is_selected "Liquid Glass Lockscreen"; then
        dry_run_begin_component
        dry_run_target "$REPO_DIR/local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen" "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen"
        dry_run_print_component "Liquid Glass lockscreen"
        printf '      Existing shell tree will be backed up if present; shared files are linked from Plasma.\n'
    fi
    if is_selected "Icons + Colors + Plasma Themes"; then
        dry_run_begin_component
        local sub
        for sub in "icons/WhiteSur-Monochrome" "color-schemes" "plasma/desktoptheme" "plasma/look-and-feel"; do
            dry_run_target "$REPO_DIR/local/share/$sub" "$HOME/.local/share/$sub"
        done
        dry_run_print_component "Icons, color schemes & Plasma themes"
    fi
    if is_selected "Terminal & CLI (Fish / Starship / Fastfetch / Cava)"; then
        dry_run_begin_component
        dry_run_config_files fish starship.toml fastfetch cava konsolerc
        dry_run_target "$REPO_DIR/local/share/konsole" "$HOME/.local/share/konsole"
        dry_run_print_component "Terminal & CLI"
    fi
    if is_selected "SDDM Login Theme (requires sudo)"; then
        if [ -d "/usr/share/sddm/themes/MacSDDM" ]; then
            dry_run_begin_component
            dry_run_target "$REPO_DIR/system/sddm/MacSDDM-theme.conf" "/usr/share/sddm/themes/MacSDDM/theme.conf"
            dry_run_target "$REPO_DIR/system/sddm/sddm.conf.d/90-macsddm.conf" "/etc/sddm.conf.d/90-macsddm.conf"
            dry_run_print_component "SDDM system configuration"
        else
            printf '  - SDDM: skipped (MacSDDM theme not found).\n'
        fi
    fi

    printf '\nBackup folder (not created): %s\n' "$BACKUP_DIR"
    if [ "$VERBOSE" = false ]; then
    printf 'Use --dry-run --verbose to list individual source and destination paths.\n'
    fi
    printf 'No files or backups were changed, no packages were installed, and no sudo or restart commands were run.\n'
}

if command -v gum >/dev/null 2>&1; then
    clear
    gum style \
        --border rounded \
        --border-foreground "#FFFFFF" \
        --padding "1 2" \
        --margin "1 0" \
        --align center \
        "$(gum style --bold --foreground '#FFFFFF' 'MONOCHROME-PLASMA')" \
        "$(gum style --foreground '#C4C4C4' 'CachyOS • KDE Plasma 6')"

    CHOICES=$(gum choose --no-limit \
        --height 8 \
        --padding "0 1" \
        --header "Select components to install:" \
        --selected "Plasma + KWin + GTK + Klassy,Liquid Glass Lockscreen,Icons + Colors + Plasma Themes,Terminal & CLI (Fish / Starship / Fastfetch / Cava)" \
        "Plasma + KWin + GTK + Klassy" \
        "Desktop Layout (replaces panels and favorites)" \
        "Liquid Glass Lockscreen" \
        "Icons + Colors + Plasma Themes" \
        "Terminal & CLI (Fish / Starship / Fastfetch / Cava)" \
        "SDDM Login Theme (requires sudo)")
elif [ "$DRY_RUN" = true ]; then
    CHOICES=$(choose_components_without_gum)
else
    echo "Error: gum is still unavailable after installation." >&2
    exit 1
fi

if [ -z "$CHOICES" ]; then
    if command -v gum >/dev/null 2>&1; then
        gum style --foreground "#9E9E9E" "Installation cancelled."
    else
        printf 'No components selected.\n'
    fi
    exit 0
fi

if [ "$DRY_RUN" = true ]; then
    print_dry_run
    exit 0
fi

echo ""

# 1. Plasma, KWin, Klassy & GTK. The personal desktop layout is not installed here.
if echo "$CHOICES" | grep -qx "Plasma + KWin + GTK + Klassy"; then
    install_config_files "Installing KDE Plasma, KWin, Klassy & GTK configs..." \
        kdeglobals plasmashellrc kwinrc darklyrc kglobalshortcutsrc kcminputrc klassy gtk-3.0 gtk-4.0
fi

# 2. The optional desktop layout can replace panels, widgets, and application favorites.
if echo "$CHOICES" | grep -qx "Desktop Layout (replaces panels and favorites)"; then
    install_config_files "Installing optional desktop layout..." \
        plasma-org.kde.plasma.desktop-appletsrc
fi

# 3. Custom Liquid Glass Lockscreen
if echo "$CHOICES" | grep -qx "Liquid Glass Lockscreen"; then
    DEST_SHELL="$HOME/.local/share/plasma/shells/org.kde.plasma.desktop"
    backup_target "$DEST_SHELL"
    gum spin --spinner dot --title "Installing Liquid Glass Lockscreen..." -- bash -c '
        source_dir="$1"
        dest="$2"
        mkdir -p "$dest/contents"
        ln -sfn /usr/share/plasma/shells/org.kde.plasma.desktop/metadata.json "$dest/metadata.json"
        for item in /usr/share/plasma/shells/org.kde.plasma.desktop/contents/*; do
            name=$(basename "$item")
            [ "$name" != "lockscreen" ] && [ "$name" != "logout" ] && ln -sfn "$item" "$dest/contents/$name"
        done
        rm -rf "$dest/contents/lockscreen"
        cp -a "$source_dir/local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen" "$dest/contents/"
        rm -rf "$dest/contents/logout"
        cp -r /usr/share/plasma/shells/org.kde.plasma.desktop/contents/logout "$dest/contents/"
    ' _ "$REPO_DIR" "$DEST_SHELL"
fi

# 4. Icons + Color Schemes + Plasma Themes
if echo "$CHOICES" | grep -qx "Icons + Colors + Plasma Themes"; then
    for sub in "icons/WhiteSur-Monochrome" "color-schemes" "plasma/desktoptheme" "plasma/look-and-feel"; do
        copy_config_item "$REPO_DIR/local/share/$sub" "$HOME/.local/share/$sub"
    done
fi

# 5. Terminal & CLI
if echo "$CHOICES" | grep -qx "Terminal & CLI (Fish / Starship / Fastfetch / Cava)"; then
    for item in fish starship.toml fastfetch cava konsolerc; do
        copy_config_item "$REPO_DIR/config/$item" "$HOME/.config/$item"
    done
    copy_config_item "$REPO_DIR/local/share/konsole" "$HOME/.local/share/konsole"

    # Replace the Fastfetch template token with the user's home directory during installation.
    FASTFETCH_CONFIG="$HOME/.config/fastfetch/config.jsonc"
    if [ -f "$FASTFETCH_CONFIG" ]; then
        home_json="${HOME//\\/\\\\}"
        home_json="${home_json//\"/\\\"}"
        home_sed="${home_json//\\/\\\\}"
        home_sed="${home_sed//&/\\&}"
        home_sed="${home_sed//|/\\|}"
        sed -i "s|__MONOCHROME_HOME__|$home_sed|g" "$FASTFETCH_CONFIG"
    fi
fi

# 6. SDDM config (system backups are stored in the user's backup directory).
if echo "$CHOICES" | grep -qx "SDDM Login Theme (requires sudo)"; then
    if [ -d "/usr/share/sddm/themes/MacSDDM" ]; then
        sudo -v
        backup_system_target "/usr/share/sddm/themes/MacSDDM/theme.conf"
        backup_system_target "/etc/sddm.conf.d/90-macsddm.conf"
        sudo cp -f "$REPO_DIR/system/sddm/MacSDDM-theme.conf" "/usr/share/sddm/themes/MacSDDM/theme.conf"
        sudo mkdir -p /etc/sddm.conf.d
        sudo cp -f "$REPO_DIR/system/sddm/sddm.conf.d/90-macsddm.conf" "/etc/sddm.conf.d/90-macsddm.conf"
    else
        HAS_SKIPPED=true
        gum style --foreground "#9E9E9E" "! The MacSDDM theme is not present at /usr/share/sddm/themes/MacSDDM (skipped)"
    fi
fi

if gum confirm "Reload KWin & Plasma Shell now to apply the changes immediately?"; then
    qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
    systemctl --user restart plasma-plasmashell.service >/dev/null 2>&1 || true
fi

if [ "$HAS_SKIPPED" = true ]; then
    FINAL_MESSAGE="Installation complete; a selected component was skipped."
else
    FINAL_MESSAGE="All selected components have been installed."
fi
if [ "$HAS_BACKUP" = true ]; then
    FINAL_MESSAGE+=$'\nBackups saved to: '"$BACKUP_DIR"
fi

gum style \
    --border rounded \
    --border-foreground "#FFFFFF" \
    --padding "0 2" \
    --margin "1 0" \
    "$FINAL_MESSAGE"
