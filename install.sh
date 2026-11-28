#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.backup-monochrome-plasma-$(date +%Y%m%d-%H%M%S)"
HAS_BACKUP=false
DRY_RUN=false

usage() {
    printf 'Usage: %s [--dry-run] [--help]\n' "${0##*/}"
    printf '  --dry-run  Simulasikan pilihan dan file yang akan terdampak tanpa mengubah sistem.\n'
    printf '  --help     Tampilkan bantuan ini.\n'
}

case "${1:-}" in
    --dry-run)
        DRY_RUN=true
        shift
        ;;
    --help|-h)
        usage
        exit 0
        ;;
    "")
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac

if [ "$#" -gt 0 ]; then
    usage >&2
    exit 2
fi

# Install gum secara diam-diam jika belum ada
ensure_gum() {
    if command -v gum >/dev/null 2>&1; then
        return 0
    fi

    if command -v pacman >/dev/null 2>&1; then
        sudo -v
        if ! sudo pacman -Sy --noconfirm --needed gum >/dev/null 2>&1; then
            echo "Error: gum gagal dipasang lewat pacman. Coba pasang gum manual lalu jalankan installer lagi." >&2
            exit 1
        fi
    else
        echo "Error: gum tidak ditemukan dan package manager pacman tidak tersedia."
        exit 1
    fi
}

if [ "$DRY_RUN" = false ]; then
    ensure_gum
fi

# Tema warna monokrom untuk gum
export GUM_CHOOSE_CURSOR_FOREGROUND="#FFFFFF"
export GUM_CHOOSE_SELECTED_FOREGROUND="#FFFFFF"
export GUM_CHOOSE_HEADER_FOREGROUND="#9E9E9E"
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
        "Plasma, KWin, Klassy & GTK Configs" \
        "Desktop Layout (opsional; mengganti panel, widget, dan favorit aplikasi)" \
        "Liquid Glass Lockscreen" \
        "Icons, Color Schemes & Plasma Themes" \
        "Terminal & CLI (Fish, Starship, Fastfetch, Cava)" \
        "SDDM Login Theme Config (Butuh sudo)"
}

choose_components_without_gum() {
    local number=0
    local selection
    local index
    local -a indices=()

    printf 'Pilih komponen untuk simulasi (nomor dipisah spasi atau koma):\n' >&2
    while IFS= read -r label; do
        number=$((number + 1))
        printf '  %d) %s\n' "$number" "$label" >&2
    done < <(component_labels)
    printf 'Pilihan: ' >&2
    IFS= read -r selection || true
    IFS=', ' read -r -a indices <<< "$selection"

    for index in "${indices[@]}"; do
        case "$index" in
            1) printf '%s\n' "Plasma, KWin, Klassy & GTK Configs" ;;
            2) printf '%s\n' "Desktop Layout (opsional; mengganti panel, widget, dan favorit aplikasi)" ;;
            3) printf '%s\n' "Liquid Glass Lockscreen" ;;
            4) printf '%s\n' "Icons, Color Schemes & Plasma Themes" ;;
            5) printf '%s\n' "Terminal & CLI (Fish, Starship, Fastfetch, Cava)" ;;
            6) printf '%s\n' "SDDM Login Theme Config (Butuh sudo)" ;;
            "") ;;
            *)
                printf 'Pilihan tidak valid: %s\n' "$index" >&2
                return 2
                ;;
        esac
    done
}

is_selected() {
    printf '%s\n' "$CHOICES" | grep -Fqx -- "$1"
}

dry_run_target() {
    local source="$1"
    local target="$2"
    local state="akan dibuat"
    if [ -e "$target" ] || [ -L "$target" ]; then
        state="sudah ada; akan diganti setelah backup"
    fi
    printf '  - %s -> %s (%s)\n' "$source" "$target" "$state"
}

dry_run_config_files() {
    local item
    for item in "$@"; do
        if [ -e "$REPO_DIR/config/$item" ] || [ -L "$REPO_DIR/config/$item" ]; then
            dry_run_target "$REPO_DIR/config/$item" "$HOME/.config/$item"
        fi
    done
}

