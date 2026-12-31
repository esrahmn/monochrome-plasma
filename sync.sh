#!/usr/bin/env bash
# Pull this machine's portable configs back into the checkout.
#
# install.sh goes one way (repo -> machine). This goes the other way and is a
# maintainer tool: it writes what is live on this computer into the working
# tree so the change can be reviewed, committed and published.
#
#   ./sync.sh              copy what changed and list it
#   ./sync.sh --dry-run    show what would change, write nothing
#   ./sync.sh --check      sync twice and fail if the second pass moves a file
#   ./sync.sh --repo DIR   sync into another checkout (or $MONOCHROME_REPO)

set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO="${MONOCHROME_REPO:-$SCRIPT_DIR}"
DRY_RUN=0
CHECK=0
FAILED=0
ADDED=0
CHANGED=0
SAME=0
REMOVED=0

usage() {
    cat <<'EOF'
Usage: ./sync.sh [options]

  -n, --dry-run    report what would change, write nothing
  -c, --check      sync, then sync again and fail if anything still moves
  -r, --repo DIR   checkout to write into (default: $MONOCHROME_REPO or
                   the checkout containing sync.sh)
  -h, --help       this text
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        -n|--dry-run) DRY_RUN=1; shift ;;
        -c|--check) CHECK=1; shift ;;
        -r|--repo) REPO="${2:?--repo needs a directory}"; shift 2 ;;
        --repo=*) REPO="${1#*=}"; shift ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'sync: unknown argument: %s\n' "$1" >&2; exit 2 ;;
    esac
done

if [ "${REPO:0:1}" = "~" ]; then
    REPO="$HOME/${REPO#\~}"
fi
requested="$REPO"
if ! REPO="$(cd "$REPO" 2>/dev/null && pwd)"; then
    printf 'error: no checkout at %s\n' "$requested" >&2
    exit 1
fi
if [ "$REPO" = "$HOME" ]; then
    printf 'error: refusing to sync into your home folder; pass the checkout instead\n' >&2
    exit 1
fi
[ -d "$REPO/.git" ] || printf 'warning: %s is not a git checkout; syncing anyway\n' "$REPO" >&2

