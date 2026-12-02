# Contributing

Thanks for helping improve Monochrome Plasma.

## Good first issues
- Typos and wording in docs
- New wallpapers / screenshots
- Small config tweaks that stay portable (no machine-specific paths or IDs)

## Before you PR
- Keep changes focused and minimal.
- Do not commit personal data (home paths, activity IDs, DPI, or Polonium state). `sync-dots` removes or replaces some known machine-specific values, but it does not sanitize every file. Review all changed files for personal or machine-specific data before committing.
- Run at least:
  - `bash -n install.sh`
  - `./install.sh --dry-run`

## Style
- Match existing file structure and naming.
- Prefer editing existing files over adding new ones.

## Reporting issues
Include your distro, Plasma version, and the relevant log/output. For installer issues, run with `--verbose --dry-run` and paste the output.
