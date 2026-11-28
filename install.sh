#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

USE_CLI=false
for arg in "$@"; do
    case "$arg" in
        -h|--help)
            cat << 'USAGE'
Usage: ./install.sh [OPTIONS]

Hybrid installer for monochrome-plasma dotfiles:
  - Default (in desktop session): Opens native Liquid Glass Qt6/QML GUI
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
            echo "Installing pyside6 for Liquid Glass GUI installer..."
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
        "kscreenlockerrc",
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
        "icons/WhiteSur-Monochrome",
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
            title="Liquid Glass Lockscreen",
            subtitle="Custom QML lockscreen override + logout prompt",
            note="Links shared Plasma shell files from /usr/share and copies custom lockscreen + logout.",
            scope_label="~/.local/share/plasma/shells/org.kde.plasma.desktop",
            default_selected=True,
            targets=lockscreen_targets,
        ),
        ComponentGroup(
            key="themes",
            title="Icons + Colors + Plasma Themes",
            subtitle="WhiteSur-Monochrome icons, Macmono colors & desktop themes",
            note="Installs monochrome icon pack, Konsole/Plasma color schemes, and Look-and-Feel.",
            scope_label="~/.local/share/ (icons, color-schemes, plasma themes)",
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


def backup_path(dst: Path, backup_dir: Path) -> bool:
    if not target_exists(dst):
        return False
    home = Path.home()
    try:
        rel = dst.relative_to(home)
    except ValueError:
        rel = Path("root") / str(dst).lstrip("/")
    backup_dst = backup_dir / rel
    backup_dst.parent.mkdir(parents=True, exist_ok=True)
    if dst.is_symlink():
        os.symlink(os.readlink(dst), backup_dst)
    elif dst.is_dir():
        shutil.copytree(dst, backup_dst, symlinks=True)
    else:
        shutil.copy2(dst, backup_dst)
    return True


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

    sys_logout = sys_shell / "contents" / "logout"
    dst_logout = contents_dir / "logout"
    if sys_logout.exists():
        if dst_logout.exists() or dst_logout.is_symlink():
            shutil.rmtree(dst_logout) if dst_logout.is_dir() and not dst_logout.is_symlink() else dst_logout.unlink()
        shutil.copytree(sys_logout, dst_logout)


def copy_regular(src: Path, dst: Path) -> None:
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
                        copy_regular(src, dst)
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
        print("\033[90mTip: Run ./install.sh without --dry-run to launch the Liquid Glass GUI.\033[0m\n")
    else:
        print(f"Applied \033[1;37m{total_applied}\033[0m targets successfully.")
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
    width: 1040
    height: 680
    minimumWidth: 940
    minimumHeight: 620
    visible: true
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    title: "monochrome-plasma"

    // Keyboard navigation & shortcuts
    Shortcut {
        sequence: "Up"
        enabled: !backend.inExecView
        onActivated: backend.moveSelection(-1)
    }
    Shortcut {
        sequence: "Down"
        enabled: !backend.inExecView
        onActivated: backend.moveSelection(1)
    }
    Shortcut {
        sequence: "Space"
        enabled: !backend.inExecView
        onActivated: backend.toggleCurrent()
    }
    Shortcut {
        sequence: "D"
        enabled: !backend.inExecView && !backend.isRunning
        onActivated: backend.toggleDryRun()
    }
    Shortcut {
        sequence: "V"
        enabled: !backend.inExecView && !backend.isRunning
        onActivated: backend.toggleVerbose()
    }
    Shortcut {
        sequence: "Escape"
        enabled: !backend.isRunning
        onActivated: Qt.quit()
    }

    // Sleek Monochrome Liquid Glass Switch
    component GlassSwitch: Item {
        id: sw
        property bool checked: false
        signal toggled()

        implicitWidth: 38
        implicitHeight: 20
        Layout.preferredWidth: 38
        Layout.preferredHeight: 20

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: sw.checked ? "#FAFAFA" : "#1E1E24"
            border.width: 1
            border.color: sw.checked ? "#FFFFFF" : "#34343D"

            Behavior on color { ColorAnimation { duration: 150 } }
            Behavior on border.color { ColorAnimation { duration: 150 } }

            Rectangle {
                width: 14
                height: 14
                radius: 7
                y: 3
                x: sw.checked ? parent.width - width - 3 : 3
                color: sw.checked ? "#09090B" : "#8E8E9A"

                Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 150 } }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: sw.toggled()
        }
    }

    // Solid-core Obsidian Glass Shell (clean contrast without terminal text bleed-through)
    Rectangle {
        id: glassShell
        anchors.fill: parent
        radius: 20
        color: "#FE0A0A0D"
        border.width: 1
        border.color: "#36FFFFFF"
        clip: true

        // Top ambient specular glass reflection
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 190
            radius: 20
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#14FFFFFF" }
                GradientStop { position: 0.45; color: "#06FFFFFF" }
                GradientStop { position: 1.0; color: "#00FFFFFF" }
            }
        }

        // Inner glass rim highlight
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 19
            color: "transparent"
            border.width: 1
            border.color: "#14FFFFFF"
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 16

            // 1. TOP HEADER BAR (DRAGGABLE)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 60
                radius: 15
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#191920" }
                    GradientStop { position: 1.0; color: "#131318" }
                }
                border.width: 1
                border.color: "#22FFFFFF"

                MouseArea {
                    anchors.fill: parent
                    onPressed: root.startSystemMove()
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 16
                    spacing: 14

                    // Monochrome layered glass emblem
                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 10
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#FFFFFF" }
                            GradientStop { position: 1.0; color: "#52525B" }
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            radius: 5
                            color: "#0B0B0E"
                            Rectangle {
                                anchors.centerIn: parent
                                width: 6
                                height: 6
                                radius: 3
                                color: "#FAFAFA"
                            }
                        }
                    }

                    ColumnLayout {
                        spacing: 2
                        RowLayout {
                            spacing: 8
                            Text {
                                text: "MONOCHROME-PLASMA"
                                color: "#FAFAFA"
                                font.pixelSize: 14
                                font.weight: Font.Bold
                                font.letterSpacing: 1.2
                            }
                            Rectangle {
                                Layout.preferredHeight: 18
                                Layout.preferredWidth: envBadge.implicitWidth + 14
                                radius: 9
                                color: "#18FFFFFF"
                                border.width: 1
                                border.color: "#20FFFFFF"
                                Text {
                                    id: envBadge
                                    anchors.centerIn: parent
                                    text: "PLASMA 6"
                                    color: "#A1A1AA"
                                    font.pixelSize: 9
                                    font.weight: Font.Bold
                                    font.letterSpacing: 0.8
                                }
                            }
                        }
                        Text {
                            text: "Liquid Glass Dotfiles Installer & Configuration Manager"
                            color: "#7E7E8A"
                            font.pixelSize: 11
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Dry-Run Control Pill
                    Rectangle {
                        Layout.preferredHeight: 34
                        Layout.preferredWidth: dryRow.implicitWidth + 22
                        radius: 17
                        color: backend.dryRun ? "#22222A" : "#16161B"
                        border.width: 1
                        border.color: backend.dryRun ? "#48FFFFFF" : "#1CFFFFFF"
                        opacity: backend.isRunning ? 0.45 : 1.0

                        RowLayout {
                            id: dryRow
                            anchors.centerIn: parent
                            spacing: 9

                            Rectangle {
                                Layout.preferredWidth: 6
                                Layout.preferredHeight: 6
                                radius: 3
                                color: backend.dryRun ? "#FAFAFA" : "#52525B"
                            }

                            Text {
                                text: "Dry-Run"
                                color: backend.dryRun ? "#FAFAFA" : "#9E9EA8"
                                font.pixelSize: 12
                                font.weight: backend.dryRun ? Font.DemiBold : Font.Normal
                            }

                            GlassSwitch {
                                checked: backend.dryRun
                                onToggled: {
                                    if (!backend.isRunning) backend.toggleDryRun()
                                }
                            }
                        }
                    }

                    // Verbose Control Pill
                    Rectangle {
                        Layout.preferredHeight: 34
                        Layout.preferredWidth: verbRow.implicitWidth + 22
                        radius: 17
                        color: backend.verbose ? "#22222A" : "#16161B"
                        border.width: 1
                        border.color: backend.verbose ? "#48FFFFFF" : "#1CFFFFFF"
                        opacity: backend.isRunning ? 0.45 : 1.0

                        RowLayout {
                            id: verbRow
                            anchors.centerIn: parent
                            spacing: 9

                            Rectangle {
                                Layout.preferredWidth: 6
                                Layout.preferredHeight: 6
                                radius: 3
                                color: backend.verbose ? "#FAFAFA" : "#52525B"
                            }

                            Text {
                                text: "Verbose"
                                color: backend.verbose ? "#FAFAFA" : "#9E9EA8"
                                font.pixelSize: 12
                                font.weight: backend.verbose ? Font.DemiBold : Font.Normal
                            }

                            GlassSwitch {
                                checked: backend.verbose
                                onToggled: {
                                    if (!backend.isRunning) backend.toggleVerbose()
                                }
                            }
                        }
                    }

                    // Window Minimize & Close Controls
                    RowLayout {
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 15
                            color: minMa.containsMouse ? "#28FFFFFF" : "#12FFFFFF"
                            border.width: 1
                            border.color: "#18FFFFFF"
                            Text {
                                anchors.centerIn: parent
                                text: "−"
                                color: "#D4D4D8"
                                font.pixelSize: 14
                            }
                            MouseArea {
                                id: minMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.showMinimized()
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            radius: 15
                            color: closeMa.containsMouse ? "#38FFFFFF" : "#12FFFFFF"
                            border.width: 1
                            border.color: "#18FFFFFF"
                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: "#FAFAFA"
                                font.pixelSize: 11
                            }
                            MouseArea {
                                id: closeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Qt.quit()
                            }
                        }
                    }
                }
            }

            // 2. MAIN WORKSPACE (SELECTION VIEW)
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 16
                visible: !backend.inExecView

                // Left Card: Component Selector
                Rectangle {
                    Layout.preferredWidth: 465
                    Layout.fillHeight: true
                    radius: 16
                    color: "#121217"
                    border.width: 1
                    border.color: "#1EFFFFFF"

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: "COMPONENTS"
                                color: "#71717A"
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                font.letterSpacing: 1.3
                            }

                            Item { Layout.fillWidth: true }

                            Rectangle {
                                Layout.preferredHeight: 26
                                Layout.preferredWidth: allLbl.implicitWidth + 20
                                radius: 13
                                color: allMa.containsMouse ? "#26FFFFFF" : "#14FFFFFF"
                                border.width: 1
                                border.color: "#1EFFFFFF"
                                Text {
                                    id: allLbl
                                    anchors.centerIn: parent
                                    text: backend.allSelected ? "Deselect All" : "Select All"
                                    color: "#E4E4E7"
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }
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
                            id: compListView
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 8
                            clip: true
                            model: backend.groupsModel

                            delegate: Rectangle {
                                width: compListView.width
                                height: 64
                                radius: 12
                                property bool isActive: index === backend.currentIndex
                                color: isActive ? "#1F1F27" : (cardMa.containsMouse ? "#18181F" : "#14141A")
                                border.width: 1
                                border.color: isActive ? "#48FFFFFF" : "#14FFFFFF"

                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }

                                // Top subtle sheen on active card
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    height: 24
                                    radius: 12
                                    visible: isActive
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: "#12FFFFFF" }
                                        GradientStop { position: 1.0; color: "#00FFFFFF" }
                                    }
                                }

                                // Left active indicator bar
                                Rectangle {
                                    width: 3
                                    height: 30
                                    radius: 2
                                    anchors.left: parent.left
                                    anchors.leftMargin: 7
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: "#FFFFFF"
                                    visible: isActive
                                }

                                MouseArea {
                                    id: cardMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: backend.setCurrentIndex(index)
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 18
                                    anchors.rightMargin: 16
                                    spacing: 12

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 3

                                        RowLayout {
                                            spacing: 8
                                            Text {
                                                text: modelData.title
                                                color: modelData.selected ? "#FAFAFA" : "#9E9EA8"
                                                font.pixelSize: 13
                                                font.weight: modelData.selected ? Font.DemiBold : Font.Normal
                                            }
                                            Rectangle {
                                                Layout.preferredHeight: 18
                                                Layout.preferredWidth: Math.max(22, cntTxt.implicitWidth + 12)
                                                radius: 9
                                                color: "#18FFFFFF"
                                                Text {
                                                    id: cntTxt
                                                    anchors.centerIn: parent
                                                    text: modelData.count
                                                    color: "#A1A1AA"
                                                    font.pixelSize: 10
                                                    font.weight: Font.DemiBold
                                                    font.family: "JetBrains Mono"
                                                }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.subtitle
                                            color: "#7E7E8A"
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                    }

                                    GlassSwitch {
                                        checked: modelData.selected
                                        onToggled: {
                                            backend.setCurrentIndex(index)
                                            backend.toggleGroup(index)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Right Column: Target Inspector + Session Summary
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 16

                    // Target Inspector Card
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 16
                        color: "#121217"
                        border.width: 1
                        border.color: "#1EFFFFFF"

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 18
                            spacing: 12

                            RowLayout {
                                Layout.fillWidth: true

                                Text {
                                    text: "TARGET INSPECTOR"
                                    color: "#71717A"
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    font.letterSpacing: 1.3
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    Layout.preferredHeight: 24
                                    Layout.preferredWidth: stLbl.implicitWidth + 20
                                    radius: 12
                                    color: backend.currentSelected ? "#FAFAFA" : "#202027"
                                    border.width: 1
                                    border.color: backend.currentSelected ? "#FFFFFF" : "#2EFFFFFF"
                                    Text {
                                        id: stLbl
                                        anchors.centerIn: parent
                                        text: backend.currentSelected ? "INCLUDED" : "SKIPPED"
                                        color: backend.currentSelected ? "#09090B" : "#9E9EA8"
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        font.letterSpacing: 0.7
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: backend.currentTitle
                                color: "#FAFAFA"
                                font.pixelSize: 17
                                font.weight: Font.Bold
                            }

                            Text {
                                Layout.fillWidth: true
                                text: backend.currentNote
                                color: "#9E9EA8"
                                font.pixelSize: 12
                                wrapMode: Text.WordWrap
                                lineHeight: 1.25
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 1
                                color: "#18FFFFFF"
                            }

                            // COMPACT VIEW
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 10
                                visible: !backend.verbose

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: scopeCol.implicitHeight + 20
                                    radius: 11
                                    color: "#17171E"
                                    border.width: 1
                                    border.color: "#18FFFFFF"

                                    ColumnLayout {
                                        id: scopeCol
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.margins: 12
                                        spacing: 3
                                        Text {
                                            text: "DESTINATION SCOPE"
                                            color: "#71717A"
                                            font.pixelSize: 10
                                            font.weight: Font.Bold
                                            font.letterSpacing: 0.9
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: backend.currentScope
                                            color: "#E4E4E7"
                                            font.pixelSize: 12
                                            font.family: "JetBrains Mono"
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: brkCol.implicitHeight + 20
                                    radius: 11
                                    color: "#17171E"
                                    border.width: 1
                                    border.color: "#18FFFFFF"

                                    ColumnLayout {
                                        id: brkCol
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.margins: 12
                                        spacing: 3
                                        Text {
                                            text: "TARGET BREAKDOWN"
                                            color: "#71717A"
                                            font.pixelSize: 10
                                            font.weight: Font.Bold
                                            font.letterSpacing: 0.9
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: backend.currentBreakdown
                                            color: "#FAFAFA"
                                            font.pixelSize: 12
                                            font.weight: Font.Medium
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }

                                Item { Layout.fillHeight: true }

                                Text {
                                    Layout.fillWidth: true
                                    text: "Compact view active — toggle Verbose (or press V) to inspect individual target paths."
                                    color: "#63636E"
                                    font.pixelSize: 11
                                    wrapMode: Text.WordWrap
                                }
                            }

                            // VERBOSE VIEW
                            ListView {
                                id: targetListView
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 6
                                clip: true
                                visible: backend.verbose
                                model: backend.currentTargets

                                ScrollBar.vertical: ScrollBar {
                                    policy: ScrollBar.AsNeeded
                                }

                                delegate: Rectangle {
                                    width: targetListView.width
                                    height: 32
                                    radius: 8
                                    color: "#17171E"
                                    border.width: 1
                                    border.color: "#12FFFFFF"

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 10
                                        spacing: 9

                                        Rectangle {
                                            Layout.preferredHeight: 19
                                            Layout.preferredWidth: 58
                                            radius: 5
                                            color: modelData.badge === "BACKUP" ? "#FAFAFA" : (modelData.badge === "SUDO" ? "#3F3F46" : "#24242C")
                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData.badge
                                                color: modelData.badge === "BACKUP" ? "#09090B" : "#E4E4E7"
                                                font.pixelSize: 9
                                                font.weight: Font.Bold
                                                font.family: "JetBrains Mono"
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.path
                                            color: "#E4E4E7"
                                            font.pixelSize: 11
                                            font.family: "JetBrains Mono"
                                            elide: Text.ElideMiddle
                                        }

                                        Text {
                                            text: modelData.meta
                                            color: "#71717A"
                                            font.pixelSize: 10
                                            font.family: "JetBrains Mono"
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Session Summary Card (Proper Layout.preferredWidth on pill so it NEVER overflows!)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: summaryCol.implicitHeight + 34
                        radius: 16
                        color: "#14141A"
                        border.width: 1
                        border.color: "#1EFFFFFF"

                        ColumnLayout {
                            id: summaryCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.margins: 17
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10

                                Text {
                                    text: "SESSION SUMMARY"
                                    color: "#71717A"
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    font.letterSpacing: 1.3
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    Layout.preferredHeight: 22
                                    Layout.preferredWidth: modeBadge.implicitWidth + 20
                                    radius: 11
                                    color: backend.dryRun ? "#24242C" : "#FAFAFA"
                                    border.width: 1
                                    border.color: backend.dryRun ? "#38FFFFFF" : "#FFFFFF"
                                    Text {
                                        id: modeBadge
                                        anchors.centerIn: parent
                                        text: backend.dryRun ? "SIMULATION MODE" : "LIVE APPLY"
                                        color: backend.dryRun ? "#E4E4E7" : "#09090B"
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        font.letterSpacing: 0.7
                                    }
                                }
                            }

                            GridLayout {
                                columns: 2
                                columnSpacing: 16
                                rowSpacing: 6
                                Layout.fillWidth: true

                                Text { text: "Host"; color: "#71717A"; font.pixelSize: 11; font.weight: Font.Medium }
                                Text { text: backend.hostInfo; color: "#E4E4E7"; font.pixelSize: 11; font.family: "JetBrains Mono"; Layout.fillWidth: true; elide: Text.ElideRight }

                                Text { text: "Selection"; color: "#71717A"; font.pixelSize: 11; font.weight: Font.Medium }
                                Text { text: backend.selectionSummary; color: "#FAFAFA"; font.pixelSize: 11; font.weight: Font.DemiBold; Layout.fillWidth: true; elide: Text.ElideRight }

                                Text { text: "Backup"; color: "#71717A"; font.pixelSize: 11; font.weight: Font.Medium }
                                Text {
                                    text: backend.backupSummary
                                    color: "#A1A1AA"
                                    font.pixelSize: 11
                                    font.family: "JetBrains Mono"
                                    elide: Text.ElideMiddle
                                    Layout.fillWidth: true
                                }
                            }
                        }
                    }
                }
            }

            // 3. EXECUTION VIEW
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 16
                color: "#121217"
                border.width: 1
                border.color: "#26FFFFFF"
                visible: backend.inExecView

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 14

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: backend.execStatusTitle
                            color: "#FAFAFA"
                            font.pixelSize: 15
                            font.weight: Font.Bold
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: Math.round(backend.progress * 100) + "%"
                            color: "#A1A1AA"
                            font.pixelSize: 12
                            font.family: "JetBrains Mono"
                        }
                    }

                    // Monochrome Liquid Progress Bar
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 8
                        radius: 4
                        color: "#1E1E25"

                        Rectangle {
                            height: parent.height
                            width: parent.width * backend.progress
                            radius: 4
                            color: "#FAFAFA"
                            Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 12
                        color: "#0C0C0F"
                        border.width: 1
                        border.color: "#18FFFFFF"

                        ListView {
                            id: logListView
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 5
                            clip: true
                            model: backend.logLines

                            onCountChanged: logListView.positionViewAtEnd()

                            ScrollBar.vertical: ScrollBar {
                                policy: ScrollBar.AsNeeded
                            }

                            delegate: Text {
                                width: logListView.width
                                text: modelData
                                color: modelData.indexOf("COMPLETE") !== -1 || modelData.indexOf("✓") !== -1 ? "#FFFFFF" : "#B4B4BE"
                                font.pixelSize: 11
                                font.family: "JetBrains Mono"
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
            }

            // 4. BOTTOM ACTION BAR
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 54
                radius: 15
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#17171E" }
                    GradientStop { position: 1.0; color: "#121217" }
                }
                border.width: 1
                border.color: "#20FFFFFF"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 16
                    spacing: 12

                    Text {
                        text: backend.inExecView
                              ? (backend.isRunning ? "Processing selected components..." : "Operation finished.")
                              : "Shortcuts: ↑/↓ Navigate  •  Space Toggle  •  D Dry-Run  •  V Verbose"
                        color: "#71717A"
                        font.pixelSize: 11
                    }

                    Item { Layout.fillWidth: true }

                    // Back button
                    Rectangle {
                        visible: backend.inExecView && !backend.isRunning
                        Layout.preferredHeight: 36
                        Layout.preferredWidth: backLbl.implicitWidth + 26
                        radius: 18
                        color: backMa.containsMouse ? "#28FFFFFF" : "#18FFFFFF"
                        border.width: 1
                        border.color: "#28FFFFFF"

                        Text {
                            id: backLbl
                            anchors.centerIn: parent
                            text: "← Back to Selector"
                            color: "#E4E4E7"
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            id: backMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.backToSelector()
                        }
                    }

                    // Reload KWin & Plasma button
                    Rectangle {
                        visible: backend.inExecView && !backend.isRunning && backend.lastWasLive
                        Layout.preferredHeight: 36
                        Layout.preferredWidth: relLbl.implicitWidth + 26
                        radius: 18
                        color: relMa.containsMouse ? "#30FFFFFF" : "#1EFFFFFF"
                        border.width: 1
                        border.color: "#44FFFFFF"

                        Text {
                            id: relLbl
                            anchors.centerIn: parent
                            text: "Reload KWin & Plasma"
                            color: "#FAFAFA"
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }

                        MouseArea {
                            id: relMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.reloadPlasma()
                        }
                    }

                    // Primary Action Pill Button
                    Rectangle {
                        visible: !backend.inExecView
                        Layout.preferredHeight: 36
                        Layout.preferredWidth: applyLbl.implicitWidth + 32
                        radius: 18
                        opacity: backend.selectedCount > 0 ? 1.0 : 0.35
                        color: applyMa.containsMouse ? "#FFFFFF" : "#E4E4E7"

                        Text {
                            id: applyLbl
                            anchors.centerIn: parent
                            text: backend.dryRun ? "Run Dry-Run Simulation" : "Apply Monochrome Setup"
                            color: "#09090B"
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }

                        MouseArea {
                            id: applyMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: backend.selectedCount > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (backend.selectedCount > 0) backend.startInstall()
                            }
                        }
                    }

                    // Quit Pill Button
                    Rectangle {
                        visible: !backend.isRunning
                        Layout.preferredHeight: 36
                        Layout.preferredWidth: quitLbl.implicitWidth + 26
                        radius: 18
                        color: quitMa.containsMouse ? "#26FFFFFF" : "#14FFFFFF"
                        border.width: 1
                        border.color: "#22FFFFFF"

                        Text {
                            id: quitLbl
                            anchors.centerIn: parent
                            text: "Close"
                            color: "#D4D4D8"
                            font.pixelSize: 12
                        }

                        MouseArea {
                            id: quitMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Qt.quit()
                        }
                    }
                }
            }
        }
    }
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
                                    copy_regular(src, dst)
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
