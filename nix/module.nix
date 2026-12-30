# NixOS module for the Monochrome Plasma dotfiles.
#
#   imports = [ ./nix/module.nix ];
#   monochrome.enable = true;
#
# The user-level files (configs, icons, themes, wallpaper) come from the
# home-manager module in ./home.nix. This file only covers what has to live in
# the system profile or in /etc, because Plasma plugins are not picked up from
# a user profile.
{ config, lib, pkgs, ... }:

let
  cfg = config.monochrome;
  repo = ../.;

  sddmTheme = pkgs.callPackage ./sddm-theme.nix { };
  plymouthTheme = pkgs.callPackage ./plymouth-theme.nix { };
  kdecoration = pkgs.callPackage ./kdecoration.nix { };

  basePackages = with pkgs; [
    kitty
    fish
    starship
    fastfetch
    cava
    asciiquarium
    darkly
    kdecoration
    bibata-cursors
    kdePackages.konsole
    kdePackages.kscreen
    kdePackages.milou
    kdePackages.layer-shell-qt
    (python3.withPackages (ps: [ ps.pyside6 ]))
  ];

  appPackages = with pkgs; [
    kdePackages.dolphin
    discord
    steam
  ];
in
{
  options.monochrome = {
    enable = lib.mkEnableOption "the Monochrome Plasma desktop";

    apps = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install the taskbar applications: Dolphin, Discord and Steam. Discord and Steam are unfree.";
    };

    sddm = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Install the MacSDDM login theme and select it.";
    };

    grub = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Use the MonoGrub boot theme. NixOS rebuilds grub.cfg, so the icon patches from system/grub.d do not apply.";
    };

    plymouth = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable Plymouth with the monochrome-plasma boot animation theme.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.desktopManager.plasma6.enable = lib.mkDefault true;

    environment.systemPackages = basePackages
      ++ lib.optionals cfg.apps appPackages
      ++ lib.optionals cfg.sddm [ sddmTheme ];

    fonts.packages = [ pkgs.nerd-fonts.jetbrains-mono ];

    # Needed by the GTK settings and shortcuts this repo ships.
    programs.dconf.enable = lib.mkDefault true;

    services.displayManager.sddm.theme = lib.mkIf cfg.sddm "MacSDDM";
    boot.loader.grub.theme = lib.mkIf cfg.grub (repo + "/system/grub/themes/monogrub");
    boot.plymouth = lib.mkIf cfg.plymouth {
      enable = true;
      theme = "monochrome-plasma";
      themePackages = [ plymouthTheme ];
    };
  };
}
