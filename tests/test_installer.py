#!/usr/bin/env python3
"""Small dependency-free checks for the installer's pure helpers."""
import importlib.util
import os
import sys
import tarfile
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]


def load_installer():
    text = (REPO / "install.sh").read_text(encoding="utf-8")
    marker = "exec 3<< 'PYEOF'\n"
    source = text.split(marker, 1)[1].rsplit("\nPYEOF\n", 1)[0]
    handle = tempfile.NamedTemporaryFile("w", suffix=".py", delete=False, encoding="utf-8")
    handle.write(source)
    handle.close()
    spec = importlib.util.spec_from_file_location("installer_under_test", handle.name)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    Path(handle.name).unlink()
    return module


def main() -> int:
    installer = load_installer()
    groups = installer.build_groups(REPO)
    keys = [group.key for group in groups]

    assert len(groups) == 9, keys
    assert keys == [
        "plasma_core",
        "desktop_layout",
        "wallpaper_classic",
        "lockscreen",
        "themes",
        "terminal",
        "sddm",
        "grub",
        "krohnkite",
    ], keys

    classic = next(group for group in groups if group.key == "wallpaper_classic")
    assert classic.targets == [], "classic wallpaper must stay a toggle, not a target"

    # Select-all must enable every real component and keep the default wallpaper.
    classic_index = keys.index("wallpaper_classic")
    selected = [group.default_selected for group in groups]
    installer.toggle_all_selection(groups, selected)
    assert not selected[classic_index], "select-all must not choose the classic wallpaper"
    assert all(
        selected[i] for i in range(len(groups)) if i != classic_index
    ), "select-all must enable every component"
    installer.toggle_all_selection(groups, selected)
    assert not any(selected), "toggling select-all twice must deselect everything"

    # GRUB must fail (not silently succeed) when grub-mkconfig is unavailable.
    original_which = installer.shutil.which
    installer.shutil.which = lambda name: None
    try:
        messages = []
        with tempfile.TemporaryDirectory() as backup:
            ok = installer.install_grub(REPO, Path(backup), True, messages.append)
    finally:
        installer.shutil.which = original_which
    assert ok is False, "GRUB must report failure when grub-mkconfig is missing"
    assert any("grub-mkconfig" in message for message in messages), messages

    # Distro detection: /etc/os-release decides first, then the package manager
    # binary, and MONOCHROME_FAMILY overrides both without leaking garbage.
    original_which = installer.shutil.which
    original_forced = os.environ.pop("MONOCHROME_FAMILY", None)
    original_release = os.environ.get("MONOCHROME_OS_RELEASE")
    try:
        with tempfile.TemporaryDirectory() as tmpdir:
            release = Path(tmpdir) / "os-release"
            for os_id, family in (
                ("arch", "arch"),
                ("cachyos", "arch"),
                ("endeavouros", "arch"),
                ("debian", "debian"),
                ("ubuntu", "debian"),
                ("linuxmint", "debian"),
                ("fedora", "fedora"),
                ("rhel", "fedora"),
                ("rocky", "fedora"),
                ("opensuse-tumbleweed", "suse"),
                ("nixos", "nixos"),
            ):
                release.write_text(
                    f'NAME="Test {os_id}"\nID={os_id}\n', encoding="utf-8"
                )
                os.environ["MONOCHROME_OS_RELEASE"] = str(release)
                installer.shutil.which = lambda name: None
                assert installer.detect_family() == family, os_id

            # Derivatives without their own entry are covered by ID_LIKE.
            release.write_text(
                'NAME="Some KDE"\nID=somekde\nID_LIKE="arch linux"\n',
                encoding="utf-8",
            )
            assert installer.detect_family() == "arch"

            # Quoted, indented and commented values must still parse.
            release.write_text(
                '# a comment\nNAME="Debian GNU/Linux"\nVERSION_ID="13"\n'
                'VERSION_CODENAME=trixie\n',
                encoding="utf-8",
            )
            info = installer.read_os_release()
            assert info["NAME"] == "Debian GNU/Linux", info
            assert info["VERSION_CODENAME"] == "trixie", info
            assert installer.distro_name() == "Debian GNU/Linux 13 (trixie)", (
                installer.distro_name()
            )

            # No os-release: fall back to the package manager on PATH.
            release.unlink()
            for family, manager in (
                ("arch", "pacman"),
                ("debian", "apt-get"),
                ("fedora", "dnf"),
                ("suse", "zypper"),
            ):
                installer.shutil.which = (
                    lambda name, manager=manager: f"/usr/bin/{name}"
                    if name == manager
                    else None
                )
                assert installer.detect_family() == family, family

            installer.shutil.which = lambda name: None
            assert installer.detect_family() == "unknown"

            os.environ["MONOCHROME_FAMILY"] = "fedora"
            assert installer.detect_family() == "fedora"
            os.environ["MONOCHROME_FAMILY"] = "gentoo"
            assert installer.detect_family() == "unknown"
    finally:
        installer.shutil.which = original_which
        os.environ.pop("MONOCHROME_FAMILY", None)
        if original_forced is not None:
            os.environ["MONOCHROME_FAMILY"] = original_forced
        os.environ.pop("MONOCHROME_OS_RELEASE", None)
        if original_release is not None:
            os.environ["MONOCHROME_OS_RELEASE"] = original_release

    assert installer.install_command("debian", ["kitty", "fish"]) == [
        "sudo",
        "apt-get",
        "install",
        "-y",
        "kitty",
        "fish",
    ]
    assert installer.install_command("suse", ["kitty"]) == [
        "sudo",
        "zypper",
        "--non-interactive",
        "install",
        "kitty",
    ]
    assert installer.install_environment("debian")["DEBIAN_FRONTEND"] == "noninteractive"

    # Logical names must be translated to the native ones, and one candidate
    # from a group is enough to satisfy the entry.
    original_installed = installer.package_installed
    original_available = installer.package_available
    installed = {"python3", "kitty"}
    available = {"fonts-inter", "kde-config-gtk-style"}
    installer.package_installed = lambda name, family: name in installed
    installer.package_available = lambda name, family: name in available
    try:
        pending, satisfied, missing = installer.resolve_packages(
            ["python", "kitty", "inter-font", "kde-gtk-config", "klassy"],
            "debian",
        )
    finally:
        installer.package_installed = original_installed
        installer.package_available = original_available
    assert pending == ["fonts-inter", "kde-config-gtk-style"], pending
    assert satisfied == ["python", "kitty"], satisfied
    assert missing == ["klassy"], missing

    # Themes no distro packages must be routed to the source build.
    original_family_fn = installer.detect_family
    original_resolve = installer.resolve_packages
    installer.detect_family = lambda: "fedora"
    installer.resolve_packages = lambda names, family: (
        [],
        [],
        ["darkly", "klassy", "claude-desktop"],
    )
    try:
        plan = installer.package_plan(with_apps=True)
    finally:
        installer.detect_family = original_family_fn
        installer.resolve_packages = original_resolve
    assert any(
        "compiled from source" in line and "darkly" in line for line in plan
    ), plan
    assert any("not packaged here: claude-desktop" in line for line in plan), plan

    # Every non-Arch family that must compile the themes needs build deps.
    for family in ("debian", "fedora", "suse"):
        assert installer.THEME_BUILD_DEPS.get(family), family
    assert all(
        installer.THEME_BUILD_DEPS[family]
        for family in ("debian", "fedora", "suse")
    )

    # Asset archives extract into place and do not leave the download behind.
    with tempfile.TemporaryDirectory() as tmpdir:
        src = Path(tmpdir) / "Bibata-Modern-Classic"
        src.mkdir()
        (src / "index.theme").write_text("[Icon Theme]\n", encoding="utf-8")
        archive = Path(tmpdir) / "Bibata.tar.xz"
        with tarfile.open(archive, "w:xz") as tar:
            tar.add(src, arcname=src.name)

        dest = Path(tmpdir) / "icons"
        messages = []
        assert installer.fetch_archive(
            archive.as_uri(), dest, False, messages.append, "test asset"
        ), messages
        assert (dest / "Bibata-Modern-Classic/index.theme").exists()
        assert not (dest / archive.name).exists(), "download must be removed"

        dry_dest = Path(tmpdir) / "dry"
        assert installer.fetch_archive(
            archive.as_uri(), dry_dest, True, messages.append, "test asset"
        )
        assert not dry_dest.exists(), "dry run must not touch the disk"
        assert any("would download" in message for message in messages), messages

    # NixOS gets a short file that points at the module shipped in the repo.
    snippet = installer.nixos_snippet_text(True, True, True)
    assert snippet.count("{") == snippet.count("}"), "unbalanced braces in the snippet"
    assert snippet.count("[") == snippet.count("]"), "unbalanced brackets in the snippet"
    assert "imports = [ ./nix/module.nix ];" in snippet, snippet
    for flag in ("apps", "sddm", "grub"):
        assert f"    {flag} = true;" in snippet, (flag, snippet)

    minimal = installer.nixos_snippet_text(False, False, False)
    for flag in ("apps", "sddm", "grub"):
        assert f"    {flag} = false;" in minimal, (flag, minimal)

    # The real Nix code has to live in the repo, not in a generated string.
    module = (REPO / "nix/module.nix").read_text(encoding="utf-8")
    home = (REPO / "nix/home.nix").read_text(encoding="utf-8")
    flake = (REPO / "flake.nix").read_text(encoding="utf-8")
    for token in (
        "services.desktopManager.plasma6.enable",
        "nerd-fonts.jetbrains-mono",
        "bibata-cursors",
        "darkly",
        "services.displayManager.sddm.theme",
        "boot.loader.grub.theme",
        "programs.dconf.enable",
    ):
        assert token in module, token
    assert "xdg.configFile" in home and "xdg.dataFile" in home
    assert "nixosModules" in flake and "homeManagerModules" in flake

    os.environ["MONOCHROME_FAMILY"] = "nixos"
    try:
        assert installer.nixos_skip_component("sddm")
        assert installer.nixos_skip_component("grub")
        assert not installer.nixos_skip_component("terminal")
    finally:
        os.environ.pop("MONOCHROME_FAMILY", None)
    assert not installer.nixos_skip_component("sddm"), (
        "other families keep the SDDM step"
    )

    with tempfile.TemporaryDirectory() as tmpdir:
        target = Path(tmpdir)
        messages = []
        installer.write_nixos_snippet(target, True, messages.append, False, False, False)
        assert not (target / "monochrome-plasma.nix").exists(), (
            "dry run must not write the module"
        )
        assert any("would write" in message for message in messages), messages

        installer.write_nixos_snippet(target, False, messages.append, False, False, False)
        written = (target / "monochrome-plasma.nix").read_text(encoding="utf-8")
        assert written == minimal, "written module must match the generator"

    print("installer tests OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