note() { printf '  %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
err() { printf 'error: %s\n' "$*" >&2; }

# ---------------------------------------------------------------------------
# What gets published.
#
# Sources are relative to $HOME unless they start with a slash, destinations are
# relative to the checkout. Each path sits in exactly one list, which is what
# stops two rules from fighting over the same file:
#
#   FILES   single files: "source|destination|cleanup"
#   DIRS    folders taken over as a whole, the checkout copy ends up identical
#   MERGED  folders copied over, files only the checkout has are kept
#   NEVER   paths that must not exist in the checkout at all
#
# The third field of FILES names the cleanup (below) applied to a copy of the
# file before it is compared, so what lands in the checkout is what a dry run
# shows. "-" means the file goes in as it is.
# ---------------------------------------------------------------------------

FILES=(
    ".config/kdeglobals|config/kdeglobals|-"
    ".config/plasmashellrc|config/plasmashellrc|-"
    ".config/kwinrc|config/kwinrc|strip_kwin_scripts"
    ".config/monoplasmadecorc|config/monoplasmadecorc|-"
    ".config/darklyrc|config/darklyrc|-"
    ".config/kglobalshortcutsrc|config/kglobalshortcutsrc|strip_legacy_shortcuts"
    ".config/kcminputrc|config/kcminputrc|-"
    ".config/kwinrulesrc|config/kwinrulesrc|strip_rule_home"
    ".config/konsolerc|config/konsolerc|-"
    ".config/starship.toml|config/starship.toml|-"
    ".config/fish/config.fish|config/fish/config.fish|-"
    ".config/fish/functions/asciiquarium.fish|config/fish/functions/asciiquarium.fish|-"
    ".config/gtk-3.0/settings.ini|config/gtk-3.0/settings.ini|strip_dpi"
    ".config/gtk-3.0/gtk.css|config/gtk-3.0/gtk.css|-"
    ".config/gtk-3.0/colors.css|config/gtk-3.0/colors.css|-"
    ".config/gtk-4.0/settings.ini|config/gtk-4.0/settings.ini|strip_dpi"
    ".config/gtk-4.0/gtk.css|config/gtk-4.0/gtk.css|gtk_import_first"
    ".config/gtk-4.0/gtk-dark.css|config/gtk-4.0/gtk-dark.css|-"
    ".config/gtk-4.0/colors.css|config/gtk-4.0/colors.css|-"
    ".config/fastfetch/config.jsonc|config/fastfetch/config.jsonc|home_placeholder"
    ".local/share/kxmlgui5/konsole/konsoleui.rc|local/share/kxmlgui5/konsole/konsoleui.rc|pin_kxmlgui_version"
    ".local/share/kxmlgui5/konsole/sessionui.rc|local/share/kxmlgui5/konsole/sessionui.rc|pin_kxmlgui_version"
    ".local/share/applications/com.anthropic.Claude.desktop|local/share/applications/com.anthropic.Claude.desktop|-"
    ".local/bin/monochrome-runner|local/bin/monochrome-runner|-"
    ".config/systemd/user/monochrome-runner.service|config/systemd/user/monochrome-runner.service|-"
    ".config/systemd/user/plasma-plasmashell.service.d/monochrome-osd.conf|config/systemd/user/plasma-plasmashell.service.d/monochrome-osd.conf|-"
    ".config/environment.d/90-monochrome-osd.conf|config/environment.d/90-monochrome-osd.conf|-"
    ".local/share/plasma/shells/org.kde.plasma.desktop/contents/configuration/AboutPlugin.qml|local/share/plasma/shells/org.kde.plasma.desktop/contents/configuration/AboutPlugin.qml|-"
    "/usr/local/bin/abdm-monochrome-tray|system/pacman/abdm-monochrome-tray|-"
    "/etc/pacman.d/hooks/abdm-monochrome-tray.hook|system/pacman/abdm-monochrome-tray.hook|-"
    "/etc/default/grub|system/grub/grub|-"
)

DIRS=(
    ".config/gtk-3.0/assets|config/gtk-3.0/assets"
    ".config/gtk-4.0/assets|config/gtk-4.0/assets"
    ".config/kitty|config/kitty"
    ".config/fastfetch/logo|config/fastfetch/logo"
    ".config/cava|config/cava"
    ".local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen|local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen"
    ".local/share/plasma/shells/org.kde.plasma.desktop/contents/logout|local/share/plasma/shells/org.kde.plasma.desktop/contents/logout"
    ".local/share/icons/MonoPlasma|local/share/icons/MonoPlasma"
    ".local/share/themes/MonoPlasma|local/share/themes/MonoPlasma"
    ".local/share/plasma/look-and-feel/com.esra.monochrome-plasma|local/share/plasma/look-and-feel/com.esra.monochrome-plasma"
    ".local/share/konsole|local/share/konsole"
    ".local/share/kwin/scripts/krohnkite|local/share/kwin/scripts/krohnkite"
    ".local/share/kwin/tabbox/monochrome_tabbox|local/share/kwin/tabbox/monochrome_tabbox"
    ".local/share/plasma/plasmoids/com.esra.monochrome-media|local/share/plasma/plasmoids/com.esra.monochrome-media"
    ".local/share/plasma/plasmoids/com.esra.monochrome-launcher|local/share/plasma/plasmoids/com.esra.monochrome-launcher"
    ".local/share/plasma/plasmoids/com.esra.monochrome-network|local/share/plasma/plasmoids/com.esra.monochrome-network"
    ".local/share/plasma/plasmoids/com.esra.monochrome-control-center|local/share/plasma/plasmoids/com.esra.monochrome-control-center"
    ".local/share/plasma/plasmoids/com.esra.monochrome-clock|local/share/plasma/plasmoids/com.esra.monochrome-clock"
    "/etc/sddm.conf.d|system/sddm/sddm.conf.d"
    "/usr/share/plymouth/themes/monochrome-plasma|system/plymouth/themes/monochrome-plasma"
)

MERGED=(
    ".local/share/plasma/desktoptheme|local/share/plasma/desktoptheme"
    ".local/share/color-schemes|local/share/color-schemes"
    ".local/share/monochrome-plasma|local/share/monochrome-plasma"
)

# Personal helpers never leave this machine, and a theme another distro shipped
# must not sneak in through a folder copy.
NEVER=(
    "config/fish/functions/gh-kampus.fish"
    "config/fish/functions/gh-me.fish"
    "config/fish/functions/db-on.fish"
    "config/fish/functions/db-off.fish"
    "config/fish/functions/agentdesktop-on.fish"
    "config/fish/functions/agentdesktop-off.fish"
    "config/kitty/themes/noctalia.conf"
    "local/share/monochrome-plasma/qml/org/kde/plasma/workspace/osd/libplasmashell_osd.so"
)

# ---------------------------------------------------------------------------
# Cleanups: each one edits a copy of the file in place.
# ---------------------------------------------------------------------------

strip_legacy_shortcuts() {
    sed -i -e '/^Polonium/d' -e '/^activate widget [0-9]*=/d' \
        -e '/^\[ActivityManager\]/,/^$/d' -e '/^ActivityManager=/d' "$1"
}

strip_kwin_scripts() {
    sed -i -e '/^\[Script-polonium\]/,/^$/d' -e '/^poloniumEnabled=/d' \
        -e '/^\[Tiling\]\[/,/^$/d' -e '/^\[Xwayland\]/,/^$/d' "$1"
}

# Window rules can carry the home folder inside the wmclass.
strip_rule_home() {
    sed -i -E 's# \(/home/[^)]*\)##' "$1"
}

strip_dpi() {
    sed -i '/^gtk-xft-dpi=/d' "$1"
}

# GTK ignores an @import that is not the first statement.
gtk_import_first() {
    grep -q "@import 'colors.css'" "$1" || return 0
    sed -i "/@import 'colors.css';/d" "$1"
    sed -i "1i @import 'colors.css';" "$1"
    sed -i '2{/^$/d}' "$1"
}

# Konsole only honors a menu override whose version is not older than the
# built-in one, so pin it high across Konsole releases.
pin_kxmlgui_version() {
    sed -i -E 's/(<gui name="(konsole|session)" version=")[0-9]+(")/\19999\3/' "$1"
}

# Fastfetch stores its logo path as a template that install.sh fills in.
home_placeholder() {
    grep -Fq -- "$HOME" "$1" || return 0
    sed -i "s|$HOME|__MONOCHROME_HOME__|g" "$1"
}

check_cleanups() {
    local name
    for name in strip_legacy_shortcuts strip_kwin_scripts strip_rule_home strip_dpi \
        gtk_import_first pin_kxmlgui_version home_placeholder; do
        declare -F "$name" >/dev/null || { err "missing cleanup: $name"; return 1; }
    done
}

# ---------------------------------------------------------------------------
# Copy primitives
# ---------------------------------------------------------------------------

resolve_src() {
    case "$1" in
        /*) printf '%s\n' "$1" ;;
        *) printf '%s\n' "$HOME/$1" ;;
    esac
}

# Names in NEVER are skipped when two folders are compared, so a private helper
# sitting next to a published file does not make the folder look different on
# every single run.
never_name() {
    local rel name
    for rel in "${NEVER[@]}"; do
        name="${rel##*/}"
        [ "$name" = "$1" ] && return 0
    done
    return 1
}

