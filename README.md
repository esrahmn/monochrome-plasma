<p align="center">
  <img src="screenshots/banner.jpeg" alt="Monochrome Plasma banner" width="100%">
</p>

<h1 align="center">Monochrome Plasma</h1>

<p align="center">
  <b>Black and white KDE Plasma 6 rice. Dark everywhere, nothing loud.</b>
</p>

<p align="center">
  <a href="https://esrahmn.github.io/monochrome-plasma/manual-install.html"><img src="https://img.shields.io/badge/Arch_Linux-1793D1?style=for-the-badge&labelColor=11111b&logo=archlinux&logoColor=1793D1&color=1a1b26" alt="Arch Linux"></a>
  <a href="https://esrahmn.github.io/monochrome-plasma/manual-install.html"><img src="https://img.shields.io/badge/Debian_%2F_Ubuntu-A81D33?style=for-the-badge&labelColor=11111b&logo=debian&logoColor=A81D33&color=1a1b26" alt="Debian / Ubuntu"></a>
  <a href="https://esrahmn.github.io/monochrome-plasma/manual-install.html"><img src="https://img.shields.io/badge/Fedora-51A2DA?style=for-the-badge&labelColor=11111b&logo=fedora&logoColor=51A2DA&color=1a1b26" alt="Fedora"></a>
  <a href="https://esrahmn.github.io/monochrome-plasma/manual-install.html"><img src="https://img.shields.io/badge/openSUSE-73BA25?style=for-the-badge&labelColor=11111b&logo=opensuse&logoColor=73BA25&color=1a1b26" alt="openSUSE"></a>
  <a href="https://esrahmn.github.io/monochrome-plasma/nix.html"><img src="https://img.shields.io/badge/NixOS-5277C3?style=for-the-badge&labelColor=11111b&logo=nixos&logoColor=7EBAE4&color=1a1b26" alt="NixOS"></a>
</p>
<p align="center">
  <a href="https://esrahmn.github.io/monochrome-plasma/"><img src="https://img.shields.io/badge/KDE-Plasma_6-1D99F3?style=for-the-badge&labelColor=11111b&logo=kde&logoColor=1D99F3&color=1a1b26" alt="KDE Plasma 6"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-2ea043?style=for-the-badge&labelColor=11111b&logo=opensourceinitiative&logoColor=white&color=2ea043" alt="MIT license"></a>
  <a href="https://github.com/esrahmn/monochrome-plasma"><img src="https://img.shields.io/github/stars/esrahmn/monochrome-plasma?style=for-the-badge&labelColor=11111b&logo=github&logoColor=f5c542&color=f5c542&label=stars" alt="Stars"></a>
</p>

| Lockscreen | Logout |
| :---: | :---: |
| ![Lockscreen](screenshots/lockscreen-preview.png) | ![Logout](screenshots/logout.png) |
| **Desktop** | **Fullscreen** |
| ![Desktop](screenshots/desktop.png) | ![Fullscreen](screenshots/fullscreenpreview.jpg) |

## Quick start

```bash
git clone https://github.com/esrahmn/monochrome-plasma.git
cd monochrome-plasma
./install.sh
```

You need `sudo`, `git`, and internet. The installer detects your distro from `/etc/os-release` and shows it in the menu header and log. Not sure yet? Run `./install.sh --dry-run` first; it writes nothing and never calls sudo.

Log out or reboot after installing so Plasma saves the new layout.

