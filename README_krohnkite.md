## Krohnkite Tiling Script

The Krohnkite KWin tiling script is bundled in the repository at `local/share/kwin/scripts/krohnkite/`. This contains the complete Krohnkite configuration including:

- `contents/code/script.js` - Main script (34KB)
- `contents/code/main.js` - Entry point
- `contents/config/main.xml` - Layout configuration
- `contents/ui/` - UI configuration and layouts
- `contents/locale/` - Translation files (Russian, Chinese)

### Manual Installation

To install Krohnkite on a fresh system, copy the script from the repository to your KWin scripts directory:

```bash
# From the repo directory
cp -a local/share/kwin/scripts/krohnkite ~/.local/share/kwin/scripts/
```

This will make the tiling layout available in KWin's window management settings.

### Notes

- The script is optional and not automatically applied by the installer
- It is bundled for backup and version control purposes
- Manual installation required as the bash+Python hybrid installer cannot safely modify KWin scripts