print_dry_run() {
    printf '\nDRY RUN — simulasi saja; tidak ada file yang ditulis.\n'
    printf 'gum: %s (tidak dipasang dalam dry-run)\n' "$(command -v gum >/dev/null 2>&1 && echo tersedia || echo tidak tersedia)"
    printf 'Backup yang akan digunakan jika file tujuan sudah ada: %s (belum dibuat)\n\n' "$BACKUP_DIR"

    if is_selected "Plasma, KWin, Klassy & GTK Configs"; then
        printf 'Plasma, KWin, Klassy & GTK:\n'
        dry_run_config_files kdeglobals plasmashellrc kwinrc darklyrc kglobalshortcutsrc kcminputrc klassy gtk-3.0 gtk-4.0
    fi
    if is_selected "Desktop Layout (opsional; mengganti panel, widget, dan favorit aplikasi)"; then
        printf 'Desktop layout opsional:\n'
        dry_run_config_files plasma-org.kde.plasma.desktop-appletsrc
    fi
    if is_selected "Liquid Glass Lockscreen"; then
        printf 'Liquid Glass Lockscreen:\n'
        dry_run_target "$REPO_DIR/local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen" "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen"
        printf '  - Backup existing shell bila ada: %s (tanpa menulis)\n' "$HOME/.local/share/plasma/shells/org.kde.plasma.desktop"
        printf '  - Membuat symlink untuk file shell Plasma lainnya dari /usr/share/plasma/shells/org.kde.plasma.desktop/\n'
    fi
    if is_selected "Icons, Color Schemes & Plasma Themes"; then
        printf 'Icons, Color Schemes & Plasma Themes:\n'
        local sub
        for sub in "icons/WhiteSur-Monochrome" "color-schemes" "plasma/desktoptheme" "plasma/look-and-feel"; do
            dry_run_target "$REPO_DIR/local/share/$sub" "$HOME/.local/share/$sub"
        done
    fi
    if is_selected "Terminal & CLI (Fish, Starship, Fastfetch, Cava)"; then
        printf 'Terminal & CLI:\n'
        dry_run_config_files fish starship.toml fastfetch cava konsolerc
        dry_run_target "$REPO_DIR/local/share/konsole" "$HOME/.local/share/konsole"
        printf '  - Fastfetch home token akan diganti saat instalasi sebenarnya.\n'
    fi
    if is_selected "SDDM Login Theme Config (Butuh sudo)"; then
        printf 'SDDM (instalasi sebenarnya memerlukan sudo):\n'
        if [ -d "/usr/share/sddm/themes/MacSDDM" ]; then
            dry_run_target "$REPO_DIR/system/sddm/MacSDDM-theme.conf" "/usr/share/sddm/themes/MacSDDM/theme.conf"
            dry_run_target "$REPO_DIR/system/sddm/sddm.conf.d/90-macsddm.conf" "/etc/sddm.conf.d/90-macsddm.conf"
        else
            printf '  - Dilewati: tema MacSDDM belum ada di /usr/share/sddm/themes/MacSDDM.\n'
        fi
    fi

    printf '\nRestart KWin/Plasma tidak dijalankan dalam dry-run.\n'
    printf 'Tidak ada sudo, pemasangan paket, backup, atau perubahan konfigurasi yang dilakukan.\n'
}

if command -v gum >/dev/null 2>&1; then
    clear
    gum style \
        --border rounded \
        --border-foreground "#FFFFFF" \
        --padding "1 3" \
        --margin "1 0" \
        --align center \
        "$(gum style --bold --foreground '#FFFFFF' 'MONOCHROME-PLASMA')" \
        "$(gum style --foreground '#9E9E9E' 'CachyOS • KDE Plasma 6 • Liquid Glass Lockscreen')"

    CHOICES=$(gum choose --no-limit \
        --header "Pilih komponen yang ingin dipasang (Spasi = pilih, Enter = lanjut):" \
        --selected "Plasma, KWin, Klassy & GTK Configs,Liquid Glass Lockscreen,Icons, Color Schemes & Plasma Themes,Terminal & CLI (Fish, Starship, Fastfetch, Cava)" \
        "Plasma, KWin, Klassy & GTK Configs" \
        "Desktop Layout (opsional; mengganti panel, widget, dan favorit aplikasi)" \
        "Liquid Glass Lockscreen" \
        "Icons, Color Schemes & Plasma Themes" \
        "Terminal & CLI (Fish, Starship, Fastfetch, Cava)" \
        "SDDM Login Theme Config (Butuh sudo)")
elif [ "$DRY_RUN" = true ]; then
    CHOICES=$(choose_components_without_gum)
else
    echo "Error: gum tidak tersedia setelah proses instalasi." >&2
    exit 1
fi

if [ -z "$CHOICES" ]; then
    if command -v gum >/dev/null 2>&1; then
        gum style --foreground "#9E9E9E" "Instalasi dibatalkan."
    else
        printf 'Tidak ada komponen dipilih.\n'
    fi
    exit 0
fi

if [ "$DRY_RUN" = true ]; then
    print_dry_run
    exit 0
fi

echo ""

# 1. Plasma, KWin, Klassy & GTK. Layout desktop pribadi tidak dipasang di sini.
if echo "$CHOICES" | grep -qx "Plasma, KWin, Klassy & GTK Configs"; then
    install_config_files "Memasang konfigurasi KDE Plasma, KWin, Klassy & GTK..." \
        kdeglobals plasmashellrc kwinrc darklyrc kglobalshortcutsrc kcminputrc klassy gtk-3.0 gtk-4.0
    gum style --foreground "#FFFFFF" "✓ Plasma, KWin, Klassy & GTK terpasang"
fi

