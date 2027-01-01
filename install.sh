#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

USE_CLI=false
CLI_FORCE=false
for arg in "$@"; do
    case "$arg" in
        -h|--help)
            cat << 'USAGE'
Usage: ./install.sh [OPTIONS]

Curses TUI installer for Monochrome Plasma dotfiles:
  - Default (interactive terminal): Opens the curses TUI with Dry-Run &
    Verbose toggles, component selection, progress, and install log.
  - With --dry-run or --cli: Runs plain terminal mode.

Works on Arch and its derivatives, Debian/Ubuntu, Fedora/RHEL and openSUSE: the
installer reads /etc/os-release, maps package names per family, and reports what
it cannot get instead of failing the run. Fonts, the cursor and the two theme
engines are handled for you when the distro's packages fall short. On NixOS it
copies the user-level files and writes a short file that imports nix/module.nix;
flake users can skip that and import the flake directly.

Options:
  --dry-run          Run simulation directly in terminal (no files modified)
  --cli              Force plain terminal mode instead of TUI
  --verbose          Start with per-file paths and metadata
  --packages         Print the package plan for this distro and exit
  --no-theme-build   Skip compiling MonoPlasma decoration & Darkly from source
  --include-layout    Select Desktop Layout (already on by default)
  --include-sddm      Select SDDM login theme + config
  --include-krohnkite Select Krohnkite tiling script
  --include-grub      Select GRUB boot theme (backs up bootloader files)
  --include-plymouth  Select Plymouth boot animation theme (rebuilds initramfs)
  --all               Select every component except the classic wallpaper
  --wallpaper-classic Use the original wallpaper instead of the new default
  --restore DIR      Restore files from a ~/.backup-monochrome-plasma-* folder
  --reload           Restart KWin + plasmashell after a successful install
  -h, --help         Show this help message

TUI keys:
  Up/Down or k/j    Move between components
  Space             Toggle the current component
  A                 Toggle all (keeps default wallpaper)
  D                 Toggle dry run
  V                 Toggle verbose
  Enter             Apply (or confirm)
  R                 Reload KWin/Plasma after the install
  Q / Esc           Quit
USAGE
            exit 0
            ;;
        --dry-run)
            USE_CLI=true
            ;;
        --cli)
            USE_CLI=true
            CLI_FORCE=true
            ;;
        --packages)
            USE_CLI=true
            ;;
        --restore|--restore=*)
            USE_CLI=true
            ;;
    esac
done

# Fall back to plain CLI when there is no usable interactive terminal.
# Without an explicit --cli flag this stays in dry-run mode so piping the
# installer into another command can never change the system by accident.
AUTO_DRY_RUN=false
if [ "$USE_CLI" = false ]; then
    if [ ! -t 0 ] || [ ! -t 1 ] || [ -z "${TERM:-}" ] || [ "${TERM:-}" = "dumb" ]; then
        USE_CLI=true
        if [ "$CLI_FORCE" = false ]; then
            AUTO_DRY_RUN=true
            echo "No interactive terminal detected: running dry-run. Use --cli for a live install." >&2
        fi
    fi
fi

exec 3<< 'PYEOF'
import curses
import json
import os
import re
import shlex
import shutil
import socket
import subprocess
import sys
import tarfile
import tempfile
import textwrap
import time
import urllib.request
import uuid
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from typing import Dict, List, Optional, Tuple


# The package managers this installer can drive. Detection is by binary name,
# so Arch derivatives (EndeavourOS, CachyOS, Garuda, Manjaro) land on "arch".
DISTRO_FAMILIES = ("arch", "debian", "fedora", "suse", "nixos")

# NixOS has no imperative install, so its entry is a label for the summary and
# the module generator, never a command the installer runs.
FAMILY_MANAGER = {
    "arch": "pacman",
    "debian": "apt-get",
    "fedora": "dnf",
    "suse": "zypper",
    "nixos": "nix",
}

# One entry per logical package, mapped to the names each family actually ships.
# An empty or missing list means "not packaged there": the installer says so and
# carries on with the configs instead of failing the run.
PACKAGE_TABLE = {
    "python": {
        "arch": ["python"],
        "debian": ["python3"],
        "fedora": ["python3"],
        "suse": ["python3"],
    },
    "plasma-desktop": {
        "arch": ["plasma-desktop"],
        "debian": ["plasma-desktop"],
        "fedora": ["plasma-desktop"],
        "suse": ["plasma6-desktop"],
    },
    "asciiquarium": {
        "arch": ["asciiquarium"],
        "debian": ["asciiquarium"],
        "fedora": ["asciiquarium"],
        "suse": ["asciiquarium"],
    },
    "kde-gtk-config": {
        "arch": ["kde-gtk-config"],
        "debian": ["kde-config-gtk-style"],
        "fedora": ["kde-gtk-config"],
        "suse": ["kde-gtk-config6"],
    },
    "kitty": {
        "arch": ["kitty"],
        "debian": ["kitty"],
        "fedora": ["kitty"],
        "suse": ["kitty"],
    },
    "konsole": {
        "arch": ["konsole"],
        "debian": ["konsole"],
        "fedora": ["konsole"],
        "suse": ["konsole"],
    },
    "fish": {
        "arch": ["fish"],
        "debian": ["fish"],
        "fedora": ["fish"],
        "suse": ["fish"],
    },
    "starship": {
        "arch": ["starship"],
        "debian": ["starship"],
        "fedora": ["starship"],
        "suse": ["starship"],
    },
    "fastfetch": {
        "arch": ["fastfetch"],
        "debian": ["fastfetch"],
        "fedora": ["fastfetch"],
        "suse": ["fastfetch"],
    },
    "cava": {
        "arch": ["cava"],
        "debian": ["cava"],
        "fedora": ["cava"],
        "suse": ["cava"],
    },
    "milou": {
        "arch": ["milou"],
        "debian": ["milou"],
        "fedora": ["milou"],
        "suse": ["milou"],
    },
    "qt6-shadertools": {
        "arch": ["qt6-shadertools"],
        "debian": ["qt6-shadertools-dev"],
        "fedora": ["qt6-qtshadertools"],
        "suse": ["qt6-shadertools-devel"],
    },
    "pyside6": {
        "arch": ["pyside6"],
        "debian": ["python3-pyside6.qtqml"],
        "fedora": ["python3-pyside6"],
        "suse": ["python3-pyside6"],
    },
    "inter-font": {
        "arch": ["inter-font"],
        "debian": ["fonts-inter"],
        "fedora": ["rsms-inter-fonts"],
        "suse": ["inter-font"],
    },
    # Debian and Fedora ship JetBrains Mono without the Nerd patch. The patched
    # release has to be dropped into ~/.local/share/fonts by hand.
    "jetbrains-mono": {
        "arch": ["ttf-jetbrains-mono-nerd"],
        "debian": ["fonts-jetbrains-mono"],
        "fedora": ["jetbrains-mono-fonts"],
        "suse": ["jetbrains-mono-fonts"],
    },
    "darkly": {
        "arch": ["darkly", "darkly-bin"],
        "debian": [],
        "fedora": [],
        "suse": [],
    },
    "bibata-cursor": {
        "arch": ["bibata-cursor-theme-bin"],
        "debian": ["bibata-cursor-theme"],
        "fedora": ["bibata-cursor-theme"],
        "suse": ["bibata-cursor-theme"],
    },
    "noto-fonts-emoji": {
        "arch": ["noto-fonts-emoji"],
        "debian": ["fonts-noto-color-emoji"],
        "fedora": ["google-noto-emoji-fonts"],
        "suse": ["noto-coloremoji-fonts"],
    },
    "qt6-multimedia-ffmpeg": {
        "arch": ["qt6-multimedia-ffmpeg"],
        "debian": ["qt6-multimedia-ffmpeg"],
        "fedora": ["qt6-qtmultimedia-ffmpeg"],
        "suse": ["qt6-multimedia-ffmpeg"],
    },
    "dolphin": {
        "arch": ["dolphin"],
        "debian": ["dolphin"],
        "fedora": ["dolphin"],
        "suse": ["dolphin"],
    },
    "discord": {
        "arch": ["discord"],
        "debian": [],
        "fedora": ["discord"],
        "suse": [],
    },
    "steam": {
        "arch": ["steam"],
        "debian": ["steam"],
        "fedora": ["steam"],
        "suse": ["steam"],
    },
    "claude-desktop": {
        "arch": ["claude-desktop"],
        "debian": [],
        "fedora": [],
        "suse": [],
    },
    "google-chrome": {
        "arch": ["google-chrome"],
        "debian": ["google-chrome-stable"],
        "fedora": ["google-chrome-stable"],
        "suse": ["google-chrome-stable"],
    },
    "spotify": {
        "arch": ["spotify"],
        "debian": [],
        "fedora": [],
        "suse": [],
    },
    "visual-studio-code": {
        "arch": ["visual-studio-code-bin"],
        "debian": ["code"],
        "fedora": ["code"],
        "suse": ["code"],
    },
}

# What the configs need. The optional ones cost a detail, not the theme, so
# their absence is reported without failing the run.
BASE_PACKAGES = [
    "python",
    "plasma-desktop",
    "asciiquarium",
    "kde-gtk-config",
    "kitty",
    "konsole",
    "fish",
    "starship",
    "fastfetch",
    "cava",
    "milou",
    "qt6-shadertools",
    "pyside6",
    "inter-font",
    "jetbrains-mono",
    "darkly",
    "bibata-cursor",
    "noto-fonts-emoji",
    "qt6-multimedia-ffmpeg",
]
OPTIONAL_PACKAGES = {"milou", "qt6-shadertools", "pyside6"}

# Apps pinned in the taskbar of the Desktop Layout. They are only installed when
# that component is selected, so the launcher never shows dead icons.
APP_PACKAGES = ["dolphin", "discord", "steam", "claude-desktop"]

# Names only the AUR provides. Used on Arch and its derivatives; other families
# report them as unavailable.
AUR_GROUPS = {
    "darkly": ["darkly", "darkly-bin"],
    "bibata-cursor": ["bibata-cursor-theme-bin"],
    "google-chrome": ["google-chrome"],
    "spotify": ["spotify"],
    "visual-studio-code": ["visual-studio-code-bin"],
}

# Theme engines no distro outside Arch packages, so the installer compiles
# them. Names come from the upstream READMEs: Fedora and openSUSE accept the
# cmake(...) capability names directly, Debian needs the package names.
THEME_SOURCES = {
    "darkly": "https://github.com/Bali10050/Darkly",
}
THEME_BUILD_DEPS = {
    "debian": [
        "git",
        "build-essential",
        "cmake",
        "extra-cmake-modules",
        "gettext",
        "qt6-base-dev",
        "qt6-declarative-dev",
        "qt6-svg-dev",
        "libkf6colorscheme-dev",
        "libkf6config-dev",
        "libkf6configwidgets-dev",
        "libkf6coreaddons-dev",
        "libkf6guiaddons-dev",
        "libkf6i18n-dev",
        "libkf6iconthemes-dev",
        "libkf6kcmutils-dev",
        "libkf6windowsystem-dev",
        "libkdecorations3-dev",
        "libplasma-dev",
    ],
    "fedora": [
        "git",
        "cmake",
        "extra-cmake-modules",
        "gettext",
        "gcc-c++",
        "make",
        "cmake(KDecoration3)",
        "cmake(KF6ColorScheme)",
        "cmake(KF6Config)",
        "cmake(KF6CoreAddons)",
        "cmake(KF6FrameworkIntegration)",
        "cmake(KF6GuiAddons)",
        "cmake(KF6I18n)",
        "cmake(KF6KCMUtils)",
        "cmake(KF6WindowSystem)",
        "cmake(Qt6Core)",
        "cmake(Qt6DBus)",
        "cmake(Qt6Quick)",
        "cmake(Qt6Svg)",
        "cmake(Qt6Widgets)",
        "cmake(Qt6Xml)",
    ],
    "suse": [
        "git",
        "cmake",
        "kf6-extra-cmake-modules",
        "gettext",
        "gcc-c++",
        "make",
        "cmake(KDecoration3)",
        "cmake(KF6ColorScheme)",
        "cmake(KF6Config)",
        "cmake(KF6CoreAddons)",
        "cmake(KF6FrameworkIntegration)",
        "cmake(KF6GuiAddons)",
        "cmake(KF6I18n)",
        "cmake(KF6KCMUtils)",
        "cmake(KF6WindowSystem)",
        "cmake(Qt6Core)",
        "cmake(Qt6DBus)",
        "cmake(Qt6Quick)",
        "cmake(Qt6Svg)",
        "cmake(Qt6Widgets)",
        "cmake(Qt6Xml)",
    ],
}

# Assets that are either not packaged or packaged without the patches the
# configs ask for. Both are a plain archive into the XDG folders.
FONT_ARCHIVE = (
    "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/"
    "JetBrainsMono.tar.xz"
)
CURSOR_ARCHIVE = (
    "https://github.com/ful1e5/Bibata_Cursor/releases/latest/download/Bibata.tar.xz"
)
CURSOR_THEME = "Bibata-Modern-Classic"

# Distro IDs sharing a package manager. Derivatives are covered by ID_LIKE, so
# the list only needs the parents plus the popular children.
ID_TO_FAMILY = {
    "arch": "arch",
    "archlinux": "arch",
    "endeavouros": "arch",
    "cachyos": "arch",
    "garuda": "arch",
    "manjaro": "arch",
    "artix": "arch",
    "arcolinux": "arch",
    "debian": "debian",
    "ubuntu": "debian",
    "linuxmint": "debian",
    "lmde": "debian",
    "pop": "debian",
    "elementary": "debian",
    "zorin": "debian",
    "kali": "debian",
    "neon": "debian",
    "mx": "debian",
    "raspbian": "debian",
    "devuan": "debian",
    "tuxedo": "debian",
    "fedora": "fedora",
    "rhel": "fedora",
    "centos": "fedora",
    "rocky": "fedora",
    "almalinux": "fedora",
    "nobara": "fedora",
    "bazzite": "fedora",
    "ultramarine": "fedora",
    "opensuse-tumbleweed": "suse",
    "opensuse-leap": "suse",
    "opensuse-slowroll": "suse",
    "opensuse": "suse",
    "suse": "suse",
    "sles": "suse",
    "sled": "suse",
    "nixos": "nixos",
}



# Default wallpaper shipped with the layout; --wallpaper-classic switches to the
# original PNG.
WALLPAPER_NAME = "wallpaper.jpg"

# True while the Krohnkite component is part of the current run. kwinrc ships
# with krohnkiteEnabled=true, so without the script it has to be switched off.
KROHNKITE_SELECTED = False

# Human-readable skipped/failed components collected during one install run.
# The CLI and TUI print this at the end so fallbacks to Breeze are never silent.
INSTALL_ISSUES: List[str] = []

# Configuration files that prove a non-GRUB bootloader is active. GRUB theme
# installation must skip instead of writing to /boot on those systems.
NON_GRUB_BOOTLOADER_MARKERS = (
    (
        "systemd-boot",
        (
            "/boot/loader/loader.conf",
            "/boot/EFI/systemd/systemd-bootx64.efi",
        ),
    ),
    (
        "limine",
        (
            "/boot/limine.conf",
            "/boot/limine/limine.conf",
            "/boot/EFI/limine/limine.conf",
            "/boot/EFI/limine/limine.efi",
            "/boot/EFI/BOOT/limine.conf",
            "/etc/default/limine",
        ),
    ),
)


def reset_install_issues() -> None:
    INSTALL_ISSUES.clear()


def record_issue(component: str, reason: str) -> None:
    entry = f"{component}: {reason}"
    if entry not in INSTALL_ISSUES:
        INSTALL_ISSUES.append(entry)


def detect_non_grub_bootloader(markers=None) -> Optional[str]:
    for name, paths in NON_GRUB_BOOTLOADER_MARKERS if markers is None else markers:
        for raw_path in paths:
            path = Path(raw_path)
            if path.exists():
                return f"{name} ({path})"
    return None


def issue_summary_lines() -> List[str]:
    """Lines printed at the end of a run so skipped fallbacks stay visible."""
    if not INSTALL_ISSUES:
        return []
    lines = ["Skipped/failed components (fallbacks may use Breeze or stock defaults):"]
    lines.extend(f"  - {issue}" for issue in INSTALL_ISSUES)
    return lines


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


def read_os_release() -> dict:
    """Parse /etc/os-release into a dict; MONOCHROME_OS_RELEASE overrides it."""
    path = Path(os.environ.get("MONOCHROME_OS_RELEASE", "/etc/os-release"))
    try:
        text = path.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return {}
    values = {}
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        values[key.strip()] = value.strip().strip('"').strip("'")
    return values


