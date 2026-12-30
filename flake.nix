{
  description = "Monochrome Plasma: black and white KDE Plasma 6 dotfiles";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, home-manager, ... }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs systems;

      # Evaluating the modules is the cheap check: it catches broken option
      # names, wrong types and a stale package attribute without building.
      nixosPackages = system:
        (nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [
            self.nixosModules.default
            ({ lib, ... }: {
              monochrome.enable = true;
              monochrome.sddm = true;
              monochrome.grub = true;
              monochrome.plymouth = true;
              nixpkgs.config.allowUnfree = true;
              fileSystems."/" = {
                device = "/dev/null";
                fsType = "ext4";
              };
              boot.loader.grub.devices = [ "/dev/null" ];
              system.stateVersion = lib.mkDefault "26.05";
            })
          ];
        }).config.environment.systemPackages;

      homeFiles = system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        (home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          modules = [
            self.homeManagerModules.default
            {
              monochrome.enable = true;
              home.username = "monochrome";
              home.homeDirectory = "/home/monochrome";
              home.stateVersion = "26.05";
            }
          ];
        }).config.xdg.configFile;
    in
    {
      nixosModules = {
        default = ./nix/module.nix;
        monochrome = ./nix/module.nix;
      };

      homeManagerModules = {
        default = ./nix/home.nix;
        monochrome = ./nix/home.nix;
      };

      packages = forAllSystems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          sddm-theme = pkgs.callPackage ./nix/sddm-theme.nix { };
          plymouth-theme = pkgs.callPackage ./nix/plymouth-theme.nix { };
          kdecoration = pkgs.callPackage ./nix/kdecoration.nix { };
        });

      checks = forAllSystems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          nixos-module = pkgs.writeText "monochrome-plasma-module" ''
            packages: ${toString (builtins.length (nixosPackages system))}
          '';
          home-module = pkgs.writeText "monochrome-plasma-home" ''
            config files: ${toString (builtins.length (builtins.attrNames (homeFiles system)))}
          '';
          kdecoration = self.packages.${system}.kdecoration;
        });
    };
}
