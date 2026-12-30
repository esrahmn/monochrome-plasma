{ lib
, stdenv
, cmake
, qt6
, kdePackages
}:

stdenv.mkDerivation {
  pname = "monoplasma-kdecoration";
  version = "1.0.0";

  src = ../src/kdecoration;

  nativeBuildInputs = [
    cmake
    kdePackages.extra-cmake-modules
  ];

  dontWrapQtApps = true;

  buildInputs = [
    qt6.qtbase
    kdePackages.kdecoration
    kdePackages.kcoreaddons
    kdePackages.kconfig
    kdePackages.kcmutils
  ];

  cmakeFlags = [
    "-DQT_PLUGIN_DIR=${qt6.qtbase.qtPluginPrefix}"
  ];

  meta = with lib; {
    description = "Native KDE Plasma 6 monochrome window decoration and KCM for Monochrome Plasma";
    license = licenses.mit;
    platforms = platforms.linux;
  };
}