def family_from_os_release() -> str:
    info = read_os_release()
    for key in ("ID", "ID_LIKE"):
        for token in (info.get(key, "") or "").lower().split():
            if token in ID_TO_FAMILY:
                return ID_TO_FAMILY[token]
    return ""


def detect_family() -> str:
    """Name the package manager family this machine uses.

    /etc/os-release comes first, so derivatives are recognised by ID instead of
    by whichever binary happens to be on PATH. MONOCHROME_FAMILY overrides both.
    """
    forced = os.environ.get("MONOCHROME_FAMILY", "").strip()
    if forced:
        return forced if forced in DISTRO_FAMILIES else "unknown"
    family = family_from_os_release()
    if family:
        return family
    for family in DISTRO_FAMILIES:
        if shutil.which(FAMILY_MANAGER[family]):
            return family
    return "unknown"


def distro_name() -> str:
    """Readable name with version and codename, e.g. Debian 13 (trixie)."""
    info = read_os_release()
    name = info.get("NAME") or info.get("ID") or "Linux"
    version = info.get("VERSION_ID") or ""
    codename = info.get("VERSION_CODENAME") or info.get("UBUNTU_CODENAME") or ""
    label = f"{name} {version}".strip()
    return f"{label} ({codename})" if codename else label


def distro_short() -> str:
    """Name and version only, for terminals that cannot fit the summary."""
    info = read_os_release()
    name = info.get("NAME") or info.get("ID") or "Linux"
    version = info.get("VERSION_ID") or ""
    return f"{name} {version}".strip()


def plasma_version() -> str:
    """Version reported by plasmashell, or an empty string when unavailable."""
    result = _run(["plasmashell", "--version"], capture_output=True, text=True)
    if result is None or result.returncode != 0:
        return ""
    parts = (result.stdout or "").strip().split()
    return parts[-1] if parts else ""


def plasma_major() -> int:
    version = plasma_version()
    try:
        return int(version.split(".")[0])
    except (ValueError, IndexError):
        return 0


def system_summary() -> str:
    """One line for the TUI and the CLI banner."""
    family = detect_family()
    parts = [distro_name(), FAMILY_MANAGER.get(family, "no package manager")]
    version = plasma_version()
    if version:
        parts.append(f"Plasma {version}")
    return " · ".join(parts)


def _run(command: List[str], **kwargs):
    """Run a command, treating a missing binary as a plain failure."""
    try:
        return subprocess.run(command, check=False, **kwargs)
    except (FileNotFoundError, PermissionError):
        return None


def package_installed(name: str, family: str) -> bool:
    if family == "arch":
        command = ["pacman", "-Qq", name]
    elif family == "debian":
        command = ["dpkg-query", "-W", "-f=${Status}", name]
    elif family in ("fedora", "suse"):
        command = ["rpm", "-q", name]
    else:
        return False
    result = _run(command, capture_output=True, text=True)
    if result is None:
        return False
    if family == "debian":
        return result.returncode == 0 and "install ok installed" in result.stdout
    return result.returncode == 0


