# Monochrome Plasma

<p align="center">
  <b>Black and white KDE Plasma 6 rice. Built on CachyOS, installs on Arch, Debian/Ubuntu, Fedora, openSUSE and NixOS. Dark everywhere, nothing loud — lockscreen, logout, boot menu, terminal, the whole thing.</b>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/ARCH%20LINUX-1793d1?logo=archlinux&logoColor=white&style=for-the-badge" alt="Arch Linux">
  <img src="https://img.shields.io/badge/DEBIAN%20%2F%20UBUNTU-a81d33?logo=debian&logoColor=white&style=for-the-badge" alt="Debian / Ubuntu">
  <img src="https://img.shields.io/badge/FEDORA-51a2da?logo=fedora&logoColor=white&style=for-the-badge" alt="Fedora">
  <img src="https://img.shields.io/badge/OPENSUSE-73ba25?logo=opensuse&logoColor=white&style=for-the-badge" alt="openSUSE">
  <img src="https://img.shields.io/badge/NIXOS-5277C3?logo=nixos&logoColor=white&style=for-the-badge" alt="NixOS">
</p>
<p align="center">
  <img src="https://img.shields.io/badge/KDE-PLASMA%206-1d99f3?logo=kde&logoColor=white&style=for-the-badge" alt="KDE Plasma 6">
  <img src="https://img.shields.io/badge/SDDM-MAC%20THEME-000000?style=for-the-badge" alt="MacSDDM">
  <img src="https://img.shields.io/badge/GRUB-MONOGRUB-000000?style=for-the-badge" alt="MonoGrub">
</p>
<p align="center">
  <a href="https://github.com/esrahmn/monochrome-plasma/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/esrahmn/monochrome-plasma/ci.yml?branch=master&style=for-the-badge&label=CI" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/LICENSE-MIT-22c55e?style=for-the-badge" alt="License: MIT"></a>
  <a href="https://github.com/esrahmn/monochrome-plasma/stargazers"><img src="https://img.shields.io/github/stars/esrahmn/monochrome-plasma?style=for-the-badge&logo=github&color=facc15&label=STARS" alt="Stars"></a>
  <a href="https://github.com/esrahmn/monochrome-plasma"><img src="https://img.shields.io/github/repo-size/esrahmn/monochrome-plasma?style=for-the-badge&label=REPO%20SIZE" alt="Repo size"></a>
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

You need `sudo`, `git`, and internet. The installer opens a menu where you pick what to apply. Not sure yet? Run `./install.sh --dry-run` first, it writes nothing and never calls sudo.

Log out or reboot after installing so Plasma saves the new layout.

