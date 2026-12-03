# Monochrome Plasma

Black and white KDE Plasma 6 rice for CachyOS and Arch. Dark everywhere, nothing loud. Lockscreen, logout, boot menu, terminal, the whole thing.

<p align="center">
  <a href="https://github.com/esrahmn/monochrome-plasma/actions/workflows/ci.yml"><img src="https://github.com/esrahmn/monochrome-plasma/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License: MIT"></a>
  <a href="https://github.com/esrahmn/monochrome-plasma/stargazers"><img src="https://img.shields.io/github/stars/esrahmn/monochrome-plasma?style=social" alt="Stars"></a>
  <a href="https://github.com/esrahmn/monochrome-plasma"><img src="https://img.shields.io/github/repo-size/esrahmn/monochrome-plasma" alt="Repo size"></a>
</p>
<p align="center">
  <img src="https://img.shields.io/badge/platform-Arch%20%2F%20CachyOS-1793d1?logo=archlinux&logoColor=white" alt="Platform">
  <img src="https://img.shields.io/badge/KDE-Plasma%206-1d99f3?logo=kde&logoColor=white" alt="KDE Plasma 6">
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
