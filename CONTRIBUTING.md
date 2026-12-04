# Contributing

Thanks for helping out.

## Good first issues
- Typos and wording in the docs
- New wallpapers or screenshots
- Small config tweaks that still work on someone else's machine (no personal paths or IDs)

## Before you PR
- Keep it small. One change per PR.
- Don't commit personal stuff (home paths, activity IDs, DPI, Polonium state). `sync.sh` cleans up some known values, but not every file, so read your diff before you commit.
- Run these at least:
  - `bash -n install.sh`
  - `python3 tests/test_installer.py`
  - `./install.sh --dry-run`
- Adding a distro? Add its OS IDs to `ID_TO_FAMILY`, its package names to `PACKAGE_TABLE`, and its theme build dependencies to `THEME_BUILD_DEPS` in `install.sh` instead of writing a second install path. Leave a list empty when the distro does not package something, the installer reports it either way.
- NixOS is the exception: it has no imperative install, so `nixos_module_text` and `NIXOS_SYSTEM_PACKAGES` produce a module instead of running commands.

## Style
- Follow the file structure and naming that's already there.
- Edit existing files instead of adding new ones.

## Reporting issues
Include your distro, Plasma version and the output or log you're seeing. Installer acting up? Run `./install.sh --packages` and `./install.sh --verbose --dry-run` and paste both.
