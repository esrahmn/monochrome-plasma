# The monochrome-plasma Plymouth boot theme, packaged so both the NixOS module
# and the flake can use it:
#
#   nix build github:esrahmn/monochrome-plasma#plymouth-theme
{ lib, stdenvNoCC }:

stdenvNoCC.mkDerivation {
  pname = "monochrome-plasma-plymouth-theme";
  version = "1.0";

  src = ../system/plymouth/themes/monochrome-plasma;

  installPhase = ''
    target=$out/share/plymouth/themes/monochrome-plasma
    mkdir -p "$target"
    cp -r . "$target"
    substituteInPlace "$target/monochrome-plasma.plymouth" \
      --replace-fail "/usr/share/plymouth/themes/monochrome-plasma" "$target"
  '';

  meta = {
    description = "Monochrome Plasma lightweight manga-panel Plymouth boot theme";
    homepage = "https://github.com/esrahmn/monochrome-plasma";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
