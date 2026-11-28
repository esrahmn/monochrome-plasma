#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.backup-monochrome-plasma-$(date +%Y%m%d-%H%M%S)"
HAS_BACKUP=false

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

ensure_gum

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

if [ -z "$CHOICES" ]; then
    gum style --foreground "#9E9E9E" "Instalasi dibatalkan."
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