def package_available(name: str, family: str) -> Optional[bool]:
    """True or False when the distro can answer, None when it cannot."""
    if family == "arch":
        command = ["pacman", "-Si", name]
    elif family == "debian":
        command = ["apt-cache", "show", name]
    elif family == "fedora":
        command = ["dnf", "--quiet", "info", name]
    elif family == "suse":
        command = ["zypper", "--non-interactive", "--quiet", "info", name]
    else:
        return None
    result = _run(command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return result is not None and result.returncode == 0


def install_command(family: str, names: List[str]) -> List[str]:
    if family == "arch":
        return ["sudo", "pacman", "-S", "--needed", "--noconfirm", *names]
    if family == "debian":
        return ["sudo", "apt-get", "install", "-y", *names]
    if family == "fedora":
        return ["sudo", "dnf", "install", "-y", *names]
    if family == "suse":
        return ["sudo", "zypper", "--non-interactive", "install", *names]
    return []


def install_environment(family: str) -> dict:
    env = dict(os.environ)
    if family == "debian":
        env["DEBIAN_FRONTEND"] = "noninteractive"
    return env


def resolve_packages(
    logical_names: List[str], family: str
) -> Tuple[List[str], List[str], List[str]]:
    """Split logical packages into (native names to install, installed, missing)."""
    pending: List[str] = []
    satisfied: List[str] = []
    missing: List[str] = []
    for logical in logical_names:
        candidates = PACKAGE_TABLE.get(logical, {}).get(family, [])
        if any(package_installed(name, family) for name in candidates):
            satisfied.append(logical)
            continue
        offered = next(
            (name for name in candidates if package_available(name, family)), None
        )
        if offered is None:
            missing.append(logical)
        elif offered not in pending:
            pending.append(offered)
    return pending, satisfied, missing


def _aur_helper() -> Optional[str]:
    for helper in ("paru", "yay"):
        if shutil.which(helper):
            return helper
    return None


def package_plan(with_apps: bool = True) -> List[str]:
    """Describe what this distro can and cannot provide for the configs."""
    family = detect_family()
    if family == "unknown":
        return ["distro: unknown (no pacman, apt-get, dnf or zypper)"]

    version = plasma_version()
    header = f"distro: {distro_name()} · {family} ({FAMILY_MANAGER[family]})"
    lines = [header + (f" · Plasma {version}" if version else "")]

    if family == "nixos":
        lines.append("system: nix/module.nix, applied by nixos-rebuild or the flake")
        lines.append("user files: nix/home.nix with home-manager, or copied by this script")
        lines.append("themes: MonoPlasma decoration, Darkly and Bibata from nix/module.nix")
        lines.append("SDDM and GRUB go through the module, never /etc")
        return lines

    wanted = BASE_PACKAGES + (APP_PACKAGES if with_apps else [])
    pending, satisfied, missing = resolve_packages(wanted, family)
    lines.append("to install: " + (" ".join(pending) if pending else "nothing"))
    if satisfied:
        lines.append("installed: " + " ".join(satisfied))

    aur = [
        AUR_GROUPS[name][0]
        for name in missing
        if family == "arch" and name in AUR_GROUPS
    ]
    if aur:
        lines.append("from the AUR: " + " ".join(aur))

    themes = ["monoplasma-kdecoration"] + [
        name for name in missing if name in THEME_SOURCES
    ]
    if themes:
        lines.append("compiled from source automatically: " + " ".join(themes))

    optional = [name for name in missing if name in OPTIONAL_PACKAGES]
    if optional:
        lines.append("optional, not packaged here: " + " ".join(optional))

    unavailable = [
        name
        for name in missing
        if not (family == "arch" and name in AUR_GROUPS)
        and name not in THEME_SOURCES
        and name not in OPTIONAL_PACKAGES
    ]
    if unavailable:
        lines.append("not packaged here: " + " ".join(unavailable))

    return lines


def build_theme(name: str, family: str, dry_run: bool, emit) -> bool:
    """Compile a theme engine the distro does not package."""
    url = THEME_SOURCES[name]
    dependencies = THEME_BUILD_DEPS.get(family, [])
    if dry_run:
        emit(f"[DEPS] would build {name} from {url}")
        if dependencies:
            emit(
                f"[DEPS] would install {name} build dependencies: "
                + " ".join(dependencies)
            )
        return True

    if dependencies:
        emit(f"[DEPS] installing {name} build dependencies")
        _run(install_command(family, dependencies), env=install_environment(family))

    for tool in ("git", "cmake"):
        if not shutil.which(tool):
            emit(f"[DEPS] {tool} is required to build {name}")
            record_issue(f"{name} build", f"{tool} is required")
            return False

    build_dir = Path(tempfile.mkdtemp(prefix=f"monochrome-{name}-"))
    source = build_dir / "src"
    try:
        emit(f"[DEPS] building {name} from {url}")
        clone = subprocess.run(
            ["git", "clone", "--depth=1", url, str(source)], check=False
        )
        if clone.returncode != 0:
            emit(f"[DEPS] could not clone {url}")
            record_issue(f"{name} build", f"could not clone {url}")
            return False
        configure = subprocess.run(
            [
                "cmake",
                "-B",
                "build",
                "-DCMAKE_BUILD_TYPE=Release",
                "-DCMAKE_INSTALL_PREFIX=/usr",
            ],
            cwd=source,
            check=False,
        )
        if configure.returncode != 0:
            emit(f"[DEPS] {name}: cmake failed; install the Qt6/KF6 development packages")
            record_issue(f"{name} build", "cmake configure failed")
            return False
        build = subprocess.run(
            ["cmake", "--build", "build", "-j"], cwd=source, check=False
        )
        if build.returncode != 0:
            emit(f"[DEPS] {name}: build failed; see {url}")
            record_issue(f"{name} build", "compile failed")
            return False
        install = subprocess.run(
            ["sudo", "cmake", "--install", "build"], cwd=source, check=False
        )
        if install.returncode != 0:
            emit(f"[DEPS] {name}: install step failed; see {url}")
            record_issue(f"{name} build", "install step failed")
            return False
    finally:
        shutil.rmtree(build_dir, ignore_errors=True)

    emit(f"[DEPS] {name} built and installed")
    return True


def build_monoplasma_kdecoration(
    repo_dir: Path, family: str, dry_run: bool, emit
) -> bool:
    """Compile and install the bundled MonoPlasma KDecoration3 plugin & KCM."""
    src_dir = repo_dir / "src/kdecoration"
    if not (src_dir / "CMakeLists.txt").is_file():
        return True

    if dry_run:
        emit("[DEPS] would build MonoPlasma window decoration & KCM (src/kdecoration)")
        if family == "arch" and not (shutil.which("cmake") and shutil.which("g++")):
            emit("[DEPS] would install build tools: cmake base-devel")
        elif family in THEME_BUILD_DEPS:
            emit(
                "[DEPS] would install Qt6/KF6 build dependencies: "
                + " ".join(THEME_BUILD_DEPS[family])
            )
        return True

    if family == "arch":
        need = [pkg for cmd, pkg in (("cmake", "cmake"), ("g++", "base-devel")) if not shutil.which(cmd)]
        if need:
            emit("[DEPS] installing build tools: " + " ".join(need))
            _run(install_command(family, need), env=install_environment(family))
    elif family in THEME_BUILD_DEPS:
        emit("[DEPS] installing MonoPlasma decoration build dependencies")
        _run(
            install_command(family, THEME_BUILD_DEPS[family]),
            env=install_environment(family),
        )

    if not shutil.which("cmake"):
        emit("[DEPS] cmake is required to build MonoPlasma window decoration")
        record_issue("MonoPlasma window decoration", "cmake is required")
        return False

    cmake_args = [
        "cmake",
        "-S",
        str(src_dir),
        "-B",
        "",
        "-DCMAKE_BUILD_TYPE=Release",
        "-DCMAKE_INSTALL_PREFIX=/usr",
    ]
    if shutil.which("qtpaths6"):
        res = _run(["qtpaths6", "--query", "QT_INSTALL_PLUGINS"], capture_output=True, text=True)
        if res is not None and res.returncode == 0 and res.stdout.strip():
            cmake_args.append(f"-DQT_PLUGIN_DIR={res.stdout.strip()}")

    build_dir = Path(tempfile.mkdtemp(prefix="monoplasma-kdecoration-"))
    cmake_args[4] = str(build_dir)
    try:
        emit("[DEPS] building MonoPlasma window decoration & KCM (src/kdecoration)")
        if subprocess.run(cmake_args, check=False).returncode != 0:
            emit("[DEPS] monoplasma-kdecoration: cmake configure failed; install Qt6/KF6 KDecoration3 dev packages")
            record_issue("MonoPlasma window decoration", "cmake configure failed (install Qt6/KF6 KDecoration3 dev packages)")
            return False
        if subprocess.run(["cmake", "--build", str(build_dir), "-j"], check=False).returncode != 0:
            emit("[DEPS] monoplasma-kdecoration: build failed")
            record_issue("MonoPlasma window decoration", "compile failed")
            return False
        if subprocess.run(["sudo", "cmake", "--install", str(build_dir)], check=False).returncode != 0:
            emit("[DEPS] monoplasma-kdecoration: install step failed")
            record_issue("MonoPlasma window decoration", "install step failed")
            return False
    finally:
        shutil.rmtree(build_dir, ignore_errors=True)

    emit("[DEPS] MonoPlasma window decoration & KCM built and installed")
    return True


def font_installed() -> bool:
    result = _run(["fc-list"], capture_output=True, text=True)
    if result is None or result.returncode != 0:
        return False
    return "JetBrainsMono Nerd Font" in (result.stdout or "")


def cursor_installed() -> bool:
    for base in (Path.home() / ".local/share/icons", Path("/usr/share/icons")):
        if (base / CURSOR_THEME).is_dir():
            return True
    return False


def fetch_archive(url: str, dest: Path, dry_run: bool, emit, label: str) -> bool:
    """Download an archive straight into an XDG folder."""
    if dry_run:
        emit(f"[DEPS] would download {label} from {url}")
        return True

    dest.mkdir(parents=True, exist_ok=True)
    archive = dest / Path(url).name
    emit(f"[DEPS] downloading {label}")
    try:
        with urllib.request.urlopen(url, timeout=120) as response:
            with archive.open("wb") as handle:
                shutil.copyfileobj(response, handle)
        with tarfile.open(archive) as tar:
            try:
                tar.extractall(dest, filter="data")
            except TypeError:  # Python < 3.12 has no extraction filter
                tar.extractall(dest)
    except (OSError, tarfile.TarError) as exc:
        emit(f"[DEPS] could not install {label}: {exc}")
        record_issue(label, f"download/extract failed: {exc}")
        return False
    finally:
        if archive.exists():
            archive.unlink()
    return True


def install_assets(dry_run: bool, emit) -> bool:
    """Fonts and cursor, from the distro when possible, upstream otherwise."""
    ok = True
    if not font_installed():
        if fetch_archive(
            FONT_ARCHIVE,
            Path.home() / ".local/share/fonts/JetBrainsMonoNerd",
            dry_run,
            emit,
            "Nerd-patched JetBrains Mono",
        ):
            if not dry_run:
                _run(["fc-cache", "-f"], stdout=subprocess.DEVNULL)
        else:
            ok = False
    if not cursor_installed():
        if not fetch_archive(
            CURSOR_ARCHIVE,
            Path.home() / ".local/share/icons",
            dry_run,
            emit,
            "Bibata cursor theme",
        ):
            ok = False
    return ok


def nixos_skip_component(key: str) -> bool:
    """System-level components NixOS takes from its own configuration."""
    return key in ("sddm", "grub", "plymouth") and detect_family() == "nixos"


def nixos_snippet_text(
    with_apps: bool,
    with_sddm: bool,
    with_grub: bool,
    with_plymouth: bool = False,
) -> str:
    """Small file that switches on the module shipped in nix/module.nix."""
    def flag(value: bool) -> str:
        return "true" if value else "false"

    return "\n".join(
        [
            "# Generated by install.sh. The module itself lives in nix/module.nix,",
            "# and the user files in nix/home.nix.",
            "# Flake users can skip this file and import the flake instead.",
            "{ ... }:",
            "",
            "{",
            "  imports = [ ./nix/module.nix ];",
            "",
            "  monochrome = {",
            "    enable = true;",
            f"    apps = {flag(with_apps)};",
            f"    sddm = {flag(with_sddm)};",
            f"    grub = {flag(with_grub)};",
            f"    plymouth = {flag(with_plymouth)};",
            "  };",
            "}",
            "",
        ]
    )


def write_nixos_snippet(
    repo_dir: Path,
    dry_run: bool,
    emit,
    with_apps: bool = True,
    with_sddm: bool = False,
    with_grub: bool = False,
    with_plymouth: bool = False,
) -> Path:
    path = repo_dir / "monochrome-plasma.nix"
    if dry_run:
        emit(f"[NIXOS] would write {path}")
        return path

    path.write_text(
        nixos_snippet_text(with_apps, with_sddm, with_grub, with_plymouth),
        encoding="utf-8",
    )
    emit(f"[NIXOS] wrote {path}")
    emit("[NIXOS] imports it, then run: sudo nixos-rebuild switch")
    return path


AUR_BUILD_TOOLS = ("git", "makepkg", "gcc", "g++", "make", "fakeroot")


def _missing_aur_build_tools() -> List[str]:
    return [tool for tool in AUR_BUILD_TOOLS if not shutil.which(tool)]


def _ensure_aur_build_tools(emit) -> bool:
    missing = _missing_aur_build_tools()
    if not missing:
        return True
    emit("[DEPS] installing base-devel and git for AUR builds")
    result = _run(
        install_command("arch", ["base-devel", "git"]),
        env=install_environment("arch"),
    )
    missing = _missing_aur_build_tools()
    if missing:
        detail = "could not install" if result is None or result.returncode != 0 else "still missing"
        emit(f"[DEPS] AUR build tools {detail}: " + " ".join(missing))
        return False
    return True


def _bootstrap_aur_helper(emit) -> Optional[str]:
    helper = _aur_helper()
    if helper:
        return helper

    if not _ensure_aur_build_tools(emit):
        return None

    build_dir = Path(tempfile.mkdtemp(prefix="monochrome-paru-"))
    try:
        emit("[DEPS] bootstrapping paru-bin from AUR")
        clone = _run(
            [
                "git",
                "clone",
                "--depth=1",
                "https://aur.archlinux.org/paru-bin.git",
                str(build_dir / "paru-bin"),
            ]
        )
        if clone is not None and clone.returncode == 0:
            _run(
                ["makepkg", "-si", "--noconfirm"],
                cwd=build_dir / "paru-bin",
            )
    finally:
        shutil.rmtree(build_dir, ignore_errors=True)

    helper = _aur_helper()
    if helper is None:
        emit("[DEPS] paru bootstrap failed; install paru/yay manually")
    return helper


def ensure_dependencies(
    dry_run: bool,
    emit,
    with_apps: bool = False,
    theme_build: bool = True,
    repo_dir: Optional[Path] = None,
) -> bool:
    """Install what this distro packages and report what it does not."""
    reset_install_issues()
    family = detect_family()
    if family == "unknown":
        emit("[DEPS] no pacman, apt-get, dnf or zypper found; install packages manually")
        record_issue("dependencies", "no supported package manager found")
        return False

    emit(f"[DEPS] {distro_name()} · {family} ({FAMILY_MANAGER[family]})")
    if plasma_version() and plasma_major() < 6:
        emit(f"[DEPS] Plasma {plasma_version()} found; these configs target Plasma 6")

    if family == "nixos":
        # Nothing can be installed imperatively here; the module covers packages.
        emit("[DEPS] NixOS: packages live in nix/module.nix")
        return install_assets(dry_run, emit)

    wanted = BASE_PACKAGES + (APP_PACKAGES if with_apps else [])
    pending, _satisfied, missing = resolve_packages(wanted, family)

    # The AUR covers the rest on Arch; other families only report the gap.
    aur_groups = []
    skipped: List[str] = []
    for logical in missing:
        group = AUR_GROUPS.get(logical) if family == "arch" else None
        if group:
            aur_groups.append((logical, group))
        else:
            skipped.append(logical)

    ok = True
    optional = [name for name in skipped if name in OPTIONAL_PACKAGES]
    themes = [name for name in skipped if name in THEME_SOURCES]
    unavailable = [
        name
        for name in skipped
        if name not in OPTIONAL_PACKAGES and name not in THEME_SOURCES
    ]

    if pending:
        action = "would install" if dry_run else "installing"
        emit(f"[DEPS] {action} via {FAMILY_MANAGER[family]}: " + " ".join(pending))
        if not dry_run:
            result = _run(
                install_command(family, pending), env=install_environment(family)
            )
            if result is not None and result.returncode != 0:
                emit(
                    f"[DEPS] {FAMILY_MANAGER[family]} install failed; "
                    "continuing with configs"
                )
                record_issue(
                    "packages",
                    f"{FAMILY_MANAGER[family]} install failed for: " + " ".join(pending),
                )
                ok = False
    else:
        emit("[DEPS] every packaged dependency is already installed")

    if optional:
        emit("[DEPS] optional extras not packaged here: " + " ".join(optional))
    if unavailable:
        emit("[DEPS] not available on this distro, skipped: " + " ".join(unavailable))

    if aur_groups:
        if dry_run:
            helper = _aur_helper() or "paru (bootstrap)"
            emit(
                f"[DEPS] would install via {helper} (AUR): "
                + " ".join(group[0] for _, group in aur_groups)
            )
        else:
            if not _ensure_aur_build_tools(emit):
                helper = None
            else:
                helper = _bootstrap_aur_helper(emit)
            if helper is None:
                aur_names = " ".join(group[0] for _, group in aur_groups)
                emit(
                    "[DEPS] AUR helper unavailable; packages skipped: "
                    + aur_names
                )
                record_issue(
                    "AUR packages",
                    f"helper unavailable; skipped: {aur_names}; Plasma may fall back to Breeze",
                )
                ok = False
            else:
                # Use --skipreview only for paru; yay does not support it
                skip_review = ["--skipreview"] if helper == "paru" else []
                for _logical, group in aur_groups:
                    for candidate in group:
                        emit(f"[DEPS] installing {candidate} from AUR via {helper}")
                        result = subprocess.run(
                            [helper, "-S", "--needed", "--noconfirm", *skip_review, candidate],
                            check=False,
                        )
                        if result.returncode == 0:
                            break
                    else:
                        emit(
                            f"[DEPS] could not install {'/'.join(group)}; "
                            f"run: {helper} -S {' '.join(group)}"
                        )
                        record_issue(
                            f"AUR package {'/'.join(group)}",
                            f"install failed via {helper}",
                        )
                        ok = False

    if themes:
        if theme_build:
            for name in themes:
                if not build_theme(name, family, dry_run, emit):
                    emit(f"[DEPS] {name} missing; Plasma falls back to Breeze")
                    record_issue(
                        name,
                        "build failed; Plasma falls back to Breeze",
                    )
                    ok = False
        else:
            emit(
                f"[DEPS] {' and '.join(themes)} not packaged on {family}; "
                "build skipped (--no-theme-build)"
            )
            for name in themes:
                record_issue(
                    name,
                    "build skipped by --no-theme-build; Plasma falls back to Breeze",
                )

    if repo_dir is not None and (repo_dir / "src/kdecoration/CMakeLists.txt").is_file():
        if theme_build:
            if not build_monoplasma_kdecoration(repo_dir, family, dry_run, emit):
                emit("[DEPS] MonoPlasma window decoration missing; Plasma falls back to Breeze")
                ok = False
        else:
            emit("[DEPS] MonoPlasma window decoration build skipped (--no-theme-build)")
            record_issue(
                "MonoPlasma window decoration",
                "build skipped by --no-theme-build; Plasma falls back to Breeze",
            )

    if not install_assets(dry_run, emit):
        ok = False
    return ok


# Entries under /etc/grub.d that system/grub/patch-entries.py may edit.
GRUB_D_SCRIPTS = ("10_linux", "30_os-prober", "30_uefi-firmware", "41_snapshots-btrfs")


def sudo_copy(src: str, dst: str, check: bool = True) -> subprocess.CompletedProcess:
    """Copy as root; fall back to a plain copy on filesystems like VFAT.

    `cp -a` fails on VFAT because ownership cannot be preserved, so retry with
    `cp -r` when the metadata-preserving copy returns non-zero.
    """
    result = subprocess.run(["sudo", "cp", "-a", src, dst], check=False)
    if result.returncode != 0:
        result = subprocess.run(["sudo", "cp", "-r", src, dst], check=False)
    if check and result.returncode != 0:
        raise subprocess.CalledProcessError(result.returncode, result.args)
    return result


def install_grub(repo_dir: Path, backup_dir: Path, dry_run: bool, emit) -> bool:
    theme_src = repo_dir / "system/grub/themes/monogrub"
    ref_grub = repo_dir / "system/grub/grub"
    patch_script = repo_dir / "system/grub/patch-entries.py"
    theme_dst = Path("/boot/grub/themes/monogrub")
    grub_default = Path("/etc/default/grub")
    grub_cfg = Path("/boot/grub/grub.cfg")
    grub_d = Path("/etc/grub.d")

    if not (theme_src.exists() and ref_grub.exists() and patch_script.exists()):
        emit("[GRUB] source files missing; skipping")
        record_issue("GRUB theme", "source files missing")
        return False

    bootloader = detect_non_grub_bootloader()
    if bootloader:
        emit(f"[GRUB] {bootloader} detected; skipping the GRUB theme")
        record_issue(
            "GRUB theme",
            f"skipped: non-GRUB bootloader detected ({bootloader})",
        )
        return False

    if not shutil.which("grub-mkconfig"):
        emit("[GRUB] grub-mkconfig not found; install the GRUB package first")
        record_issue("GRUB theme", "grub-mkconfig not found")
        return False

    if not grub_default.exists():
        emit("[GRUB] /etc/default/grub not found; is GRUB your bootloader?")
        record_issue("GRUB theme", "/etc/default/grub not found")
        return False

    if dry_run:
        emit("[GRUB] would copy theme to /boot/grub/themes/monogrub")
        emit("[GRUB] would merge GRUB_THEME into /etc/default/grub")
        emit("[GRUB] would add icon classes to the /etc/grub.d entries (backed up first)")
        emit("[GRUB] would run: grub-mkconfig -o /boot/grub/grub.cfg")
        return True

    grub_d_files = [grub_d / name for name in GRUB_D_SCRIPTS if (grub_d / name).exists()]
    theme_backed_up = backup_path(theme_dst, backup_dir, elevate_cmd="sudo")
    backup_path(grub_default, backup_dir, elevate_cmd="sudo")
    backup_path(grub_cfg, backup_dir, elevate_cmd="sudo")
    for path in grub_d_files:
        backup_path(path, backup_dir, elevate_cmd="sudo")

    def restore() -> bool:
        failures = []
        theme_backup = backup_dir / "system/boot/grub/themes/monogrub"
        theme_staging = theme_dst.with_name(f".{theme_dst.name}.monochrome-new")

        def run_restore(label: str, command: List[str]) -> None:
            try:
                result = subprocess.run(command, check=False)
            except OSError:
                failures.append(label)
                return
            if result.returncode != 0:
                failures.append(label)

        def run_copy(label: str, src: Path, dst: Path) -> None:
            try:
                result = sudo_copy(str(src), str(dst), check=False)
            except OSError:
                failures.append(label)
                return
            if result.returncode != 0:
                failures.append(label)

        run_restore("temporary theme cleanup", ["sudo", "rm", "-rf", str(theme_staging)])
        run_restore("installed theme cleanup", ["sudo", "rm", "-rf", str(theme_dst)])
        if theme_backed_up and theme_backup.exists():
            run_copy("previous GRUB theme", theme_backup, theme_dst)
        pairs = [
            (backup_dir / "system/etc/default/grub", grub_default),
            (backup_dir / "system/boot/grub/grub.cfg", grub_cfg),
        ]
        pairs += [(backup_dir / "system/etc/grub.d" / path.name, path) for path in grub_d_files]
        for src_backup, dst in pairs:
            if src_backup.exists():
                run_copy(str(dst), src_backup, dst)

        if failures:
            emit("[GRUB] rollback incomplete; failed to restore: " + ", ".join(failures))
            return False
        emit("[GRUB] backups restored")
        return True

    theme_staging = theme_dst.with_name(f".{theme_dst.name}.monochrome-new")
    emit("[GRUB] staging theme before replacing /boot/grub/themes/monogrub")
    try:
        subprocess.run(["sudo", "rm", "-rf", str(theme_staging)], check=True)
        subprocess.run(["sudo", "mkdir", "-p", str(theme_dst.parent)], check=True)
        sudo_copy(f"{theme_src}/.", str(theme_staging))
    except (OSError, subprocess.CalledProcessError) as exc:
        try:
            cleanup = subprocess.run(["sudo", "rm", "-rf", str(theme_staging)], check=False)
            if cleanup.returncode != 0:
                emit("[GRUB] could not remove the incomplete staged theme")
        except OSError as cleanup_exc:
            emit(f"[GRUB] could not remove the incomplete staged theme: {cleanup_exc}")
        emit(f"[GRUB] theme staging failed; existing theme was left untouched: {exc}")
        record_issue("GRUB theme", f"theme staging failed: {exc}")
        return False

    try:
        emit("[GRUB] activating staged theme")
        subprocess.run(["sudo", "rm", "-rf", str(theme_dst)], check=True)
        subprocess.run(["sudo", "mv", str(theme_staging), str(theme_dst)], check=True)
    except (OSError, subprocess.CalledProcessError) as exc:
        emit(f"[GRUB] theme replacement failed; restoring backups: {exc}")
        restore()
        record_issue("GRUB theme", f"theme replacement failed: {exc}")
        return False

    # Merge only the theme-related keys into the existing /etc/default/grub.
    merge_keys = {"GRUB_THEME", "GRUB_GFXMODE", "GRUB_GFXPAYLOAD_LINUX"}
    ref_values = {}
    for line in ref_grub.read_text(encoding="utf-8").splitlines():
        stripped = line.strip()
        if "=" in stripped and not stripped.startswith("#"):
            key = stripped.split("=", 1)[0].strip()
            if key in merge_keys:
                ref_values[key] = stripped

    existing = ""
    if grub_default.exists():
        existing = enable_grub_gfxterm(grub_default.read_text(encoding="utf-8"))
    output_lines = []
    seen = set()
    for line in existing.splitlines():
        stripped = line.strip()
        if "=" in stripped and not stripped.startswith("#"):
            key = stripped.split("=", 1)[0].strip()
            if key in merge_keys and key in ref_values:
                output_lines.append(ref_values[key])
                seen.add(key)
                continue
            if stripped.replace('"', "").replace("'", "") == "GRUB_TERMINAL_OUTPUT=console":
                # A console-only terminal would hide the graphical theme.
                output_lines.append("#" + line)
                continue
        output_lines.append(line)
    for key, value in ref_values.items():
        if key not in seen:
            output_lines.append(value)
    new_text = "\n".join(output_lines).rstrip("\n") + "\n"

    temp_file: Optional[Path] = None
    try:
        with tempfile.NamedTemporaryFile(
            "w", prefix="monochrome-grub-default-", delete=False, encoding="utf-8"
        ) as handle:
            handle.write(new_text)
            temp_file = Path(handle.name)
        subprocess.run(["sudo", "cp", str(temp_file), str(grub_default)], check=True)
    except (OSError, subprocess.CalledProcessError) as exc:
        emit(f"[GRUB] updating /etc/default/grub failed; restoring backups: {exc}")
        restore()
        record_issue("GRUB theme", f"updating /etc/default/grub failed: {exc}")
        return False
    finally:
        if temp_file is not None:
            temp_file.unlink(missing_ok=True)

    # The theme's icons are picked by menu-entry class; patch-entries.py adds the
    # classes to the stock /etc/grub.d scripts (idempotent, keeps its own backups).
    emit("[GRUB] adding icon classes to the /etc/grub.d entries")
    patched = subprocess.run(
        ["sudo", "python3", str(patch_script)],
        capture_output=True,
        text=True,
        check=False,
    )
    if patched.returncode != 0:
        emit("[GRUB] patching the GRUB entries failed; restoring backups")
        restore()
        tail = (patched.stderr or patched.stdout or "").strip().splitlines()[-5:]
        for line in tail:
            emit(f"[GRUB] {line}")
        record_issue("GRUB theme", "patching /etc/grub.d entries failed")
        return False

    emit("[GRUB] running grub-mkconfig")
    result = subprocess.run(
        ["sudo", "grub-mkconfig", "-o", str(grub_cfg)],
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        emit("[GRUB] grub-mkconfig failed; restoring backups")
        restore()
        tail = (result.stderr or result.stdout or "").strip().splitlines()[-5:]
        for line in tail:
            emit(f"[GRUB] {line}")
        record_issue("GRUB theme", "grub-mkconfig failed")
        return False
    emit("[GRUB] bootloader configuration updated")
    return True


def add_hook_to_mkinitcpio(text: str, hook: str = "plymouth") -> str:
    """Insert the Plymouth hook into HOOKS after systemd/udev/base."""
    match = re.search(r"(?ms)^HOOKS=\((.*?)\)[ \t]*$", text)
    if not match:
        suffix = "\n" if text.endswith("\n") else "\n"
        return text + suffix + f"HOOKS=(base udev {hook})\n"
    hooks = shlex.split(match.group(1))
    if hook in hooks:
        return text
    anchor = "systemd" if "systemd" in hooks else ("udev" if "udev" in hooks else None)
    if anchor:
        hooks.insert(hooks.index(anchor) + 1, hook)
    elif hooks and hooks[0] == "base":
        hooks.insert(1, hook)
    else:
        hooks.insert(0, hook)
    replacement = f"HOOKS=({' '.join(hooks)})"
    return text[: match.start()] + replacement + text[match.end() :]


def enable_grub_gfxterm(text: str) -> str:
    """Ensure GRUB's output terminal includes gfxterm for graphical themes."""
    output: List[str] = []
    for line in text.splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#") or "=" not in stripped:
            output.append(line)
            continue
        key, raw = stripped.split("=", 1)
        key = key.strip()
        value = raw.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        tokens = value.split()
        if key == "GRUB_TERMINAL" and "gfxterm" not in tokens:
            other = [token for token in tokens if token != "gfxterm"]
            output.append("#" + line)
            if other:
                output.append(f'GRUB_TERMINAL_INPUT="{" ".join(other)}"')
            output.append(f'GRUB_TERMINAL_OUTPUT="{" ".join(["gfxterm"] + other)}"')
            continue
        if key == "GRUB_TERMINAL_OUTPUT" and tokens and "gfxterm" not in tokens:
            output.append(f'GRUB_TERMINAL_OUTPUT="{" ".join(["gfxterm"] + tokens)}"')
            continue
        output.append(line)
    newline = "\n" if text.endswith("\n") else ""
    return "\n".join(output) + newline


def add_splash_to_grub_default(text: str) -> str:
    """Ensure quiet and splash are present on the main GRUB command line."""
    lines = text.splitlines()
    target: Optional[int] = None
    present: set = set()
    for index, line in enumerate(lines):
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        match = re.match(r"^(GRUB_CMDLINE_LINUX(?:_DEFAULT)?)=(.*)$", stripped)
        if not match:
            continue
        raw = match.group(2).strip()
        value = raw[1:-1] if len(raw) >= 2 and raw[0] == raw[-1] and raw[0] in "\"'" else raw
        present.update(value.split())
        if match.group(1) == "GRUB_CMDLINE_LINUX_DEFAULT":
            if target is None or not lines[target].strip().startswith("GRUB_CMDLINE_LINUX_DEFAULT="):
                target = index
        elif target is None:
            target = index

    missing = [token for token in ("quiet", "splash") if token not in present]
    if not missing:
        return text
    if target is None:
        lines.append(f'GRUB_CMDLINE_LINUX_DEFAULT="{" ".join(missing)}"')
    else:
        line = lines[target]
        match = re.match(r"^(\s*)(GRUB_CMDLINE_LINUX(?:_DEFAULT)?=)(.*?)(\s*)$", line)
        assert match is not None
        prefix, key, raw, trailing = match.groups()
        if len(raw) >= 2 and raw[0] == raw[-1] and raw[0] in "\"'":
            quote = raw[0]
            value = raw[1:-1]
            addition = (" " if value.strip() else "") + " ".join(missing)
            lines[target] = f"{prefix}{key}{quote}{value}{addition}{quote}{trailing}"
        elif not raw.strip():
            lines[target] = f'{prefix}{key}"{" ".join(missing)}"{trailing}'
        else:
            lines[target] = f"{prefix}{key}{raw} {' '.join(missing)}{trailing}"
    newline = "\n" if text.endswith("\n") else ""
    return "\n".join(lines) + newline


def install_plymouth(repo_dir: Path, backup_dir: Path, dry_run: bool, emit) -> bool:
    """Install the monochrome-plasma Plymouth theme and rebuild initramfs."""
    src_theme = repo_dir / "system/plymouth/themes/monochrome-plasma"
    dst_theme = Path("/usr/share/plymouth/themes/monochrome-plasma")
    plymouth_conf = Path("/etc/plymouth/plymouthd.conf")
    mkinitcpio_conf = Path("/etc/mkinitcpio.conf")
    grub_default = Path("/etc/default/grub")
    grub_cfg = Path("/boot/grub/grub.cfg")

    if not (src_theme / "monochrome-plasma.plymouth").is_file():
        emit("[PLYMOUTH] theme files missing in repo; skipped.")
        record_issue("Plymouth theme", "theme files missing in repo")
        return False

    if not shutil.which("plymouth-set-default-theme"):
        emit("[PLYMOUTH] plymouth-set-default-theme not found; install plymouth first.")
        record_issue("Plymouth theme", "plymouth-set-default-theme not found")
        return False

    if not mkinitcpio_conf.is_file():
        emit("[PLYMOUTH] /etc/mkinitcpio.conf not found; cannot enable boot splash.")
        record_issue("Plymouth boot splash", "/etc/mkinitcpio.conf not found")
        return False

    if not grub_default.is_file():
        emit("[PLYMOUTH] /etc/default/grub not found; cannot add splash kernel parameter.")
        record_issue("Plymouth boot splash", "/etc/default/grub not found")
        return False

    if not shutil.which("grub-mkconfig"):
        emit("[PLYMOUTH] grub-mkconfig not found; cannot apply splash kernel parameter.")
        record_issue("Plymouth boot splash", "grub-mkconfig not found")
        return False

    if dry_run:
        emit(f"[PLYMOUTH] would copy {src_theme.name} -> {dst_theme}")
        if plymouth_conf.exists():
            emit(f"[PLYMOUTH] would back up {plymouth_conf}")
        emit(f"[PLYMOUTH] would back up {mkinitcpio_conf} and {grub_default}")
        emit("[PLYMOUTH] would add the plymouth hook to mkinitcpio and quiet+splash to GRUB")
        emit("[PLYMOUTH] would rebuild GRUB config and initramfs")
        return True

    conf_backed_up = False
    theme_backed_up = False
    mkinitcpio_backed_up = False
    grub_default_backed_up = False
    grub_cfg_backed_up = False
    if plymouth_conf.exists():
        conf_backed_up = backup_path(plymouth_conf, backup_dir, elevate_cmd="sudo")
    if target_exists(dst_theme):
        theme_backed_up = backup_path(dst_theme, backup_dir, elevate_cmd="sudo")
    mkinitcpio_backed_up = backup_path(mkinitcpio_conf, backup_dir, elevate_cmd="sudo")
    grub_default_backed_up = backup_path(grub_default, backup_dir, elevate_cmd="sudo")
    if grub_cfg.exists():
        grub_cfg_backed_up = backup_path(grub_cfg, backup_dir, elevate_cmd="sudo")

    def restore_root_file(path: Path, backed_up: bool) -> None:
        if not backed_up:
            return
        saved = backup_dir / "system" / path.relative_to("/")
        if saved.exists():
            sudo_copy(str(saved), str(path), check=False)

    def restore_plymouth() -> None:
        subprocess.run(["sudo", "rm", "-rf", str(dst_theme)], check=False)
        if theme_backed_up:
            saved_theme = backup_dir / "system" / dst_theme.relative_to("/")
            if saved_theme.exists():
                sudo_copy(str(saved_theme), str(dst_theme), check=False)
        if conf_backed_up:
            saved_conf = backup_dir / "system" / plymouth_conf.relative_to("/")
            if saved_conf.exists():
                sudo_copy(str(saved_conf), str(plymouth_conf), check=False)
        restore_root_file(mkinitcpio_conf, mkinitcpio_backed_up)
        restore_root_file(grub_default, grub_default_backed_up)
        restore_root_file(grub_cfg, grub_cfg_backed_up)

    def write_root_file(path: Path, content: str) -> None:
        temp_file: Optional[Path] = None
        try:
            with tempfile.NamedTemporaryFile(
                "w", prefix="monochrome-plymouth-", delete=False, encoding="utf-8"
            ) as handle:
                handle.write(content)
                temp_file = Path(handle.name)
            subprocess.run(["sudo", "cp", str(temp_file), str(path)], check=True)
        finally:
            if temp_file is not None:
                temp_file.unlink(missing_ok=True)

    try:
        copy_sudo(src_theme, dst_theme, "sudo")
    except (OSError, subprocess.CalledProcessError) as exc:
        emit(f"[PLYMOUTH] copying theme failed; restoring previous state: {exc}")
        restore_plymouth()
        record_issue("Plymouth theme", f"copying theme failed: {exc}")
        return False

    emit("[PLYMOUTH] copied monochrome-plasma theme; enabling boot splash...")
    try:
        mkinitcpio_text = mkinitcpio_conf.read_text(encoding="utf-8")
        updated_mkinitcpio = add_hook_to_mkinitcpio(mkinitcpio_text)
        if updated_mkinitcpio != mkinitcpio_text:
            write_root_file(mkinitcpio_conf, updated_mkinitcpio)
            emit("[PLYMOUTH] added plymouth hook to /etc/mkinitcpio.conf")

        grub_text = grub_default.read_text(encoding="utf-8")
        updated_grub = add_splash_to_grub_default(grub_text)
        if updated_grub != grub_text:
            write_root_file(grub_default, updated_grub)
            emit("[PLYMOUTH] added quiet+splash to the GRUB kernel command line")
        grub_text = grub_default.read_text(encoding="utf-8")
        updated_grub = enable_grub_gfxterm(grub_text)
        if updated_grub != grub_text:
            write_root_file(grub_default, updated_grub)
            emit("[PLYMOUTH] enabled the GRUB graphical terminal for the boot menu")
    except (OSError, subprocess.CalledProcessError) as exc:
        emit(f"[PLYMOUTH] updating boot configuration failed; restoring previous state: {exc}")
        restore_plymouth()
        record_issue("Plymouth boot splash", f"updating boot configuration failed: {exc}")
        return False

    grub_res = subprocess.run(
        ["sudo", "grub-mkconfig", "-o", str(grub_cfg)],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        check=False,
    )
    if grub_res.returncode != 0:
        emit("[PLYMOUTH] grub-mkconfig failed; restoring previous config and theme.")
        restore_plymouth()
        record_issue("Plymouth boot splash", "grub-mkconfig failed")
        return False

    res = subprocess.run(
        ["sudo", "plymouth-set-default-theme", "-R", "monochrome-plasma"],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        check=False,
    )
    if res.returncode != 0:
        emit("[PLYMOUTH] plymouth-set-default-theme -R failed; restoring previous config and theme.")
        restore_plymouth()
        record_issue("Plymouth theme", "plymouth-set-default-theme -R failed")
        return False

    emit("[PLYMOUTH] monochrome-plasma active and initramfs rebuilt.")
    return True


def build_groups(repo_dir: Path) -> List[ComponentGroup]:
    home = Path.home()

    plasma_items = [
        "kdeglobals",
        "plasmashellrc",
        "kwinrc",
        "darklyrc",
        "kglobalshortcutsrc",
        "kcminputrc",
        "kwinrulesrc",
        "monoplasmadecorc",
        "gtk-3.0",
        "gtk-4.0",
    ]
    plasma_targets = [
        TargetItem(f"config/{item}", home / ".config" / item)
        for item in plasma_items
        if (repo_dir / "config" / item).exists()
    ]
    if (repo_dir / "config/kscreenlockerrc").exists():
        # Only the greeter theme is merged; the rest of this file holds the
        # user's lock-screen wallpaper and timing preferences.
        plasma_targets.append(
            TargetItem(
                "config/kscreenlockerrc",
                home / ".config" / "kscreenlockerrc",
                special="lockscreen_theme",
            )
        )
    if (repo_dir / "local/share/kwin/tabbox/monochrome_tabbox").exists():
        plasma_targets.append(
            TargetItem(
                "local/share/kwin/tabbox/monochrome_tabbox",
                home / ".local/share/kwin/tabbox/monochrome_tabbox",
            )
        )
    if (repo_dir / "local/bin/monochrome-runner").exists():
        plasma_targets.append(
            TargetItem(
                "local/bin/monochrome-runner",
                home / ".local/bin/monochrome-runner",
            )
        )
    if (repo_dir / "local/share/monochrome-plasma/fonts").exists():
        plasma_targets.append(
            TargetItem(
                "local/share/monochrome-plasma/fonts",
                home / ".local/share/monochrome-plasma/fonts",
            )
        )
    for unit_rel in (
        "systemd/user/monochrome-runner.service",
        "systemd/user/plasma-plasmashell.service.d/monochrome-osd.conf",
        "environment.d/90-monochrome-osd.conf",
    ):
        if (repo_dir / "config" / unit_rel).exists():
            plasma_targets.append(
                TargetItem(f"config/{unit_rel}", home / ".config" / unit_rel)
            )

    krohnkite_targets = []
    if (repo_dir / "local/share/kwin/scripts/krohnkite").exists():
        krohnkite_targets.append(
            TargetItem(
                "local/share/kwin/scripts/krohnkite",
                home / ".local/share/kwin/scripts/krohnkite",
            )
        )

    layout_targets = []
    if (repo_dir / "config" / "plasma-org.kde.plasma.desktop-appletsrc").exists():
        layout_targets.append(
            TargetItem(
                "config/plasma-org.kde.plasma.desktop-appletsrc",
                home / ".config" / "plasma-org.kde.plasma.desktop-appletsrc",
            )
        )

    claude_entry = "local/share/applications/com.anthropic.Claude.desktop"
    if layout_targets and (repo_dir / claude_entry).exists():
        # The taskbar pins this launcher; the app only writes it after first run.
        layout_targets.append(
            TargetItem(
                claude_entry,
                home / ".local/share/applications/com.anthropic.Claude.desktop",
            )
        )

    # Gate: system Plasma shell directory must exist for lockscreen component
    has_plasma_shell = Path("/usr/share/plasma/shells/org.kde.plasma.desktop/contents").is_dir()

    lockscreen_targets = []
    if has_plasma_shell and (repo_dir / "local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen").exists():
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
        "plasma/plasmoids/com.esra.monochrome-media",
        "plasma/plasmoids/com.esra.monochrome-launcher",
        "plasma/plasmoids/com.esra.monochrome-network",
        "plasma/plasmoids/com.esra.monochrome-control-center",
        "plasma/plasmoids/com.esra.monochrome-clock",
    ]
    theme_targets = [
        TargetItem(f"local/share/{sub}", home / ".local/share" / sub)
        for sub in theme_subpaths
        if (repo_dir / "local/share" / sub).exists()
    ]
    if (repo_dir / "local/share/monochrome-plasma").exists():
        theme_targets.append(
            TargetItem(
                "local/share/monochrome-plasma",
                home / ".local/share/monochrome-plasma",
            )
        )

    cli_targets = []
    for item in ["kitty", "fish", "starship.toml", "fastfetch", "cava", "konsolerc"]:
        if (repo_dir / "config" / item).exists():
            cli_targets.append(TargetItem(f"config/{item}", home / ".config" / item))
    if (repo_dir / "local/share/konsole").exists():
        cli_targets.append(TargetItem("local/share/konsole", home / ".local/share/konsole"))
    if (repo_dir / "local/share/kxmlgui5/konsole").exists():
        cli_targets.append(
            TargetItem(
                "local/share/kxmlgui5/konsole",
                home / ".local/share/kxmlgui5/konsole",
            )
        )

    sddm_targets = []
    sddm_theme_src = repo_dir / "system/sddm/themes/MacSDDM"
    sddm_theme_dst = Path("/usr/share/sddm/themes/MacSDDM")
    if sddm_theme_src.exists():
        sddm_targets.append(
            TargetItem(
                "system/sddm/themes/MacSDDM",
                sddm_theme_dst,
                is_sudo=True,
            )
        )
    if (repo_dir / "system/sddm/sddm.conf.d/90-macsddm.conf").exists() and (
        sddm_theme_src.exists() or sddm_theme_dst.exists()
    ):
        sddm_targets.append(
            TargetItem(
                "system/sddm/sddm.conf.d/90-macsddm.conf",
                Path("/etc/sddm.conf.d/90-macsddm.conf"),
                is_sudo=True,
            )
        )

    grub_targets = []
    grub_theme_src = repo_dir / "system/grub/themes/monogrub"
    grub_ref = repo_dir / "system/grub/grub"
    grub_patch = repo_dir / "system/grub/patch-entries.py"
    if grub_theme_src.exists() and grub_ref.exists() and grub_patch.exists():
        grub_targets.append(
            TargetItem(
                "system/grub",
                Path("/boot/grub/themes/monogrub"),
                is_sudo=True,
                special="grub",
            )
        )

    plymouth_targets = []
    plymouth_theme_src = repo_dir / "system/plymouth/themes/monochrome-plasma"
    if (plymouth_theme_src / "monochrome-plasma.plymouth").is_file():
        plymouth_targets.append(
            TargetItem(
                "system/plymouth/themes/monochrome-plasma",
                Path("/usr/share/plymouth/themes/monochrome-plasma"),
                is_sudo=True,
                special="plymouth",
            )
        )

    groups = [
        ComponentGroup(
            key="plasma_core",
            title="Plasma + KWin + GTK + MonoPlasma",
            subtitle="Colors, native decoration, shortcuts, custom OSD, Alt+Tab & Pill Runner",
            note="Applies monochrome color schemes, native MonoPlasma window decoration, Darkly widget style, cursor, GTK-3/4 settings, custom Glass Card OSD, Monochrome Strip Alt+Tab switcher, and Alt+Space Pill Runner.",
            scope_label="~/.config/, ~/.local/bin/ & ~/.local/share/kwin/tabbox/",
            default_selected=True,
            targets=plasma_targets,
        ),
        ComponentGroup(
            key="desktop_layout",
            title="Desktop Layout",
            subtitle="Replaces panels, docks & launcher favorites",
            note="CAUTION: Replaces plasma-org.kde.plasma.desktop-appletsrc (panels & pinned apps) and installs the pinned apps: Chrome, Spotify, VS Code, Discord, Steam, Claude, Dolphin.",
            scope_label="~/.config/ (Plasma applets & panel layout)",
            default_selected=True,
            targets=layout_targets,
        ),
        ComponentGroup(
            key="wallpaper_classic",
            title="Wallpaper: Use classic",
            subtitle="Use the original wallpaper instead of the new default",
            note="Toggle only: no files are copied. Changes which bundled wallpaper the Desktop Layout points to. Requires Desktop Layout to be selected.",
            scope_label="~/.local/share/monochrome-plasma/",
            default_selected=False,
            targets=[],
        ),
        ComponentGroup(
            key="lockscreen",
            title="Monochrome Plasma Lockscreen",
            subtitle="Custom QML lockscreen + logout prompt",
            note="Links shared Plasma shell files from /usr/share, copies the tracked lockscreen and logout QML, and enables the custom greeter theme.",
            scope_label="~/.local/share/plasma/shells/org.kde.plasma.desktop",
            default_selected=True,
            targets=lockscreen_targets,
        ),
        ComponentGroup(
            key="themes",
            title="Icons + GTK + Colors + Plasma Themes",
            subtitle="Monochrome Plasma icons, themes, Launcher, Media, Network, Control Center & Clock",
            note="Installs monochrome icon pack, Monochrome Plasma GTK theme, Konsole/Plasma color schemes, Look-and-Feel, Monochrome Launcher, Media Pill, Network, Control Center & Clock plasmoids, and OSD/Runner QML assets.",
            scope_label="~/.local/share/ (icons, themes, color-schemes, plasma themes & plasmoids)",
            default_selected=True,
            targets=theme_targets,
        ),
        ComponentGroup(
            key="terminal",
            title="Terminal & CLI",
            subtitle="Kitty, Konsole, Fish shell, Starship, Fastfetch & Cava",
            note="Configures Kitty (with EseaChrome theme), Fish functions, Starship prompt, Yeezus Fastfetch, and Konsole.",
            scope_label="~/.config/, ~/.local/share/konsole, ~/.local/share/kxmlgui5/konsole",
            default_selected=True,
            targets=cli_targets,
        ),
        ComponentGroup(
            key="sddm",
            title="SDDM Login Theme",
            subtitle="MacSDDM theme files & sddm.conf.d (requires sudo)",
            note="Installs the complete MacSDDM theme, then enables it via /etc/sddm.conf.d. Requires sudo.",
            scope_label="/usr/share/sddm/themes/MacSDDM & /etc/sddm.conf.d/",
            default_selected=False,
            requires_sudo=True,
            targets=sddm_targets,
        ),
        ComponentGroup(
            key="grub",
            title="GRUB Boot Theme",
            subtitle="MonoGrub glass theme + grub-mkconfig (requires sudo)",
            note="Copies the theme to /boot/grub/themes, merges GRUB_THEME into /etc/default/grub, adds icon classes to the /etc/grub.d entries, then runs grub-mkconfig. Backs up every file it touches and restores them if it fails.",
            scope_label="/boot/grub, /etc/default/grub & /etc/grub.d",
            default_selected=False,
            requires_sudo=True,
            targets=grub_targets,
        ),
        ComponentGroup(
            key="plymouth",
            title="Plymouth Boot Theme",
            subtitle="Lightweight monochrome manga-panel boot animation (requires sudo)",
            note="Copies the monochrome-plasma Plymouth theme to /usr/share/plymouth/themes, backs up /etc/plymouth/plymouthd.conf, and runs plymouth-set-default-theme -R to rebuild initramfs.",
            scope_label="/usr/share/plymouth/themes & /etc/plymouth/",
            default_selected=False,
            requires_sudo=True,
            targets=plymouth_targets,
        ),
        ComponentGroup(
            key="krohnkite",
            title="Krohnkite Tiling",
            subtitle="KWin tiling script & layout config (optional)",
            note="Copies the Krohnkite KWin effect script to ~/.local/share/kwin/scripts/krohnkite. The default Plasma + KWin component enables it in kwinrc; if that component is unselected, enable Krohnkite manually. When this component is unselected, existing user or system-wide installations are detected before the KWin setting is disabled.",
            scope_label="~/.local/share/kwin/scripts/krohnkite",
            default_selected=False,
            targets=krohnkite_targets,
        ),
    ]
    return [g for g in groups if g.targets or g.key == "wallpaper_classic"]


def toggle_all_selection(
    groups: List[ComponentGroup], selected: List[bool]
) -> List[bool]:
    """Toggle every component, leaving the classic-wallpaper variant off."""
    variant = next(
        (i for i, group in enumerate(groups) if group.key == "wallpaper_classic"),
        None,
    )
    components = [i for i in range(len(groups)) if i != variant]
    target = not all(selected[i] for i in components)
    for i in components:
        selected[i] = target
    if variant is not None:
        selected[variant] = False
    return selected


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


def _backup_tree_preserve(src: Path, dst: Path) -> None:
    """Copy a directory into a backup location without clobbering earlier backups."""
    dst.mkdir(parents=True, exist_ok=True)
    for entry in src.iterdir():
        target = dst / entry.name
        if entry.is_symlink():
            if not target.exists() and not target.is_symlink():
                os.symlink(os.readlink(entry), target)
        elif entry.is_dir():
            _backup_tree_preserve(entry, target)
        else:
            if not target.exists() and not target.is_symlink():
                shutil.copy2(entry, target)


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
            if not backup_dst.exists() and not backup_dst.is_symlink():
                os.symlink(os.readlink(dst), backup_dst)
        elif dst.is_dir():
            if backup_dst.exists() and not backup_dst.is_dir():
                return True
            _backup_tree_preserve(dst, backup_dst)
        else:
            if not backup_dst.exists() and not backup_dst.is_symlink():
                shutil.copy2(dst, backup_dst)
    except PermissionError:
        if not elevate_cmd:
            raise
        if not backup_dst.exists() and not backup_dst.is_symlink():
            subprocess.run([elevate_cmd, "cp", "-a", str(dst), str(backup_dst)], check=True)
    return True


def copy_sudo(src: Path, dst: Path, elevate_cmd: str) -> None:
    if src.is_dir():
        tmp = dst.with_name(f".{dst.name}.monochrome-new")
        cmd = " && ".join(
            [
                f"mkdir -p {shlex.quote(str(dst.parent))}",
                f"rm -rf {shlex.quote(str(tmp))}",
                f"cp -a {shlex.quote(str(src))} {shlex.quote(str(tmp))}",
                f"rm -rf {shlex.quote(str(dst))}",
                f"mv {shlex.quote(str(tmp))} {shlex.quote(str(dst))}",
            ]
        )
        subprocess.run([elevate_cmd, "sh", "-c", cmd], check=True)
    else:
        subprocess.run(
            [elevate_cmd, "install", "-Dm644", str(src), str(dst)],
            check=True,
        )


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


def find_system_osd_plugin() -> Optional[Path]:
    """Locate Plasma 6.8+'s native libplasmashell_osd.so across distro layouts."""
    candidates: List[Path] = []
    if shutil.which("qtpaths6"):
        res = _run(["qtpaths6", "--query", "QT_INSTALL_QML"])
        if res.returncode == 0 and res.stdout.strip():
            candidates.append(
                Path(res.stdout.strip())
                / "org/kde/plasma/workspace/osd/libplasmashell_osd.so"
            )
    for base in (
        "/usr/lib/qt6/qml",
        "/usr/lib64/qt6/qml",
        "/usr/lib/x86_64-linux-gnu/qt6/qml",
        "/usr/lib/aarch64-linux-gnu/qt6/qml",
    ):
        candidates.append(Path(base) / "org/kde/plasma/workspace/osd/libplasmashell_osd.so")
    for path in candidates:
        if path.is_file():
            return path
    return None


def configure_monochrome_extras(emit=print) -> None:
    """Link the Plasma 6.8 OSD plugin and enable the Pill Runner user service."""
    home = Path.home()
    osd_dir = home / ".local/share/monochrome-plasma/qml/org/kde/plasma/workspace/osd"
    osd_dropin = home / ".config/systemd/user/plasma-plasmashell.service.d/monochrome-osd.conf"
    osd_env = home / ".config/environment.d/90-monochrome-osd.conf"

    if (osd_dir / "qmldir").is_file():
        plugin = find_system_osd_plugin()
        link = osd_dir / "libplasmashell_osd.so"
        if plugin is not None:
            if link.exists() or link.is_symlink():
                link.unlink()
            link.symlink_to(plugin)
        else:
            # Older Plasma (<6.8) does not ship libplasmashell_osd.so; remove the
            # QML_IMPORT_PATH drop-in so plasmashell keeps using its stock OSD.
            for p in (link, osd_dropin, osd_env):
                if p.exists() or p.is_symlink():
                    p.unlink()
            emit("[OSD] Plasma < 6.8 detected; skipped QML OSD override")

    runner_bin = home / ".local/bin/monochrome-runner"
    if runner_bin.is_file():
        runner_bin.chmod(0o755)

    if shutil.which("systemctl"):
        _run(["systemctl", "--user", "daemon-reload"])
        runner_unit = home / ".config/systemd/user/monochrome-runner.service"
        if runner_unit.is_file() and runner_bin.is_file():
            has_pyside = _run(
                ["python3", "-c", "import PySide6"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            ).returncode == 0
            if has_pyside:
                _run(["systemctl", "--user", "enable", "--now", "monochrome-runner.service"])
            else:
                emit("[RUNNER] PySide6 not installed; Alt+Space Pill Runner disabled")


def reload_plasma_session(emit=print) -> bool:
    """Reconfigure KWin and restart plasmashell so new settings take effect."""
    ok = True
    if shutil.which("qdbus6"):
        result = subprocess.run(
            ["qdbus6", "org.kde.KWin", "/KWin", "reconfigure"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        ok = ok and result.returncode == 0
    else:
        ok = False
    if shutil.which("systemctl"):
        result = subprocess.run(
            ["systemctl", "--user", "restart", "plasma-plasmashell.service"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
        ok = ok and result.returncode == 0
        if (Path.home() / ".config/systemd/user/monochrome-runner.service").is_file():
            subprocess.run(
                ["systemctl", "--user", "restart", "monochrome-runner.service"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )
    else:
        ok = False
    emit(
        "[RELOAD] KWin & Plasma reloaded"
        if ok
        else "[RELOAD] reload failed; reboot or log out instead"
    )
    return ok


def install_plasma_shell(src_lockscreen: Path, dst_shell: Path) -> None:
    sys_shell = Path("/usr/share/plasma/shells/org.kde.plasma.desktop")
    if not (sys_shell / "contents").is_dir():
        raise FileNotFoundError(
            f"System Plasma shell directory not found: {sys_shell / 'contents'}"
        )
    contents_dir = dst_shell / "contents"
    contents_dir.mkdir(parents=True, exist_ok=True)

    meta_link = dst_shell / "metadata.json"
    if meta_link.exists() or meta_link.is_symlink():
        meta_link.unlink()
    os.symlink(sys_shell / "metadata.json", meta_link)

    src_about = src_lockscreen.parent / "configuration" / "AboutPlugin.qml"
    sys_cfg = sys_shell / "contents" / "configuration"
    skip_entries = {"lockscreen", "logout"}
    if src_about.is_file() and sys_cfg.is_dir():
        skip_entries.add("configuration")

    for entry in (sys_shell / "contents").iterdir():
        if entry.name in skip_entries:
            continue
        link_path = contents_dir / entry.name
        if link_path.exists() or link_path.is_symlink():
            if link_path.is_dir() and not link_path.is_symlink():
                shutil.rmtree(link_path)
            else:
                link_path.unlink()
        os.symlink(entry, link_path)

    if src_about.is_file() and sys_cfg.is_dir():
        dst_cfg = contents_dir / "configuration"
        if dst_cfg.is_symlink() or (dst_cfg.exists() and not dst_cfg.is_dir()):
            dst_cfg.unlink()
        dst_cfg.mkdir(parents=True, exist_ok=True)
        for cfg_entry in sys_cfg.iterdir():
            if cfg_entry.name == "AboutPlugin.qml":
                continue
            cfg_link = dst_cfg / cfg_entry.name
            if cfg_link.exists() or cfg_link.is_symlink():
                if cfg_link.is_dir() and not cfg_link.is_symlink():
                    shutil.rmtree(cfg_link)
                else:
                    cfg_link.unlink()
            os.symlink(cfg_entry, cfg_link)
        shutil.copy2(src_about, dst_cfg / "AboutPlugin.qml")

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


def current_activity_id() -> str:
    """Return this machine's Plasma activity id, or "" when it cannot be found.

    The layout points at an activity by UUID and every install gets its own,
    so the id is filled in at install time instead of being stored in the repo.
    """
    uuid_re = re.compile(r"^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$")
    if shutil.which("qdbus6"):
        result = subprocess.run(
            ["qdbus6", "org.kde.ActivityManager", "/ActivityManager/Activities", "CurrentActivity"],
            capture_output=True,
            text=True,
            check=False,
        )
        value = result.stdout.strip()
        if result.returncode == 0 and uuid_re.match(value):
            return value
    try:
        in_activities = False
        for line in (Path.home() / ".config/kactivitymanagerdrc").read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if line.startswith("["):
                in_activities = line == "[activities]"
            elif in_activities and "=" in line:
                key = line.split("=", 1)[0].strip()
                if uuid_re.match(key):
                    return key
    except OSError:
        pass
    return ""


def ensure_activity_id() -> str:
    """Return the Plasma activity id, seeding a default one when none exists.

    Running the installer over SSH before the first Plasma login means
    kactivitymanagerd has not created its config yet.  Without a matching
    activity id Plasma replaces the whole desktop containment, dropping the
    bundled wallpaper.  Seed the default activity once so the rendered layout
    and kactivitymanagerd agree on the same UUID.
    """
    activity = current_activity_id()
    if activity:
        return activity

    activity = str(uuid.uuid4())
    config = Path.home() / ".config/kactivitymanagerdrc"
    try:
        config.parent.mkdir(parents=True, exist_ok=True)
        if config.exists():
            content = config.read_text(encoding="utf-8")
            lines = content.splitlines()
            try:
                header = lines.index("[activities]")
            except ValueError:
                lines.extend(["", "[activities]", f"{activity}=Default"])
            else:
                lines.insert(header + 1, f"{activity}=Default")
            config.write_text("\n".join(lines).rstrip("\n") + "\n", encoding="utf-8")
        else:
            config.write_text(
                f"[activities]\n{activity}=Default\n", encoding="utf-8"
            )
    except OSError:
        return ""
    return activity


def _desktop_file(name: str) -> Optional[Path]:
    if not name.endswith(".desktop"):
        name += ".desktop"
    data_dirs = os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")
    bases = [Path.home() / ".local/share/applications"]
    bases += [Path(directory) / "applications" for directory in data_dirs if directory]
    for base in bases:
        path = base / name
        if path.is_file():
            return path
    return None


def _desktop_entry_usable(path: Path) -> bool:
    try:
        text = path.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return False
    for line in text.splitlines():
        if not line.startswith("TryExec="):
            continue
        binary = line.split("=", 1)[1].strip()
        if not binary:
            return True
        if os.path.isabs(binary):
            return Path(binary).exists()
        return shutil.which(binary) is not None
    return True


def prune_missing_launchers(appletsrc: Path) -> None:
    """Drop pinned apps whose launcher or binary is not installed.

    The layout pins apps that the installer may have to skip (Steam without
    multilib, Claude Desktop outside CachyOS). Leaving them pinned would show
    dead icons in the taskbar, so entries that do not resolve are removed.
    """
    try:
        lines = appletsrc.read_text(encoding="utf-8").splitlines()
    except OSError:
        return

    changed = False
    for index, line in enumerate(lines):
        if not line.startswith("launchers="):
            continue
        kept: List[str] = []
        for entry in line.split("=", 1)[1].split(","):
            if not entry or not entry.startswith("applications:"):
                kept.append(entry)
                continue
            path = _desktop_file(entry.split(":", 1)[1])
            if path is not None and _desktop_entry_usable(path):
                kept.append(entry)
            else:
                changed = True
        if changed:
            lines[index] = "launchers=" + ",".join(kept)

    if changed:
        appletsrc.write_text("\n".join(lines).rstrip("\n") + "\n", encoding="utf-8")


# Directories that commonly hold unrelated user files alongside Monochrome's
# tracked files. These are merged file-by-file so unmanaged user files survive.
MERGED_DIR_TARGETS = {
    "config/gtk-3.0",
    "config/gtk-4.0",
    "config/kitty",
    "config/fish",
    "config/fastfetch",
    "config/cava",
    "local/share/color-schemes",
    "local/share/plasma/desktoptheme",
    "local/share/plasma/look-and-feel",
    "local/share/konsole",
    "local/share/kxmlgui5/konsole",
    "local/share/monochrome-plasma",
    "local/share/monochrome-plasma/fonts",
}


def _merge_directory_tree(src: Path, dst: Path) -> None:
    """Copy every file and symlink from src into dst without deleting unmanaged entries."""
    if dst.is_symlink() or (dst.exists() and not dst.is_dir()):
        dst.unlink()
    dst.mkdir(parents=True, exist_ok=True)
    for entry in src.iterdir():
        target = dst / entry.name
        if entry.is_symlink():
            if target.exists() or target.is_symlink():
                if target.is_dir() and not target.is_symlink():
                    shutil.rmtree(target)
                else:
                    target.unlink()
            os.symlink(os.readlink(entry), target)
        elif entry.is_dir():
            _merge_directory_tree(entry, target)
        else:
            if target.is_dir() and not target.is_symlink():
                shutil.rmtree(target)
            elif target.is_symlink():
                target.unlink()
            shutil.copy2(entry, target)


def copy_regular(src: Path, dst: Path, src_rel: str = "") -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    if src.is_dir() and src_rel in MERGED_DIR_TARGETS:
        _merge_directory_tree(src, dst)
    elif src.is_dir():
        staging = dst.with_name(f".{dst.name}.monochrome-new")
        old_dst = dst.with_name(f".{dst.name}.monochrome-old")
        if target_exists(staging):
            shutil.rmtree(staging) if staging.is_dir() and not staging.is_symlink() else staging.unlink()
        if target_exists(old_dst):
            shutil.rmtree(old_dst) if old_dst.is_dir() and not old_dst.is_symlink() else old_dst.unlink()
        moved_old = False
        try:
            shutil.copytree(src, staging, symlinks=True)
            if target_exists(dst):
                dst.rename(old_dst)
                moved_old = True
            staging.rename(dst)
        except Exception:
            if moved_old and target_exists(old_dst) and not target_exists(dst):
                try:
                    old_dst.rename(dst)
                except OSError:
                    pass
            if target_exists(staging):
                try:
                    shutil.rmtree(staging) if staging.is_dir() and not staging.is_symlink() else staging.unlink()
                except OSError:
                    pass
            raise
        if moved_old and target_exists(old_dst):
            try:
                shutil.rmtree(old_dst) if old_dst.is_dir() and not old_dst.is_symlink() else old_dst.unlink()
            except OSError:
                pass
    else:
        if dst.is_dir() and not dst.is_symlink():
            shutil.rmtree(dst)
        staging = dst.with_name(f".{dst.name}.monochrome-tmp")
        if staging.exists() or staging.is_symlink():
            staging.unlink()
        try:
            shutil.copy2(src, staging)
            os.replace(staging, dst)
        except Exception:
            if staging.exists() or staging.is_symlink():
                staging.unlink()
            raise

    def substitute(path: Path, replacements: dict) -> None:
        if not path.is_file():
            return
        try:
            content = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            return
        updated = content
        for token, value in replacements.items():
            updated = updated.replace(token, value)
        if updated != content:
            path.write_text(updated, encoding="utf-8")

    home = str(Path.home())
    if src_rel == "config/fastfetch":
        # config.jsonc is JSON, so the path has to be JSON-escaped.
        substitute(
            dst / "config.jsonc",
            {"__MONOCHROME_HOME__": json.dumps(home, ensure_ascii=False)[1:-1]},
        )
    elif src_rel == "config/kwinrc":
        xdg_data_dirs = os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
        krohnkite_data_dirs = [Path.home() / ".local/share"]
        krohnkite_data_dirs.extend(
            Path(data_dir)
            for data_dir in xdg_data_dirs.split(os.pathsep)
            if data_dir
        )
        krohnkite_installed = any(
            (data_dir / "kwin/scripts/krohnkite").is_dir()
            for data_dir in krohnkite_data_dirs
        )
        if not KROHNKITE_SELECTED and not krohnkite_installed:
            substitute(dst, {"krohnkiteEnabled=true": "krohnkiteEnabled=false"})
    elif src_rel == "config/plasma-org.kde.plasma.desktop-appletsrc":
        substitute(
            dst,
            {
                "__MONOCHROME_HOME__": home,
                "__MONOCHROME_ACTIVITY__": ensure_activity_id(),
                "__MONOCHROME_WALLPAPER__": WALLPAPER_NAME,
            },
        )
        prune_missing_launchers(dst)


def merge_kscreenlocker_theme(src: Path, dst: Path) -> None:
    """Apply the greeter theme and bundled wallpaper, preserving other settings.

    kscreenlockerrc also stores timing options and other greeter preferences, so
    only [Greeter] Theme/WallpaperPlugin and the org.kde.image wallpaper image
    are updated. Everything else is left untouched.
    """
    def parse_sections(text: str) -> Dict[str, Dict[str, str]]:
        sections: Dict[str, Dict[str, str]] = {}
        current: Optional[str] = None
        for raw in text.splitlines():
            stripped = raw.strip()
            if stripped.startswith("[") and stripped.endswith("]"):
                current = stripped[1:-1]
                sections.setdefault(current, {})
            elif (
                current is not None
                and stripped
                and not stripped.startswith(("#", ";"))
                and "=" in stripped
            ):
                key, value = stripped.split("=", 1)
                sections[current][key.strip()] = value.strip()
        return sections

    src_sections = parse_sections(src.read_text(encoding="utf-8"))
    greeter = src_sections.get("Greeter", {})
    theme = greeter.get("Theme", "org.kde.plasma.desktop")
    plugin = greeter.get("WallpaperPlugin", "org.kde.image")
    home = str(Path.home())

    def render(value: str) -> str:
        return value.replace("__MONOCHROME_HOME__", home).replace(
            "__MONOCHROME_WALLPAPER__", WALLPAPER_NAME
        )

    updates: Dict[str, Dict[str, str]] = {
        "Greeter": {
            "Theme": theme,
            "WallpaperPlugin": plugin,
        }
    }
    wallpaper_section = f"Greeter][Wallpaper][{plugin}][General"
    wallpaper_src = src_sections.get(wallpaper_section)
    if wallpaper_src:
        wallpaper_keys = ("DynamicMode", "Image", "PreviewImage", "SlidePaths")
        updates[wallpaper_section] = {
            key: render(wallpaper_src[key])
            for key in wallpaper_keys
            if key in wallpaper_src
        }

    lines: List[str] = []
    if target_exists(dst):
        try:
            lines = dst.read_text(encoding="utf-8").splitlines()
        except (UnicodeDecodeError, OSError):
            lines = []

    output: List[str] = []
    seen_sections = set()
    index = 0
    total = len(lines)
    while index < total:
        line = lines[index]
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            section = stripped[1:-1]
            end = index + 1
            while end < total:
                next_line = lines[end].strip()
                if next_line.startswith("[") and next_line.endswith("]"):
                    break
                end += 1
            block = lines[index + 1 : end]
            if section in updates:
                seen_sections.add(section)
                desired = updates[section]
                found = set()
                new_block: List[str] = []
                for block_line in block:
                    candidate = block_line.strip()
                    if (
                        candidate
                        and not candidate.startswith(("#", ";"))
                        and "=" in candidate
                    ):
                        key = candidate.split("=", 1)[0].strip()
                        if key in desired:
                            if key not in found:
                                new_block.append(f"{key}={desired[key]}")
                                found.add(key)
                            continue
                    new_block.append(block_line)
                trailing: List[str] = []
                while new_block and not new_block[-1].strip():
                    trailing.insert(0, new_block.pop())
                for key, value in desired.items():
                    if key not in found:
                        new_block.append(f"{key}={value}")
                new_block.extend(trailing)
                output.append(line)
                output.extend(new_block)
            else:
                output.append(line)
                output.extend(block)
            index = end
        else:
            output.append(line)
            index += 1

    for section, values in updates.items():
        if section in seen_sections:
            continue
        if output and output[-1].strip():
            output.append("")
        output.append(f"[{section}]")
        for key, value in values.items():
            output.append(f"{key}={value}")

    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text("\n".join(output).rstrip("\n") + "\n", encoding="utf-8")


def parse_restore_arg(raw_args: List[str]) -> Optional[str]:
    """Extract the backup directory from --restore DIR or --restore=DIR."""
    for idx, token in enumerate(raw_args):
        if token.startswith("--restore="):
            return token.split("=", 1)[1].strip()
        if token == "--restore":
            if idx + 1 < len(raw_args) and not raw_args[idx + 1].startswith("-"):
                return raw_args[idx + 1].strip()
            return ""
    return None


def restore_from_backup(backup_dir: Path, dry_run: bool, emit) -> bool:
    """Restore user and system files saved inside a Monochrome backup directory."""
    resolved = backup_dir.expanduser().resolve()
    if not resolved.is_dir():
        emit(f"[RESTORE] backup directory not found: {resolved}")
        return False

    home = Path.home()
    system_root = resolved / "system"
    user_leaves: List[Path] = []

    def collect_user_leaves(directory: Path) -> None:
        for child in sorted(directory.iterdir()):
            if directory == resolved and child.name == "system":
                continue
            if child.is_symlink() or not child.is_dir():
                user_leaves.append(child)
            else:
                collect_user_leaves(child)

    collect_user_leaves(resolved)
    system_files = (
        sorted(p for p in system_root.rglob("*") if p.is_file() or p.is_symlink())
        if system_root.is_dir()
        else []
    )

    if not user_leaves and not system_files:
        emit(f"[RESTORE] backup directory is empty: {resolved}")
        return False

    restored_count = 0
    errors: List[str] = []
    for entry in user_leaves:
        target = home / entry.relative_to(resolved)
        if dry_run:
            emit(f"[RESTORE] would restore {short_path(target)}")
            restored_count += 1
            continue
        try:
            target.parent.mkdir(parents=True, exist_ok=True)
            if entry.is_symlink():
                if target_exists(target):
                    shutil.rmtree(target) if target.is_dir() and not target.is_symlink() else target.unlink()
                os.symlink(os.readlink(entry), target)
            else:
                if target.is_dir() and not target.is_symlink():
                    shutil.rmtree(target)
                staging = target.with_name(f".{target.name}.monochrome-tmp")
                try:
                    shutil.copy2(entry, staging)
                    os.replace(staging, target)
                except Exception:
                    if target_exists(staging):
                        try:
                            staging.unlink()
                        except OSError:
                            pass
                    raise
            emit(f"[RESTORE] restored {short_path(target)}")
            restored_count += 1
        except OSError as exc:
            msg = f"{short_path(target)}: {exc}"
            errors.append(msg)
            emit(f"[RESTORE] failed to restore {msg}")

    if system_files:
        if dry_run:
            for src_file in system_files:
                dst_file = Path("/") / src_file.relative_to(system_root)
                emit(f"[RESTORE] would restore (sudo) {dst_file}")
                restored_count += 1
        else:
            if subprocess.run(["sudo", "-v"], check=False).returncode != 0:
                emit("[RESTORE] sudo authentication failed; system files not restored.")
                return False
            for src_file in system_files:
                dst_file = Path("/") / src_file.relative_to(system_root)
                try:
                    subprocess.run(["sudo", "mkdir", "-p", str(dst_file.parent)], check=True)
                    if src_file.is_symlink():
                        subprocess.run(["sudo", "rm", "-rf", str(dst_file)], check=True)
                    sudo_copy(str(src_file), str(dst_file))
                    emit(f"[RESTORE] restored (sudo) {dst_file}")
                    restored_count += 1
                except (OSError, subprocess.CalledProcessError) as exc:
                    msg = f"{dst_file}: {exc}"
                    errors.append(msg)
                    emit(f"[RESTORE] failed to restore (sudo) {msg}")

    verb = "Simulated restore of" if dry_run else "Restored"
    if errors:
        emit(f"[RESTORE] {verb} {restored_count} entries with {len(errors)} error(s) from {short_path(resolved)}")
        return False
    emit(f"[RESTORE] {verb} {restored_count} entries from {short_path(resolved)}")
    return True


def run_cli_mode(repo_dir: Path, args: set, raw_args: Optional[List[str]] = None) -> int:
    global WALLPAPER_NAME, KROHNKITE_SELECTED
    dry_run = "--dry-run" in args
    verbose = "--verbose" in args
    theme_build = "--no-theme-build" not in args
    all_requested = "--all" in args

    # Pre-flight check for pacman lock file
    if not dry_run and Path("/var/lib/pacman/db.lck").exists():
        print(
            "  \033[93m[WARN]\033[0m Pacman lock file exists: /var/lib/pacman/db.lck"
        )
        print(
            "  \033[93m[WARN]\033[0m Another pacman process may be running, or a stale lock remains."
        )
        print(
            "  \033[93m[WARN]\033[0m If you're sure no other pacman is running, remove it manually:"
        )
        print("  \033[93m[WARN]\033[0m   sudo rm /var/lib/pacman/db.lck")
        print("  \033[93m[WARN]\033[0m Continuing in 5 seconds... (Ctrl+C to abort)")
        try:
            time.sleep(5)
        except KeyboardInterrupt:
            print("\n  \033[91m[ERROR]\033[0m Aborted by user.")
            return 1

    restore_arg = parse_restore_arg(raw_args if raw_args is not None else list(args))
    if restore_arg is not None:
        if not restore_arg:
            print("  \033[91m[ERROR]\033[0m --restore requires a backup directory path.")
            return 1
        ok = restore_from_backup(Path(restore_arg), dry_run, lambda m: print(f"  {m}"))
        if ok and not dry_run and "--reload" in args:
            reload_plasma_session()
        return 0 if ok else 1

    if "--packages" in args:
        print("PACKAGE PLAN")
        for line in package_plan(True):
            print("  " + line)
        return 0
    inc_layout = "--include-layout" in args or all_requested
    if "--wallpaper-classic" in args:
        WALLPAPER_NAME = "wallpaper.png"
    elif "--wallpaper-new" in args:
        WALLPAPER_NAME = "wallpaper.jpg"
    inc_sddm = "--include-sddm" in args or all_requested
    inc_krohnkite = "--include-krohnkite" in args or all_requested
    inc_grub = "--include-grub" in args or all_requested
    inc_plymouth = "--include-plymouth" in args or all_requested
    reload_requested = "--reload" in args

    groups = build_groups(repo_dir)
    include_flags = {
        "desktop_layout": inc_layout,
        "sddm": inc_sddm,
        "krohnkite": inc_krohnkite,
        "grub": inc_grub,
        "plymouth": inc_plymouth,
    }
    selected_groups = [
        g for g in groups if g.default_selected or include_flags.get(g.key, False)
    ]

    if any(g.key == "wallpaper_classic" for g in selected_groups) or "--wallpaper-classic" in args:
        WALLPAPER_NAME = "wallpaper.png"
    else:
        WALLPAPER_NAME = "wallpaper.jpg"
    KROHNKITE_SELECTED = any(g.key == "krohnkite" for g in selected_groups)

    backup_dir = Path.home() / f".backup-monochrome-plasma-{datetime.now().strftime('%Y%m%d-%H%M%S')}"
    mode_tag = "DRY-RUN" if dry_run else "LIVE"

    print(f"\033[1;37mMONOCHROME-PLASMA\033[0m  \033[90m//\033[0m  CLI Installer [\033[1m{mode_tag}\033[0m]")
    print("\033[90m" + system_summary() + "\033[0m")
    print("\033[90m" + "─" * 64 + "\033[0m")

    def dep_emit(message: str) -> None:
        if verbose or any(
            marker in message
            for marker in (
                "would install",
                "installing",
                "would build",
                "building",
                "built",
                "would download",
                "downloading",
                "could not",
                "skipped",
                "failed",
                "unavailable",
            )
        ):
            print(f"  \033[90m{message}\033[0m")

    deps_ok = ensure_dependencies(
        dry_run,
        dep_emit,
        any(g.key == "desktop_layout" for g in selected_groups),
        theme_build,
        repo_dir,
    )
    failed = not dry_run and not deps_ok
    if failed:
        print("  \033[90m[DEPS] some packages are missing; continuing with configs\033[0m")

    if detect_family() == "nixos":
        write_nixos_snippet(
            repo_dir,
            dry_run,
            print,
            any(g.key == "desktop_layout" for g in selected_groups),
            any(g.key == "sddm" for g in selected_groups),
            any(g.key == "grub" for g in selected_groups),
            any(g.key == "plymouth" for g in selected_groups),
        )

    if not dry_run and any(g.requires_sudo for g in selected_groups):
        if subprocess.run(["sudo", "-v"], check=False).returncode != 0:
            print("  \033[91m[ERROR]\033[0m sudo authentication failed; aborting.")
            return 1

    total_applied = 0
    total_backed = 0

    for grp in selected_groups:
        grp_applied = 0
        grp_backed = 0

        if nixos_skip_component(grp.key):
            print(
                f"  \033[90m[NIXOS]\033[0m {grp.title} comes from "
                "monochrome-plasma.nix; skipped"
            )
            continue

        if grp.key == "sddm" and not shutil.which("sddm"):
            print("  \033[91m[SDDM]\033[0m sddm is not installed; skipping the login theme.")
            record_issue("SDDM theme", "sddm is not installed; skipped")
            if not dry_run:
                failed = True
            continue

        if grp.key == "lockscreen" and not Path("/usr/share/plasma/shells/org.kde.plasma.desktop/contents").is_dir():
            print(
                "  \033[93m[WARN]\033[0m System Plasma shell directory not found: "
                "/usr/share/plasma/shells/org.kde.plasma.desktop/contents"
            )
            print(
                "  \033[93m[WARN]\033[0m Lockscreen component requires Plasma desktop; skipping."
            )
            record_issue(
                "Lockscreen",
                "system Plasma shell directory missing; requires Plasma desktop",
            )
            if not dry_run:
                failed = True
            continue

        try:
            for item in grp.targets:
                src = repo_dir / item.src_rel
                dst = item.dst
                exists = target_exists(dst)

                if dry_run:
                    special_ok = True
                    if item.special == "grub":
                        special_ok = install_grub(repo_dir, backup_dir, True, print)
                    elif item.special == "plymouth":
                        special_ok = install_plymouth(repo_dir, backup_dir, True, print)
                    if special_ok:
                        if exists:
                            total_backed += 1
                            grp_backed += 1
                        total_applied += 1
                        grp_applied += 1
                    if verbose:
                        badge = "BACKUP+APPLY" if exists else "NEW APPLY   "
                        print(f"  \033[90m[{badge}]\033[0m {short_path(dst)} ({describe_source(src)})")
                else:
                    if item.is_sudo and item.special == "grub":
                        if install_grub(repo_dir, backup_dir, False, lambda m: print(f"  \033[90m{m}\033[0m")):
                            total_applied += 1
                            grp_applied += 1
                        else:
                            failed = True
                    elif item.is_sudo and item.special == "plymouth":
                        if install_plymouth(repo_dir, backup_dir, False, lambda m: print(f"  \033[90m{m}\033[0m")):
                            total_applied += 1
                            grp_applied += 1
                        else:
                            failed = True
                    elif item.is_sudo:
                        if backup_path(dst, backup_dir, elevate_cmd="sudo"):
                            total_backed += 1
                            grp_backed += 1
                        copy_sudo(src, dst, "sudo")
                        total_applied += 1
                        grp_applied += 1
                        if verbose:
                            print(f"  \033[1;37m[SUDO COPIED ]\033[0m {short_path(dst)}")
                    else:
                        if backup_path(dst, backup_dir):
                            total_backed += 1
                            grp_backed += 1
                        if item.special == "lockscreen_theme":
                            merge_kscreenlocker_theme(src, dst)
                            if verbose:
                                print(f"  \033[1;37m[MERGED      ]\033[0m {short_path(dst)} (greeter theme only)")
                        elif item.special == "plasma_shell":
                            install_plasma_shell(src, dst)
                            if verbose:
                                print(f"  \033[1;37m[SHELL LINKED]\033[0m {short_path(dst)} (+ lockscreen & logout)")
                        else:
                            copy_regular(src, dst, item.src_rel)
                            if verbose:
                                print(f"  \033[1;37m[INSTALLED   ]\033[0m {short_path(dst)}")
                        total_applied += 1
                        grp_applied += 1
        except Exception as exc:
            print(f"  \033[91m[ERROR]\033[0m {grp.title}: {exc}")
            failed = True
            break

        if not verbose:
            if dry_run:
                new_count = max(0, grp_applied - grp_backed)
                print(f"  \033[1;37m•\033[0m {grp.title:<34} \033[90m{grp_applied} targets ({grp_backed} backup, {new_count} new)\033[0m")
            else:
                print(f"  \033[1;37m✓\033[0m {grp.title:<34} \033[90m{grp_applied} targets applied\033[0m")

    print("\033[90m" + "─" * 64 + "\033[0m")
    for line in issue_summary_lines():
        print(f"  \033[93m{line}\033[0m" if line.startswith("  -") else f"  \033[93m{line}\033[0m")
    if dry_run:
        print(f"Simulated \033[1;37m{total_applied}\033[0m targets ({total_backed} would be backed up to {short_path(backup_dir)}).")
        print("\033[90mTip: Run ./install.sh in an interactive terminal to launch the TUI.\033[0m\n")
    else:
        if failed:
            print(f"Applied \033[1;37m{total_applied}\033[0m targets with errors; review the messages above.")
        else:
            print(f"Applied \033[1;37m{total_applied}\033[0m targets successfully.")
        apply_gtk_gsettings()
        configure_monochrome_extras(lambda m: print(f"  \033[90m{m}\033[0m"))
        if total_backed > 0:
            print(f"Backup saved to: {short_path(backup_dir)}")
            print(f"Restore command: ./install.sh --restore {short_path(backup_dir)}")
        if failed:
            print("Skipping the Plasma reload because the install reported errors.")
        elif reload_requested:
            reload_plasma_session()
            print("If GTK apps or the login screen look unchanged, log out or reboot.")
        print("When convenient, log out or reboot so plasmashell cannot overwrite the new layout on exit.\n")
    return 1 if failed else 0


def _safe_addstr(stdscr, y: int, x: int, text: str, attr: int = 0) -> None:
    try:
        h, w = stdscr.getmaxyx()
        if y < 0 or y >= h or x < 0 or x >= w:
            return
        stdscr.addnstr(y, x, str(text), max(0, w - x - 1), attr)
    except curses.error:
        pass


def _wrap_text(text: str, width: int) -> List[str]:
    if width <= 0:
        return []
    return textwrap.wrap(str(text), width=width) or [""]


class TuiInstaller:
    def __init__(self, stdscr, repo_dir: Path, args: set) -> None:
        self.stdscr = stdscr
        self._setup_colors()
        self.repo_dir = repo_dir
        self.groups = build_groups(repo_dir)
        self.selected = [g.default_selected for g in self.groups]
        if "--all" in args:
            self.selected = [
                group.key != "wallpaper_classic" for group in self.groups
            ]
        if "--include-layout" in args:
            for index, group in enumerate(self.groups):
                if group.key == "desktop_layout":
                    self.selected[index] = True
        if "--include-sddm" in args:
            for index, group in enumerate(self.groups):
                if group.key == "sddm":
                    self.selected[index] = True
        if "--include-krohnkite" in args:
            for index, group in enumerate(self.groups):
                if group.key == "krohnkite":
                    self.selected[index] = True
        if "--include-grub" in args:
            for index, group in enumerate(self.groups):
                if group.key == "grub":
                    self.selected[index] = True
        if "--include-plymouth" in args:
            for index, group in enumerate(self.groups):
                if group.key == "plymouth":
                    self.selected[index] = True
        if "--wallpaper-classic" in args:
            for index, group in enumerate(self.groups):
                if group.key == "wallpaper_classic":
                    self.selected[index] = True
        self.current = 0
        self.dry_run = "--dry-run" in args
        self.verbose = "--verbose" in args
        self.theme_build = "--no-theme-build" not in args
        self.reload_after_install = "--reload" in args
        self.status = ""
        self.current_label = ""
        self.mode = "select"
        self.show_help = False
        self._oy = 0
        self._ox = 0
        self.confirm = False
        self.log: List[str] = []
        self.progress = 0.0
        self.applied = 0
        self.backed = 0
        self.total_targets = 1
        self.last_was_live = False
        self.finished = False
        self.failed = False
        self.had_errors = False
        self.backup_dir = Path.home() / (
            f".backup-monochrome-plasma-{datetime.now().strftime('%Y%m%d-%H%M%S')}"
        )

        try:
            curses.curs_set(0)
        except curses.error:
            pass
        self.stdscr.keypad(True)

    def add(self, y: int, x: int, text: str, attr: int = 0) -> None:
        _safe_addstr(self.stdscr, y + self._oy, x + self._ox, text, attr)

    def selected_groups(self) -> List[ComponentGroup]:
        return [group for index, group in enumerate(self.groups) if self.selected[index]]

    @property
    def selected_count(self) -> int:
        return sum(1 for value in self.selected if value)

    def _draw_border(self, h: int, w: int) -> None:
        if h < 3 or w < 4:
            return
        self.add(0, 0, "┌" + "─" * (w - 3) + "┐", self.color_dim)
        for y in range(1, h - 1):
            self.add(y, 0, "│", self.color_dim)
            self.add(y, w - 2, "│", self.color_dim)
        self.add(h - 1, 0, "└" + "─" * (w - 3) + "┘", self.color_dim)

    def draw_header(self, h: int, w: int) -> None:
        mode = "DRY-RUN" if self.dry_run else "LIVE"
        title = "Monochrome Plasma Installer"
        mode_str = f"[{mode}]"
        x = max(0, (w - len(title)) // 2)
        self.add(0, x, title[: w - 1], self.color_text)
        # Detected distro on the left, so the user sees what the installer
        # resolved. Narrow terminals get the short form instead of a cut label.
        room = max(0, x - 2)
        if room > 12:
            for candidate in (system_summary(), distro_short()):
                if len(candidate) <= room:
                    self.add(0, 1, candidate, self.color_dim)
                    break
            else:
                self.add(0, 1, distro_short()[:room], self.color_dim)
        if w - len(mode_str) - 1 > x + len(title) + 1:
            self.add(0, w - len(mode_str) - 1, mode_str, self.color_dim)
        self.add(1, 0, "─" * (w - 1), self.color_dim)

    def draw_footer(self, h: int, w: int) -> None:
        dry = "ON" if self.dry_run else "OFF"
        verb = "ON" if self.verbose else "OFF"
        hint = (
            f"[D] Dry:{dry}  [V] Verbose:{verb}  "
            "[Space] Toggle  [A] All  [?] Help  [Enter] Apply  [Q] Quit"
        )
        if self.status:
            self.add(h - 2, 0, self.status[: w - 1], self.color_dim)
        self.add(h - 1, 0, hint[: w - 1], self.color_highlight)

    def draw_help(self, h: int, w: int) -> None:
        lines = [
            "Help",
            "",
            "Components:",
            "  Plasma + KWin + GTK + MonoPlasma - color schemes, native window decoration, GTK",
            "  Desktop Layout                - panels, docks, pinned apps, wallpaper",
            "  Wallpaper: Use classic        - toggle to use the original wallpaper",
            "  Monochrome Plasma Lockscreen  - custom QML lockscreen + logout",
            "  Icons + GTK + Colors + Themes - icons, GTK theme, color schemes",
            "  Terminal & CLI                - Kitty, Konsole, Fish, Starship, Fastfetch, Cava",
            "  SDDM Login Theme              - MacSDDM, opt-in (needs sddm + sudo)",
            "  GRUB Boot Theme               - MonoGrub, opt-in (needs GRUB + sudo)",
            "  Plymouth Boot Theme           - opt-in boot splash (needs plymouth + sudo)",
            "  Krohnkite Tiling              - KWin tiling script",
            "",
            "For the full 100% reference look, opt in to SDDM, GRUB and Plymouth;",
            "otherwise those stay on your current/default login and boot theme.",
            "",
            "Keys:",
            "  Up/Down or j/k  - move",
            "  Space           - toggle selected component",
            "  A               - toggle all (keeps default wallpaper)",
            "  D               - toggle dry run",
            "  V               - toggle verbose",
            "  ?               - toggle this help",
            "  Enter           - apply",
            "  R               - reload KWin/Plasma after install",
            "  Q / Esc         - quit",
            "",
            "Press any key to close help.",
        ]
        y = 3
        for text in lines:
            if y >= h - 3:
                break
            self.add(y, 2, text[: w - 4])
            y += 1

    def draw_select(self, h: int, w: int) -> None:
        if h < 18 or w < 70:
            self.add(3, 2, "Terminal too small. Minimum 70x18.", curses.A_BOLD)
            self.add(4, 2, "Resize the terminal or press Q to quit.", self.color_dim)
            return

        top = 3
        bottom = h - 3
        left_w = min(50, max(38, w * 45 // 100))
        self.add(top - 1, 0, "COMPONENTS", self.color_dim)
        self.add(top - 1, left_w + 2, "DETAIL", self.color_dim)
        for y in range(top, bottom):
            self.add(y, left_w, "│", self.color_dim)

        row = top
        for index, group in enumerate(self.groups):
            if row + 1 >= bottom:
                break
            active = index == self.current
            mark = "[x]" if self.selected[index] else "[ ]"
            line1 = f"{mark} {group.title}"
            attr = self.color_highlight if active else self.color_text
            if self.selected[index] and not active:
                attr |= 0
            if active:
                attr |= 0
            self.add(row, 0, line1[: left_w - 1].ljust(left_w - 1), attr)
            row += 1
            sub_lines = _wrap_text(group.subtitle, left_w - 4) or [""]
            sub_lines = sub_lines[:2]
            for sub in sub_lines:
                if row >= bottom:
                    break
                self.add(
                    row,
                    0,
                    ("    " + sub)[: left_w - 1].ljust(left_w - 1),
                    attr if active else self.color_dim,
                )
                row += 1

        x = left_w + 2
        width = w - x - 1
        group = self.groups[self.current] if self.groups else None
        if group:
            lines = [(group.title, self.color_text), ("", 0)]
            for text in _wrap_text(group.note, width):
                lines.append((text, 0))
            lines.append(("", 0))
            lines.append(("Installs to:", self.color_dim))
            for text in _wrap_text(group.scope_label, width):
                lines.append((text, self.color_dim))
            lines.append(("", 0))
            lines.append((f"Targets ({len(group.targets)})", self.color_dim))
            max_targets = max(1, bottom - (top + len(lines)) - 1)
            for item in group.targets[:max_targets]:
                exists = target_exists(item.dst)
                badge = "SUDO" if item.is_sudo else ("BACKUP" if exists else "NEW")
                lines.append((f"  {badge:<6} {short_path(item.dst)}", 0))
            if len(group.targets) > max_targets:
                lines.append(
                    (f"  ... {len(group.targets) - max_targets} more", self.color_dim)
                )

            y = top
            for text, attr in lines:
                if y >= bottom:
                    break
                self.add(y, x, text[: width - 1], attr)
                y += 1

            pentagram = [
                '          🮇🬼',
                '          ▐🭐',
                '         🭇🭁█🬹🬹🬹🬽     _▁_',
                '      🭇🭄▇█▛🮂🭔🬱🬭𜷜🭌▆▆▇█🭞𜴂𜺨',
                '▁▁▂▂▂🬭🬸█𜷤█🮅🬎▀🭔█🬂𜷎██🭚΄',
                ' ▔🭣▀🭧🭓█𜶮🭁🭡   🭤██🬎🭙🮋▌',
                '     ▕█𜷚█🭍🭑🬽🭊𜵯🬎█🭐🭋█🭙',
                '      🭔█🭪𜵲𜷣██𜷞🬽🭦██🭛',
                '      ▐🭞██𜷂𜶬▂🬰████🬾',
                '     🭊█𜷥𜴗🮂🬂▀🬆🮂▔ 🭥🭒█🬭',
                '    🭋🭝🭚΄          🭣🭧𜶩🬿',
                '   🭋🭜΄               ⠈𜺨',
            ]
            pentagram = [ln.rstrip() for ln in pentagram]
            pw = max(len(ln) for ln in pentagram)
            ph = len(pentagram)
            if width >= pw + 1:
                py = max(y + 1, bottom - ph)
                if py + ph <= bottom:
                    px = x + max(0, width - pw - 5)
                    for ln in pentagram:
                        self.add(py, px, ln, self.color_water)
                        py += 1

        summary = (
            f"{self.selected_count} of {len(self.groups)} components selected"
            f"  |  backup: {short_path(self.backup_dir)}"
        )
        self.add(bottom, 0, summary[: w - 1], self.color_dim)

    def draw_confirm(self, h: int, w: int) -> None:
        groups = self.selected_groups()
        targets = sum(len(group.targets) for group in groups)
        lines = [
            "Apply to your system?",
            "",
            f"{len(groups)} groups, {targets} targets selected.",
            "Existing files will be backed up first to:",
            short_path(self.backup_dir),
            "",
            "Enter = Apply    Esc = Cancel",
        ]
        box_w = min(w - 4, max(len(line) for line in lines) + 4)
        box_h = len(lines) + 2
        y0 = max(1, (h - box_h) // 2)
        x0 = max(1, (w - box_w) // 2)

        for row in range(box_h):
            self.add(y0 + row, x0, " " * box_w, self.color_highlight)
        for index, line in enumerate(lines):
            attr = self.color_highlight
            if index == 0:
                attr |= self.color_dim
            self.add(y0 + 1 + index, x0 + 2, line[: box_w - 4], attr)

    def draw_exec(self, h: int, w: int) -> None:
        if h < 10 or w < 50:
            self.add(2, 1, "Terminal too small for the installer log.", curses.A_BOLD)
            return

        # Same header, border and spacing as the selection page.
        self.draw_header(h, w)

        progress = max(0.0, min(1.0, self.progress))
        bar_w = max(16, min(96, w - 4))
        exact = progress * bar_w
        full = min(bar_w, int(exact))
        partial = ""
        if full < bar_w and exact - full > 0:
            partial = "▏▎▍▌▋▊▉"[min(6, int((exact - full) * 8))]
        used = full + (1 if partial else 0)
        empty = max(0, bar_w - used)

        percent = f"{int(round(progress * 100)):3d}%"
        counter = f"{self.applied}/{self.total_targets}"
        self.add(2, 0, "PROGRESS", self.color_dim)
        self.add(2, max(0, w - len(counter) - len(percent) - 3), counter, self.color_dim)
        self.add(2, max(0, w - len(percent) - 1), percent, self.color_text)

        self.add(3, 0, "█" * full, self.color_text)
        if partial:
            self.add(3, full, partial, self.color_bright)
        if empty:
            self.add(3, used, "░" * empty, self.color_dim)

        if self.finished:
            if self.failed:
                status = f"✗ Failed after {self.applied} targets; backups are kept."
            elif self.had_errors:
                status = f"! Completed with errors: {self.applied} targets applied, {self.backed} backed up."
            elif self.dry_run:
                status = f"✓ Dry run complete: {self.applied} targets simulated, {self.backed} would be backed up."
            else:
                status = f"✓ Complete: {self.applied} targets applied, {self.backed} backed up."
        elif self.current_label:
            verb = "Simulating" if self.dry_run else "Installing"
            spinner = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"[self.applied % 10]
            status = f"{spinner} {verb}: {self.current_label}"
        else:
            status = "Preparing installation..."
        self.add(5, 0, status[: w - 1], self.color_text)
        self.add(6, 0, f"Backup: {short_path(self.backup_dir)}"[: w - 1], self.color_dim)

        self.add(8, 0, "LOG", self.color_dim)
        log_top = 9
        available = h - log_top - 2
        if available > 0:
            for line in self.log[-available:]:
                self.add(log_top, 0, line[: w - 1], self.color_text)
                log_top += 1

        if self.finished:
            if self.last_was_live:
                hint = "[Enter] Back   [R] Reload   [Q] Quit"
            else:
                hint = "[Enter] Back   [Q] Quit"
        else:
            hint = "Working... please wait"
        self.add(h - 1, 0, hint[: w - 1], self.color_highlight)

    def _setup_colors(self) -> None:
        self.color_text = 0
        self.color_dim = curses.A_DIM
        self.color_border = curses.A_DIM
        self.color_water = curses.A_DIM
        self.color_bright = curses.A_BOLD
        self.color_highlight = curses.A_REVERSE
        self.color_bg = 0
        try:
            if curses.has_colors():
                curses.start_color()
                curses.use_default_colors()
                if curses.COLORS >= 256:
                    curses.init_pair(1, 252, -1)   # soft white text
                    curses.init_pair(2, 244, -1)   # dim gray
                    curses.init_pair(3, 240, -1)   # watermark
                    curses.init_pair(4, 255, -1)   # bright progress edge
                    self.color_text = curses.color_pair(1)
                    self.color_dim = curses.color_pair(2)
                    self.color_border = curses.color_pair(2)
                    self.color_water = curses.color_pair(3)
                    self.color_bright = curses.color_pair(4)
        except Exception:
            pass

    def draw(self) -> None:
        self.stdscr.erase()
        h, w = self.stdscr.getmaxyx()
        # outer border (raw coordinates)
        self._draw_border(h, w)
        self._oy, self._ox = 1, 1
        if self.mode == "exec":
            self.draw_exec(h - 2, w - 2)
        elif self.show_help:
            self.draw_header(h - 2, w - 2)
            self.draw_help(h - 2, w - 2)
            self.draw_footer(h - 2, w - 2)
        else:
            self.draw_header(h - 2, w - 2)
            self.draw_select(h - 2, w - 2)
            self.draw_footer(h - 2, w - 2)
            if self.confirm:
                self.draw_confirm(h - 2, w - 2)
        self._oy, self._ox = 0, 0
        self.stdscr.refresh()

    def authenticate_sudo(self) -> bool:
        try:
            curses.def_prog_mode()
            curses.endwin()
            print("Monochrome Plasma installer needs sudo for system files.")
            result = subprocess.run(["sudo", "-v"], check=False)
            return result.returncode == 0
        except FileNotFoundError:
            return False
        finally:
            try:
                curses.reset_prog_mode()
                self.stdscr.refresh()
            except curses.error:
                pass

    def reload_plasma(self) -> None:
        self.log.append("Reloading KWin & Plasma...")
        self.draw()
        reload_plasma_session(lambda message: self.log.append(message))
        self.draw()



    def apply(self) -> None:
        global WALLPAPER_NAME, KROHNKITE_SELECTED
        groups = self.selected_groups()
        if not groups:
            self.status = "Select at least one component first."
            return
        if any(group.key == "wallpaper_classic" for group in groups):
            WALLPAPER_NAME = "wallpaper.png"
        else:
            WALLPAPER_NAME = "wallpaper.jpg"
        KROHNKITE_SELECTED = any(group.key == "krohnkite" for group in groups)

        self.mode = "exec"
        self.finished = False
        self.failed = False
        self.had_errors = False
        self.current_label = ""
        self.log = []
        self.progress = 0.0
        self.applied = 0
        self.backed = 0
        self.last_was_live = not self.dry_run
        mode_txt = "DRY-RUN" if self.dry_run else "LIVE"
        self.log.append(f"[{mode_txt}] Starting installation...")
        self.draw()

        with_apps = any(group.key == "desktop_layout" for group in groups)
        if self.dry_run:
            ensure_dependencies(
                True,
                lambda message: self.log.append(message),
                with_apps,
                self.theme_build,
                self.repo_dir,
            )
            self.draw()
        else:
            self.log.append("[DEPS] Checking packages...")
            self.draw()
            curses.def_prog_mode()
            curses.endwin()
            if not ensure_dependencies(False, print, with_apps, self.theme_build, self.repo_dir):
                self.had_errors = True
                self.log.append("[WARN] Some packages could not be installed; configs will still be applied.")
            print("\nPress Enter to continue...", end="", flush=True)
            try:
                input()
            except EOFError:
                pass
            self.stdscr.refresh()
            self.stdscr.clear()
            self.draw()

        if detect_family() == "nixos":
            write_nixos_snippet(
                self.repo_dir,
                self.dry_run,
                lambda message: self.log.append(message),
                with_apps,
                any(group.key == "sddm" for group in groups),
                any(group.key == "grub" for group in groups),
                any(group.key == "plymouth" for group in groups),
            )
            self.draw()

        if not self.dry_run and any(group.requires_sudo for group in groups):
            if not self.authenticate_sudo():
                self.log.append("[ERROR] sudo authentication failed or was cancelled.")
                self.failed = True
                self.finished = True
                self.draw()
                return

        total = max(sum(len(group.targets) for group in groups), 1)
        self.total_targets = total
        step = 0

        for group in groups:
            group_applied = 0
            group_backed = 0
            if nixos_skip_component(group.key):
                self.log.append(
                    f"[NIXOS] {group.title} comes from monochrome-plasma.nix; skipped"
                )
                self.draw()
                continue
            if group.key == "sddm" and not shutil.which("sddm"):
                self.log.append("[SDDM] sddm is not installed; skipping the login theme.")
                record_issue("SDDM theme", "sddm is not installed; skipped")
                if not self.dry_run:
                    self.had_errors = True
                self.draw()
                continue
            if group.key == "lockscreen" and not Path("/usr/share/plasma/shells/org.kde.plasma.desktop/contents").is_dir():
                self.log.append("[WARN] System Plasma shell directory not found; skipping lockscreen.")
                record_issue(
                    "Lockscreen",
                    "system Plasma shell directory missing; requires Plasma desktop",
                )
                if not self.dry_run:
                    self.had_errors = True
                self.draw()
                continue
            self.current_label = group.title
            self.log.append(f"[RUNNING] {group.title}")
            self.draw()
            try:
                for item in group.targets:
                    step += 1
                    src = self.repo_dir / item.src_rel
                    dst = item.dst
                    exists = target_exists(dst)
                    badge = "SUDO" if item.is_sudo else ("BACKUP" if exists else "NEW")
                    if self.verbose or item.is_sudo:
                        self.log.append(f"[{badge}] {short_path(dst)}")

                    if self.dry_run:
                        if exists:
                            self.backed += 1
                            group_backed += 1
                        special_ok = True
                        if item.special == "grub":
                            special_ok = install_grub(
                                self.repo_dir, self.backup_dir, True, lambda m: self.log.append(m)
                            )
                        elif item.special == "plymouth":
                            special_ok = install_plymouth(
                                self.repo_dir, self.backup_dir, True, lambda m: self.log.append(m)
                            )
                        if special_ok:
                            self.applied += 1
                            group_applied += 1
                    else:
                        if item.special not in ("grub", "plymouth") and backup_path(
                            dst,
                            self.backup_dir,
                            elevate_cmd="sudo" if item.is_sudo else "",
                        ):
                            self.backed += 1
                            group_backed += 1
                        special_ok = True
                        if item.special == "grub":
                            special_ok = install_grub(self.repo_dir, self.backup_dir, False, lambda m: self.log.append(m))
                        elif item.special == "plymouth":
                            special_ok = install_plymouth(self.repo_dir, self.backup_dir, False, lambda m: self.log.append(m))
                        elif item.is_sudo:
                            copy_sudo(src, dst, "sudo")
                        elif item.special == "lockscreen_theme":
                            merge_kscreenlocker_theme(src, dst)
                        elif item.special == "plasma_shell":
                            install_plasma_shell(src, dst)
                        else:
                            copy_regular(src, dst, item.src_rel)
                        if special_ok:
                            self.applied += 1
                            group_applied += 1
                        else:
                            self.had_errors = True

                    self.progress = step / total
                    self.draw()
            except Exception as exc:
                self.log.append(f"[ERROR] {group.title}: {exc}")
                self.failed = True
                break

            if not self.verbose:
                if self.dry_run:
                    self.log.append(
                        f"[SIMULATED] {group.title} "
                        f"({group_applied} targets, {group_backed} backups)"
                    )
                else:
                    self.log.append(
                        f"[INSTALLED] {group.title} ({group_applied} targets applied)"
                    )
            self.draw()

        if not self.failed and not self.dry_run:
            apply_gtk_gsettings()
            configure_monochrome_extras(self.log.append)

        self.progress = 1.0
        self.finished = True
        if self.failed:
            self.log.append("[FAILED] Installation stopped. Backups are kept.")
        elif self.had_errors:
            self.log.append(
                f"[COMPLETE] {self.applied} targets applied with errors; review the log above."
            )
        elif self.dry_run:
            self.log.append(f"[COMPLETE] Dry run: {self.applied} targets simulated.")
        else:
            self.log.append(
                f"[COMPLETE] {self.applied} targets applied. Log out or reboot when convenient."
            )
        for line in issue_summary_lines():
            self.log.append(f"[ISSUES] {line.strip()}" if line.startswith("  -") else f"[ISSUES] {line}")
        self.draw()

        if (
            self.reload_after_install
            and not self.dry_run
            and not self.failed
            and not self.had_errors
        ):
            self.reload_plasma()

    def run(self) -> int:
        global WALLPAPER_NAME
        if "--wallpaper-classic" in sys.argv:
            WALLPAPER_NAME = "wallpaper.png"
        enter_keys = {10, 13, getattr(curses, "KEY_ENTER", 10)}

        while True:
            self.draw()
            try:
                ch = self.stdscr.getch()
            except KeyboardInterrupt:
                return 130

            if ch == curses.KEY_RESIZE:
                continue
            if self.show_help:
                if ch not in (ord("?"), ord("q"), ord("Q"), 27):
                    self.show_help = False
                    continue

            if self.mode == "exec":
                if self.finished:
                    if ch in enter_keys or ch in (ord("q"), ord("Q"), 27):
                        return 1 if (self.failed or self.had_errors) else 0
                    if ch in (ord("r"), ord("R")) and self.last_was_live:
                        self.reload_plasma()
                continue

            if self.confirm:
                if ch in enter_keys:
                    self.confirm = False
                    self.apply()
                elif ch in (27, ord("q"), ord("Q")):
                    self.confirm = False
                continue

            if ch in (ord("q"), ord("Q"), 27):
                return 0
            if not self.groups:
                continue

            if ch in (curses.KEY_UP, ord("k")):
                self.current = (self.current - 1) % len(self.groups)
                self.status = ""
            elif ch in (curses.KEY_DOWN, ord("j")):
                self.current = (self.current + 1) % len(self.groups)
                self.status = ""
            elif ch == ord(" "):
                if self.groups[self.current].key == "wallpaper_classic":
                    layout_idx = next((i for i, g in enumerate(self.groups) if g.key == "desktop_layout"), None)
                    if layout_idx is not None and not self.selected[layout_idx]:
                        self.status = "Select Desktop Layout first."
                        continue
                self.selected[self.current] = not self.selected[self.current]
                self.status = ""
            elif ch == ord("?"):
                self.show_help = not self.show_help
                self.status = ""
            elif ch in (ord("a"), ord("A")):
                # "Classic wallpaper" is a variant toggle, not a component.
                # Selecting all must never switch the wallpaper silently.
                self.selected = toggle_all_selection(self.groups, self.selected)
                self.status = ""
            elif ch in (ord("d"), ord("D")):
                self.dry_run = not self.dry_run
                self.status = ""
            elif ch in (ord("v"), ord("V")):
                self.verbose = not self.verbose
                self.status = ""
            elif ch in enter_keys:
                if self.selected_count == 0:
                    self.status = "Select at least one component first."
                elif self.dry_run:
                    self.apply()
                else:
                    self.confirm = True


def run_tui_mode(repo_dir: Path, args: set) -> int:
    if not sys.stdin.isatty() or not sys.stdout.isatty():
        return 2
    try:
        return curses.wrapper(lambda stdscr: TuiInstaller(stdscr, repo_dir, args).run())
    except KeyboardInterrupt:
        return 130
    except curses.error as exc:
        print(f"TUI unavailable: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    repo = Path(sys.argv[1]).resolve()
    cli_mode = sys.argv[2] == "1"
    raw_args = sys.argv[3:]
    extra_args = set(raw_args)
    if cli_mode:
        sys.exit(run_cli_mode(repo, extra_args, raw_args))
    rc = run_tui_mode(repo, extra_args)
    if rc == 2:
        sys.exit(run_cli_mode(repo, extra_args, raw_args))
    sys.exit(rc)
PYEOF

if ! command -v python3 >/dev/null 2>&1; then
    if [ "$AUTO_DRY_RUN" = true ] || [[ " $* " == *" --dry-run "* ]]; then
        echo "python3 is required even for a dry run." >&2
        exit 1
    fi
    echo "python3 is required by the installer; installing it..." >&2
    if command -v pacman >/dev/null 2>&1; then
        sudo pacman -S --needed --noconfirm python
    elif command -v apt-get >/dev/null 2>&1; then
        sudo apt-get install -y python3
    elif command -v dnf >/dev/null 2>&1; then
        sudo dnf install -y python3
    elif command -v zypper >/dev/null 2>&1; then
        sudo zypper --non-interactive install python3
    else
        echo "No supported package manager found; install python3 first." >&2
        exit 1
    fi
fi

CLI_FLAG=0
[ "$USE_CLI" = true ] && CLI_FLAG=1
if [ "$AUTO_DRY_RUN" = true ]; then
    set -- "$@" --dry-run
fi
exec python3 /dev/fd/3 "$REPO_DIR" "$CLI_FLAG" "$@"
