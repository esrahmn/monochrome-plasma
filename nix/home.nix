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
#   * config/kscreenlockerrc (install.sh merges the greeter theme and syncs
#     the bundled lock-screen wallpaper while keeping timing preferences)
{ config, lib, pkgs, ... }:

let
  cfg = config.monochrome;
  repo = ../.;
  homeDir = config.home.homeDirectory;
  qtQmlPrefix = pkgs.qt6.qtbase.qtQmlPrefix;

  runnerPython = pkgs.python3.withPackages (ps: [ ps.pyside6 ]);
  runnerQmlPaths = lib.makeSearchPath qtQmlPrefix [
    pkgs.qt6.qtdeclarative
    pkgs.kdePackages.kirigami
    pkgs.kdePackages.milou
    pkgs.kdePackages.layer-shell-qt
  ];
  runnerLibPaths = lib.makeLibraryPath [
    pkgs.kdePackages.kwindowsystem
    pkgs.qt6.qtbase
  ];
  runnerScript = pkgs.writeShellScript "monochrome-runner" ''
    export QML2_IMPORT_PATH="${runnerQmlPaths}''${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
    export QML_IMPORT_PATH="${runnerQmlPaths}''${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
    export LD_LIBRARY_PATH="${runnerLibPaths}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    exec ${runnerPython}/bin/python3 ${repo + "/local/bin/monochrome-runner"} "$@"
  '';

  # Plasma 6.8+ ships libplasmashell_osd.so; on older Plasma builds the qml
  # directory stays empty so plasmashell keeps using its stock OSD cleanly.
  osdQmlRoot = pkgs.runCommandLocal "monochrome-plasma-osd-qml" { } ''
    mkdir -p "$out/qml"
    ln -s "${repo + "/local/share/monochrome-plasma/fonts"}" "$out/fonts"
    plugin="${pkgs.kdePackages.plasma-workspace}/${qtQmlPrefix}/org/kde/plasma/workspace/osd/libplasmashell_osd.so"
    if [ -f "$plugin" ]; then
      mkdir -p "$out/qml/org/kde/plasma/workspace/osd"
      cp -r "${repo + "/local/share/monochrome-plasma/qml/org/kde/plasma/workspace/osd"}/." \
        "$out/qml/org/kde/plasma/workspace/osd/"
      ln -s "$plugin" "$out/qml/org/kde/plasma/workspace/osd/libplasmashell_osd.so"
    fi
  '';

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
    "plasma/plasmoids/com.esra.monochrome-control-center"
    "plasma/plasmoids/com.esra.monochrome-clock"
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
      "systemd/user/plasma-plasmashell.service.d/monochrome-osd.conf".text = ''
        [Service]
        Environment="QML_IMPORT_PATH=${osdQmlRoot}/qml"
      '';
    };

    xdg.dataFile = builtins.listToAttrs (map
      (name: {
        name = name;
        value.source = repo + "/local/share/${name}";
      })
      existingData);

    home.file.".local/bin/monochrome-runner" = {
      source = runnerScript;
      executable = true;
    };

    systemd.user.services.monochrome-runner = {
      Unit = {
        Description = "Monochrome Plasma Pill Runner";
        PartOf = [ "graphical-session.target" ];
        After = [ "plasma-plasmashell.service" ];
      };
      Service = {
        ExecStart = "${homeDir}/.local/bin/monochrome-runner --daemon";
        Restart = "always";
        RestartSec = 2;
      };
      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };

    home.packages = [ pkgs.bibata-cursors ];
  };
}
