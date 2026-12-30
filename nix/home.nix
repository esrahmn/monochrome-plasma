# Home Manager module for the Monochrome Plasma dotfiles.
#
#   imports = [ ./nix/home.nix ];
#   monochrome.enable = true;
#
# This installs the user-level half: everything under config/ and local/share/
# that Plasma, kitty, fish and the theme engines read from $XDG_CONFIG_HOME and
# $XDG_DATA_HOME.
#
# Deliberately left out, because they are machine state rather than config:
#   * config/plasma-org.kde.plasma.desktop-appletsrc (panel layout; it carries
#     the activity id and the wallpaper placeholder that only install.sh can
#     resolve for the running session)
#   * config/kscreenlockerrc (install.sh merges only the greeter theme and
#     keeps the wallpaper and timing you already chose)
{ config, lib, pkgs, ... }:

let
  cfg = config.monochrome;
  repo = ../.;
  homeDir = config.home.homeDirectory;

  configEntries = [
    "kdeglobals"
    "plasmashellrc"
    "kwinrc"
    "darklyrc"
    "kglobalshortcutsrc"
    "kcminputrc"
    "kwinrulesrc"
    "monoplasmadecorc"
    "gtk-3.0"
    "gtk-4.0"
    "kitty"
    "fish"
    "starship.toml"
    "cava"
    "konsolerc"
  ];

  dataEntries = [
    "konsole"
    "kxmlgui5/konsole"
    "icons/MonoPlasma"
    "themes/MonoPlasma"
    "color-schemes"
    "plasma/desktoptheme"
    "plasma/look-and-feel"
    "plasma/plasmoids/com.esra.monochrome-media"
    "plasma/plasmoids/com.esra.monochrome-launcher"
    "plasma/plasmoids/com.esra.monochrome-network"
    "monochrome-plasma"
    "kwin/scripts/krohnkite"
    "kwin/tabbox/monochrome_tabbox"
    "plasma/shells/org.kde.plasma.desktop/contents/lockscreen"
    "plasma/shells/org.kde.plasma.desktop/contents/logout"
    "plasma/shells/org.kde.plasma.desktop/contents/configuration/AboutPlugin.qml"
    "applications/com.anthropic.Claude.desktop"
  ];

  existingConfig = builtins.filter
    (name: builtins.pathExists (repo + "/config/${name}"))
    configEntries;

  existingData = builtins.filter
    (name: builtins.pathExists (repo + "/local/share/${name}"))
    dataEntries;
in
{
  options.monochrome.enable = lib.mkEnableOption "the Monochrome Plasma user files";

  config = lib.mkIf cfg.enable {
    xdg.configFile = builtins.listToAttrs (map
      (name: {
        name = name;
        value.source = repo + "/config/${name}";
      })
      existingConfig)
    // {
      # The installer patches this placeholder with the real home path; the
      # module does the same thing at build time instead.
      "fastfetch/config.jsonc".text =
        builtins.replaceStrings
          [ "__MONOCHROME_HOME__" ]
          [ homeDir ]
          (builtins.readFile (repo + "/config/fastfetch/config.jsonc"));
    };

    xdg.dataFile = builtins.listToAttrs (map
      (name: {
        name = name;
        value.source = repo + "/local/share/${name}";
      })
      existingData);

    home.packages = [ pkgs.bibata-cursors ];
  };
}
