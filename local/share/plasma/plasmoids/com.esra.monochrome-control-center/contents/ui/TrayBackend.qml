import QtQuick
import org.kde.plasma.private.systemtray as SystemTrayPrivate
import org.kde.plasma.workspace.dbus as DBus

Item {
    id: backend

    property var pinnedIds: []
    signal pinnedIdsModified(var nextIds)

    readonly property alias model: sniModel

    // Active DBusMenu inspection state
    property string menuAppKey: ""
    property string menuAppTitle: ""
    property var menuAppIcon: ""
    property string menuService: ""
    property string menuSniPath: ""
    property string menuObjectPath: ""
    property bool menuLoading: false
    property string menuError: ""
    property var menuRootItems: []
    property var menuPathStack: []
    property int menuRequestSeq: 0

    readonly property var activeMenuItems: {
        if (menuPathStack.length === 0) {
            return menuRootItems;
        }
        const top = menuPathStack[menuPathStack.length - 1];
        return (top && top.children) ? top.children : [];
    }

    readonly property string activeMenuHeading: {
        if (menuPathStack.length === 0) {
            return menuAppTitle || "App Menu";
        }
        const top = menuPathStack[menuPathStack.length - 1];
        return (top && top.label) ? top.label : (menuAppTitle || "App Menu");
    }

    SystemTrayPrivate.StatusNotifierModel {
        id: sniModel
    }

    function unwrapDbus(val) {
        if (val !== null && val !== undefined && typeof val === "object" && "value" in val) {
            return val.value;
        }
        return val;
    }

    function cleanMnemonic(text) {
        const s = String(text || "");
        if (!s) return "";
        return s
            .replace(/__/g, "\u0001")
            .replace(/_/g, "")
            .replace(/\u0001/g, "_")
            .replace(/&&/g, "\u0002")
            .replace(/&/g, "")
            .replace(/\u0002/g, "&")
            .trim();
    }

    function stableId(itemId, rawId, title, dataEngineSource) {
        const candidates = [itemId, rawId, title, dataEngineSource];
        for (let i = 0; i < candidates.length; i++) {
            const v = String(candidates[i] || "").trim();
            if (v.length > 0) return v;
        }
        return "";
    }

    function isRecordingItem(itemId, rawId, title, iconName) {
        const idStr = (String(itemId || "") + " " + String(rawId || "") + " " + String(title || "")).toLowerCase();
        if (idStr.indexOf("spectacle") !== -1) {
            return true;
        }
        const iconStr = String(iconName || "").toLowerCase();
        return iconStr.indexOf("media-record") !== -1 || iconStr.indexOf("recording") !== -1;
    }

    function isPinned(key) {
        const k = String(key || "").trim();
        if (!k || !pinnedIds) return false;
        for (let i = 0; i < pinnedIds.length; i++) {
            if (String(pinnedIds[i]) === k) return true;
        }
        return false;
    }

    function togglePin(key) {
        const k = String(key || "").trim();
        if (!k) return;
        const next = [];
        let found = false;
        if (pinnedIds) {
            for (let i = 0; i < pinnedIds.length; i++) {
                const cur = String(pinnedIds[i] || "").trim();
                if (!cur) continue;
                if (cur === k) {
                    found = true;
                } else if (next.indexOf(cur) === -1) {
                    next.push(cur);
                }
            }
        }
        if (!found) {
            next.push(k);
        }
        pinnedIdsModified(next);
    }

    function parseSource(dataEngineSource) {
        const raw = String(dataEngineSource || "").trim();
        if (!raw) return { service: "", path: "" };
        const slash = raw.indexOf("/");
        if (slash > 0) {
            return {
                service: raw.slice(0, slash),
                path: raw.slice(slash)
            };
        }
        return { service: raw, path: "/StatusNotifierItem" };
    }

    // Parenthesized D-Bus signatures ensure Plasma's DBusConnection marshals
    // arguments even when Electron/Chromium apps export empty Introspect XML.
    function callSniAction(dataEngineSource, memberName) {
        const ep = parseSource(dataEngineSource);
        if (!ep.service || !ep.path) return;
        const r = DBus.SessionBus.asyncCall({
            service: ep.service,
            path: ep.path,
            iface: "org.kde.StatusNotifierItem",
            member: memberName,
            signature: "(ii)",
            arguments: [0, 0]
        });
        r.finished.connect(function() {
            if (r.isError) {
                DBus.SessionBus.asyncCall({
                    service: ep.service,
                    path: ep.path,
                    iface: "org.freedesktop.StatusNotifierItem",
                    member: memberName,
                    signature: "(ii)",
                    arguments: [0, 0]
                });
            }
        });
    }

    function activateItem(dataEngineSource) {
        callSniAction(dataEngineSource, "Activate");
    }

    function secondaryActivateItem(dataEngineSource) {
        callSniAction(dataEngineSource, "SecondaryActivate");
    }

    function openNativeContextMenu(dataEngineSource) {
        callSniAction(dataEngineSource, "ContextMenu");
    }

    function parseMenuChildren(rawChildren) {
        if (!rawChildren || !rawChildren.length) return [];
        const out = [];
        for (let i = 0; i < rawChildren.length; i++) {
            const node = rawChildren[i];
            if (!node || node.length < 2) continue;
            const nodeId = Number(unwrapDbus(node[0]));
            const props = node[1] || {};
            const childArr = node.length >= 3 ? node[2] : [];

            const visVal = unwrapDbus(props["visible"]);
            if (visVal === false) continue;

            const typeVal = String(unwrapDbus(props["type"]) || "standard").toLowerCase();
            if (typeVal === "separator") {
                if (out.length > 0 && !out[out.length - 1].isSeparator) {
                    out.push({
                        id: nodeId,
                        isSeparator: true,
                        label: "",
                        enabled: false,
                        toggleType: "",
                        toggleState: 0,
                        iconName: "",
                        children: []
                    });
                }
                continue;
            }

            const rawLabel = unwrapDbus(props["label"]);
            const label = cleanMnemonic(rawLabel);
            const children = parseMenuChildren(childArr);
            if (!label && children.length === 0) continue;

            const enabledVal = unwrapDbus(props["enabled"]);
            const toggleType = String(unwrapDbus(props["toggle-type"]) || "").toLowerCase();
            const toggleState = Number(unwrapDbus(props["toggle-state"]) || 0);
            const iconName = String(unwrapDbus(props["icon-name"]) || "");

            out.push({
                id: nodeId,
                isSeparator: false,
                label: label || "Submenu",
                enabled: enabledVal !== false,
                toggleType: toggleType,
                toggleState: toggleState,
                iconName: iconName,
                children: children
            });
        }
        while (out.length > 0 && out[out.length - 1].isSeparator) {
            out.pop();
        }
        return out;
    }

    function clearMenuState() {
        menuRequestSeq++;
        menuLoading = false;
        menuError = "";
        menuPathStack = [];
    }

    function popSubmenu() {
        if (menuPathStack.length === 0) return false;
        menuPathStack = menuPathStack.slice(0, menuPathStack.length - 1);
        return true;
    }

    function pushSubmenu(item) {
        if (!item || !item.children || item.children.length === 0) return;
        const next = menuPathStack.slice();
        next.push(item);
        menuPathStack = next;
    }

    function fetchDbusMenuLayout(seq, svc, mp) {
        backend.menuObjectPath = mp;

        // Notify app before reading layout so lazy menus (Steam, Electron) populate
        const aboutReply = DBus.SessionBus.asyncCall({
            service: svc,
            path: mp,
            iface: "com.canonical.dbusmenu",
            member: "AboutToShow",
            signature: "(i)",
            arguments: [0]
        });

        const fetchLayout = function() {
            if (seq !== backend.menuRequestSeq) return;
            const layoutReply = DBus.SessionBus.asyncCall({
                service: svc,
                path: mp,
                iface: "com.canonical.dbusmenu",
                member: "GetLayout",
                signature: "(iias)",
                arguments: [
                    0,
                    3,
                    ["label", "enabled", "visible", "type", "children-display", "toggle-type", "toggle-state", "icon-name"]
                ]
            });

            layoutReply.finished.connect(function() {
                if (seq !== backend.menuRequestSeq) return;
                backend.menuLoading = false;
                if (layoutReply.isError) {
                    backend.menuError = "Could not load app menu";
                    return;
                }
                const vals = layoutReply.values;
                const rootNode = (vals && vals.length >= 2) ? vals[1] : null;
                const rawChildren = (rootNode && rootNode.length >= 3) ? rootNode[2] : [];
                const parsed = backend.parseMenuChildren(rawChildren);
                backend.menuRootItems = parsed;
                if (parsed.length === 0) {
                    backend.menuError = "No menu actions available";
                }
            });
        };

        aboutReply.finished.connect(fetchLayout);
    }

    function queryMenuPath(seq, ep, dataEngineSource, ifaceIndex) {
        const ifaces = ["org.kde.StatusNotifierItem", "org.freedesktop.StatusNotifierItem"];
        if (ifaceIndex >= ifaces.length) {
            backend.menuLoading = false;
            backend.menuError = "App menu unavailable";
            backend.openNativeContextMenu(dataEngineSource);
            return;
        }
        const propReply = DBus.SessionBus.asyncCall({
            service: ep.service,
            path: ep.path,
            iface: "org.freedesktop.DBus.Properties",
            member: "Get",
            signature: "(ss)",
            arguments: [ifaces[ifaceIndex], "Menu"]
        });

        propReply.finished.connect(function() {
            if (seq !== backend.menuRequestSeq) return;
            if (propReply.isError) {
                backend.queryMenuPath(seq, ep, dataEngineSource, ifaceIndex + 1);
                return;
            }
            const mp = String(backend.unwrapDbus(propReply.value) || "").trim();
            if (!mp || mp.indexOf("/") !== 0 || mp === "/NO_DBUSMENU") {
                backend.menuLoading = false;
                backend.menuError = "This app uses its own window menu";
                backend.openNativeContextMenu(dataEngineSource);
                return;
            }
            backend.fetchDbusMenuLayout(seq, ep.service, mp);
        });
    }

    function openAppMenu(appKey, title, iconSource, dataEngineSource) {
        const ep = parseSource(dataEngineSource);
        menuRequestSeq++;
        const seq = menuRequestSeq;

        menuAppKey = String(appKey || "");
        menuAppTitle = String(title || "App");
        menuAppIcon = iconSource || "";
        menuService = ep.service;
        menuSniPath = ep.path;
        menuObjectPath = "";
        menuLoading = true;
        menuError = "";
        menuRootItems = [];
        menuPathStack = [];

        if (!ep.service || !ep.path) {
            menuLoading = false;
            menuError = "App menu unavailable";
            return;
        }

        queryMenuPath(seq, ep, dataEngineSource, 0);
    }

    function triggerMenuItem(itemId) {
        if (!menuService || !menuObjectPath) return;
        DBus.SessionBus.asyncCall({
            service: menuService,
            path: menuObjectPath,
            iface: "com.canonical.dbusmenu",
            member: "Event",
            signature: "(isvu)",
            arguments: [
                Number(itemId),
                "clicked",
                new DBus.variant(0),
                Math.floor(Date.now() / 1000)
            ]
        });
    }

    // Native KDE Spectacle D-Bus recording launcher (zero shell spawning)
    property string pendingRecordMode: ""

    Timer {
        id: recordLaunchDelay
        interval: 150
        repeat: false
        onTriggered: {
            const mode = backend.pendingRecordMode || "region";
            let method = "RecordRegion";
            if (mode === "screen") {
                method = "RecordScreen";
            } else if (mode === "window") {
                method = "RecordWindow";
            }
            DBus.SessionBus.asyncCall({
                service: "org.kde.Spectacle",
                path: "/",
                iface: "org.kde.Spectacle",
                member: method,
                signature: "(i)",
                arguments: [-1]
            });
        }
    }

    function launchScreenRecord(mode) {
        pendingRecordMode = String(mode || "region");
        recordLaunchDelay.restart();
    }

    function openSpectacleApp() {
        DBus.SessionBus.asyncCall({
            service: "org.kde.Spectacle",
            path: "/",
            iface: "org.kde.Spectacle",
            member: "OpenWithoutScreenshot",
            arguments: []
        });
    }
}