# True when copying src over dest would change nothing.
dir_same() {
    local out line base
    out="$(diff -rq "$1" "$2" 2>&1)" || true
    [ -n "$out" ] || return 0
    while IFS= read -r line; do
        case "$line" in
            "Only in "*)
                base="${line##*: }"
                never_name "$base" || return 1
                ;;
            *) return 1 ;;
        esac
    done <<<"$out"
    return 0
}

# Merges only ever add or update, never delete, so compare one way.
merge_differs() {
    local f rel
    while IFS= read -r -d '' f; do
        rel="${f#"$1"/}"
        [ -f "$2/$rel" ] || return 0
        cmp -s "$f" "$2/$rel" || return 0
    done < <(find "$1" -type f -print0)
    return 1
}

publish_file() {
    local src dest rel cleanup tmp
    src="$(resolve_src "$1")"
    rel="$2"
    cleanup="$3"
    dest="$REPO/$rel"
    [ -f "$src" ] || return 0

    if [ "$DRY_RUN" -eq 1 ]; then
        tmp="$(mktemp)"
    else
        mkdir -p "$(dirname "$dest")"
        # Same folder as the target, so the move below is atomic.
        tmp="$(mktemp "$(dirname "$dest")/.sync-dots.XXXXXX")"
    fi
    cp -p "$src" "$tmp"

    if [ "$cleanup" != "-" ]; then
        if ! "$cleanup" "$tmp"; then
            rm -f "$tmp"
            err "cleanup $cleanup failed for $rel"
            return 1
        fi
    fi

    if [ -f "$dest" ] && cmp -s "$tmp" "$dest"; then
        rm -f "$tmp"
        SAME=$((SAME + 1))
        return 0
    fi
    if [ -f "$dest" ]; then
        CHANGED=$((CHANGED + 1))
        note "~ $rel"
    else
        ADDED=$((ADDED + 1))
        note "+ $rel"
    fi
    if [ "$DRY_RUN" -eq 1 ]; then
        rm -f "$tmp"
        return 0
    fi
    if ! mv -f "$tmp" "$dest"; then
        rm -f "$tmp"
        err "could not write $rel"
        return 1
    fi
}

