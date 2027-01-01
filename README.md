<p align="center">
  <img src="screenshots/banner.jpeg" alt="Monochrome Plasma banner" width="100%">
</p>

<h1 align="center">Monochrome Plasma</h1>

<p align="center">
  <b>Black and white KDE Plasma 6 rice. Dark everywhere, nothing loud.</b>
</p>


<p align="center">
  <a href="#other-distributions"><img src="https://img.shields.io/badge/Arch_Linux-1793D1?style=for-the-badge&labelColor=11111b&logo=archlinux&logoColor=1793D1&color=1a1b26" alt="Arch Linux"></a>
  <a href="#other-distributions"><img src="https://img.shields.io/badge/Debian_%2F_Ubuntu-A81D33?style=for-the-badge&labelColor=11111b&logo=debian&logoColor=A81D33&color=1a1b26" alt="Debian / Ubuntu"></a>
  <a href="#other-distributions"><img src="https://img.shields.io/badge/Fedora-51A2DA?style=for-the-badge&labelColor=11111b&logo=fedora&logoColor=51A2DA&color=1a1b26" alt="Fedora"></a>
  <a href="#other-distributions"><img src="https://img.shields.io/badge/openSUSE-73BA25?style=for-the-badge&labelColor=11111b&logo=opensuse&logoColor=73BA25&color=1a1b26" alt="openSUSE"></a>
  <a href="#nixos"><img src="https://img.shields.io/badge/NixOS-5277C3?style=for-the-badge&labelColor=11111b&logo=nixos&logoColor=7EBAE4&color=1a1b26" alt="NixOS"></a>
</p>
<p align="center">
  <img src="https://img.shields.io/badge/KDE-Plasma_6-1D99F3?style=for-the-badge&labelColor=11111b&logo=kde&logoColor=1D99F3&color=1a1b26" alt="KDE Plasma 6">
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

You need `sudo`, `git` and internet. The installer checks `/etc/os-release` first and shows the distro it found in the menu header and the log. Not sure yet? Run `./install.sh --dry-run` first, it writes nothing and never calls sudo.

Log out or reboot after installing so Plasma saves the new layout.

