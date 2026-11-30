// Layout panel Monochrome Plasma: top bar (30px) + floating dock (60px).
// Dijalankan kalau "Use desktop layout from theme" dicentang di Global Themes.
var plasma = getApiVersion(1);

// Buang panel lama supaya tidak dobel.
panels().forEach(function (p) { p.remove(); });

// ---------------- Top bar ----------------
var top = new Panel;
top.location = "top";
top.height = 30;
top.lengthMode = "fit";
top.floating = true;
top.opacity = "translucent";

var menu = top.addWidget("org.kde.plasma.kickoff");
menu.currentConfigGroup = ["General"];
// Nama ikon (bukan path): file-nya ikut tema di icons/hicolor/256x256/apps/.
menu.writeConfig("icon", "monochrome-plasma-menu");
menu.writeConfig("highlightNewlyInstalledApps", false);
menu.writeConfig("systemFavorites", "suspend\\,hibernate\\,reboot\\,shutdown");

top.addWidget("org.kde.plasma.panelspacer");

var clock = top.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("autoFontAndSize", false);
clock.writeConfig("boldText", true);
clock.writeConfig("fontFamily", "Inter");
clock.writeConfig("fontStyleName", "Bold");
clock.writeConfig("fontWeight", 700);
clock.writeConfig("showDate", false);
clock.writeConfig("use24hFormat", 2);

top.addWidget("org.kde.plasma.panelspacer");
top.addWidget("org.kde.plasma.marginsseparator");

var tray = top.addWidget("org.kde.plasma.systemtray");
tray.currentConfigGroup = ["General"];
tray.writeConfig("scaleIconsToFit", true);
tray.writeConfig("extraItems", [
    "org.kde.kdeconnect", "org.kde.plasma.devicenotifier",
    "org.kde.plasma.manage-inputmethod", "org.kde.plasma.mediacontroller",
    "org.kde.plasma.keyboardindicator", "org.kde.kscreen",
    "org.kde.plasma.dwellclicker", "org.kde.plasma.keyboardlayout",
    "org.kde.plasma.networkmanagement", "org.kde.plasma.addons.katesessions",
    "org.kde.plasma.volume", "org.kde.plasma.bluetooth",
    "org.kde.plasma.brightness", "org.kde.plasma.clipboard",
    "org.kde.plasma.cameraindicator", "org.kde.plasma.notifications",
    "org.kde.plasma.battery"
].join(","));
tray.writeConfig("hiddenItems", [
    "org.kde.plasma.addons.katesessions", "org.kde.plasma.volume",
    "org.kde.plasma.bluetooth", "org.kde.plasma.brightness", "Cachy-Update",
    "org.kde.plasma.clipboard", "org.kde.plasma.cameraindicator",
    "org.kde.plasma.notifications", "org.kde.plasma.battery"
].join(","));
tray.reloadConfig();

// ---------------- Dock ----------------
var dock = new Panel;
dock.location = "bottom";
dock.height = 60;
dock.lengthMode = "fit";
dock.floating = true;
dock.opacity = "translucent";
dock.hiding = "dodgewindows";

var tasks = dock.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
    "preferred://filemanager", "applications:spotify.desktop",
    "applications:discord.desktop", "applications:com.microsoft.VSCode.desktop",
    "preferred://browser", "applications:steam.desktop",
    "applications:com.anthropic.Claude.desktop", "applications:org.kde.konsole.desktop",
    "applications:systemsettings.desktop"
].join(","));
