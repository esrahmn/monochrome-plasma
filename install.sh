#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

for arg in "$@"; do
    case "$arg" in
        -h|--help)
            cat << 'USAGE'
Usage: ./install.sh [OPTIONS]

Interactive Split-Pane TUI installer for monochrome-plasma dotfiles.

Options:
  --dry-run     Start with Dry-Run mode enabled (no files modified)
  --verbose     Expand full per-file paths in inspector & execution log
  -h, --help    Show this help message
USAGE
            exit 0
            ;;
    esac
done

# If launched from a GUI file manager without a controlling terminal, open in Konsole
if [ ! -t 1 ] && [ ! -r /dev/tty ]; then
    if command -v konsole >/dev/null 2>&1; then
        exec konsole -e "$0" "$@"
    fi
fi

ensure_textual() {
    if python3 -c "import textual, rich" >/dev/null 2>&1; then
        return 0
    fi

    if command -v pacman >/dev/null 2>&1; then
        echo "Installing python-textual for TUI installer..."
        sudo -v </dev/tty
        sudo pacman -Sy --noconfirm --needed python-textual </dev/tty >/dev/null 2>&1
    else
        echo "Error: python-textual is required. Install it via pip or your package manager."
        exit 1
    fi
}

ensure_textual

# Keep stdin bound to /dev/tty so Textual receives keyboard and mouse events properly
exec 3<< 'PYEOF'
import os
import shutil
import socket
import subprocess
import sys
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from typing import List, Tuple

