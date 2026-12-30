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

var menu = top.addWidget("com.esra.monochrome-launcher");
menu.currentConfigGroup = ["General"];
menu.writeConfig("favoritesPortedToKAstats", true);
menu.writeConfig("highlightNewlyInstalledApps", false);
menu.writeConfig("icon", "monochrome-plasma");
menu.writeConfig("systemFavorites", "suspend\\,hibernate\\,reboot\\,shutdown");

top.addWidget("org.kde.plasma.panelspacer");

var media = top.addWidget("com.esra.monochrome-media");
media.currentConfigGroup = ["General"];
media.writeConfig("pillHoverControls", false);
media.writeConfig("pillMinWidth", 160);
media.writeConfig("pillShowArtist", true);
media.writeConfig("pillShowProgress", false);

top.addWidget("org.kde.plasma.marginsseparator");

top.addWidget("com.esra.monochrome-network");

var tray = top.addWidget("org.kde.plasma.systemtray");
tray.currentConfigGroup = ["General"];
tray.writeConfig("scaleIconsToFit", true);
tray.writeConfig("showAllItems", true);
tray.writeConfig("extraItems", "");
tray.writeConfig("hiddenItems", "");
tray.reloadConfig();

top.addWidget("com.esra.monochrome-control-center");

top.addWidget("org.kde.plasma.marginsseparator");

var clock = top.addWidget("com.esra.monochrome-clock");
clock.currentConfigGroup = ["General"];
clock.writeConfig("use24hFormat", true);
clock.writeConfig("showDateBar", false);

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
