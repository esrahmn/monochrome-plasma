# Contributing

Thanks for helping out.

## Good first issues
- Typos and wording in the docs
- New wallpapers or screenshots
- Small config tweaks that still work on someone else's machine (no personal paths or IDs)

## Before you PR
- Keep it small. One change per PR.
- Don't commit personal stuff (home paths, activity IDs, DPI, Polonium state). `sync-dots` cleans up some known values, but not every file, so read your diff before you commit.
- Run these at least:
  - `bash -n install.sh`
  - `./install.sh --dry-run`

## Style
- Follow the file structure and naming that's already there.
- Edit existing files instead of adding new ones.

## Reporting issues
Include your distro, Plasma version and the output or log you're seeing. Installer acting up? Run it with `--verbose --dry-run` and paste that.
