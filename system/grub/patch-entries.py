#!/usr/bin/env python3
"""Give GRUB menu entries the --class values that the monogrub icons expect.

Run as root (install.sh --include-grub does this). Safe to run many times; re-run it
after a `grub` / `grub-btrfs` package upgrade because pacman restores the
original scripts.

  10_linux              Advanced options   -> advanced_options.png
  30_uefi-firmware      UEFI Firmware      -> uefi_firmware_settings.png
  41_snapshots-btrfs    snapshots submenu  -> snapshots.png
  30_os-prober          drop "(on /dev/nvme0n1p3)" from Windows entry
"""
import shutil
import sys
from pathlib import Path

GD = Path("/etc/grub.d")
BACKUP = Path("/etc/monogrub-backup")  # NOT inside /etc/grub.d: grub-mkconfig would run backups

PATCHES = [
    ("10_linux",
     "' \\$menuentry_id_option 'gnulinux-advanced-",
     "' --class advanced_options \\$menuentry_id_option 'gnulinux-advanced-",
     "--class advanced_options"),
    ("30_uefi-firmware",
     "menuentry '$LABEL' \\$menuentry_id_option 'uefi-firmware'",
     "menuentry '$LABEL' --class uefi_firmware_settings \\$menuentry_id_option 'uefi-firmware'",
     "--class uefi_firmware_settings"),
    ("41_snapshots-btrfs",
     "submenu '${submenuname}' ${protection_authorized_users}",
     "submenu '${submenuname}' --class snapshots ${protection_authorized_users}",
     "--class snapshots ${protection"),
    ("30_os-prober",
     'onstr="$(gettext_printf "(on %s)" "${DEVICE}")"',
     'onstr=""',
     'onstr=""'),
    # "Windows Boot Manager" -> "Windows" (use the short os-prober label)
    ("30_os-prober",
     "LONGNAME=\"`echo ${OS} | cut -d ':' -f 2 | tr '^' ' '`\"",
     "LONGNAME=\"`echo ${OS} | cut -d ':' -f 3 | tr '^' ' '`\"",
     "LONGNAME=\"`echo ${OS} | cut -d ':' -f 3 |"),
    # "Advanced options for CachyOS Linux" -> "Advanced options"
    ("10_linux",
     'gettext_printf "Advanced options for %s" "${OS}"',
     'echo "Advanced options"',
     'echo "Advanced options"'),
    ("10_linux",
     'echo "Advanced options for ${OS}"',
     'echo "Advanced options"',
     'echo "Advanced options" |'),
]


def main() -> int:
    updates = {}
    patch_counts = {}
    errors = []

    for name, old, new, marker in PATCHES:
        path = GD / name
        if not path.exists():
            print(f"skip   {name} (not installed)")
            continue
        text = updates[path] if path in updates else path.read_text()
        if old not in text:
            state = "already patched" if marker in text else "pattern NOT found"
            print(f"skip   {name} ({state})")
            if marker not in text:
                errors.append(name)
            continue

        patch_counts[path] = patch_counts.get(path, 0) + text.count(old)
        updates[path] = text.replace(old, new)

    if errors:
        print(
            "error  patch aborted; no GRUB scripts were modified because "
            "expected source patterns were not found: " + ", ".join(errors)
        )
        return 1

    if not updates:
        return 0

    BACKUP.mkdir(exist_ok=True)
    for path, updated_text in updates.items():
        backup = BACKUP / f"{path.name}.orig"
        if not backup.exists():  # keep the very first (pristine) copy
            shutil.copy2(path, backup)
        path.write_text(updated_text)
        print(f"patch  {path.name} ({patch_counts[path]}x)")

    return 0


if __name__ == "__main__":
    sys.exit(main())