# Folders are staged next to the target and moved into place, so an interrupted
# run leaves the previous copy untouched instead of half a folder.
publish_dir() {
    local src dest rel parent stage
    src="$(resolve_src "$1")"
    rel="$2"
    dest="$REPO/$rel"
    [ -d "$src" ] || return 0

    if [ -d "$dest" ] && dir_same "$src" "$dest"; then
        SAME=$((SAME + 1))
        return 0
    fi
    CHANGED=$((CHANGED + 1))
    note "~ $rel/"
    [ "$DRY_RUN" -eq 1 ] && return 0

    parent="$(dirname "$dest")"
    mkdir -p "$parent"
    stage="$(mktemp -d "$parent/.sync-dots.XXXXXX")"
    if ! cp -a "$src" "$stage/content"; then
        rm -rf "$stage"
        err "could not copy $1"
        return 1
    fi
    if [ -e "$dest" ] || [ -L "$dest" ]; then
        if ! mv "$dest" "$stage/previous"; then
            rm -rf "$stage"
            err "could not set aside $rel"
            return 1
        fi
    fi
    if ! mv "$stage/content" "$dest"; then
        if [ -e "$stage/previous" ]; then
            mv "$stage/previous" "$dest" || warn "previous $rel left in $stage"
        fi
        rm -rf "$stage"
        err "could not place $rel"
        return 1
    fi
    rm -rf "$stage"
}

# Copy over the top and keep whatever only the checkout has (wallpapers, color
# schemes and themes that are not installed on this machine).
merge_dir() {
    local src dest rel
    src="$(resolve_src "$1")"
    rel="$2"
    dest="$REPO/$rel"
    [ -d "$src" ] || return 0

    if [ -d "$dest" ] && ! merge_differs "$src" "$dest"; then
        SAME=$((SAME + 1))
        return 0
    fi
    CHANGED=$((CHANGED + 1))
    note "~ $rel/ (merged)"
    [ "$DRY_RUN" -eq 1 ] && return 0

    mkdir -p "$dest"
    if ! cp -a "$src/." "$dest/"; then
        err "could not merge $1"
        return 1
    fi
}