For the full feature tour, screenshots, and manual path:
[Website](https://esrahmn.github.io/monochrome-plasma/) ·
[Manual installation](https://esrahmn.github.io/monochrome-plasma/manual-install.html) ·
[NixOS guide](https://esrahmn.github.io/monochrome-plasma/nix.html)

## What you get

- **MonoPlasma look**: Plasma style, icon theme, GTK theme, cursor, fonts, wallpaper, and supporting configs.
- **Custom Plasma 6 widgets**: Monochrome Launcher, Media, Network, Control Center, and Clock, plus Pill Runner, glass OSD, and monochrome Alt+Tab.
- **Desktop screens**: MonoPlasma lockscreen and logout screen.
- **Window decoration and widget style**: native MonoPlasma KDecoration plugin and Darkly widget style, built locally when needed.
- **Opt-in boot extras**: MacSDDM login theme, MonoGRUB boot theme, Plymouth splash, and Krohnkite tiling.

Details and screenshots for every component are on the [website](https://esrahmn.github.io/monochrome-plasma/).

## Installer keys

`↑/↓` move, `Space` toggle, `A` select all, `D` dry run, `V` verbose, `Enter` apply, `R` reload KWin and Plasma after a live install, `Q` quit.

```bash
./install.sh --dry-run     # preview only
./install.sh --cli         # plain prompts, no menu
./install.sh --all         # everything except the classic wallpaper
./install.sh --reload      # restart KWin and Plasma when done
./install.sh --restore DIR # restore files from a backup directory
```

SDDM, GRUB, Plymouth, and Krohnkite are opt-in. Pick them in the menu or with `--include-sddm`, `--include-grub`, `--include-plymouth`, and `--include-krohnkite`. For the full reference look, opt in to SDDM, GRUB, and Plymouth explicitly; otherwise your existing login screen, boot menu, and boot splash stay untouched.

## Distro support

Arch-based distros are the primary target. Debian/Ubuntu, Fedora, and openSUSE are supported by the installer with distro-specific package handling; NixOS is handled through the flake and Home Manager modules.

```bash
./install.sh --packages     # show package plan for your distro, changes nothing
```

The installer fills gaps where it can: it builds the bundled MonoPlasma window decoration locally, compiles Darkly when no package is available, downloads the Nerd-patched JetBrains Mono and Bibata cursor when missing, and logs anything it cannot install. See the [manual installation guide](https://esrahmn.github.io/monochrome-plasma/manual-install.html) for the full package matrix and per-distro notes.

### NixOS

The Nix modules live in `nix/` and are exported from the root flake. Minimal setup:

```nix
# flake.nix
monochrome.url = "github:esrahmn/monochrome-plasma";

# NixOS configuration
imports = [ inputs.monochrome.nixosModules.default ];
monochrome.enable = true;

# home-manager configuration
imports = [ inputs.monochrome.homeManagerModules.default ];
monochrome.enable = true;
```

Options: `monochrome.apps` (default `true`), `monochrome.sddm`, `monochrome.grub`, and `monochrome.plymouth` (all default `false`). Full module options and standalone usage are documented in the [NixOS guide](https://esrahmn.github.io/monochrome-plasma/nix.html).

## Before you run it

- **Everything gets backed up** to `~/.backup-monochrome-plasma-<timestamp>/` before being replaced. Shared user directories are merged file-by-file so your other personal files stay untouched.
- **GRUB and Plymouth roll back on failure.** Both are opt-in; the installer backs up their config and restores it if rebuilding fails. Keeping a live USB around is still smart.
- **Pinned apps** (Dolphin, Chrome, Spotify, Discord, VS Code, Steam, Claude) are installed when available; missing apps are skipped and their pins removed.
- **GRUB package upgrades** reset stock `/etc/grub.d` scripts and menu icons. Re-run `sudo python3 system/grub/patch-entries.py && sudo grub-mkconfig -o /boot/grub/grub.cfg` after an upgrade.

## Keep your setup in sync

`sync.sh` copies portable live configs back into the repo. It skips machine-specific state, strips stale shortcuts and scripts, merges color schemes and Plasma themes, and fails if a config looks like it contains a key.

```bash
cd ~/monochrome-plasma
./sync.sh --dry-run   # see what would change
./sync.sh             # write it
git status            # check the diff first
git add .
git commit -m "update configs"
git push
```

`./sync.sh --check` runs the sync twice and fails if the second pass still moves a file, so you know cleanup rules are settled. It works on a fresh machine before fish is installed.

## Repo layout

`config/`, `local/`, and `system/` mirror the live paths they install to, so the installer and `sync.sh` can copy them predictably.

| Path | Purpose |
| :--- | :--- |
| `config/` | Mirror of `~/.config`: Plasma, KWin, GTK, Konsole, Fish, Starship, Fastfetch, Cava. |
| `local/` | Mirror of `~/.local`: icons, themes, plasmoids, QML, fonts, wallpaper, and launcher helper. |
| `system/` | System payloads: MacSDDM, MonoGRUB, Plymouth, and related scripts. |
| `src/` | C++ source for the MonoPlasma KDecoration plugin and its KCM. |
| `nix/` | NixOS and Home Manager modules; root `flake.nix` exports them. |
| `docs/` | Source for the GitHub Pages website in `docs/`. |
| `screenshots/` | Preview images used by this README. |
| `install.sh` | Main installer: TUI, CLI, package setup, backups, and optional components. |
| `sync.sh` | Maintainer tool to pull portable live configs back into the repo. |

## Credits

Monochrome Plasma is built on top of these projects:

<table>
  <thead>
    <tr>
      <th align="left" width="300">Project</th>
      <th align="left" width="260">Author</th>
      <th align="left" width="120">License</th>
      <th align="left" width="240">Link</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td>DedSec splash</td>
      <td><img src="https://github.com/Mortal-Jelly.png?size=64" width="28" height="28"> Aida Jelly</td>
      <td>GPLv3</td>
      <td><a href="https://github.com/Mortal-Jelly/DedSec_Splash">DedSec_Splash</a></td>
    </tr>
    <tr>
      <td>WhiteSur-kde</td>
      <td><img src="https://github.com/vinceliuice.png?size=64" width="28" height="28"> Vince Liuice</td>
      <td>GPLv3</td>
      <td><a href="https://github.com/vinceliuice/WhiteSur-kde">WhiteSur-kde</a></td>
    </tr>
    <tr>
      <td>MacSDDM login theme</td>
      <td><img src="https://github.com/MagentaFNS.png?size=64" width="28" height="28"> MagentaFNS</td>
      <td>MIT</td>
      <td><a href="https://github.com/MagentaFNS/MacSDDM">MacSDDM</a></td>
    </tr>
  </tbody>
</table>

### Contributors

<a href="https://github.com/esrahmn/monochrome-plasma/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=esrahmn/monochrome-plasma" alt="Contributors" />
</a>

## Star History

[![Star History Chart](https://api.star-history.com/svg?repos=esrahmn/monochrome-plasma&type=Date)](https://star-history.com/#esrahmn/monochrome-plasma&Date)