from rich.text import Text
from textual.app import App, ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.widgets import OptionList, ProgressBar, RichLog, Static
from textual.widgets.option_list import Option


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
            subtitle="Core KDE styling, window borders, shortcuts & GTK themes",
            note="Applies monochrome color schemes, Klassy/Darkly styles, cursor, and GTK-3/4 settings.",
            scope_label="~/.config/ (Plasma, KWin, Klassy, Darkly, GTK)",
            default_selected=True,
            targets=plasma_targets,
        ),
        ComponentGroup(
            key="desktop_layout",
            title="Desktop Layout",
            subtitle="Replaces current panels, docks & launcher favorites",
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


class MonochromeInstallerApp(App):
    CSS = """
    Screen {
        background: #0B0B0B;
        color: #EDEDED;
    }

    #header-box {
        height: 4;
        border: round #FFFFFF;
        background: #101010;
        padding: 0 2;
        margin: 0 1;
        layout: horizontal;
        align-vertical: middle;
    }

    #header-left {
        width: 1fr;
        height: 100%;
        content-align: left middle;
    }

    #header-right {
        width: auto;
        height: 100%;
        content-align: right middle;
    }

    #workspace {
        height: 1fr;
        margin: 0 1;
    }

    #left-pane {
        width: 46%;
        height: 100%;
        border: round #8A8A8A;
        background: #0F0F0F;
        padding: 0 1;
    }

    #left-pane:focus-within {
        border: round #FFFFFF;
    }

    #comp-list {
        height: 1fr;
        background: #0F0F0F;
        border: none;
        padding: 0;
    }

    #comp-list > .option-list--option-highlighted {
        background: #242424;
        color: #FFFFFF;
        text-style: bold;
    }

    #right-pane {
        width: 54%;
        height: 100%;
        margin-left: 1;
    }

    #inspector-box {
        height: 1fr;
        border: round #8A8A8A;
        background: #0F0F0F;
        padding: 0 1;
    }

    #summary-box {
        height: 8;
        border: round #555555;
        background: #121212;
        padding: 0 1;
        margin-top: 1;
    }

    #exec-pane {
        height: 1fr;
        margin: 0 1;
        border: round #FFFFFF;
        background: #0F0F0F;
        padding: 1 2;
        display: none;
    }

    #exec-title {
        height: 1;
        margin-bottom: 1;
    }

    #exec-progress {
        height: 1;
        margin-bottom: 1;
    }

    Bar > .bar--bar {
        color: #FFFFFF;
        background: #2A2A2A;
    }

    Bar > .bar--complete {
        color: #FFFFFF;
    }

    #exec-log {
        height: 1fr;
        border: round #444444;
        background: #0A0A0A;
        padding: 0 1;
    }

    #footer-bar {
        height: 3;
        border: round #555555;
        background: #101010;
        padding: 0 2;
        margin: 0 1;
        content-align: center middle;
    }
    """

    BINDINGS = [
        Binding("space", "toggle_current", "Toggle", show=False),
        Binding("x", "toggle_current", "Toggle", show=False),
        Binding("a", "toggle_all", "All", show=False),
        Binding("d", "toggle_dry_run", "Dry-Run", show=False),
        Binding("v", "toggle_verbose", "Verbose", show=False),
        Binding("enter", "run_install", "Install", show=False, priority=True),
        Binding("b", "back_to_select", "Back", show=False),
        Binding("escape", "back_to_select", "Back", show=False),
        Binding("r", "reload_plasma", "Reload Plasma", show=False),
        Binding("q", "quit", "Quit", show=False),
        Binding("ctrl+c", "quit", "Quit", show=False, priority=True),
    ]

    def __init__(self, repo_dir: Path, dry_run: bool = False, verbose: bool = False) -> None:
        super().__init__()
        self.repo_dir = repo_dir
        self.dry_run = dry_run
        self.verbose = verbose
        self.groups = build_groups(repo_dir)
        self.selected = [g.default_selected for g in self.groups]
        self.current_index = 0
        self.in_exec_view = False
        self.install_finished = False
        self.last_was_live = False
        self.backup_dir = Path.home() / f".backup-monochrome-plasma-{datetime.now().strftime('%Y%m%d-%H%M%S')}"
        self.hostname = socket.gethostname()

    def compose(self) -> ComposeResult:
        with Horizontal(id="header-box"):
            yield Static(id="header-left")
            yield Static(id="header-right")

        with Horizontal(id="workspace"):
            with Vertical(id="left-pane") as left:
                left.border_title = "COMPONENTS"
                yield OptionList(id="comp-list")

            with Vertical(id="right-pane"):
                with VerticalScroll(id="inspector-box") as insp:
                    insp.border_title = "TARGET INSPECTOR"
                    yield Static(id="inspector-content")

                with Vertical(id="summary-box") as summ:
                    summ.border_title = "SESSION SUMMARY"
                    yield Static(id="summary-content")

        with Vertical(id="exec-pane") as ep:
            ep.border_title = "EXECUTION LOG"
            yield Static(id="exec-title")
            yield ProgressBar(total=100, show_eta=False, id="exec-progress")
            yield RichLog(id="exec-log", highlight=False, markup=True)

        yield Static(id="footer-bar")

    def on_mount(self) -> None:
        self._refresh_header()
        self._rebuild_option_list()
        self._refresh_inspector()
        self._refresh_summary()
        self._refresh_footer()
        self.query_one("#comp-list", OptionList).focus()

    def _refresh_header(self) -> None:
        left = Text()
        left.append("MONOCHROME-PLASMA", style="bold #FFFFFF")
        left.append("  //  ", style="#555555")
        left.append("KDE Plasma 6 Dotfiles Installer", style="#A0A0A0")
        self.query_one("#header-left", Static).update(left)

        right = Text()
        if self.dry_run:
            right.append(" DRY-RUN ", style="bold #000000 on #BDBDBD")
        else:
            right.append(" LIVE ", style="bold #000000 on #FFFFFF")
        right.append(" ")
        if self.verbose:
            right.append(" VERBOSE ", style="bold #FFFFFF on #2C2C2C")
        else:
            right.append(" COMPACT ", style="#777777 on #1A1A1A")
        self.query_one("#header-right", Static).update(right)

    def _format_option(self, idx: int) -> Text:
        grp = self.groups[idx]
        is_sel = self.selected[idx]
        t = Text()
        if is_sel:
            t.append(" [■] ", style="bold #FFFFFF")
            t.append(grp.title, style="bold #FFFFFF")
        else:
            t.append(" [ ] ", style="#666666")
            t.append(grp.title, style="#999999")
        count_label = f"  ({len(grp.targets)})"
        t.append(count_label, style="#6E6E6E")
        return t

    def _rebuild_option_list(self) -> None:
        ol = self.query_one("#comp-list", OptionList)
        saved_idx = self.current_index
        ol.clear_options()
        for idx in range(len(self.groups)):
            ol.add_option(Option(self._format_option(idx), id=self.groups[idx].key))
        if self.groups:
            ol.highlighted = min(saved_idx, len(self.groups) - 1)

    def _refresh_inspector(self) -> None:
        if not self.groups:
            return
        grp = self.groups[self.current_index]
        is_sel = self.selected[self.current_index]

        t = Text()
        status_pill = " SELECTED " if is_sel else " SKIPPED "
        status_style = "bold #000000 on #FFFFFF" if is_sel else "#888888 on #222222"
        t.append(grp.title, style="bold #FFFFFF")
        t.append("  ")
        t.append(status_pill, style=status_style)
        t.append("\n")
        t.append(grp.subtitle + "\n", style="#B0B0B0")
        t.append(grp.note + "\n", style="#7A7A7A")
        t.append("─" * 48 + "\n", style="#333333")

        if not self.verbose:
            # COMPACT MODE: High-level summary without flooding individual file paths
            backup_cnt = sum(1 for item in grp.targets if not item.is_sudo and target_exists(item.dst))
            new_cnt = sum(1 for item in grp.targets if not item.is_sudo and not target_exists(item.dst))
            sudo_cnt = sum(1 for item in grp.targets if item.is_sudo)

            t.append("Scope   : ", style="#7A7A7A")
            t.append(f"{grp.scope_label}\n", style="#E0E0E0")

            t.append("Targets : ", style="#7A7A7A")
            t.append(f"{len(grp.targets)} items", style="bold #FFFFFF")
            if sudo_cnt:
                t.append(f" ({sudo_cnt} system/sudo targets)\n", style="#9E9E9E")
            else:
                t.append(f" ({backup_cnt} backup, {new_cnt} new)\n", style="#9E9E9E")

            t.append("\n")
            t.append("Compact view active — press ", style="#666666")
            t.append("V", style="bold #CCCCCC")
            t.append(" to inspect individual target paths.", style="#666666")
        else:
            # VERBOSE MODE: Full per-file list with single-line metadata (no duplicate stacked path)
            for item in grp.targets:
                exists = target_exists(item.dst)
                if item.is_sudo:
                    badge = "[ SUDO ]"
                    bstyle = "bold #D0D0D0"
                elif exists:
                    badge = "[BACKUP]"
                    bstyle = "bold #FFFFFF"
                else:
                    badge = "[ NEW  ]"
                    bstyle = "#888888"

                meta = describe_source(self.repo_dir / item.src_rel)
                t.append(f"{badge} ", style=bstyle)
                t.append(short_path(item.dst), style="#E0E0E0")
                t.append(f"  ({meta})\n", style="#686868")

        self.query_one("#inspector-content", Static).update(t)

    def _compute_stats(self) -> Tuple[int, int, int, int]:
        sel_groups = 0
        total_targets = 0
        to_backup = 0
        new_targets = 0
        for idx, grp in enumerate(self.groups):
            if not self.selected[idx]:
                continue
            sel_groups += 1
            for item in grp.targets:
                total_targets += 1
                if target_exists(item.dst):
                    to_backup += 1
                else:
                    new_targets += 1
        return sel_groups, total_targets, to_backup, new_targets

    def _refresh_summary(self) -> None:
        sel_groups, total_targets, to_backup, new_targets = self._compute_stats()
        t = Text()
        t.append("Host      : ", style="#7A7A7A")
        t.append(f"{self.hostname} (CachyOS / KDE Plasma 6)\n", style="#E0E0E0")

        t.append("Selection : ", style="#7A7A7A")
        t.append(f"{sel_groups}/{len(self.groups)} groups", style="bold #FFFFFF")
        t.append(f" • {total_targets} targets ", style="#CCCCCC")
        t.append(f"({to_backup} backup, {new_targets} new)\n", style="#888888")

        t.append("Backup    : ", style="#7A7A7A")
        b_suffix = " (simulated)" if self.dry_run else ""
        t.append(f"{short_path(self.backup_dir)}{b_suffix}\n", style="#B8B8B8")

        t.append("Action    : ", style="#7A7A7A")
        if total_targets == 0:
            t.append("No components selected", style="#777777")
        elif self.dry_run:
            t.append("Simulate installation without modifying files", style="#D0D0D0")
        else:
            t.append("Backup existing configs & apply monochrome setup", style="bold #FFFFFF")

        self.query_one("#summary-content", Static).update(t)

    def _refresh_footer(self) -> None:
        t = Text()
        if not self.in_exec_view:
            hints = [
                ("Space", "Toggle"),
                ("A", "All/None"),
                ("D", "Dry-Run"),
                ("V", "Verbose"),
                ("Enter", "Apply"),
                ("Q", "Quit"),
            ]
        elif not self.install_finished:
            hints = [("...", "Running installation")]
        else:
            hints = [("B / Esc", "Back to Selector")]
            if self.last_was_live:
                hints.append(("R", "Reload KWin & Plasma"))
            hints.append(("Q", "Quit"))

        for i, (key, label) in enumerate(hints):
            if i > 0:
                t.append("   •   ", style="#444444")
            t.append(f" {key} ", style="bold #000000 on #D8D8D8")
            t.append(f" {label}", style="#B0B0B0")

        self.query_one("#footer-bar", Static).update(t)

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        self.current_index = event.option_index
        self._refresh_inspector()

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if self.in_exec_view:
            return
        self.current_index = event.option_index
        self.action_toggle_current()

    def action_toggle_current(self) -> None:
        if self.in_exec_view or not self.groups:
            return
        self.selected[self.current_index] = not self.selected[self.current_index]
        self._rebuild_option_list()
        self._refresh_inspector()
        self._refresh_summary()

    def action_toggle_all(self) -> None:
        if self.in_exec_view or not self.groups:
            return
        target_state = not all(self.selected)
        self.selected = [target_state for _ in self.groups]
        self._rebuild_option_list()
        self._refresh_inspector()
        self._refresh_summary()

    def action_toggle_dry_run(self) -> None:
        if self.in_exec_view:
            return
        self.dry_run = not self.dry_run
        self._refresh_header()
        self._refresh_summary()

    def action_toggle_verbose(self) -> None:
        if self.in_exec_view:
            return
        self.verbose = not self.verbose
        self._refresh_header()
        self._refresh_inspector()

    def _backup_path(self, dst: Path) -> bool:
        if not target_exists(dst):
            return False
        home = Path.home()
        try:
            rel = dst.relative_to(home)
        except ValueError:
            rel = Path("root") / str(dst).lstrip("/")
        backup_dst = self.backup_dir / rel
        backup_dst.parent.mkdir(parents=True, exist_ok=True)
        if dst.is_symlink():
            os.symlink(os.readlink(dst), backup_dst)
        elif dst.is_dir():
            shutil.copytree(dst, backup_dst, symlinks=True)
        else:
            shutil.copy2(dst, backup_dst)
        return True

    def _install_plasma_shell(self, src_lockscreen: Path, dst_shell: Path) -> None:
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

    def _copy_regular(self, src: Path, dst: Path) -> None:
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

    def action_run_install(self) -> None:
        if self.in_exec_view:
            return
        selected_groups = [g for idx, g in enumerate(self.groups) if self.selected[idx]]
        if not selected_groups:
            return

        needs_sudo = (not self.dry_run) and any(g.requires_sudo for g in selected_groups)
        if needs_sudo:
            with self.suspend():
                subprocess.run(["sudo", "-v"], check=False)

        self.in_exec_view = True
        self.install_finished = False
        self.last_was_live = not self.dry_run

        self.query_one("#workspace").styles.display = "none"
        exec_pane = self.query_one("#exec-pane")
        exec_pane.styles.display = "block"
        self._refresh_footer()

        total_targets = sum(len(g.targets) for g in selected_groups)
        pbar = self.query_one("#exec-progress", ProgressBar)
        pbar.update(total=max(total_targets, 1), progress=0)

        mode_label = "DRY-RUN SIMULATION" if self.dry_run else "LIVE INSTALLATION"
        self.query_one("#exec-title", Static).update(
            Text(f"{mode_label} — Processing {total_targets} targets...", style="bold #FFFFFF")
        )

        log = self.query_one("#exec-log", RichLog)
        log.clear()

        backed_up_count = 0
        applied_count = 0
        step_idx = 0

        for grp in selected_groups:
            grp_applied = 0
            grp_backed = 0
            grp_skipped = False

            for item in grp.targets:
                step_idx += 1
                src = self.repo_dir / item.src_rel
                dst = item.dst
                exists = target_exists(dst)

                if self.dry_run:
                    if exists:
                        backed_up_count += 1
                        grp_backed += 1
                    applied_count += 1
                    grp_applied += 1
                    if self.verbose:
                        tag = "[bold #FFFFFF]BACKUP+APPLY[/]" if exists else "[#999999]NEW APPLY   [/]"
                        log.write(f"{tag}  {short_path(dst)}")
                else:
                    if item.is_sudo:
                        if not Path("/usr/share/sddm/themes/MacSDDM").exists():
                            grp_skipped = True
                            if self.verbose:
                                log.write(f"[#777777]SKIPPED     [/]  {short_path(dst)} (MacSDDM not installed)")
                            pbar.update(progress=step_idx)
                            continue
                        subprocess.run(["sudo", "mkdir", "-p", str(dst.parent)], check=True)
                        subprocess.run(["sudo", "cp", "-f", str(src), str(dst)], check=True)
                        applied_count += 1
                        grp_applied += 1
                        if self.verbose:
                            log.write(f"[bold #FFFFFF]SUDO COPIED [/]  {short_path(dst)}")
                    else:
                        if self._backup_path(dst):
                            backed_up_count += 1
                            grp_backed += 1
                        if item.special == "plasma_shell":
                            self._install_plasma_shell(src, dst)
                            if self.verbose:
                                log.write(f"[bold #FFFFFF]SHELL LINKED[/]  {short_path(dst)} (+ lockscreen & logout)")
                        else:
                            self._copy_regular(src, dst)
                            if self.verbose:
                                log.write(f"[bold #FFFFFF]INSTALLED   [/]  {short_path(dst)}")
                        applied_count += 1
                        grp_applied += 1

                pbar.update(progress=step_idx)

            if not self.verbose:
                if grp_skipped and grp_applied == 0:
                    log.write(f"[#777777]SKIPPED     [/]  {grp.title} (MacSDDM not installed)")
                elif self.dry_run:
                    log.write(
                        f"[bold #FFFFFF]SIMULATED   [/]  {grp.title} "
                        f"[#888888]({grp_applied} targets: {grp_backed} backup, {grp_applied - grp_backed} new)[/]"
                    )
                else:
                    log.write(
                        f"[bold #FFFFFF]INSTALLED   [/]  {grp.title} "
                        f"[#888888]({grp_applied} targets applied)[/]"
                    )

        log.write("")
        log.write("[#444444]" + "─" * 60 + "[/]")
        if self.dry_run:
            log.write(
                f"[bold #FFFFFF]DRY-RUN COMPLETE:[/] {applied_count} targets simulated "
                f"({backed_up_count} would be backed up to {short_path(self.backup_dir)})."
            )
            log.write("[#999999]Press B to return, D to switch to LIVE mode, then Enter to install.[/]")
        else:
            log.write(f"[bold #FFFFFF]COMPLETE:[/] {applied_count} targets applied successfully.")
            if backed_up_count > 0:
                log.write(f"[#B0B0B0]Previous configs backed up to:[/] {short_path(self.backup_dir)}")
            log.write("[#999999]Press R to reload KWin & Plasma Shell now, or Q to exit.[/]")

        self.query_one("#exec-title", Static).update(
            Text(f"{mode_label} — Finished ({applied_count} targets)", style="bold #FFFFFF")
        )
        self.install_finished = True
        self._refresh_footer()

    def action_back_to_select(self) -> None:
        if not self.in_exec_view or not self.install_finished:
            return
        self.in_exec_view = False
        self.query_one("#exec-pane").styles.display = "none"
        self.query_one("#workspace").styles.display = "horizontal"
        self._refresh_inspector()
        self._refresh_summary()
        self._refresh_footer()
        self.query_one("#comp-list", OptionList).focus()

    def action_reload_plasma(self) -> None:
        if not self.in_exec_view or not self.install_finished or not self.last_was_live:
            return
        log = self.query_one("#exec-log", RichLog)
        log.write("[#B0B0B0]Reloading KWin and Plasma Shell...[/]")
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
        log.write("[bold #FFFFFF]✓ KWin & Plasma Shell reloaded.[/]")


if __name__ == "__main__":
    repo = Path(sys.argv[1]).resolve()
    args = set(sys.argv[2:])
    app = MonochromeInstallerApp(
        repo_dir=repo,
        dry_run="--dry-run" in args,
        verbose="--verbose" in args,
    )
    app.run()
PYEOF
exec python3 /dev/fd/3 "$REPO_DIR" "$@" </dev/tty
