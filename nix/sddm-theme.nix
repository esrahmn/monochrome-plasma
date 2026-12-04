# The MacSDDM login theme, packaged so both the NixOS module and the flake can
# use it:
#
#   nix build github:esrahmn/monochrome-plasma#sddm-theme
#
# SDDM looks for themes under share/sddm/themes, so that is all this installs.
{ lib, stdenvNoCC }:

stdenvNoCC.mkDerivation {
  pname = "macsddm-theme";
  version = "1.0";

  src = ../system/sddm/themes/MacSDDM;

  installPhase = ''
    mkdir -p $out/share/sddm/themes/MacSDDM
    cp -r . $out/share/sddm/themes/MacSDDM
  '';

  meta = {
    description = "MacSDDM login theme for the Monochrome Plasma dotfiles";
    homepage = "https://github.com/esrahmn/monochrome-plasma";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
