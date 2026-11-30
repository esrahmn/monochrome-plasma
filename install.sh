#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

USE_CLI=false
for arg in "$@"; do
    case "$arg" in
        -h|--help)
            cat << 'USAGE'
Usage: ./install.sh [OPTIONS]

Hybrid installer for Monochrome Plasma dotfiles:
  - Default (in desktop session): Opens native Monochrome Plasma Qt6/QML GUI
    with interactive Dry-Run & Verbose toggles.
  - With --dry-run or --cli: Runs directly in the terminal.

Options:
  --dry-run          Run simulation directly in terminal (no files modified)
  --cli              Force terminal mode instead of QML GUI
  --verbose          Show per-file paths and metadata
  --include-layout   Include Desktop Layout in CLI mode
  --include-sddm     Include SDDM Login Theme config in CLI mode
  -h, --help         Show this help message
USAGE
            exit 0
            ;;
        --dry-run|--cli)
            USE_CLI=true
            ;;
    esac
done

# Fallback to CLI if no Wayland/X11 display is present
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ -z "${DISPLAY:-}" ]; then
    USE_CLI=true
fi

if [ "$USE_CLI" = false ]; then
    ensure_pyside6() {
        if python3 -c "import PySide6.QtQml, PySide6.QtQuick, PySide6.QtGui, PySide6.QtCore" >/dev/null 2>&1; then
            return 0
        fi

        if command -v pacman >/dev/null 2>&1; then
            echo "Installing pyside6 for Monochrome Plasma GUI installer..."
            if [ -r /dev/tty ]; then
                sudo -v </dev/tty
                sudo pacman -Sy --noconfirm --needed pyside6 </dev/tty >/dev/null 2>&1
            else
                sudo pacman -Sy --noconfirm --needed pyside6 >/dev/null 2>&1
            fi
        else
            echo "Warning: pyside6 not available, falling back to terminal mode."
            USE_CLI=true
        fi
    }
    ensure_pyside6
fi

exec 3<< 'PYEOF'
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from typing import List


@dataclass
class TargetItem:
    src_rel: str
    dst: Path
    is_sudo: bool = False
    special: str = ""  # "", "plasma_shell"


@dataclass
class ComponentGroup:
    key: str
    title: str
    subtitle: str
    note: str
    scope_label: str
    default_selected: bool
    requires_sudo: bool = False
    targets: List[TargetItem] = field(default_factory=list)


def build_groups(repo_dir: Path) -> List[ComponentGroup]:
    home = Path.home()

    plasma_items = [
        "kdeglobals",
        "plasmashellrc",
        "kwinrc",
        "darklyrc",
        "kglobalshortcutsrc",
        "kcminputrc",
        "klassy",
        "gtk-3.0",
        "gtk-4.0",
    ]
    plasma_targets = [
        TargetItem(f"config/{item}", home / ".config" / item)
        for item in plasma_items
        if (repo_dir / "config" / item).exists()
    ]

    layout_targets = []
    if (repo_dir / "config" / "plasma-org.kde.plasma.desktop-appletsrc").exists():
        layout_targets.append(
            TargetItem(
                "config/plasma-org.kde.plasma.desktop-appletsrc",
                home / ".config" / "plasma-org.kde.plasma.desktop-appletsrc",
            )
        )

    lockscreen_targets = []
    if (repo_dir / "local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen").exists():
        lockscreen_targets.append(
            TargetItem(
                "local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen",
                home / ".local/share/plasma/shells/org.kde.plasma.desktop",
                special="plasma_shell",
            )
        )

    theme_subpaths = [
        "icons/MonoPlasma",
        "themes/MonoPlasma",
        "color-schemes",
        "plasma/desktoptheme",
        "plasma/look-and-feel",
    ]
    theme_targets = [
        TargetItem(f"local/share/{sub}", home / ".local/share" / sub)
        for sub in theme_subpaths
        if (repo_dir / "local/share" / sub).exists()
    ]

    cli_targets = []
    for item in ["fish", "starship.toml", "fastfetch", "cava", "konsolerc"]:
        if (repo_dir / "config" / item).exists():
            cli_targets.append(TargetItem(f"config/{item}", home / ".config" / item))
    if (repo_dir / "local/share/konsole").exists():
        cli_targets.append(TargetItem("local/share/konsole", home / ".local/share/konsole"))

    sddm_targets = []
    if (repo_dir / "system/sddm/MacSDDM-theme.conf").exists():
        sddm_targets.append(
            TargetItem(
                "system/sddm/MacSDDM-theme.conf",
                Path("/usr/share/sddm/themes/MacSDDM/theme.conf"),
                is_sudo=True,
            )
        )
    if (repo_dir / "system/sddm/sddm.conf.d/90-macsddm.conf").exists():
        sddm_targets.append(
            TargetItem(
                "system/sddm/sddm.conf.d/90-macsddm.conf",
                Path("/etc/sddm.conf.d/90-macsddm.conf"),
                is_sudo=True,
            )
        )

    groups = [
        ComponentGroup(
            key="plasma_core",
            title="Plasma + KWin + GTK + Klassy",
            subtitle="KDE color schemes, window borders, shortcuts & GTK themes",
            note="Applies monochrome color schemes, Klassy/Darkly window styles, cursor, and GTK-3/4 settings.",
            scope_label="~/.config/ (Plasma, KWin, Klassy, Darkly, GTK)",
            default_selected=True,
            targets=plasma_targets,
        ),
        ComponentGroup(
            key="desktop_layout",
            title="Desktop Layout",
            subtitle="Replaces panels, docks & launcher favorites",
            note="CAUTION: Replaces plasma-org.kde.plasma.desktop-appletsrc (panels & pinned apps).",
            scope_label="~/.config/ (Plasma applets & panel layout)",
            default_selected=False,
            targets=layout_targets,
        ),
        ComponentGroup(
            key="lockscreen",
            title="Monochrome Plasma Lockscreen",
            subtitle="Custom QML lockscreen override + logout prompt",
            note="Links shared Plasma shell files from /usr/share and copies the tracked lockscreen and logout QML.",
            scope_label="~/.local/share/plasma/shells/org.kde.plasma.desktop",
            default_selected=True,
            targets=lockscreen_targets,
        ),
        ComponentGroup(
            key="themes",
            title="Icons + GTK + Colors + Plasma Themes",
            subtitle="Monochrome Plasma icons/GTK theme, Macmono colors & desktop themes",
            note="Installs monochrome icon pack, Monochrome Plasma GTK theme, Konsole/Plasma color schemes, and Look-and-Feel.",
            scope_label="~/.local/share/ (icons, themes, color-schemes, plasma themes)",
            default_selected=True,
            targets=theme_targets,
        ),
        ComponentGroup(
            key="terminal",
            title="Terminal & CLI",
            subtitle="Konsole profiles, Fish shell, Starship, Fastfetch & Cava",
            note="Configures Fish functions (including sync-dots), Starship prompt, and Yeezus Fastfetch.",
            scope_label="~/.config/ & ~/.local/share/konsole/",
            default_selected=True,
            targets=cli_targets,
        ),
        ComponentGroup(
            key="sddm",
            title="SDDM Login Theme",
            subtitle="MacSDDM theme.conf & sddm.conf.d (requires sudo)",
            note="Requires sudo; automatically skipped if /usr/share/sddm/themes/MacSDDM is not installed.",
            scope_label="/usr/share/sddm/ & /etc/sddm.conf.d/",
            default_selected=False,
            requires_sudo=True,
            targets=sddm_targets,
        ),
    ]
    return [g for g in groups if g.targets]


