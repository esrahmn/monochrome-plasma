# Nix

Two modules for the Monochrome Plasma dotfiles:

- `module.nix`: NixOS. Plasma 6, `kdecoration`, Milou/LayerShell/PySide6 dependencies, fonts and optional SDDM/GRUB/Plymouth themes.
- `home.nix`: home-manager. The files under `config/` and `local/share/`, including all custom plasmoids (`launcher`, `media`, `network`, `control-center`, `clock`), the `monochrome-runner` user service, and the Plasma OSD override.

Both are exported by the flake at the repo root as `nixosModules.default` and
`homeManagerModules.default`.

## Flake

```nix
# flake.nix
monochrome.url = "github:esrahmn/monochrome-plasma";
```

```nix
# NixOS configuration
imports = [ inputs.monochrome.nixosModules.default ];
monochrome.enable = true;

# home-manager configuration
imports = [ inputs.monochrome.homeManagerModules.default ];
monochrome.enable = true;
```

## Without flakes

```nix
imports = [ ./monochrome-plasma/nix/module.nix ];
monochrome.enable = true;
```

The same path works for `nix/home.nix` inside a home-manager configuration.

## Options

| Option | Default | What it does |
| :-- | :-- | :-- |
| `monochrome.enable` | `false` | Turns the module on in either context. |
| `monochrome.apps` | `true` | Adds Dolphin, Discord and Steam to the taskbar set. Discord and Steam are unfree. |
| `monochrome.sddm` | `false` | Installs the MacSDDM theme from `system/sddm` and selects it. |
| `monochrome.grub` | `false` | Points `boot.loader.grub.theme` at `system/grub/themes/monogrub`. NixOS rebuilds `grub.cfg` itself, so the icon patches in `system/grub.d` do not apply. |
| `monochrome.plymouth` | `false` | Enables Plymouth with the `monochrome-plasma` boot theme from `system/plymouth`. |

## Packages

The theme is also exposed on its own, for machines that do not want the whole module:

```bash
nix build github:esrahmn/monochrome-plasma#sddm-theme
nix profile install github:esrahmn/monochrome-plasma#sddm-theme   # or install it
```

| Output | What |
| :-- | :-- |
| `packages.${system}.kdecoration` | Native MonoPlasma `KDecoration3` plugin & KCM built from `src/kdecoration` |
| `packages.${system}.sddm-theme` | MacSDDM under `share/sddm/themes/MacSDDM` |
| `packages.${system}.plymouth-theme` | `monochrome-plasma` under `share/plymouth/themes/monochrome-plasma` |

## Not covered

- **Panel layout.** `config/plasma-org.kde.plasma.desktop-appletsrc` carries the
  activity id and the wallpaper placeholder that only the running session can
  resolve, so `install.sh` applies it instead of the module.
- **Lock screen settings.** `install.sh` merges just the greeter theme and keeps
  your own wallpaper and timings.

## Checking it

```bash
nix flake check                      # evaluates both modules and compiles kdecoration
nix build .#checks.x86_64-linux.nixos-module --print-out-paths && cat result
```

`nix flake check` fails if an option name, type, package attribute, or the native
`src/kdecoration` C++ build breaks when nixpkgs moves.