drop_never() {
    local rel
    for rel in "${NEVER[@]}"; do
        [ -e "$REPO/$rel" ] || [ -L "$REPO/$rel" ] || continue
        REMOVED=$((REMOVED + 1))
        note "- $rel"
        [ "$DRY_RUN" -eq 1 ] && continue
        rm -f "$REPO/$rel"
    done
}

# ---------------------------------------------------------------------------
# Guard rails
# ---------------------------------------------------------------------------

# This working tree gets published, so a key that leaked into a config file must
# stop the run before it can be committed.
scan_secrets() {
    local hits pattern
    local -a patterns=(
        '-----BEGIN [A-Z ]*PRIVATE KEY-----'
        'gh[pousr]_[A-Za-z0-9]{20,}'
        'github_pat_[A-Za-z0-9_]{20,}'
        'AKIA[0-9A-Z]{16}'
        'xox[abposr]-[A-Za-z0-9-]{10,}'
        'sk-[A-Za-z0-9_-]{20,}'
        'AIza[0-9A-Za-z_-]{30,}'
        'https://hooks\.slack\.com/services/[A-Za-z0-9/]+'
        'https://(discord|discordapp)\.com/api/webhooks/[0-9]+/[A-Za-z0-9_-]+'
        "(api[_-]?key|password|passwd|secret|token)[[:space:]]*[=:][[:space:]]*[\"']?[A-Za-z0-9][A-Za-z0-9_./+:@-]{15,}"
    )

    for pattern in "${patterns[@]}"; do
        hits="$(grep -rInE -e "$pattern" "$REPO/config" "$REPO/local" "$REPO/system" 2>/dev/null | head -10 || true)"
        if [ -n "$hits" ]; then
            printf 'error: these lines look like a key or a password:\n%s\n' "$hits" >&2
            printf 'Keep the value in a file the shell reads at runtime, then sync again.\n' >&2
            return 1
        fi
    done
    return 0
}

snapshot() {
    find "$REPO" -path "$REPO/.git" -prune -o -type f -print0 \
        | sort -z | xargs -0 -r sha256sum >"$1"
}

# ---------------------------------------------------------------------------
# Run
# ---------------------------------------------------------------------------

run_pass() {
    local spec rest
    for spec in "${FILES[@]}"; do
        rest="${spec#*|}"
        publish_file "${spec%%|*}" "${rest%%|*}" "${rest#*|}" || FAILED=1
    done
    for spec in "${DIRS[@]}"; do
        publish_dir "${spec%%|*}" "${spec#*|}" || FAILED=1
    done
    for spec in "${MERGED[@]}"; do
        merge_dir "${spec%%|*}" "${spec#*|}" || FAILED=1
    done
    drop_never
}

check_cleanups || exit 1

printf 'sync: %s\n' "$REPO"
run_pass

if ! scan_secrets; then
    FAILED=1
fi

if [ "$CHECK" -eq 1 ] && [ "$DRY_RUN" -eq 0 ]; then
    before="$(mktemp)"
    after="$(mktemp)"
    ADDED=0
    CHANGED=0
    SAME=0
    REMOVED=0
    snapshot "$before"
    run_pass
    snapshot "$after"
    if diff -q "$before" "$after" >/dev/null 2>&1; then
        printf 'check: a second pass changed nothing\n'
    else
        printf 'error: a second pass still moved these files:\n' >&2
        diff "$before" "$after" | sed -n 's/^[<>] [0-9a-f]*  //p' | sort -u >&2 || true
        FAILED=1
    fi
    rm -f "$before" "$after"
fi

printf 'sync: %d added, %d changed, %d unchanged, %d removed\n' \
    "$ADDED" "$CHANGED" "$SAME" "$REMOVED"

if [ "$FAILED" -ne 0 ]; then
    printf 'error: finished with errors\n' >&2
    exit 1
fi
printf 'Review with: git -C %s status && git -C %s diff --stat\n' "$REPO" "$REPO"