def target_exists(path: Path) -> bool:
    return path.exists() or path.is_symlink()


def short_path(path: Path) -> str:
    home_str = str(Path.home())
    s = str(path)
    if s.startswith(home_str):
        return "~" + s[len(home_str):]
    return s


def describe_source(src: Path) -> str:
    if not src.exists():
        return "missing"
    if src.is_dir():
        count = sum(1 for _ in src.rglob("*") if _.is_file())
        return f"dir · {count} files"
    size_kb = max(1, (src.stat().st_size + 1023) // 1024)
    return f"file · {size_kb} KB"


def backup_path(dst: Path, backup_dir: Path, elevate_cmd: str = "") -> bool:
    if not target_exists(dst):
        return False
    home = Path.home()
    try:
        rel = dst.relative_to(home)
    except ValueError:
        rel = Path("system") / str(dst).lstrip("/")
    backup_dst = backup_dir / rel
    backup_dst.parent.mkdir(parents=True, exist_ok=True)
    try:
        if dst.is_symlink():
            os.symlink(os.readlink(dst), backup_dst)
        elif dst.is_dir():
            shutil.copytree(dst, backup_dst, symlinks=True)
        else:
            shutil.copy2(dst, backup_dst)
    except PermissionError:
        if not elevate_cmd:
            raise
        subprocess.run([elevate_cmd, "cp", "-a", str(dst), str(backup_dst)], check=True)
    return True


def apply_gtk_gsettings() -> None:
    if not shutil.which("gsettings"):
        return
    if (Path.home() / ".local/share/themes/MonoPlasma").exists():
        subprocess.run(
            ["gsettings", "set", "org.gnome.desktop.interface", "gtk-theme", "MonoPlasma"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    subprocess.run(
        ["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", "prefer-dark"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )


def install_plasma_shell(src_lockscreen: Path, dst_shell: Path) -> None:
    sys_shell = Path("/usr/share/plasma/shells/org.kde.plasma.desktop")
    contents_dir = dst_shell / "contents"
    contents_dir.mkdir(parents=True, exist_ok=True)

    meta_link = dst_shell / "metadata.json"
    if meta_link.exists() or meta_link.is_symlink():
        meta_link.unlink()
    os.symlink(sys_shell / "metadata.json", meta_link)

    for entry in (sys_shell / "contents").iterdir():
        if entry.name in ("lockscreen", "logout"):
            continue
        link_path = contents_dir / entry.name
        if link_path.exists() or link_path.is_symlink():
            if link_path.is_dir() and not link_path.is_symlink():
                shutil.rmtree(link_path)
            else:
                link_path.unlink()
        os.symlink(entry, link_path)

    dst_lock = contents_dir / "lockscreen"
    if dst_lock.exists() or dst_lock.is_symlink():
        shutil.rmtree(dst_lock) if dst_lock.is_dir() and not dst_lock.is_symlink() else dst_lock.unlink()
    shutil.copytree(src_lockscreen, dst_lock)

    # Prefer the logout QML tracked in the repo; fall back to Plasma's copy
    # only for older checkouts that do not have contents/logout yet.
    src_logout = src_lockscreen.parent / "logout"
    sys_logout = sys_shell / "contents" / "logout"
    logout_source = src_logout if src_logout.is_dir() else sys_logout
    dst_logout = contents_dir / "logout"
    if logout_source.is_dir():
        if dst_logout.exists() or dst_logout.is_symlink():
            shutil.rmtree(dst_logout) if dst_logout.is_dir() and not dst_logout.is_symlink() else dst_logout.unlink()
        shutil.copytree(logout_source, dst_logout)


def copy_regular(src: Path, dst: Path, src_rel: str = "") -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    if dst.exists() or dst.is_symlink():
        if dst.is_dir() and not dst.is_symlink():
            shutil.rmtree(dst)
        else:
            dst.unlink()
    if src.is_dir():
        shutil.copytree(src, dst)
    else:
        shutil.copy2(src, dst)

    if src_rel == "config/fastfetch":
        fastfetch_cfg = dst / "config.jsonc"
        if fastfetch_cfg.is_file():
            home_json = json.dumps(str(Path.home()))[1:-1]
            content = fastfetch_cfg.read_text(encoding="utf-8")
            if "__MONOCHROME_HOME__" in content:
                fastfetch_cfg.write_text(
                    content.replace("__MONOCHROME_HOME__", home_json),
                    encoding="utf-8",
                )


def run_cli_mode(repo_dir: Path, args: set) -> int:
    dry_run = "--dry-run" in args
    verbose = "--verbose" in args
    inc_layout = "--include-layout" in args
    inc_sddm = "--include-sddm" in args

    groups = build_groups(repo_dir)
    selected_groups = []
    for g in groups:
        if g.key == "desktop_layout" and not inc_layout:
            continue
        if g.key == "sddm" and not inc_sddm:
            continue
        selected_groups.append(g)

    backup_dir = Path.home() / f".backup-monochrome-plasma-{datetime.now().strftime('%Y%m%d-%H%M%S')}"
    mode_tag = "DRY-RUN" if dry_run else "LIVE"

    print(f"\033[1;37mMONOCHROME-PLASMA\033[0m  \033[90m//\033[0m  CLI Installer [\033[1m{mode_tag}\033[0m]")
    print("\033[90m" + "─" * 64 + "\033[0m")

    if not dry_run and any(g.requires_sudo for g in selected_groups):
        subprocess.run(["sudo", "-v"], check=True)

    total_applied = 0
    total_backed = 0

    for grp in selected_groups:
        grp_applied = 0
        grp_backed = 0
        grp_skipped = False

        for item in grp.targets:
            src = repo_dir / item.src_rel
            dst = item.dst
            exists = target_exists(dst)

            if dry_run:
                if exists:
                    total_backed += 1
                    grp_backed += 1
                total_applied += 1
                grp_applied += 1
                if verbose:
                    badge = "BACKUP+APPLY" if exists else "NEW APPLY   "
                    print(f"  \033[90m[{badge}]\033[0m {short_path(dst)} ({describe_source(src)})")
            else:
                if item.is_sudo:
                    if not Path("/usr/share/sddm/themes/MacSDDM").exists():
                        grp_skipped = True
                        if verbose:
                            print(f"  \033[90m[SKIPPED     ]\033[0m {short_path(dst)} (MacSDDM not installed)")
                        continue
                    if backup_path(dst, backup_dir, elevate_cmd="sudo"):
                        total_backed += 1
                        grp_backed += 1
                    subprocess.run(["sudo", "mkdir", "-p", str(dst.parent)], check=True)
                    subprocess.run(["sudo", "cp", "-f", str(src), str(dst)], check=True)
                    total_applied += 1
                    grp_applied += 1
                    if verbose:
                        print(f"  \033[1;37m[SUDO COPIED ]\033[0m {short_path(dst)}")
                else:
                    if backup_path(dst, backup_dir):
                        total_backed += 1
                        grp_backed += 1
                    if item.special == "plasma_shell":
                        install_plasma_shell(src, dst)
                        if verbose:
                            print(f"  \033[1;37m[SHELL LINKED]\033[0m {short_path(dst)} (+ lockscreen & logout)")
                    else:
                        copy_regular(src, dst, item.src_rel)
                        if verbose:
                            print(f"  \033[1;37m[INSTALLED   ]\033[0m {short_path(dst)}")
                    total_applied += 1
                    grp_applied += 1

        if not verbose:
            if grp_skipped and grp_applied == 0:
                print(f"  \033[90m• {grp.title:<34} skipped (MacSDDM missing)\033[0m")
            elif dry_run:
                print(f"  \033[1;37m•\033[0m {grp.title:<34} \033[90m{grp_applied} targets ({grp_backed} backup, {grp_applied - grp_backed} new)\033[0m")
            else:
                print(f"  \033[1;37m✓\033[0m {grp.title:<34} \033[90m{grp_applied} targets applied\033[0m")

    print("\033[90m" + "─" * 64 + "\033[0m")
    if dry_run:
        print(f"Simulated \033[1;37m{total_applied}\033[0m targets ({total_backed} would be backed up to {short_path(backup_dir)}).")
        print("\033[90mTip: Run ./install.sh without --dry-run to launch the Monochrome Plasma GUI.\033[0m\n")
    else:
        print(f"Applied \033[1;37m{total_applied}\033[0m targets successfully.")
        apply_gtk_gsettings()
        if total_backed > 0:
            print(f"Backup saved to: {short_path(backup_dir)}\n")
    return 0


QML_UI = r"""
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Window

Window {
    id: root
    width: 1000
    height: 620
    minimumWidth: 920
    minimumHeight: 560
    visible: true
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    title: "Monochrome Plasma"

    // Palette. Inline components below cannot see this object, so they repeat the few literals they need.
    QtObject {
        id: theme
        readonly property color bg: "#FA101012"
        readonly property color hairline: "#18FFFFFF"
        readonly property color hover: "#0CFFFFFF"
        readonly property color selected: "#17FFFFFF"
        readonly property color text: "#F4F4F5"
        readonly property color textDim: "#A0A0A6"
        readonly property color textFaint: "#76767C"
        readonly property string mono: "JetBrains Mono"
    }

    property bool confirmOpen: false
    readonly property bool browsing: !backend.inExecView && !confirmOpen

    function requestApply() {
        if (backend.selectedCount < 1) return
        if (backend.dryRun) backend.startInstall()
        else confirmOpen = true
    }

    Shortcut { sequence: "Up";    enabled: root.browsing; onActivated: backend.moveSelection(-1) }
    Shortcut { sequence: "Down";  enabled: root.browsing; onActivated: backend.moveSelection(1) }
    Shortcut { sequence: "Space"; enabled: root.browsing; onActivated: backend.toggleCurrent() }
    Shortcut { sequence: "D";     enabled: root.browsing && !backend.isRunning; onActivated: backend.toggleDryRun() }
    Shortcut { sequence: "V";     enabled: root.browsing && !backend.isRunning; onActivated: backend.toggleVerbose() }
    Shortcut {
        sequence: "Escape"
        enabled: !backend.isRunning
        onActivated: { if (root.confirmOpen) root.confirmOpen = false; else Qt.quit() }
    }
    Shortcut {
        sequences: ["Return", "Enter"]
        enabled: root.confirmOpen
        onActivated: { root.confirmOpen = false; backend.startInstall() }
    }

    // ---- building blocks -------------------------------------------------

    component Txt: Text {
        color: "#F4F4F5"
        font.family: "Inter"
        font.pixelSize: 13
        renderType: Text.NativeRendering
    }

    component Light: Rectangle {
        id: light
        property string glyph: ""
        signal clicked()
        width: 12
        height: 12
        radius: 6
        color: lightMa.containsMouse ? "#E8E8EC" : "#56565C"
        Behavior on color { ColorAnimation { duration: 100 } }
        Text {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -1
            text: light.glyph
            visible: lightMa.containsMouse
            color: "#101012"
            font.pixelSize: 10
            font.weight: Font.Bold
        }
        MouseArea {
            id: lightMa
            anchors.fill: parent
            anchors.margins: -3
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: light.clicked()
        }
    }

    component Check: Item {
        id: ck
        property bool on: false
        implicitWidth: 20
        implicitHeight: 20
        Rectangle {
            anchors.fill: parent
            radius: 10
            color: ck.on ? "#F4F4F5" : "transparent"
            border.width: ck.on ? 0 : 1
            border.color: "#55555B"
            Behavior on color { ColorAnimation { duration: 120 } }
            Canvas {
                anchors.fill: parent
                visible: ck.on
                onPaint: {
                    var c = getContext("2d")
                    c.reset()
                    c.strokeStyle = "#101012"
                    c.lineWidth = 2
                    c.lineCap = "round"
                    c.lineJoin = "round"
                    c.beginPath()
                    c.moveTo(6, 10.5)
                    c.lineTo(9, 13.5)
                    c.lineTo(14.5, 7)
                    c.stroke()
                }
            }
        }
    }

    component Toggle: Item {
        id: sw
        property bool checked: false
        property string label: ""
        signal toggled()
        implicitWidth: swRow.implicitWidth
        implicitHeight: 24
        opacity: enabled ? 1.0 : 0.4
        RowLayout {
            id: swRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 9
            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 18
                radius: 9
                color: sw.checked ? "#F4F4F5" : "#2C2C31"
                Behavior on color { ColorAnimation { duration: 140 } }
                Rectangle {
                    width: 12
                    height: 12
                    radius: 6
                    y: 3
                    x: sw.checked ? parent.width - width - 3 : 3
                    color: sw.checked ? "#101012" : "#A0A0A6"
                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 140 } }
                }
            }
            Txt {
                text: sw.label
                color: sw.checked ? "#F4F4F5" : "#A0A0A6"
                font.pixelSize: 12
                font.weight: Font.Medium
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: sw.toggled()
        }
    }

    component Btn: Rectangle {
        id: btn
        property string label: ""
        property bool primary: false
        signal clicked()
        implicitWidth: btnLbl.implicitWidth + 30
        implicitHeight: 32
        radius: 8
        opacity: enabled ? 1.0 : 0.35
        scale: btnMa.pressed ? 0.97 : 1.0
        color: primary ? (btnMa.containsMouse ? "#FFFFFF" : "#EDEDEF")
                       : (btnMa.containsMouse ? "#22FFFFFF" : "#13FFFFFF")
        Behavior on color { ColorAnimation { duration: 100 } }
        Behavior on scale { NumberAnimation { duration: 90 } }
        Txt {
            id: btnLbl
            anchors.centerIn: parent
            text: btn.label
            color: btn.primary ? "#101012" : "#E4E4E7"
            font.pixelSize: 12
            font.weight: btn.primary ? Font.DemiBold : Font.Medium
        }
        MouseArea {
            id: btnMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: btn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (btn.enabled) btn.clicked()
        }
    }

    component Thin: ScrollBar {
        policy: ScrollBar.AsNeeded
        visible: size < 1.0
        contentItem: Rectangle { implicitWidth: 4; radius: 2; color: "#44FFFFFF" }
        background: Item {}
    }

    component Edge: MouseArea {
        property int edges: 0
        z: 20
    }

    // ---- window ----------------------------------------------------------

    Rectangle {
        id: shell
        anchors.fill: parent
        radius: 14
        color: theme.bg
        border.width: 1
        border.color: "#2EFFFFFF"
        clip: true

        Component.onCompleted: intro.start()
        ParallelAnimation {
            id: intro
            NumberAnimation { target: shell; property: "opacity"; from: 0; to: 1; duration: 220 }
            NumberAnimation { target: shell; property: "scale"; from: 0.985; to: 1; duration: 280; easing.type: Easing.OutCubic }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 150
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#0BFFFFFF" }
                GradientStop { position: 1.0; color: "#00FFFFFF" }
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Title bar
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 46

                MouseArea { anchors.fill: parent; onPressed: root.startSystemMove() }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Light { glyph: "×"; onClicked: Qt.quit() }
                    Light { glyph: "–"; onClicked: root.showMinimized() }
                }

                Txt {
                    anchors.centerIn: parent
                    text: "Monochrome Plasma"
                    color: theme.textDim
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                Txt {
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: backend.hostInfo
                    color: theme.textFaint
                    font.pixelSize: 11
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.hairline }

            // Selection view
            RowLayout {
                id: selView
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0
                visible: !backend.inExecView
                onVisibleChanged: if (visible) selFade.restart()
                NumberAnimation { id: selFade; target: selView; property: "opacity"; from: 0; to: 1; duration: 180 }

                ColumnLayout {
                    Layout.preferredWidth: 386
                    Layout.fillHeight: true
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 22
                        Layout.rightMargin: 20
                        Layout.topMargin: 16
                        Layout.bottomMargin: 10

                        Txt { text: "Components"; color: theme.textDim; font.pixelSize: 12; font.weight: Font.Medium }
                        Item { Layout.fillWidth: true }
                        Txt {
                            text: backend.allSelected ? "Deselect all" : "Select all"
                            color: allMa.containsMouse ? theme.text : theme.textDim
                            font.pixelSize: 12
                            MouseArea {
                                id: allMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.toggleAll()
                            }
                        }
                    }

                    ListView {
                        id: compList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.leftMargin: 10
                        Layout.rightMargin: 10
                        spacing: 2
                        clip: true
                        model: backend.groupsModel

                        delegate: Rectangle {
                            width: compList.width
                            height: 58
                            radius: 10
                            property bool isActive: index === backend.currentIndex
                            color: isActive ? theme.selected : (rowMa.containsMouse ? theme.hover : "transparent")
                            Behavior on color { ColorAnimation { duration: 110 } }

                            MouseArea {
                                id: rowMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.setCurrentIndex(index)
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 14
                                spacing: 12

                                Check {
                                    on: modelData.selected
                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -7
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            backend.setCurrentIndex(index)
                                            backend.toggleGroup(index)
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Txt {
                                        Layout.fillWidth: true
                                        text: modelData.title
                                        color: modelData.selected ? theme.text : theme.textDim
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }
                                    Txt {
                                        Layout.fillWidth: true
                                        text: modelData.subtitle
                                        color: theme.textFaint
                                        font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                }

                                Txt {
                                    text: modelData.count
                                    color: theme.textFaint
                                    font.family: theme.mono
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }

                    Txt {
                        Layout.leftMargin: 22
                        Layout.topMargin: 8
                        Layout.bottomMargin: 14
                        text: "↑ ↓ move    space select    D dry run    V verbose"
                        color: theme.textFaint
                        font.pixelSize: 11
                    }
                }

                Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: theme.hairline }

                // Detail
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.leftMargin: 32
                    Layout.rightMargin: 32
                    Layout.topMargin: 22
                    Layout.bottomMargin: 16
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        Txt {
                            Layout.fillWidth: true
                            text: backend.currentTitle
                            font.pixelSize: 22
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Row {
                            spacing: 7
                            Rectangle {
                                width: 7
                                height: 7
                                radius: 3.5
                                anchors.verticalCenter: parent.verticalCenter
                                color: backend.currentSelected ? theme.text : "transparent"
                                border.width: backend.currentSelected ? 0 : 1
                                border.color: theme.textFaint
                            }
                            Txt {
                                text: backend.currentSelected ? "Included" : "Skipped"
                                color: backend.currentSelected ? theme.text : theme.textFaint
                                font.pixelSize: 12
                                font.weight: Font.Medium
                            }
                        }
                    }

                    Txt {
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        text: backend.currentNote
                        color: theme.textDim
                        wrapMode: Text.WordWrap
                        lineHeight: 1.35
                    }

                    Txt {
                        Layout.topMargin: 16
                        text: "Installs to"
                        color: theme.textFaint
                        font.pixelSize: 11
                    }
                    Txt {
                        Layout.fillWidth: true
                        Layout.topMargin: 3
                        text: backend.currentScope
                        color: theme.textDim
                        font.family: theme.mono
                        font.pixelSize: 11
                        wrapMode: Text.WordWrap
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.topMargin: 18
                        Layout.preferredHeight: 1
                        color: theme.hairline
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 14
                        Layout.bottomMargin: 6
                        Txt { text: "Files"; color: theme.textDim; font.pixelSize: 12; font.weight: Font.Medium }
                        Item { Layout.fillWidth: true }
                        Txt { text: backend.currentBreakdown; color: theme.textFaint; font.pixelSize: 11 }
                    }

                    ListView {
                        id: fileList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        rightMargin: 12
                        clip: true
                        model: backend.currentTargets
                        ScrollBar.vertical: Thin {}

                        delegate: Item {
                            width: fileList.width
                            height: 32

                            HoverHandler { id: fileHover }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 1
                                color: "#0DFFFFFF"
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.rightMargin: 8
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 7
                                    Layout.preferredHeight: 7
                                    radius: 3.5
                                    color: modelData.badge === "NEW" ? "transparent"
                                           : (modelData.badge === "SUDO" ? "#7A7A80" : "#F4F4F5")
                                    border.width: modelData.badge === "NEW" ? 1 : 0
                                    border.color: "#A0A0A6"
                                }

                                Txt {
                                    Layout.fillWidth: true
                                    text: modelData.path
                                    font.family: theme.mono
                                    font.pixelSize: 11
                                    elide: Text.ElideMiddle
                                }

                                Txt {
                                    Layout.preferredWidth: 84
                                    horizontalAlignment: Text.AlignRight
                                    opacity: (backend.verbose || fileHover.hovered) ? 1.0 : 0.0
                                    Behavior on opacity { NumberAnimation { duration: 120 } }
                                    text: modelData.meta
                                    color: theme.textFaint
                                    font.family: theme.mono
                                    font.pixelSize: 11
                                }

                                Txt {
                                    Layout.preferredWidth: 46
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.badge.toLowerCase()
                                    color: theme.textFaint
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }

                    Txt {
                        Layout.topMargin: 10
                        text: backend.selectionSummary
                        color: theme.textDim
                        font.pixelSize: 11
                    }
                    Txt {
                        Layout.fillWidth: true
                        Layout.topMargin: 3
                        text: "Backup  " + backend.backupSummary
                        color: theme.textFaint
                        font.family: theme.mono
                        font.pixelSize: 11
                        elide: Text.ElideMiddle
                    }
                }
            }

            // Execution view
            ColumnLayout {
                id: execView
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 26
                Layout.topMargin: 22
                spacing: 16
                visible: backend.inExecView
                onVisibleChanged: if (visible) execFade.restart()
                NumberAnimation { id: execFade; target: execView; property: "opacity"; from: 0; to: 1; duration: 180 }

                readonly property bool finished: !backend.isRunning
                readonly property string doneLine: {
                    var l = backend.logLines
                    for (var i = l.length - 1; i >= 0; i--)
                        if (l[i].indexOf("COMPLETE") !== -1) return l[i]
                    return ""
                }
                readonly property var doneCount: /(\d+) targets/.exec(doneLine)
                readonly property string heroText: doneCount
                    ? doneCount[1] + " targets " + (backend.lastWasLive ? "applied" : "simulated")
                    : backend.execStatusTitle

                RowLayout {
                    visible: !execView.finished
                    Layout.fillWidth: true
                    Txt {
                        Layout.fillWidth: true
                        text: backend.execStatusTitle
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Txt {
                        text: Math.round(backend.progress * 100) + "%"
                        color: theme.textDim
                        font.family: theme.mono
                        font.pixelSize: 12
                    }
                }

                Rectangle {
                    visible: !execView.finished
                    Layout.fillWidth: true
                    Layout.preferredHeight: 3
                    radius: 1.5
                    color: "#20FFFFFF"
                    Rectangle {
                        height: parent.height
                        width: parent.width * backend.progress
                        radius: 1.5
                        color: theme.text
                        Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    }
                }

                RowLayout {
                    visible: execView.finished
                    Layout.fillWidth: true
                    spacing: 16

                    Rectangle {
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 44
                        radius: 22
                        color: "#F4F4F5"
                        Canvas {
                            anchors.fill: parent
                            onPaint: {
                                var c = getContext("2d")
                                c.reset()
                                c.strokeStyle = "#101012"
                                c.lineWidth = 3
                                c.lineCap = "round"
                                c.lineJoin = "round"
                                c.beginPath()
                                c.moveTo(13, 22.5)
                                c.lineTo(19.5, 29)
                                c.lineTo(31, 15.5)
                                c.stroke()
                            }
                        }
                    }

                    ColumnLayout {
                        spacing: 3
                        Txt { text: execView.heroText; font.pixelSize: 22; font.weight: Font.DemiBold }
                        Txt {
                            text: backend.lastWasLive
                                  ? "Reload KWin & Plasma to see the changes."
                                  : "Dry run only. Nothing on your system was changed."
                            color: theme.textDim
                            font.pixelSize: 12
                        }
                    }

                    Item { Layout.fillWidth: true }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 10
                    color: "#40000000"
                    border.width: 1
                    border.color: "#12FFFFFF"

                    ListView {
                        id: logList
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 0
                        rightMargin: 12
                        clip: true
                        model: backend.logLines
                        onCountChanged: logList.positionViewAtEnd()
                        ScrollBar.vertical: Thin {}

                        delegate: Item {
                            id: logRow
                            width: logList.width
                            readonly property var m: /^\[([^\]]+)\]\s+(.*)$/.exec(modelData)
                            readonly property bool isTag: m !== null
                            readonly property bool hidden: modelData.indexOf("──") === 0 || modelData.indexOf("COMPLETE") !== -1
                            readonly property string tag: isTag ? m[1].trim().toLowerCase() : ""
                            readonly property string body: isTag ? m[2] : modelData.trim()
                            readonly property bool skipped: tag.indexOf("skipped") === 0
                            visible: !hidden
                            height: hidden ? 0 : 28

                            RowLayout {
                                anchors.fill: parent
                                spacing: 10

                                Rectangle {
                                    visible: logRow.isTag
                                    Layout.preferredWidth: 7
                                    Layout.preferredHeight: 7
                                    radius: 3.5
                                    color: logRow.skipped ? "transparent" : "#F4F4F5"
                                    border.width: logRow.skipped ? 1 : 0
                                    border.color: "#A0A0A6"
                                }

                                Txt {
                                    Layout.fillWidth: true
                                    text: logRow.body
                                    color: logRow.isTag ? theme.text : theme.textDim
                                    font.family: logRow.isTag ? theme.mono : "Inter"
                                    font.pixelSize: 11
                                    elide: Text.ElideMiddle
                                }

                                Txt {
                                    visible: logRow.isTag
                                    text: logRow.tag
                                    color: theme.textFaint
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: theme.hairline }

            // Footer
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 62
                Layout.leftMargin: 22
                Layout.rightMargin: 20
                spacing: 22

                Toggle {
                    visible: !backend.inExecView
                    label: "Dry run"
                    checked: backend.dryRun
                    enabled: !backend.isRunning
                    onToggled: backend.toggleDryRun()
                }
                Toggle {
                    visible: !backend.inExecView
                    label: "Verbose"
                    checked: backend.verbose
                    enabled: !backend.isRunning
                    onToggled: backend.toggleVerbose()
                }

                Txt {
                    visible: backend.inExecView
                    text: backend.isRunning ? "Working…" : "Finished"
                    color: theme.textFaint
                    font.pixelSize: 12
                }

                Item { Layout.fillWidth: true }

                Btn {
                    visible: backend.inExecView && !backend.isRunning
                    primary: !backend.lastWasLive
                    label: "Back"
                    onClicked: backend.backToSelector()
                }
                Btn {
                    visible: backend.inExecView && !backend.isRunning && backend.lastWasLive
                    primary: true
                    label: "Reload KWin & Plasma"
                    onClicked: backend.reloadPlasma()
                }
                Btn {
                    visible: !backend.inExecView
                    primary: true
                    label: backend.dryRun ? "Run dry run" : "Apply setup"
                    enabled: backend.selectedCount > 0
                    onClicked: root.requestApply()
                }
                Btn {
                    visible: !backend.isRunning
                    label: "Close"
                    onClicked: Qt.quit()
                }
            }
        }

        // Confirm before touching the real system
        Rectangle {
            id: scrim
            anchors.fill: parent
            z: 10
            radius: 14
            color: "#B3000000"
            visible: root.confirmOpen
            onVisibleChanged: if (visible) scrimFade.restart()
            NumberAnimation { id: scrimFade; target: scrim; property: "opacity"; from: 0; to: 1; duration: 140 }

            MouseArea { anchors.fill: parent; onClicked: root.confirmOpen = false }

            Rectangle {
                anchors.centerIn: parent
                width: 400
                height: dlg.implicitHeight + 48
                radius: 14
                color: "#1A1A1E"
                border.width: 1
                border.color: "#2AFFFFFF"

                MouseArea { anchors.fill: parent }

                ColumnLayout {
                    id: dlg
                    anchors.fill: parent
                    anchors.margins: 24
                    spacing: 6

                    Txt { text: "Apply to your system?"; font.pixelSize: 16; font.weight: Font.DemiBold }
                    Txt {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        text: backend.selectionSummary
                        color: theme.textDim
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                    Txt {
                        Layout.topMargin: 10
                        text: "Existing files are backed up first to"
                        color: theme.textFaint
                        font.pixelSize: 11
                    }
                    Txt {
                        Layout.fillWidth: true
                        text: backend.backupSummary
                        color: theme.textDim
                        font.family: theme.mono
                        font.pixelSize: 11
                        elide: Text.ElideMiddle
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 18
                        spacing: 10
                        Item { Layout.fillWidth: true }
                        Btn { label: "Cancel"; onClicked: root.confirmOpen = false }
                        Btn { primary: true; label: "Apply"; onClicked: { root.confirmOpen = false; backend.startInstall() } }
                    }
                }
            }
        }
    }

    // Resize handles (the window is frameless)
    Edge { edges: Qt.LeftEdge;   cursorShape: Qt.SizeHorCursor; width: 5; anchors { left: parent.left; top: parent.top; bottom: parent.bottom; topMargin: 10; bottomMargin: 10 } onPressed: root.startSystemResize(edges) }
    Edge { edges: Qt.RightEdge;  cursorShape: Qt.SizeHorCursor; width: 5; anchors { right: parent.right; top: parent.top; bottom: parent.bottom; topMargin: 10; bottomMargin: 10 } onPressed: root.startSystemResize(edges) }
    Edge { edges: Qt.TopEdge;    cursorShape: Qt.SizeVerCursor; height: 5; anchors { top: parent.top; left: parent.left; right: parent.right; leftMargin: 10; rightMargin: 10 } onPressed: root.startSystemResize(edges) }
    Edge { edges: Qt.BottomEdge; cursorShape: Qt.SizeVerCursor; height: 5; anchors { bottom: parent.bottom; left: parent.left; right: parent.right; leftMargin: 10; rightMargin: 10 } onPressed: root.startSystemResize(edges) }
    Edge { edges: Qt.LeftEdge | Qt.TopEdge;     cursorShape: Qt.SizeFDiagCursor; width: 10; height: 10; anchors { left: parent.left; top: parent.top } onPressed: root.startSystemResize(edges) }
    Edge { edges: Qt.RightEdge | Qt.BottomEdge; cursorShape: Qt.SizeFDiagCursor; width: 10; height: 10; anchors { right: parent.right; bottom: parent.bottom } onPressed: root.startSystemResize(edges) }
    Edge { edges: Qt.RightEdge | Qt.TopEdge;    cursorShape: Qt.SizeBDiagCursor; width: 10; height: 10; anchors { right: parent.right; top: parent.top } onPressed: root.startSystemResize(edges) }
    Edge { edges: Qt.LeftEdge | Qt.BottomEdge;  cursorShape: Qt.SizeBDiagCursor; width: 10; height: 10; anchors { left: parent.left; bottom: parent.bottom } onPressed: root.startSystemResize(edges) }
}
"""


def run_gui_mode(repo_dir: Path, args: set) -> int:
    os.environ.setdefault("QT_LOGGING_RULES", "qt.qpa.services=false")
    from PySide6.QtCore import QObject, Property, Signal, Slot
    from PySide6.QtGui import QGuiApplication
    from PySide6.QtQml import QQmlApplicationEngine

    class InstallerBackend(QObject):
        stateChanged = Signal()
        progressUpdated = Signal(float, str)
        logAppended = Signal(str)
        executionFinished = Signal(bool, int, int, str)

        def __init__(self, repo: Path, dry_run: bool, verbose: bool) -> None:
            super().__init__()
            self.repo_dir = repo
            self._dry_run = dry_run
            self._verbose = verbose
            self.groups = build_groups(repo)
            self.selected = [g.default_selected for g in self.groups]
            self._current_index = 0
            self._in_exec_view = False
            self._is_running = False
            self._last_was_live = False
            self._progress = 0.0
            self._exec_status_title = ""
            self._log_lines: List[str] = []
            self.hostname = socket.gethostname()
            self.backup_dir = Path.home() / f".backup-monochrome-plasma-{datetime.now().strftime('%Y%m%d-%H%M%S')}"

            self.progressUpdated.connect(self._on_progress)
            self.logAppended.connect(self._on_log)
            self.executionFinished.connect(self._on_finished)

        @Property(bool, notify=stateChanged)
        def dryRun(self) -> bool:
            return self._dry_run

        @Property(bool, notify=stateChanged)
        def verbose(self) -> bool:
            return self._verbose

        @Property(int, notify=stateChanged)
        def currentIndex(self) -> int:
            return self._current_index

        @Property(bool, notify=stateChanged)
        def inExecView(self) -> bool:
            return self._in_exec_view

        @Property(bool, notify=stateChanged)
        def isRunning(self) -> bool:
            return self._is_running

        @Property(bool, notify=stateChanged)
        def lastWasLive(self) -> bool:
            return self._last_was_live

        @Property(float, notify=stateChanged)
        def progress(self) -> float:
            return self._progress

        @Property(str, notify=stateChanged)
        def execStatusTitle(self) -> str:
            return self._exec_status_title

        @Property("QVariantList", notify=stateChanged)
        def logLines(self):
            return self._log_lines

        @Property(bool, notify=stateChanged)
        def allSelected(self) -> bool:
            return bool(self.selected) and all(self.selected)

        @Property(int, notify=stateChanged)
        def selectedCount(self) -> int:
            return sum(1 for s in self.selected if s)

        @Property("QVariantList", notify=stateChanged)
        def groupsModel(self):
            out = []
            for idx, g in enumerate(self.groups):
                out.append({
                    "title": g.title,
                    "subtitle": g.subtitle,
                    "count": str(len(g.targets)),
                    "selected": self.selected[idx],
                })
            return out

        @Property(bool, notify=stateChanged)
        def currentSelected(self) -> bool:
            return self.selected[self._current_index] if self.groups else False

        @Property(str, notify=stateChanged)
        def currentTitle(self) -> str:
            return self.groups[self._current_index].title if self.groups else ""

        @Property(str, notify=stateChanged)
        def currentNote(self) -> str:
            return self.groups[self._current_index].note if self.groups else ""

        @Property(str, notify=stateChanged)
        def currentScope(self) -> str:
            return self.groups[self._current_index].scope_label if self.groups else ""

        @Property(str, notify=stateChanged)
        def currentBreakdown(self) -> str:
            if not self.groups:
                return ""
            grp = self.groups[self._current_index]
            b_cnt = sum(1 for item in grp.targets if not item.is_sudo and target_exists(item.dst))
            n_cnt = sum(1 for item in grp.targets if not item.is_sudo and not target_exists(item.dst))
            s_cnt = sum(1 for item in grp.targets if item.is_sudo)
            if s_cnt:
                return f"{len(grp.targets)} system targets (requires sudo)"
            return f"{len(grp.targets)} items  ({b_cnt} existing to backup, {n_cnt} new)"

        @Property("QVariantList", notify=stateChanged)
        def currentTargets(self):
            if not self.groups:
                return []
            grp = self.groups[self._current_index]
            out = []
            for item in grp.targets:
                exists = target_exists(item.dst)
                badge = "SUDO" if item.is_sudo else ("BACKUP" if exists else "NEW")
                out.append({
                    "badge": badge,
                    "path": short_path(item.dst),
                    "meta": describe_source(self.repo_dir / item.src_rel),
                })
            return out

        @Property(str, notify=stateChanged)
        def hostInfo(self) -> str:
            return f"{self.hostname}  •  CachyOS / KDE Plasma 6"

        @Property(str, notify=stateChanged)
        def selectionSummary(self) -> str:
            sel_g = sum(1 for s in self.selected if s)
            tot = 0
            b_cnt = 0
            n_cnt = 0
            for idx, g in enumerate(self.groups):
                if not self.selected[idx]:
                    continue
                for item in g.targets:
                    tot += 1
                    if target_exists(item.dst):
                        b_cnt += 1
                    else:
                        n_cnt += 1
            return f"{sel_g}/{len(self.groups)} groups  •  {tot} targets ({b_cnt} backup, {n_cnt} new)"

        @Property(str, notify=stateChanged)
        def backupSummary(self) -> str:
            suffix = " (simulated)" if self._dry_run else ""
            return f"{short_path(self.backup_dir)}{suffix}"

        @Slot()
        def toggleDryRun(self) -> None:
            self._dry_run = not self._dry_run
            self.stateChanged.emit()

        @Slot()
        def toggleVerbose(self) -> None:
            self._verbose = not self._verbose
            self.stateChanged.emit()

        @Slot(int)
        def setCurrentIndex(self, idx: int) -> None:
            if 0 <= idx < len(self.groups) and idx != self._current_index:
                self._current_index = idx
                self.stateChanged.emit()

        @Slot(int)
        def moveSelection(self, delta: int) -> None:
            if not self.groups:
                return
            self._current_index = (self._current_index + delta) % len(self.groups)
            self.stateChanged.emit()

        @Slot()
        def toggleCurrent(self) -> None:
            if 0 <= self._current_index < len(self.groups):
                self.selected[self._current_index] = not self.selected[self._current_index]
                self.stateChanged.emit()

        @Slot(int)
        def toggleGroup(self, idx: int) -> None:
            if 0 <= idx < len(self.groups):
                self.selected[idx] = not self.selected[idx]
                self.stateChanged.emit()

        @Slot()
        def toggleAll(self) -> None:
            target = not self.allSelected
            self.selected = [target for _ in self.groups]
            self.stateChanged.emit()

        @Slot()
        def backToSelector(self) -> None:
            if self._is_running:
                return
            self._in_exec_view = False
            self.stateChanged.emit()

        @Slot()
        def reloadPlasma(self) -> None:
            if self._is_running or not self._last_was_live:
                return
            self._log_lines.append("Reloading KWin & Plasma Shell...")
            self.stateChanged.emit()
            subprocess.run(
                ["qdbus6", "org.kde.KWin", "/KWin", "reconfigure"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )
            subprocess.run(
                ["systemctl", "--user", "restart", "plasma-plasmashell.service"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )
            self._log_lines.append("✓ KWin & Plasma Shell reloaded.")
            self.stateChanged.emit()

        def _on_progress(self, val: float, title: str) -> None:
            self._progress = val
            self._exec_status_title = title
            self.stateChanged.emit()

        def _on_log(self, line: str) -> None:
            self._log_lines.append(line)
            self.stateChanged.emit()

        def _on_finished(self, was_live: bool, applied: int, backed: int, bdir: str) -> None:
            self._is_running = False
            self._last_was_live = was_live
            self._progress = 1.0
            mode_txt = "LIVE INSTALLATION" if was_live else "DRY-RUN SIMULATION"
            self._exec_status_title = f"{mode_txt} — Finished ({applied} targets)"
            self._log_lines.append("─" * 58)
            if was_live:
                self._log_lines.append(f"✓ COMPLETE: {applied} targets applied successfully.")
                if backed > 0:
                    self._log_lines.append(f"  Previous configs backed up to: {bdir}")
                self._log_lines.append("  Click 'Reload KWin & Plasma' below to apply changes immediately.")
            else:
                self._log_lines.append(f"✓ DRY-RUN COMPLETE: {applied} targets simulated ({backed} would be backed up to {bdir}).")
                self._log_lines.append("  Click 'Back to Selector' and turn off Dry-Run to perform live installation.")
            self.stateChanged.emit()

        @Slot()
        def startInstall(self) -> None:
            if self._is_running:
                return
            sel_groups = [g for i, g in enumerate(self.groups) if self.selected[i]]
            if not sel_groups:
                return

            dry = self._dry_run
            verb = self._verbose
            bdir = self.backup_dir

            if not dry and any(g.requires_sudo for g in sel_groups):
                res = subprocess.run(["pkexec", "true"], check=False)
                if res.returncode != 0:
                    return

            self._in_exec_view = True
            self._is_running = True
            self._progress = 0.0
            self._log_lines = []
            mode_txt = "DRY-RUN SIMULATION" if dry else "LIVE INSTALLATION"
            self._exec_status_title = f"{mode_txt} — Starting..."
            self.stateChanged.emit()

            def worker() -> None:
                total = max(sum(len(g.targets) for g in sel_groups), 1)
                step = 0
                applied = 0
                backed = 0

                for grp in sel_groups:
                    g_app = 0
                    g_bak = 0
                    g_skip = False

                    for item in grp.targets:
                        step += 1
                        src = self.repo_dir / item.src_rel
                        dst = item.dst
                        exists = target_exists(dst)

                        if dry:
                            if exists:
                                backed += 1
                                g_bak += 1
                            applied += 1
                            g_app += 1
                            if verb:
                                tag = "BACKUP+APPLY" if exists else "NEW APPLY   "
                                self.logAppended.emit(f"[{tag}]  {short_path(dst)}")
                        else:
                            if item.is_sudo:
                                if not Path("/usr/share/sddm/themes/MacSDDM").exists():
                                    g_skip = True
                                    if verb:
                                        self.logAppended.emit(f"[SKIPPED     ]  {short_path(dst)} (MacSDDM not installed)")
                                    self.progressUpdated.emit(step / total, f"{mode_txt} — {grp.title}")
                                    continue
                                if backup_path(dst, bdir, elevate_cmd="pkexec"):
                                    backed += 1
                                    g_bak += 1
                                subprocess.run(["pkexec", "install", "-Dm644", str(src), str(dst)], check=True)
                                applied += 1
                                g_app += 1
                                if verb:
                                    self.logAppended.emit(f"[SUDO COPIED ]  {short_path(dst)}")
                            else:
                                if backup_path(dst, bdir):
                                    backed += 1
                                    g_bak += 1
                                if item.special == "plasma_shell":
                                    install_plasma_shell(src, dst)
                                    if verb:
                                        self.logAppended.emit(f"[SHELL LINKED]  {short_path(dst)} (+ lockscreen & logout)")
                                else:
                                    copy_regular(src, dst, item.src_rel)
                                    if verb:
                                        self.logAppended.emit(f"[INSTALLED   ]  {short_path(dst)}")
                                applied += 1
                                g_app += 1

                        self.progressUpdated.emit(step / total, f"{mode_txt} — {grp.title}")

                    if not verb:
                        if g_skip and g_app == 0:
                            self.logAppended.emit(f"[SKIPPED     ]  {grp.title} (MacSDDM not installed)")
                        elif dry:
                            self.logAppended.emit(f"[SIMULATED   ]  {grp.title} ({g_app} targets: {g_bak} backup, {g_app - g_bak} new)")
                        else:
                            self.logAppended.emit(f"[INSTALLED   ]  {grp.title} ({g_app} targets applied)")

                if not dry:
                    apply_gtk_gsettings()
                self.executionFinished.emit(not dry, applied, backed, short_path(bdir))

            threading.Thread(target=worker, daemon=True).start()

    app = QGuiApplication(sys.argv[:1])
    app.setApplicationName("monochrome-plasma-installer")

    backend = InstallerBackend(
        repo=repo_dir,
        dry_run="--dry-run" in args,
        verbose="--verbose" in args,
    )

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("backend", backend)

    with tempfile.NamedTemporaryFile("w", suffix=".qml", delete=False, encoding="utf-8") as tf:
        tf.write(QML_UI)
        qml_path = tf.name

    try:
        engine.load(qml_path)
        if not engine.rootObjects():
            return 1
        return app.exec()
    finally:
        try:
            os.unlink(qml_path)
        except OSError:
            pass


if __name__ == "__main__":
    repo = Path(sys.argv[1]).resolve()
    cli_mode = sys.argv[2] == "1"
    extra_args = set(sys.argv[3:])
    if cli_mode:
        sys.exit(run_cli_mode(repo, extra_args))
    else:
        sys.exit(run_gui_mode(repo, extra_args))
PYEOF

CLI_FLAG=0
[ "$USE_CLI" = true ] && CLI_FLAG=1
exec python3 /dev/fd/3 "$REPO_DIR" "$CLI_FLAG" "$@"