# 2. Layout desktop opsional karena dapat mengganti panel, widget, dan favorit aplikasi.
if echo "$CHOICES" | grep -qx "Desktop Layout (opsional; mengganti panel, widget, dan favorit aplikasi)"; then
    install_config_files "Memasang layout desktop opsional..." \
        plasma-org.kde.plasma.desktop-appletsrc
    gum style --foreground "#FFFFFF" "✓ Layout desktop terpasang; wallpaper dan ikon gunakan default sistem"
fi

# 3. Custom Liquid Glass Lockscreen
if echo "$CHOICES" | grep -qx "Liquid Glass Lockscreen"; then
    DEST_SHELL="$HOME/.local/share/plasma/shells/org.kde.plasma.desktop"
    backup_target "$DEST_SHELL"
    gum spin --spinner dot --title "Memasang Liquid Glass Lockscreen..." -- bash -c '
        source_dir="$1"
        dest="$2"
        mkdir -p "$dest/contents"
        ln -sfn /usr/share/plasma/shells/org.kde.plasma.desktop/metadata.json "$dest/metadata.json"
        for item in /usr/share/plasma/shells/org.kde.plasma.desktop/contents/*; do
            name=$(basename "$item")
            [ "$name" != "lockscreen" ] && ln -sfn "$item" "$dest/contents/$name"
        done
        rm -rf "$dest/contents/lockscreen"
        cp -a "$source_dir/local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen" "$dest/contents/"
    ' _ "$REPO_DIR" "$DEST_SHELL"
    gum style --foreground "#FFFFFF" "✓ Liquid Glass Lockscreen terpasang"
fi

# 4. Icons, Color Schemes & Plasma Themes
if echo "$CHOICES" | grep -qx "Icons, Color Schemes & Plasma Themes"; then
    for sub in "icons/WhiteSur-Monochrome" "color-schemes" "plasma/desktoptheme" "plasma/look-and-feel"; do
        copy_config_item "$REPO_DIR/local/share/$sub" "$HOME/.local/share/$sub"
    done
    gum style --foreground "#FFFFFF" "✓ WhiteSur-Monochrome, Color Schemes & Plasma Themes terpasang"
fi

# 5. Terminal & CLI
if echo "$CHOICES" | grep -qx "Terminal & CLI (Fish, Starship, Fastfetch, Cava)"; then
    for item in fish starship.toml fastfetch cava konsolerc; do
        copy_config_item "$REPO_DIR/config/$item" "$HOME/.config/$item"
    done
    copy_config_item "$REPO_DIR/local/share/konsole" "$HOME/.local/share/konsole"

    # Ganti token template Fastfetch dengan direktori home pengguna saat instalasi.
    FASTFETCH_CONFIG="$HOME/.config/fastfetch/config.jsonc"
    if [ -f "$FASTFETCH_CONFIG" ]; then
        home_json="${HOME//\\/\\\\}"
        home_json="${home_json//\"/\\\"}"
        home_sed="${home_json//\\/\\\\}"
        home_sed="${home_sed//&/\\&}"
        home_sed="${home_sed//|/\\|}"
        sed -i "s|__MONOCHROME_HOME__|$home_sed|g" "$FASTFETCH_CONFIG"
    fi
    gum style --foreground "#FFFFFF" "✓ Konsole, Fish, Starship, Fastfetch & Cava terpasang"
fi

# 6. SDDM Config (backup sistem disimpan di folder backup pengguna)
if echo "$CHOICES" | grep -qx "SDDM Login Theme Config (Butuh sudo)"; then
    if [ -d "/usr/share/sddm/themes/MacSDDM" ]; then
        sudo -v
        backup_system_target "/usr/share/sddm/themes/MacSDDM/theme.conf"
        backup_system_target "/etc/sddm.conf.d/90-macsddm.conf"
        sudo cp -f "$REPO_DIR/system/sddm/MacSDDM-theme.conf" "/usr/share/sddm/themes/MacSDDM/theme.conf"
        sudo mkdir -p /etc/sddm.conf.d
        sudo cp -f "$REPO_DIR/system/sddm/sddm.conf.d/90-macsddm.conf" "/etc/sddm.conf.d/90-macsddm.conf"
        gum style --foreground "#FFFFFF" "✓ Konfigurasi MacSDDM terpasang"
    else
        gum style --foreground "#9E9E9E" "! Tema MacSDDM belum ada di /usr/share/sddm/themes/MacSDDM (dilewati)"
    fi
fi

echo ""
if [ "$HAS_BACKUP" = true ]; then
    gum style --foreground "#9E9E9E" "Backup config lama disimpan di: $BACKUP_DIR"
fi

if gum confirm "Muat ulang KWin & Plasma Shell sekarang agar perubahan langsung aktif?"; then
    qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
    systemctl --user restart plasma-plasmashell.service >/dev/null 2>&1 || true
fi

gum style \
    --border rounded \
    --border-foreground "#FFFFFF" \
    --padding "0 2" \
    --margin "1 0" \
    "Selesai! Tema monochrome-plasma berhasil diterapkan."
