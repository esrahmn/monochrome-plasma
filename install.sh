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
        sudo pacman -Sy --noconfirm --needed gum >/dev/null 2>&1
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
            HAS_BACKUP=true
        fi
        local rel="${target#"$HOME"/}"
        mkdir -p "$BACKUP_DIR/$(dirname "$rel")"
        cp -a "$target" "$BACKUP_DIR/$rel" 2>/dev/null || true
    fi
}

copy_config_item() {
    local src="$1"
    local dst="$2"
    if [ -e "$src" ]; then
        backup_target "$dst"
        mkdir -p "$(dirname "$dst")"
        rm -rf "$dst"
        cp -r "$src" "$dst"
    fi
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
    "Liquid Glass Lockscreen" \
    "Icons, Color Schemes & Plasma Themes" \
    "Terminal & CLI (Fish, Starship, Fastfetch, Cava)" \
    "SDDM Login Theme Config (Butuh sudo)")

if [ -z "$CHOICES" ]; then
    gum style --foreground "#9E9E9E" "Instalasi dibatalkan."
    exit 0
fi

echo ""

# 1. Plasma, KWin, Klassy & GTK
if echo "$CHOICES" | grep -qx "Plasma, KWin, Klassy & GTK Configs"; then
    gum spin --spinner dot --title "Memasang konfigurasi KDE Plasma, KWin, Klassy & GTK..." -- bash -c '
        source_dir="$1"
        for item in kdeglobals plasma-org.kde.plasma.desktop-appletsrc plasmashellrc kwinrc darklyrc kscreenlockerrc kglobalshortcutsrc kcminputrc klassy gtk-3.0 gtk-4.0; do
            if [ -e "$source_dir/config/$item" ]; then
                mkdir -p "$HOME/.config"
                rm -rf "$HOME/.config/$item"
                cp -r "$source_dir/config/$item" "$HOME/.config/$item"
            fi
        done
    ' _ "$REPO_DIR"
    gum style --foreground "#FFFFFF" "✓ Plasma, KWin, Klassy & GTK terpasang"
fi

# 2. Custom Liquid Glass Lockscreen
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
        cp -r "$source_dir/local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen" "$dest/contents/"
    ' _ "$REPO_DIR" "$DEST_SHELL"
    gum style --foreground "#FFFFFF" "✓ Liquid Glass Lockscreen terpasang"
fi

# 3. Icons, Color Schemes & Plasma Themes
if echo "$CHOICES" | grep -qx "Icons, Color Schemes & Plasma Themes"; then
    for sub in "icons/WhiteSur-Monochrome" "color-schemes" "plasma/desktoptheme" "plasma/look-and-feel"; do
        copy_config_item "$REPO_DIR/local/share/$sub" "$HOME/.local/share/$sub"
    done
    gum style --foreground "#FFFFFF" "✓ WhiteSur-Monochrome, Color Schemes & Plasma Themes terpasang"
fi

# 4. Terminal & CLI
if echo "$CHOICES" | grep -qx "Terminal & CLI (Fish, Starship, Fastfetch, Cava)"; then
    for item in fish starship.toml fastfetch cava konsolerc; do
        copy_config_item "$REPO_DIR/config/$item" "$HOME/.config/$item"
    done
    copy_config_item "$REPO_DIR/local/share/konsole" "$HOME/.local/share/konsole"
    gum style --foreground "#FFFFFF" "✓ Konsole, Fish, Starship, Fastfetch & Cava terpasang"
fi

# 5. SDDM Config
if echo "$CHOICES" | grep -qx "SDDM Login Theme Config (Butuh sudo)"; then
    if [ -d "/usr/share/sddm/themes/MacSDDM" ]; then
        sudo -v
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