Full component list and screenshots: [showcase](https://esrahmn.github.io/monochrome-plasma/). Prefer copying files by hand? The [manual guide](https://esrahmn.github.io/monochrome-plasma/manual-install.html) has every command.

## Installer keys

`↑/↓` move, `Space` toggle, `A` select all, `D` dry run, `V` verbose, `Enter` apply, `R` reload KWin and Plasma after a live install, `Q` quit.

```bash
./install.sh --dry-run     # preview only
./install.sh --cli         # plain prompts, no menu
./install.sh --all         # everything except the classic wallpaper
./install.sh --reload      # restart KWin and Plasma when done
```

Optional stuff (SDDM, GRUB, Krohnkite) stays off unless you pick it, either in the menu or with `--include-sddm`, `--include-grub`, `--include-krohnkite`. `--wallpaper-classic` swaps in the original PNG.

## Other distributions

The installer reads `/etc/os-release`, so it knows it is on CachyOS, Ubuntu, Rocky or Tumbleweed before it touches anything, and it prints that line in the menu header and in the log. Package names come from one table with a column per family, so Arch and its derivatives, Debian/Ubuntu, Fedora/RHEL and openSUSE each get the names they actually ship.

```bash
./install.sh --packages     # plan for this distro, changes nothing
```

It fills the gaps itself instead of leaving homework: Darkly and Klassy are compiled from source where no package exists, the Nerd-patched JetBrains Mono and the Bibata cursor are downloaded into `~/.local/share` when the distro has no patched package, and anything that still cannot be installed is named in the log rather than failing the run. When it finishes, log out and back in.

| | Arch-based | Debian / Ubuntu | Fedora | openSUSE |
| :-- | :-- | :-- | :-- | :-- |
| Package manager | `pacman`, plus AUR | `apt` | `dnf` | `zypper` |
| Darkly, Klassy | AUR | compiled | compiled | compiled |
| Nerd JetBrains Mono | packaged | downloaded | downloaded | downloaded |
| Bibata cursor | AUR | packaged | downloaded | downloaded |

`--no-theme-build` stops before compiling the two theme engines if you would rather do that by hand. Without them Plasma falls back to Breeze and keeps only the colors, icons and wallpaper.

Still Arch-shaped: the GRUB step edits `/etc/grub.d` scripts, which differ per distro, and the AUR-only apps (Chrome, Spotify, VS Code, Claude Desktop) are skipped elsewhere.

### NixOS

The repo ships the Nix side as real files: a flake, `nix/module.nix` for the system and `nix/home.nix` for the user files. Details in [nix/README.md](nix/README.md).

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

| Option | Default | What it does |
| :-- | :-- | :-- |
| `monochrome.apps` | `true` | Dolphin, Discord and Steam alongside the base packages. |
| `monochrome.sddm` | `false` | MacSDDM login theme, installed from `system/sddm`. |
| `monochrome.grub` | `false` | MonoGrub boot theme through `boot.loader.grub.theme`. |

No flakes? Clone the repo and `imports = [ ./monochrome-plasma/nix/module.nix ];`. Running `./install.sh` on NixOS still works: it copies the user files and writes a five-line file that imports the module with the components you picked, then you run `sudo nixos-rebuild switch`.

Two things stay outside the module. The panel layout (`plasma-org.kde.plasma.desktop-appletsrc`) needs the activity id of the running session, and Klassy is not in nixpkgs, so the window decoration falls back to Breeze while colours, icons, wallpaper and the Darkly widget style still apply. Both modules are evaluated by `nix flake check`.

Only the Arch path has been run on a real machine. Debian, Fedora and openSUSE are covered by unit tests against stubbed package managers, and the Ubuntu path runs in CI. If a name is wrong on your distro, the log prints the exact command it tried.

## Before you run it

- **Everything gets backed up** to `~/.backup-monochrome-plasma-<timestamp>/` before it's replaced. Nothing gets deleted.
- **GRUB can brick your boot** if something goes wrong. It's opt-in for that reason. The installer backs up `/etc/default/grub` and `grub.cfg` and restores them if the rebuild fails, but run the dry run and keep a live USB around anyway.
- **Pinned apps** (Dolphin, Chrome, Spotify, Discord, VS Code, Steam, Claude) get installed when they're available. If not, they're skipped and their pins removed.
- **GRUB package upgrades** reset the stock `/etc/grub.d` scripts and the menu icons. Run `sudo python3 system/grub/patch-entries.py && sudo grub-mkconfig -o /boot/grub/grub.cfg` to bring them back.

## Keep your setup in sync

`sync.sh` copies your portable configs back into the repo. It skips machine-specific stuff like panel layout and lockscreen state, strips shortcuts and scripts this machine no longer uses, and merges color schemes and Plasma themes instead of overwriting them. It exits non-zero if a copy fails or a config looks like it holds a key.

```bash
cd ~/monochrome-plasma
./sync.sh --dry-run   # see what would change
./sync.sh             # write it
git status            # check the diff first
git add .
git commit -m "update configs"
git push
```

`./sync.sh --check` runs the sync twice and fails if the second pass still moves a file, which is how you know the cleanup rules are settled. The script is plain bash, so it works on a fresh machine before fish is installed. Linking it keeps the old command around:

```bash
ln -s ~/monochrome-plasma/sync.sh ~/.local/bin/sync-dots
```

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
      <td>MonoPlasma (WhiteSur-kde fork)</td>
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