Full component list and screenshots: [showcase](https://esrahmn.github.io/monochrome-plasma/). Prefer copying files by hand? The [manual guide](https://esrahmn.github.io/monochrome-plasma/manual-install.html) has every command.

## Custom Plasma 6 widgets & overlays

All desktop widgets and overlays share native KDE Plasma 6.8 glass blur, dark translucent grey active surfaces, `MonoPlasma` iconography, and `Inter` typography (Lockscreen, Logout, and MacSDDM keep `OpenRunde`):

- **Monochrome Launcher** (`com.esra.monochrome-launcher`): top-left split command dock with pinned apps, favorites, search, and session actions.
- **Monochrome Media** (`com.esra.monochrome-media`): borderless top-bar media pill with auto-switching MPRIS playback and album-hero popup.
- **Monochrome Network** (`com.esra.monochrome-network`): minimal glass Wi-Fi switcher with speed readout, Airplane Mode, and password prompt.
- **Monochrome Control Center** (`com.esra.monochrome-control-center`): modular control center replacing the bulky default tray popup with Bluetooth device picker, Night Light, Power profiles, Power & Battery view with Keep Awake inhibition, Focus (Do Not Disturb), Notifications history, native glass notification toasts with screenshot previews and Wayland drag-and-drop, Clipboard history with image thumbnails, Background Apps manager with top-bar pinning and native DBusMenu actions, native Spectacle Screen Record tile and top-bar stop pill, thick Display and Sound sliders, and an Audio & Mixer view.
- **Monochrome Clock** (`com.esra.monochrome-clock`): unified borderless top-bar clock and calendar sheet.
- **Pill Runner, Glass OSD & TabBox**: floating Milou/KRunner pill (`monochrome-runner`), glass volume/brightness OSD, and monochrome strip window switcher.

## Installer keys

`↑/↓` move, `Space` toggle, `A` select all, `D` dry run, `V` verbose, `Enter` apply, `R` reload KWin and Plasma after a live install, `Q` quit.

```bash
./install.sh --dry-run     # preview only
./install.sh --cli         # plain prompts, no menu
./install.sh --all         # everything except the classic wallpaper
./install.sh --reload      # restart KWin and Plasma when done
./install.sh --restore DIR # restore files from a backup directory
```

Optional stuff (SDDM, GRUB, Plymouth, Krohnkite) stays off unless you pick it, either in the menu or with `--include-sddm`, `--include-grub`, `--include-plymouth`, `--include-krohnkite`. **For the full 100% reference look, explicitly opt in to SDDM, GRUB and Plymouth**; otherwise your current/default login screen, boot menu and boot splash stay untouched (Plasma also falls back to Breeze if the optional window decoration or Darkly theme cannot be built). `--wallpaper-classic` swaps in the original PNG.

## Other distributions

The installer checks `/etc/os-release` before it touches anything, so it knows if you're on Arch, Debian/Ubuntu, Fedora or openSUSE. Package names live in one table with a column per family, so each distro gets the names it actually ships.

```bash
./install.sh --packages     # plan for this distro, changes nothing
```

It fills the gaps itself: the bundled **MonoPlasma** window decoration (`src/kdecoration/`) compiles locally on every distro, Darkly gets compiled from source where there's no package, the Nerd-patched JetBrains Mono and the Bibata cursor get downloaded into `~/.local/share` when the distro doesn't package them, and anything it still can't install gets named in the log instead of killing the run. Log out and back in when it's done.

| | Arch-based | Debian / Ubuntu | Fedora | openSUSE |
| :-- | :-- | :-- | :-- | :-- |
| Package manager | `pacman`, plus AUR | `apt` | `dnf` | `zypper` |
| MonoPlasma decoration | built from repo | built from repo | built from repo | built from repo |
| Darkly widget style | AUR | compiled | compiled | compiled |
| Nerd JetBrains Mono | packaged | downloaded | downloaded | downloaded |
| Bibata cursor | AUR | packaged | downloaded | downloaded |

`--no-theme-build` skips compiling the window decoration and Darkly if you'd rather do that by hand. Without them Plasma falls back to Breeze and keeps only the colors, icons and wallpaper.

Still Arch-only for now: the GRUB step edits `/etc/grub.d` scripts, which differ per distro, and the AUR-only apps (Chrome, Spotify, VS Code, Claude Desktop) get skipped elsewhere. On systemd-boot or Limine systems the GRUB step safely skips instead of writing to `/boot`. Anything skipped or failed is listed at the end of the run, and `--no-theme-build` leaves Plasma on Breeze as expected.

### NixOS

The Nix side lives in the repo as real files: a flake, `nix/module.nix` for the system and `nix/home.nix` for the user files. The root flake exports them as `nixosModules.default` and `homeManagerModules.default`.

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
| `monochrome.plymouth` | `false` | Lightweight monochrome manga-panel Plymouth boot theme (`monochrome-plasma`). |

No flakes? Clone the repo and `imports = [ ./monochrome-plasma/nix/module.nix ];`. Running `./install.sh` on NixOS still works: it copies the user files and writes a five-line file that imports the module with the components you picked, then you run `sudo nixos-rebuild switch`.

One thing stays outside the module: the panel layout (`plasma-org.kde.plasma.desktop-appletsrc`) needs the activity id of the running session, so `install.sh` applies it. The native MonoPlasma window decoration (`src/kdecoration/`), Darkly widget style, custom plasmoid suite, Pill Runner user service, colors, icons and wallpaper all build and apply declaratively. `nix flake check` evaluates both modules and compiles `src/kdecoration`.

## Before you run it

- **Everything gets backed up** to `~/.backup-monochrome-plasma-<timestamp>/` before it's replaced, and shared user directories (such as `~/.config/fish`, `~/.config/kitty`, `~/.local/share/color-schemes`, and `~/.local/share/plasma/desktoptheme`) are merged file-by-file so your other personal files stay untouched.
- **GRUB and Plymouth roll back on failure.** Both are opt-in. The installer backs up `/etc/default/grub`, `grub.cfg`, `plymouthd.conf`, and any existing Plymouth theme and restores them automatically if rebuilding fails, though keeping a live USB around is still smart.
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

`./sync.sh --check` runs the sync twice and fails if the second pass still moves a file, so you know the cleanup rules are settled. It's plain bash, so it works on a fresh machine before fish is installed. Want the old command name back? Link it:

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
