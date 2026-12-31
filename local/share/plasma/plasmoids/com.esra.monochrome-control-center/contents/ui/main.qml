/*
    Monochrome Plasma - Style 1 Mac Modular Control Center
    Pure native KDE Plasma 6.8 glass & backends:
    - Audio: org.kde.plasma.private.volume
    - Brightness & Night Light: org.kde.plasma.private.brightnesscontrolplugin
    - Bluetooth: org.kde.bluezqt
    - Power Profiles & Battery: org.kde.plasma.private.batterymonitor / battery
    - Notifications & DND: org.kde.notificationmanager
    - Clipboard: org.kde.plasma.private.clipboard

    Design rule: dark translucent grey active fills (never solid/bright white blocks,
    no decorative status dots).
*/

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQml.Models
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.layershell 1.0 as LayerShell
import org.kde.plasma.private.volume as PulseAudio
import org.kde.plasma.private.brightnesscontrolplugin as Brightness
import org.kde.bluezqt as BluezQt
import org.kde.plasma.private.batterymonitor as BatteryMonitor
import org.kde.plasma.private.battery as BatteryControl
import org.kde.notificationmanager as NotificationManager
import org.kde.plasma.private.clipboard as ClipboardPrivate
import org.kde.plasma.workspace.dbus as DBus
import org.kde.taskmanager as TaskManager
import "ToastOwner.js" as ToastOwner

PlasmoidItem {
    id: root

    toolTipMainText: ""
    toolTipSubText: ""

    // Configuration
    readonly property int cfgIconSize: Plasmoid.configuration.iconSize !== undefined ? Plasmoid.configuration.iconSize : 25
    readonly property string cfgWheelAction: Plasmoid.configuration.wheelAction || "volume"
    readonly property int cfgWheelStep: Plasmoid.configuration.wheelVolumeStep !== undefined ? Plasmoid.configuration.wheelVolumeStep : 5
    readonly property string cfgMiddleClickAction: Plasmoid.configuration.middleClickAction || "mute"

    readonly property int cfgPopupWidth: Plasmoid.configuration.popupWidth !== undefined ? Plasmoid.configuration.popupWidth : 396
    readonly property int cfgSliderHeight: Plasmoid.configuration.sliderHeight !== undefined ? Plasmoid.configuration.sliderHeight : 32
    readonly property int cfgModuleRadius: Plasmoid.configuration.moduleRadius !== undefined ? Plasmoid.configuration.moduleRadius : 17
    readonly property real cfgModuleOpacity: (Plasmoid.configuration.moduleOpacity !== undefined ? Plasmoid.configuration.moduleOpacity : 5) / 100.0
    readonly property real cfgActiveFillOpacity: (Plasmoid.configuration.activeFillOpacity !== undefined ? Plasmoid.configuration.activeFillOpacity : 19) / 100.0

    readonly property bool cfgShowBluetooth: Plasmoid.configuration.showBluetooth !== false
    readonly property bool cfgShowNightLight: Plasmoid.configuration.showNightLight !== false
    readonly property bool cfgShowPower: Plasmoid.configuration.showPower !== false
    readonly property bool cfgShowBatteryPercent: Plasmoid.configuration.showBatteryPercent !== false
    readonly property bool cfgShowFocus: Plasmoid.configuration.showFocus !== false
    readonly property bool cfgShowDisplaySlider: Plasmoid.configuration.showDisplaySlider !== false
    readonly property bool cfgShowSoundSlider: Plasmoid.configuration.showSoundSlider !== false
    readonly property bool cfgShowNotifications: Plasmoid.configuration.showNotifications !== false
    readonly property bool cfgShowClipboard: Plasmoid.configuration.showClipboard !== false
    readonly property bool cfgShowClipboardImages: Plasmoid.configuration.showClipboardImages !== false
    readonly property bool cfgShowApps: Plasmoid.configuration.showApps !== false
    readonly property bool cfgShowRecord: Plasmoid.configuration.showRecord !== false
    readonly property string cfgRecordMode: Plasmoid.configuration.recordMode || "region"
    readonly property string recordModeLabel: {
        if (cfgRecordMode === "screen") return "Screen";
        if (cfgRecordMode === "window") return "Window";
        return "Region";
    }
    readonly property bool cfgShowToasts: Plasmoid.configuration.showToasts !== false
    readonly property int cfgToastTimeoutSec: Plasmoid.configuration.toastTimeoutSec !== undefined ? Plasmoid.configuration.toastTimeoutSec : 5

    // Navigation state: "home" | "audio" | "bt" | "power" | "notif" | "clip" | "apps" | "app-menu"
    property string currentView: "home"
    property string viewTransitionFrom: ""
    property int viewTransitionDir: 1

    function viewDepth(viewName) {
        if (viewName === "home") return 0;
        if (viewName === "app-menu") return 2;
        return 1;
    }

    function viewGroup(viewName) {
        if (viewName === "apps" || viewName === "app-menu") return "tray";
        return viewName;
    }

    function navigateTo(viewName) {
        if (root.currentView === viewName) return;
        const oldView = root.currentView;
        if (root.viewGroup(oldView) === root.viewGroup(viewName)) {
            root.currentView = viewName;
            return;
        }
        root.viewTransitionDir = root.viewDepth(viewName) >= root.viewDepth(oldView) ? 1 : -1;
        root.viewTransitionFrom = oldView;
        root.currentView = viewName;
        viewTransitionTimer.restart();
    }

    property string btBusyAddress: ""
    property string btErrorAddress: ""
    property string btErrorText: ""
    property int toastLayoutTick: 0
    property int notifTimeTick: 0
    property int toastInstanceToken: 0
    property bool isToastOwner: false

    // Native KDE StatusNotifierItem recording monitor (Spectacle, OBS, etc.)
    property string recordingSniRaw: ""
    property string recordingService: ""
    property string recordingPath: ""
    property string recordingLabel: "Recording"
    property double recordingStartedMs: 0
    property int recordingElapsedSec: 0
    readonly property bool recordingActive: recordingService.length > 0 && recordingPath.length > 0

    readonly property var toastOwnerCallback: function() {
        if (!root.cfgShowToasts || root.toastInstanceToken <= 0) {
            root.isToastOwner = false;
            return;
        }
        root.isToastOwner = ToastOwner.claim(root.toastInstanceToken, root.toastOwnerCallback);
    }

    function syncToastOwnership() {
        if (root.toastInstanceToken <= 0) {
            root.toastInstanceToken = ToastOwner.nextToken();
        }
        if (root.cfgShowToasts) {
            root.isToastOwner = ToastOwner.claim(root.toastInstanceToken, root.toastOwnerCallback);
        } else {
            root.isToastOwner = false;
            ToastOwner.release(root.toastInstanceToken, root.toastOwnerCallback);
        }
    }

    function clearRecordingState() {
        root.recordingSniRaw = "";
        root.recordingService = "";
        root.recordingPath = "";
        root.recordingLabel = "Recording";
        root.recordingStartedMs = 0;
        root.recordingElapsedSec = 0;
    }

    function formatRecordingDuration(sec) {
        const total = Math.max(0, Math.floor(sec));
        const h = Math.floor(total / 3600);
        const m = Math.floor((total % 3600) / 60);
        const s = total % 60;
        const mm = (m < 10 ? "0" : "") + m;
        const ss = (s < 10 ? "0" : "") + s;
        return h > 0 ? (h + ":" + mm + ":" + ss) : (mm + ":" + ss);
    }

    function probeRecordingItem(rawItem) {
        const raw = String(rawItem || "").trim();
        if (!raw) return;
        const slash = raw.indexOf("/");
        const svc = slash > 0 ? raw.slice(0, slash) : raw;
        const pth = slash > 0 ? raw.slice(slash) : "/StatusNotifierItem";
        if (!svc) return;

        const idReply = DBus.SessionBus.asyncCall({
            service: svc,
            path: pth,
            iface: "org.freedesktop.DBus.Properties",
            member: "Get",
            signature: "(ss)",
            arguments: ["org.kde.StatusNotifierItem", "Id"]
        });
        idReply.finished.connect(function() {
            if (idReply.error.isValid) return;
            const itemId = String(idReply.value || "").toLowerCase();
            if (itemId.indexOf("spectacle") !== -1) {
                root.recordingSniRaw = raw;
                root.recordingService = svc;
                root.recordingPath = pth;
                root.recordingLabel = "Spectacle";
                if (root.recordingStartedMs <= 0) {
                    root.recordingStartedMs = Date.now();
                    root.recordingElapsedSec = 0;
                }
                return;
            }
            const iconReply = DBus.SessionBus.asyncCall({
                service: svc,
                path: pth,
                iface: "org.freedesktop.DBus.Properties",
                member: "Get",
                signature: "(ss)",
                arguments: ["org.kde.StatusNotifierItem", "IconName"]
            });
            iconReply.finished.connect(function() {
                if (iconReply.error.isValid) return;
                const iconName = String(iconReply.value || "").toLowerCase();
                if (iconName.indexOf("media-record") !== -1 || iconName.indexOf("recording") !== -1) {
                    root.recordingSniRaw = raw;
                    root.recordingService = svc;
                    root.recordingPath = pth;
                    root.recordingLabel = "Recording";
                    if (root.recordingStartedMs <= 0) {
                        root.recordingStartedMs = Date.now();
                        root.recordingElapsedSec = 0;
                    }
                }
            });
        });
    }

    function scanRecordingItems() {
        const reply = DBus.SessionBus.asyncCall({
            service: "org.kde.StatusNotifierWatcher",
            path: "/StatusNotifierWatcher",
            iface: "org.freedesktop.DBus.Properties",
            member: "Get",
            signature: "(ss)",
            arguments: ["org.kde.StatusNotifierWatcher", "RegisteredStatusNotifierItems"]
        });
        reply.finished.connect(function() {
            if (reply.error.isValid) return;
            const items = reply.value || [];
            for (let i = 0; i < items.length; i++) {
                root.probeRecordingItem(items[i]);
            }
        });
    }

    function stopRecording() {
        if (!root.recordingActive) return;
        const svc = root.recordingService;
        const pth = root.recordingPath;
        const reply = DBus.SessionBus.asyncCall({
            service: svc,
            path: pth,
            iface: "org.kde.StatusNotifierItem",
            member: "Activate",
            signature: "(ii)",
            arguments: [0, 0]
        });
        reply.finished.connect(function() {
            if (reply.error.isValid) {
                root.clearRecordingState();
            }
        });
    }

    DBus.SignalWatcher {
        id: sniWatcher
        busType: DBus.BusType.Session
        service: "org.kde.StatusNotifierWatcher"
        path: "/StatusNotifierWatcher"
        iface: "org.kde.StatusNotifierWatcher"

        signal dbusStatusNotifierItemRegistered(string item)
        signal dbusStatusNotifierItemUnregistered(string item)
        signal dbusStatusNotifierHostRegistered()
        signal dbusStatusNotifierHostUnregistered()

        onDbusStatusNotifierItemRegistered: (item) => root.probeRecordingItem(item)
        onDbusStatusNotifierItemUnregistered: (item) => {
            if (String(item || "") === root.recordingSniRaw) {
                root.clearRecordingState();
            }
        }
    }

    Timer {
        id: recordingElapsedTimer
        interval: 1000
        repeat: true
        running: root.recordingActive
        onTriggered: {
            if (root.recordingStartedMs > 0) {
                root.recordingElapsedSec = Math.max(0, Math.floor((Date.now() - root.recordingStartedMs) / 1000));
            }
        }
    }

    onCfgShowToastsChanged: root.syncToastOwnership()

    Component.onCompleted: {
        root.syncToastOwnership();
        root.scanRecordingItems();
    }

    Component.onDestruction: {
        if (root.toastInstanceToken > 0) {
            ToastOwner.release(root.toastInstanceToken, root.toastOwnerCallback);
        }
    }

    Timer {
        id: notifTimeRefreshTimer
        interval: 60000
        repeat: true
        running: root.expanded && root.currentView === "notif" && notifModel.count > 0
        onTriggered: root.notifTimeTick++
    }

    // System Inter typography
    readonly property string uiFont: "Inter"
    readonly property string regularUiFont: "Inter"

    // =========================================================================
    // Native KDE Backends
    // =========================================================================
    readonly property int paNormalVolume: 65536
    readonly property int paMaxVolume: audioConfig.raiseMaximumVolume
        ? Math.round(paNormalVolume * 1.5)
        : paNormalVolume

    PulseAudio.GlobalConfig {
        id: audioConfig
    }

    PulseAudio.PulseObjectFilterModel {
        id: sinkModel
        filterOutInactiveDevices: true
        sourceModel: PulseAudio.SinkModel {}
    }

    PulseAudio.PulseObjectFilterModel {
        id: sourceModel
        filterOutInactiveDevices: true
        sourceModel: PulseAudio.SourceModel {}
    }

    PulseAudio.PulseObjectFilterModel {
        id: sinkInputModel
        filters: [{ role: "VirtualStream", value: false }]
        sourceModel: PulseAudio.SinkInputModel {}
    }

    Brightness.ScreenBrightnessControl {
        id: screenBrightness
    }

    DBus.Properties {
        id: nightLightProps
        busType: DBus.BusType.Session
        service: "org.kde.KWin"
        path: "/org/kde/KWin/NightLight"
        iface: "org.kde.KWin.NightLight"
    }

    BatteryMonitor.PowerProfilesControl {
        id: powerProfiles
    }

    BatteryControl.BatteryControlModel {
        id: batteryModel
    }

    BatteryMonitor.InhibitionControl {
        id: inhibitionControl
    }

    property double dndNowMs: Date.now()

    NotificationManager.Settings {
        id: notifSettings
        live: true
        onSettingsChanged: root.dndNowMs = Date.now()
    }

    Timer {
        id: dndExpiryTimer
        repeat: false
        running: root.manualDndActive
        interval: {
            if (!root.manualDndActive) return 60000;
            const remaining = root.dndUntilMs - root.dndNowMs;
            return Math.max(500, Math.min(2147483000, Math.ceil(remaining + 250)));
        }
        onTriggered: root.dndNowMs = Date.now()
    }

    NotificationManager.Notifications {
        id: notifModel
        showExpired: true
        showDismissed: false
        showJobs: true
        showNotifications: true
        sortMode: NotificationManager.Notifications.SortByDate
        groupMode: NotificationManager.Notifications.GroupDisabled
    }

    NotificationManager.Notifications {
        id: popupModel
        limit: 3
        showExpired: false
        showDismissed: false
        showJobs: false
        showNotifications: true
        sortMode: NotificationManager.Notifications.SortByDate
        groupMode: NotificationManager.Notifications.GroupDisabled
    }

    TaskManager.TasksModel {
        id: tasksModel
        groupMode: TaskManager.TasksModel.GroupDisabled
        filterByVirtualDesktop: false
        filterByActivity: false
        filterByScreen: false
    }

    function cleanNotifText(raw) {
        if (!raw) return "";
        let s = String(raw);
        s = s.replace(/<\?xml[\s\S]*?\?>/gi, "");
        s = s.replace(/<br\s*\/?>/gi, "\n");
        s = s.replace(/<\/(p|div|li)>/gi, "\n");
        s = s.replace(/<[^>]+>/g, "");
        s = s.replace(/&nbsp;/gi, " ")
             .replace(/&lt;/gi, "<")
             .replace(/&gt;/gi, ">")
             .replace(/&quot;/gi, "\"")
             .replace(/&apos;|&#39;|&#x27;/gi, "'")
             .replace(/&#(\d+);/g, function(_, code) { return String.fromCharCode(parseInt(code, 10)); })
             .replace(/&#x([0-9a-fA-F]+);/g, function(_, hex) { return String.fromCharCode(parseInt(hex, 16)); })
             .replace(/&amp;/gi, "&");
        s = s.replace(/[ \t]+\n/g, "\n").replace(/\n{3,}/g, "\n\n").trim();
        return s;
    }

    function focusRunningApp(desktopEntry, appName) {
        const targetDesktop = (desktopEntry || "").toLowerCase().replace(/\.desktop$/, "").trim();
        const targetApp = (appName || "").toLowerCase().trim();
        if (!targetDesktop && !targetApp) return false;
        const n = tasksModel.count;
        let exactNameIdx = null;
        let partialNameIdx = null;
        for (let i = 0; i < n; i++) {
            const idx = tasksModel.index(i, 0);
            const isWin = tasksModel.data(idx, TaskManager.AbstractTasksModel.IsWindow);
            if (!isWin) continue;
            const winAppId = String(tasksModel.data(idx, TaskManager.AbstractTasksModel.AppId) || "")
                .toLowerCase().replace(/\.desktop$/, "").trim();
            const winAppName = String(tasksModel.data(idx, TaskManager.AbstractTasksModel.AppName) || "")
                .toLowerCase().trim();
            if (targetDesktop && winAppId && (winAppId === targetDesktop || winAppId.endsWith("." + targetDesktop))) {
                tasksModel.requestActivate(idx);
                return true;
            }
            if (!exactNameIdx && targetApp && (winAppName === targetApp || winAppId === targetApp)) {
                exactNameIdx = idx;
            } else if (!partialNameIdx && targetApp.length >= 4 && winAppName.indexOf(targetApp) !== -1) {
                partialNameIdx = idx;
            }
        }
        const chosen = exactNameIdx || partialNameIdx;
        if (chosen) {
            tasksModel.requestActivate(chosen);
            return true;
        }
        return false;
    }

    function extractImageUrl(urls) {
        if (!urls || urls.length === 0) return "";
        for (let i = 0; i < urls.length; i++) {
            const u = String(urls[i] || "");
            if (/\.(png|jpe?g|webp|gif|bmp|avif|tiff?)(\?.*)?$/i.test(u)) {
                return u;
            }
        }
        return "";
    }

    function latestClipboardImageUrl(_tick) {
        if (!clipTopDelegate || clipTopDelegate.items.count <= 0) return "";
        const entry = clipTopDelegate.items.get(0);
        if (!entry || !entry.model) return "";
        if (entry.model.type !== 4) return "";
        return entry.model.decoration ? String(entry.model.decoration) : "";
    }

    function resolveToastIcon(itemModel) {
        const raw = String(itemModel.iconName || itemModel.applicationIconName || "notifications").trim();
        const app = String(itemModel.applicationName || "").toLowerCase();
        const body = String(itemModel.body || "").toLowerCase();
        const sum = String(itemModel.summary || "").toLowerCase();
        if (raw === "applications-internet"
                || raw === "preferences-system-network"
                || app.indexOf("network management") !== -1) {
            if (body.indexOf("deactivated") !== -1
                    || body.indexOf("disconnected") !== -1
                    || body.indexOf("failed") !== -1) {
                return "network-wireless-disconnected";
            }
            if (sum === "lo" || body.indexOf("wired") !== -1 || body.indexOf("ethernet") !== -1) {
                return "network-wired-symbolic";
            }
            return "network-wireless-symbolic";
        }
        if (raw === "preferences-system-bluetooth" || app.indexOf("bluetooth") !== -1) {
            return "bluetooth-active-symbolic";
        }
        if (raw === "preferences-system-power-management" || raw === "battery-charging-low") {
            return (body.indexOf("low") !== -1 || body.indexOf("critical") !== -1)
                ? "battery-symbolic"
                : "quickopen";
        }
        if (raw === "preferences-desktop-thunderbolt") {
            return "thunderbolt-symbolic";
        }
        if (raw === "kwalletmanager") {
            return "lock-symbolic";
        }
        if (raw === "preferences-system-linux") {
            return "dialog-warning-symbolic";
        }
        return raw || "notifications";
    }

    function resolveToastIconSource(itemModel) {
        const namedIcon = resolveToastIcon(itemModel);
        // Notifications with only an image hint (avatars, Chromium/Electron
        // notification icons) have no iconName role. Reuse that image as the
        // header icon instead of showing it as a large content preview.
        if (namedIcon === "notifications" && itemModel.image) {
            return itemModel.image;
        }
        return namedIcon;
    }

    function resolveModelIndex(modelObj, fallbackRow, persistentIdx) {
        if (!modelObj) return null;
        if (persistentIdx && persistentIdx.valid) {
            return persistentIdx;
        }
        if (fallbackRow >= 0 && fallbackRow < modelObj.count) {
            return modelObj.index(fallbackRow, 0);
        }
        return null;
    }

    function activateNotification(modelObj, rowIdx, win, itemModel, persistentIdx) {
        const idx = root.resolveModelIndex(modelObj, rowIdx, persistentIdx);
        if (!idx) return;
        if (win) {
            modelObj.window = win;
        }
        const desktopEntry = itemModel.desktopEntry || "";
        const appName = itemModel.applicationName || "";
        const urls = itemModel.urls || [];
        const hasDefault = itemModel.hasDefaultAction === true;

        if (hasDefault) {
            modelObj.invokeDefaultAction(idx, NotificationManager.Notifications.Close);
            root.focusRunningApp(desktopEntry, appName);
        } else if (urls.length > 0) {
            Qt.openUrlExternally(urls[0]);
            modelObj.close(idx);
        } else if (root.focusRunningApp(desktopEntry, appName)) {
            modelObj.close(idx);
        } else {
            modelObj.expire(idx);
        }
    }

    readonly property int toastPopupPos: notifSettings.popupPosition !== undefined
        ? notifSettings.popupPosition
        : NotificationManager.Settings.TopRight
    readonly property bool toastAtBottom: toastPopupPos === NotificationManager.Settings.BottomLeft
        || toastPopupPos === NotificationManager.Settings.BottomCenter
        || toastPopupPos === NotificationManager.Settings.BottomRight
        || (toastPopupPos === NotificationManager.Settings.CloseToWidget
            && Plasmoid.location === PlasmaCore.Types.BottomEdge)
    readonly property string toastHorizontalAlign: {
        if (toastPopupPos === NotificationManager.Settings.TopLeft
                || toastPopupPos === NotificationManager.Settings.BottomLeft) {
            return "left";
        }
        if (toastPopupPos === NotificationManager.Settings.TopCenter
                || toastPopupPos === NotificationManager.Settings.BottomCenter) {
            return "center";
        }
        return "right";
    }

    function toastStackOffset(idx, _tick) {
        let y = 10;
        for (let i = 0; i < idx; i++) {
            const win = toastInstantiator.objectAt(i);
            if (win && win.visible) {
                y += win.height + 10;
            }
        }
        return y;
    }

    // Native KDE Plasma glass notification toasts (follows KDE popupPosition, non-focus-stealing)
    Instantiator {
        id: toastInstantiator
        active: root.cfgShowToasts && root.isToastOwner
        model: popupModel
        onObjectAdded: root.toastLayoutTick++
        onObjectRemoved: root.toastLayoutTick++

        delegate: PlasmaCore.Window {
            id: toastWin
            required property int index
            required property var model

            property bool ready: false
            property bool actionHovered: false
            property var persistentIdx: null
            readonly property bool isCritical: model.urgency === NotificationManager.Notifications.CriticalUrgency
            readonly property bool allowedByDnd: !root.dndActive
                || (isCritical && notifSettings.criticalPopupsInDoNotDisturbMode)

            visible: ready && root.cfgShowToasts && root.isToastOwner && allowedByDnd && width > 0 && height > 0
            backgroundHints: PlasmaCore.Window.StandardBackground
            flags: Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus

            readonly property int targetWidth: Math.ceil(toastContent.implicitWidth + leftPadding + rightPadding)
            readonly property int targetHeight: Math.max(72, Math.ceil(toastContent.implicitHeight + topPadding + bottomPadding))

            width: targetWidth
            height: targetHeight

            LayerShell.Window.layer: LayerShell.Window.LayerTop
            LayerShell.Window.anchors: (root.toastAtBottom ? LayerShell.Window.AnchorBottom : LayerShell.Window.AnchorTop)
                | (root.toastHorizontalAlign === "left"
                    ? LayerShell.Window.AnchorLeft
                    : (root.toastHorizontalAlign === "right" ? LayerShell.Window.AnchorRight : 0))
            LayerShell.Window.exclusionZone: 0
            LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
            LayerShell.Window.activateOnShow: false
            LayerShell.Window.wantsToBeOnActiveScreen: true
            LayerShell.Window.scope: "notification"
            LayerShell.Window.margins.left: root.toastHorizontalAlign === "left" ? 12 : 0
            LayerShell.Window.margins.right: root.toastHorizontalAlign === "right" ? 12 : 0
            LayerShell.Window.margins.top: root.toastAtBottom ? 0 : root.toastStackOffset(index, root.toastLayoutTick)
            LayerShell.Window.margins.bottom: root.toastAtBottom ? root.toastStackOffset(index, root.toastLayoutTick) : 0

            onHeightChanged: root.toastLayoutTick++
            onVisibleChanged: root.toastLayoutTick++
            Component.onCompleted: {
                if (index >= 0 && index < popupModel.count) {
                    toastWin.persistentIdx = popupModel.makePersistentModelIndex(popupModel.index(index, 0));
                }
                Qt.callLater(function() {
                    if (toastWin) {
                        toastWin.ready = true;
                        root.toastLayoutTick++;
                    }
                });
            }

            Timer {
                id: toastExpireTimer
                interval: (model.timeout > 0) ? model.timeout : (root.cfgToastTimeoutSec * 1000)
                repeat: false
                running: toastWin.visible
                    && !toastHover.hovered
                    && !toastDrag.active
                    && !toastWin.isCritical
                    && model.timeout !== 0
                onTriggered: {
                    const idx = root.resolveModelIndex(popupModel, toastWin.index, toastWin.persistentIdx);
                    if (idx) {
                        popupModel.expire(idx);
                    }
                }
            }

            mainItem: Item {
                id: toastContent

                readonly property string appLabel: model.applicationName || "Notification"
                readonly property string summaryText: root.cleanNotifText(model.summary)
                readonly property string bodyText: root.cleanNotifText(model.body)
                readonly property bool duplicateSummary: summaryText.length > 0
                    && summaryText.toLowerCase() === appLabel.toLowerCase()
                readonly property bool hasVisibleAppLabel: !duplicateSummary && appLabel.length > 0
                readonly property bool hasActions: (model.actionNames || []).length > 0
                readonly property int toastDurationMs: model.timeout > 0
                    ? model.timeout
                    : Math.max(0, root.cfgToastTimeoutSec * 1000)
                readonly property bool timedToast: !toastWin.isCritical
                    && model.timeout !== 0
                    && toastDurationMs > 0
                property real timeoutProgress: 1.0

                TextMetrics {
                    id: appLabelMetrics
                    font.family: root.uiFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    text: toastContent.hasVisibleAppLabel ? toastContent.appLabel : ""
                }

                TextMetrics {
                    id: summaryMetrics
                    font.family: root.uiFont
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    text: toastContent.summaryText
                }

                TextMetrics {
                    id: bodyMetrics
                    font.family: root.regularUiFont
                    font.pixelSize: 13
                    text: toastContent.bodyText.replace(/\n/g, " ")
                }

                readonly property real naturalTextWidth: Math.ceil(Math.max(
                    summaryText.length > 0 ? summaryMetrics.advanceWidth : 0,
                    bodyText.length > 0 ? bodyMetrics.advanceWidth : 0,
                    hasVisibleAppLabel ? appLabelMetrics.advanceWidth : 0
                ))
                readonly property real compactWidth: {
                    const chrome = 24 + 42 + 24 + 28;
                    let w = chrome + Math.max(0, naturalTextWidth);
                    if (hasActions) w = Math.max(w, 340);
                    if (previewUrl.length > 0) w = Math.max(w, 400);
                    return Math.max(300, Math.min(400, w));
                }

                implicitWidth: compactWidth
                implicitHeight: toastCol.implicitHeight + 24

                readonly property string urlImageSource: root.extractImageUrl(model.urls)
                readonly property bool isClipboardScreenshot: urlImageSource.length === 0
                    && ((model.desktopEntry || "").toLowerCase().indexOf("spectacle") !== -1
                        || appLabel.toLowerCase() === "spectacle")
                    && bodyText.toLowerCase().indexOf("clipboard") !== -1
                property string snappedClipboardUrl: ""

                function captureClipboardPreviewOnce() {
                    if (!isClipboardScreenshot || snappedClipboardUrl.length > 0) return;
                    const url = root.latestClipboardImageUrl(root.clipboardTick);
                    if (url.length > 0) {
                        snappedClipboardUrl = url;
                    }
                }

                Component.onCompleted: captureClipboardPreviewOnce()

                Connections {
                    target: root
                    enabled: toastContent.isClipboardScreenshot && toastContent.snappedClipboardUrl.length === 0
                    function onClipboardTickChanged() {
                        toastContent.captureClipboardPreviewOnce();
                    }
                }

                readonly property string previewUrl: urlImageSource.length > 0
                    ? urlImageSource
                    : snappedClipboardUrl
                readonly property var dragUriList: {
                    const out = [];
                    const urls = model.urls || [];
                    for (let i = 0; i < urls.length; i++) {
                        const u = String(urls[i] || "").trim();
                        if (u.length > 0) out.push(u);
                    }
                    if (out.length === 0 && previewUrl.length > 0) {
                        out.push(previewUrl);
                    }
                    return out;
                }
                property url dragThumb: ""

                Drag.active: toastDrag.active
                Drag.dragType: Drag.Automatic
                Drag.supportedActions: Qt.CopyAction
                Drag.imageSource: dragThumb
                Drag.mimeData: ({
                    "text/uri-list": toastContent.dragUriList
                })

                HoverHandler {
                    id: toastHover
                    cursorShape: toastDrag.active
                        ? Qt.ClosedHandCursor
                        : (toastContent.dragUriList.length > 0
                            ? Qt.OpenHandCursor
                            : ((model.hasDefaultAction
                                || (model.desktopEntry || "").length > 0
                                || (model.applicationName || "").length > 0)
                                ? Qt.PointingHandCursor : Qt.ArrowCursor))
                }

                DragHandler {
                    id: toastDrag
                    enabled: toastContent.dragUriList.length > 0 && !toastCloseHover.hovered && !toastWin.actionHovered
                    target: null
                }

                TapHandler {
                    id: toastTap
                    enabled: !toastCloseHover.hovered && !toastWin.actionHovered
                    onTapped: {
                        root.activateNotification(popupModel, toastWin.index, toastWin, toastWin.model, toastWin.persistentIdx);
                    }
                }

                ColumnLayout {
                    id: toastCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    anchors.topMargin: 12
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        // App icon in dark translucent circle
                        Rectangle {
                            Layout.preferredWidth: 42
                            Layout.preferredHeight: 42
                            Layout.alignment: Qt.AlignTop
                            radius: 21
                            color: Qt.rgba(1, 1, 1, 0.09)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.14)

                            Kirigami.Icon {
                                readonly property var resolvedIconSource: root.resolveToastIconSource(toastWin.model)
                                readonly property bool namedIcon: typeof resolvedIconSource === "string"
                                anchors.centerIn: parent
                                width: 24
                                height: 24
                                roundToIconSize: false
                                smooth: true
                                source: resolvedIconSource
                                fallback: "notifications"
                                isMask: namedIcon && (resolvedIconSource.indexOf("-symbolic") !== -1
                                    || resolvedIconSource === "notifications"
                                    || resolvedIconSource === "network-wireless-disconnected"
                                    || resolvedIconSource === "quickopen")
                                color: "#ffffff"
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 4

                            Text {
                                visible: toastContent.hasVisibleAppLabel
                                Layout.fillWidth: true
                                text: toastContent.appLabel
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: root.uiFont
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Qt.rgba(1, 1, 1, 0.60)
                            }

                            Text {
                                visible: toastContent.summaryText.length > 0
                                Layout.fillWidth: true
                                text: toastContent.summaryText
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: root.uiFont
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                color: "#ffffff"
                            }

                            Text {
                                visible: toastContent.bodyText.length > 0
                                Layout.fillWidth: true
                                text: toastContent.bodyText
                                textFormat: Text.PlainText
                                wrapMode: Text.WordWrap
                                maximumLineCount: 4
                                elide: Text.ElideRight
                                font.family: root.regularUiFont
                                font.pixelSize: 13
                                color: Qt.rgba(1, 1, 1, 0.80)
                            }
                        }

                        // Circular dismiss button
                        Item {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            Layout.alignment: Qt.AlignVCenter
                            z: 2

                            Rectangle {
                                anchors.fill: parent
                                radius: 14
                                color: toastCloseHover.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.06)
                                border.width: 1
                                border.color: toastCloseHover.hovered ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.10)
                            }

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 13
                                height: 13
                                roundToIconSize: false
                                source: "window-close-symbolic"
                                isMask: true
                                color: toastCloseHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.76)
                            }

                            HoverHandler { id: toastCloseHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    mouse.accepted = true;
                                    const idx = root.resolveModelIndex(popupModel, toastWin.index, toastWin.persistentIdx);
                                    if (idx) {
                                        popupModel.close(idx);
                                    }
                                }
                            }
                        }
                    }

                    // Rounded image preview for saved files (model.urls) or clipboard screenshots.
                    // Notification image hints are icons/avatars and stay in the header instead.
                    Loader {
                        id: toastPreviewLoader
                        active: toastContent.previewUrl.length > 0
                        visible: active
                        Layout.fillWidth: true
                        Layout.preferredHeight: active ? 212 : 0
                        sourceComponent: toastUrlPreviewComp

                        Component {
                            id: toastUrlPreviewComp
                            Item {
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 11
                                    color: Qt.rgba(0, 0, 0, 0.28)
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.12)
                                }

                                Image {
                                    id: toastUrlImg
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    visible: false
                                    cache: false
                                    asynchronous: true
                                    smooth: true
                                    fillMode: (implicitWidth > 0 && implicitHeight > 0
                                        && (implicitWidth / implicitHeight > 3.2 || implicitHeight / implicitWidth > 2.0))
                                        ? Image.PreserveAspectFit
                                        : Image.PreserveAspectCrop
                                    sourceSize.width: 800
                                    source: toastContent.previewUrl
                                }

                                Rectangle {
                                    id: toastUrlMask
                                    anchors.fill: toastUrlImg
                                    radius: 10
                                    visible: false
                                    layer.enabled: true
                                }

                                MultiEffect {
                                    id: toastUrlVisual
                                    anchors.fill: toastUrlImg
                                    source: toastUrlImg
                                    maskEnabled: true
                                    maskSource: toastUrlMask
                                    visible: toastUrlImg.status === Image.Ready
                                    onVisibleChanged: {
                                        if (visible) {
                                            Qt.callLater(function() {
                                                if (toastUrlVisual && toastUrlVisual.visible && toastUrlVisual.width > 0 && toastUrlVisual.height > 0) {
                                                    toastUrlVisual.grabToImage(function(res) {
                                                        if (toastContent && res && res.url) {
                                                            toastContent.dragThumb = res.url;
                                                        }
                                                    }, Qt.size(160, 90));
                                                }
                                            });
                                        }
                                    }
                                }
                            }
                        }

                    }

                    // Action buttons (dark translucent pills, only when notification defines actions)
                    RowLayout {
                        visible: toastContent.hasActions
                        Layout.fillWidth: true
                        Layout.leftMargin: toastPreviewLoader.active ? 0 : 54
                        spacing: 8

                        Repeater {
                            model: Math.min(3, (toastWin.model.actionNames || []).length)
                            delegate: Item {
                                required property int index
                                readonly property string actId: (toastWin.model.actionNames || [])[index] || ""
                                readonly property string actLabel: (toastWin.model.actionLabels || [])[index] || actId

                                Layout.fillWidth: true
                                implicitHeight: 34

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 10
                                    color: actHover.hovered
                                        ? Qt.rgba(1, 1, 1, Math.min(0.36, root.cfgActiveFillOpacity + 0.04))
                                        : Qt.rgba(1, 1, 1, Math.max(0.11, root.cfgActiveFillOpacity * 0.75))
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, Math.min(0.38, root.cfgActiveFillOpacity + 0.10))
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: actLabel
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.family: root.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: "#ffffff"
                                }

                                HoverHandler {
                                    id: actHover
                                    onHoveredChanged: toastWin.actionHovered = hovered
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        mouse.accepted = true;
                                        const idx = root.resolveModelIndex(popupModel, toastWin.index, toastWin.persistentIdx);
                                        if (idx) {
                                            popupModel.window = toastWin;
                                            popupModel.invokeAction(
                                                idx,
                                                actId,
                                                NotificationManager.Notifications.Close
                                            );
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Subtle timeout progress line
                Rectangle {
                    id: toastProgressTrack
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    anchors.bottomMargin: 3
                    height: 2
                    radius: 1
                    visible: toastContent.timedToast && toastWin.visible
                    color: Qt.rgba(1, 1, 1, 0.08)

                    Rectangle {
                        height: parent.height
                        width: Math.max(0, parent.width * toastContent.timeoutProgress)
                        radius: 1
                        color: Qt.rgba(1, 1, 1, 0.42)
                    }
                }

                NumberAnimation {
                    id: toastProgressAnim
                    target: toastContent
                    property: "timeoutProgress"
                    from: 1.0
                    to: 0.0
                    duration: Math.max(1, toastContent.toastDurationMs)
                    running: toastWin.visible
                        && !toastHover.hovered
                        && !toastDrag.active
                        && toastContent.timedToast
                }
            }
        }
    }

    property int clipboardTick: 0

    ClipboardPrivate.HistoryModel {
        id: clipboardModel
        onRowsInserted: root.clipboardTick++
        onModelReset: root.clipboardTick++
        onDataChanged: root.clipboardTick++
        onCountChanged: root.clipboardTick++
    }

    DelegateModel {
        id: clipTopDelegate
        model: clipboardModel
    }

    // =========================================================================
    // Derived State Helpers
    // =========================================================================
    readonly property var activeSink: PulseAudio.PreferredDevice.sink
    readonly property var activeSource: PulseAudio.PreferredDevice.source

    readonly property int masterVolumePercent: {
        if (!activeSink) return 0;
        return Math.round((activeSink.volume / paNormalVolume) * 100);
    }

    readonly property bool masterMuted: activeSink ? activeSink.muted : false

    readonly property int micVolumePercent: {
        if (!activeSource) return 0;
        return Math.round((activeSource.volume / paNormalVolume) * 100);
    }

    readonly property bool micMuted: activeSource ? activeSource.muted : false

    Timer {
        id: btBusyTimeout
        repeat: false
        interval: 15000
        running: root.btBusyAddress.length > 0
        onTriggered: {
            root.btErrorAddress = root.btBusyAddress;
            root.btErrorText = "Connection timed out";
            root.btBusyAddress = "";
        }
    }

    readonly property bool btAvailable: Boolean(BluezQt.Manager.adapters && BluezQt.Manager.adapters.length > 0)
    readonly property bool btActive: btAvailable && BluezQt.Manager.bluetoothOperational

    readonly property string btSubtext: {
        if (!btAvailable) return "Unavailable";
        if (!btActive) return "Off";
        const connected = BluezQt.Manager.connectedDevices;
        if (connected && connected.length === 1 && connected[0]) {
            return connected[0].name || "Connected";
        }
        if (connected && connected.length > 1) {
            return connected.length + " connected";
        }
        return "On";
    }

    readonly property double dndUntilMs: {
        const until = notifSettings.notificationsInhibitedUntil;
        if (!until) return 0;
        const ms = until.valueOf();
        return isNaN(ms) ? 0 : ms;
    }
    readonly property bool manualDndActive: dndUntilMs > root.dndNowMs
    readonly property bool appDndActive: notifSettings.notificationsInhibitedByApplication === true
    readonly property bool fullscreenDndActive: notifSettings.inhibitNotificationsWhenFullscreen === true
        && notifSettings.fullscreenFocused === true
    readonly property bool mirroredDndActive: notifSettings.inhibitNotificationsWhenScreensMirrored === true
        && notifSettings.screensMirrored === true
    readonly property bool dndActive: manualDndActive || appDndActive || fullscreenDndActive || mirroredDndActive
    readonly property string dndSubtext: {
        if (manualDndActive) return "DND On";
        if (appDndActive) return "Silenced";
        if (fullscreenDndActive) return "Fullscreen";
        if (mirroredDndActive) return "Mirrored";
        return "DND Off";
    }

    readonly property bool nightAvailable: Boolean(nightLightProps.properties && nightLightProps.properties.available === true)
    readonly property bool nightEnabled: Boolean(nightLightProps.properties && nightLightProps.properties.enabled === true)
    readonly property bool nightRunning: Boolean(nightLightProps.properties && nightLightProps.properties.running === true)
    readonly property bool nightInhibited: Brightness.NightLightInhibitor.inhibited
        || Boolean(nightLightProps.properties && nightLightProps.properties.inhibited === true)
    readonly property bool nightActive: nightAvailable && nightEnabled && nightRunning && !nightInhibited
    readonly property string nightSubtext: {
        if (!nightAvailable) return "Unavailable";
        if (!nightEnabled) return "Off";
        if (nightInhibited) return "Paused";
        if (nightRunning) return "Active";
        return "Scheduled";
    }

    function toggleNightLight() {
        if (!root.nightAvailable || !root.nightEnabled) {
            root.expanded = false;
            KCM.KCMLauncher.openSystemSettings("kcm_nightlight");
            return;
        }
        Brightness.NightLightInhibitor.toggleInhibition();
    }

    readonly property string powerProfileLabel: {
        const p = powerProfiles.activeProfile || "";
        if (p === "power-saver") return "Power Saver";
        if (p === "performance") return "Performance";
        if (p === "balanced") return "Balanced";
        return batteryModel.hasBatteries ? (batteryModel.percent + "%") : "Standard";
    }

    readonly property string powerSubtext: {
        const base = powerProfileLabel;
        if (root.cfgShowBatteryPercent && batteryModel.hasBatteries && powerProfiles.isPowerProfileDaemonInstalled) {
            return base + " · " + batteryModel.percent + "%";
        }
        return base;
    }

    function stepDisplayBrightness(deltaPct) {
        if (!screenBrightness.isBrightnessAvailable) {
            return;
        }
        if (typeof screenBrightness.adjustBrightnessStep === "function") {
            screenBrightness.adjustBrightnessStep(
                deltaPct > 0
                    ? Brightness.ScreenBrightnessControl.StepAction.Increase
                    : Brightness.ScreenBrightnessControl.StepAction.Decrease
            );
        }
    }

    function setMasterVolumePercent(pct) {
        if (!activeSink) return;
        const maxPct = audioConfig.raiseMaximumVolume ? 150 : 100;
        const clamped = Math.max(0, Math.min(maxPct, Math.round(pct)));
        activeSink.volume = Math.round((clamped / 100.0) * paNormalVolume);
        if (clamped > 0 && activeSink.muted) {
            activeSink.muted = false;
        }
    }

    function stepMasterVolume(deltaPct) {
        setMasterVolumePercent(masterVolumePercent + deltaPct);
    }

    function toggleMasterMute() {
        if (!activeSink) return;
        activeSink.muted = !activeSink.muted;
    }

    readonly property var pairedBtDevices: {
        const all = BluezQt.Manager.devices;
        if (!all || all.length === 0) return [];
        const list = [];
        for (let i = 0; i < all.length; i++) {
            const d = all[i];
            if (d && (d.paired || d.connected)) {
                list.push(d);
            }
        }
        list.sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            const an = String(a.friendlyName || a.name || "").toLowerCase();
            const bn = String(b.friendlyName || b.name || "").toLowerCase();
            return an < bn ? -1 : (an > bn ? 1 : 0);
        });
        return list;
    }

    function toggleBtDevice(dev) {
        if (!dev || !root.btAvailable) return;
        const addr = String(dev.address || "");
        if (root.btErrorAddress === addr) {
            root.btErrorAddress = "";
            root.btErrorText = "";
        }
        root.btBusyAddress = addr;
        const call = dev.connected ? dev.disconnectFromDevice() : dev.connectToDevice();
        if (call && call.finished) {
            call.finished.connect(function() {
                if (root.btBusyAddress === addr) {
                    root.btBusyAddress = "";
                }
                if (call.error !== undefined && call.error !== 0) {
                    root.btErrorAddress = addr;
                    root.btErrorText = call.errorText ? String(call.errorText) : "Connection failed";
                }
            });
        } else {
            root.btBusyAddress = "";
        }
    }

    function toggleBluetooth() {
        if (!root.btAvailable) {
            root.expanded = false;
            KCM.KCMLauncher.openSystemSettings("kcm_bluetooth");
            return;
        }
        const turnOn = !BluezQt.Manager.bluetoothOperational;
        BluezQt.Manager.bluetoothBlocked = !turnOn;
        const adapters = BluezQt.Manager.adapters;
        if (adapters) {
            for (let i = 0; i < adapters.length; i++) {
                if (adapters[i]) {
                    adapters[i].powered = turnOn;
                }
            }
        }
    }

    function toggleDnd() {
        if (root.dndActive) {
            notifSettings.notificationsInhibitedUntil = undefined;
            notifSettings.revokeApplicationInhibitions();
            if (notifSettings.fullscreenFocused) {
                notifSettings.fullscreenFocused = false;
            }
            if (notifSettings.screensMirrored) {
                notifSettings.screensMirrored = false;
            }
        } else {
            const d = new Date();
            d.setFullYear(d.getFullYear() + 1);
            notifSettings.notificationsInhibitedUntil = d;
        }
        notifSettings.save();
        root.dndNowMs = Date.now();
    }

    function cyclePowerProfile() {
        if (!powerProfiles.isPowerProfileDaemonInstalled) {
            KCM.KCMLauncher.openSystemSettings("kcm_powerdevilprofilesconfig");
            return;
        }
        const list = powerProfiles.profiles;
        if (!list || list.length === 0) return;
        const idx = list.indexOf(powerProfiles.activeProfile);
        const next = list[(idx + 1) % list.length];
        powerProfiles.setProfile(next);
    }

    function formatRelativeTime(dt, _tick) {
        if (!dt) return "";
        const diffSec = Math.max(0, Math.floor((Date.now() - dt.valueOf()) / 1000));
        if (diffSec < 60) return "now";
        if (diffSec < 3600) return Math.floor(diffSec / 60) + "m";
        if (diffSec < 86400) return Math.floor(diffSec / 3600) + "h";
        return Math.floor(diffSec / 86400) + "d";
    }

    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground
    preferredRepresentation: compactRepresentation

    // Modular native KDE StatusNotifier + DBusMenu + Spectacle backend
    TrayBackend {
        id: trayBackend
        pinnedIds: Plasmoid.configuration.pinnedTrayIds || []
        onPinnedIdsModified: (nextIds) => {
            Plasmoid.configuration.pinnedTrayIds = nextIds;
        }
    }

    Timer {
        id: viewTransitionTimer
        interval: 200
        onTriggered: root.viewTransitionFrom = ""
    }

    onExpandedChanged: {
        root.dndNowMs = Date.now();
        root.notifTimeTick++;
        if (!root.expanded) {
            root.currentView = "home";
            root.viewTransitionFrom = "";
            root.btErrorAddress = "";
            root.btErrorText = "";
            trayBackend.clearMenuState();
        }
    }

    // =========================================================================
    // Compact Representation - Pinned Apps + Recording Pill + 2-Toggle Icon
    // =========================================================================
    compactRepresentation: Item {
        id: compactRoot

        readonly property int iconBox: Math.min(Math.max(22, height - 2), 28)

        Layout.minimumWidth: compactRow.implicitWidth
        Layout.preferredWidth: compactRow.implicitWidth
        Layout.maximumWidth: compactRow.implicitWidth
        Layout.fillHeight: true

        RowLayout {
            id: compactRow
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            spacing: 6

            // Pinned Background Tray App Icons (hidden until user pins an app)
            Row {
                id: pinnedStrip
                visible: implicitWidth > 0
                Layout.alignment: Qt.AlignVCenter
                spacing: 4

                Repeater {
                    model: trayBackend.model

                    delegate: Item {
                        id: pinnedSlot
                        required property var model

                        readonly property string itemKey: trayBackend.stableId(
                            model.itemId, model.Id, model.Title, model.DataEngineSource
                        )
                        readonly property string appTitle: {
                            const t = String(model.Title || model.ToolTipTitle || model.itemId || model.Id || "").trim();
                            return t.length > 0 ? t : "App";
                        }
                        readonly property bool isRec: trayBackend.isRecordingItem(
                            model.itemId, model.Id, model.Title, model.IconName
                        )
                        readonly property bool shown: !isRec && trayBackend.isPinned(itemKey)
                        readonly property var appIcon: (model.decoration !== undefined && model.decoration !== null && model.decoration !== "")
                            ? model.decoration
                            : (model.IconName || "application-x-executable")

                        visible: shown
                        width: shown ? compactRoot.iconBox : 0
                        height: compactRoot.iconBox

                        Rectangle {
                            anchors.centerIn: parent
                            width: compactRoot.iconBox
                            height: compactRoot.iconBox
                            radius: 7
                            color: pinItemHover.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                            Behavior on color { ColorAnimation { duration: 100 } }
                        }

                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: Math.min(18, compactRoot.iconBox - 6)
                            height: width
                            roundToIconSize: false
                            smooth: true
                            source: pinnedSlot.appIcon
                            opacity: pinItemHover.hovered ? 1.0 : 0.90
                        }

                        HoverHandler { id: pinItemHover }

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton || model.ItemIsMenu === true) {
                                    trayBackend.openAppMenu(
                                        pinnedSlot.itemKey,
                                        pinnedSlot.appTitle,
                                        pinnedSlot.appIcon,
                                        model.DataEngineSource
                                    );
                                    root.currentView = "app-menu";
                                    root.expanded = true;
                                } else if (mouse.button === Qt.MiddleButton) {
                                    trayBackend.secondaryActivateItem(model.DataEngineSource);
                                } else {
                                    trayBackend.activateItem(model.DataEngineSource);
                                }
                            }
                        }

                    }
                }
            }

            // Monochrome Screen Recording Indicator & 1-Click Stop Pill
            Item {
                id: recPill
                visible: root.recordingActive
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: recRow.implicitWidth + 16
                implicitHeight: Math.min(24, Math.max(20, compactRoot.height - 4))

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: recHover.hovered ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.14)
                    border.width: 1
                    border.color: recHover.hovered ? Qt.rgba(1, 1, 1, 0.36) : Qt.rgba(1, 1, 1, 0.26)
                    Behavior on color { ColorAnimation { duration: 110 } }
                    Behavior on border.color { ColorAnimation { duration: 110 } }
                }

                RowLayout {
                    id: recRow
                    anchors.centerIn: parent
                    spacing: 5

                    // Subtle pulsing stop-square inside monochrome ring
                    Rectangle {
                        Layout.preferredWidth: 13
                        Layout.preferredHeight: 13
                        radius: 6.5
                        color: "transparent"
                        border.width: 1.2
                        border.color: Qt.rgba(1, 1, 1, 0.62)

                        Rectangle {
                            id: stopSquare
                            anchors.centerIn: parent
                            width: 5.5
                            height: 5.5
                            radius: 1.4
                            color: "#ffffff"

                            SequentialAnimation on opacity {
                                running: root.recordingActive
                                loops: Animation.Infinite
                                NumberAnimation { from: 1.0; to: 0.42; duration: 750; easing.type: Easing.InOutSine }
                                NumberAnimation { from: 0.42; to: 1.0; duration: 750; easing.type: Easing.InOutSine }
                            }
                        }
                    }

                    Text {
                        text: root.formatRecordingDuration(root.recordingElapsedSec)
                        textFormat: Text.PlainText
                        font.family: root.uiFont
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        color: "#ffffff"
                    }
                }

                HoverHandler { id: recHover }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.stopRecording()
                }

            }

            // Control Center 2-Toggle Top Bar Icon
            Item {
                id: ccIconSlot
                Layout.preferredWidth: compactRoot.iconBox
                Layout.fillHeight: true

                Rectangle {
                    anchors.centerIn: parent
                    width: compactRoot.iconBox
                    height: compactRoot.iconBox
                    radius: 7
                    color: compactHover.hovered || root.expanded
                        ? Qt.rgba(1, 1, 1, 0.08)
                        : "transparent"

                    Behavior on color { ColorAnimation { duration: 110 } }
                }

                // Exact MonoPlasma 2-toggle icon (matches actions/32/arrow-up.svg when
                // closed and arrow-down.svg when open, with smooth knob slide).
                Item {
                    id: toggleIcon
                    anchors.centerIn: parent
                    readonly property real s: Math.min(root.cfgIconSize, compactRoot.iconBox)
                    width: s
                    height: s
                    opacity: root.expanded || compactHover.hovered ? 1.0 : 0.90

                    Behavior on opacity { NumberAnimation { duration: 110 } }

                    Rectangle {
                        id: topPill
                        x: toggleIcon.s * (2.5 / 16.0)
                        y: toggleIcon.s * (3.5 / 16.0)
                        width: toggleIcon.s * (11.0 / 16.0)
                        height: toggleIcon.s * (4.0 / 16.0)
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, 0.35)

                        Rectangle {
                            readonly property real pad: (parent.height - width) / 2
                            width: toggleIcon.s * (3.0 / 16.0)
                            height: width
                            radius: width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            x: root.expanded ? pad : (parent.width - width - pad)
                            color: "#dedede"

                            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        }
                    }

                    Rectangle {
                        id: bottomPill
                        x: toggleIcon.s * (2.5 / 16.0)
                        y: toggleIcon.s * (8.5 / 16.0)
                        width: toggleIcon.s * (11.0 / 16.0)
                        height: toggleIcon.s * (4.0 / 16.0)
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, 0.35)

                        Rectangle {
                            readonly property real pad: (parent.height - width) / 2
                            width: toggleIcon.s * (3.0 / 16.0)
                            height: width
                            radius: width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            x: root.expanded ? (parent.width - width - pad) : pad
                            color: "#dedede"

                            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        }
                    }
                }

                HoverHandler { id: compactHover }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.MiddleButton) {
                            if (root.cfgMiddleClickAction === "mute") {
                                root.toggleMasterMute();
                            } else if (root.cfgMiddleClickAction === "dnd") {
                                root.toggleDnd();
                            }
                        } else {
                            root.expanded = !root.expanded;
                        }
                    }
                    onWheel: (wheel) => {
                        if (root.cfgWheelAction === "none") return;
                        const delta = wheel.angleDelta.y > 0 ? root.cfgWheelStep : -root.cfgWheelStep;
                        if (root.cfgWheelAction === "volume") {
                            root.stepMasterVolume(delta);
                        } else if (root.cfgWheelAction === "brightness") {
                            root.stepDisplayBrightness(delta);
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // Full Representation - Style 1: Mac Modular (Dark Translucent Monochrome)
    // =========================================================================
    fullRepresentation: Item {
        id: fullRoot

        readonly property int contentHeight: Math.ceil(mainStack.implicitHeight + 8)
        readonly property int minViewHeight: root.currentView === "home"
            ? contentHeight
            : Math.min(contentHeight, 320)

        Layout.minimumWidth: Math.max(350, root.cfgPopupWidth - 20)
        Layout.preferredWidth: root.cfgPopupWidth
        Layout.maximumWidth: root.cfgPopupWidth + 60
        Layout.minimumHeight: minViewHeight
        Layout.preferredHeight: Math.min(600, Math.max(minViewHeight, contentHeight))
        Layout.maximumHeight: root.currentView === "home" ? (contentHeight + 60) : 640

        Keys.onEscapePressed: (event) => {
            if (root.currentView === "app-menu") {
                if (!trayBackend.popSubmenu()) {
                    root.navigateTo("apps");
                }
                event.accepted = true;
            } else if (root.currentView !== "home") {
                root.navigateTo("home");
                event.accepted = true;
            } else {
                event.accepted = false;
            }
        }

        // Minimal translucent hover tooltip

        // Thick Mac-style Pill Slider with dark translucent grey fill (never bright white)
        component MonoThickSlider: Item {
            id: sliderRoot
            property real from: 0
            property real to: 100
            property real value: 0
            property bool enabledControl: true
            property string iconName: ""
            property string iconTip: ""
            property int barHeight: 28
            signal movedValue(real newVal)
            signal iconClicked()

            readonly property real ratio: to > from
                ? Math.max(0.0, Math.min(1.0, (value - from) / (to - from)))
                : 0.0

            implicitHeight: barHeight
            Layout.fillWidth: true
            opacity: enabledControl ? 1.0 : 0.42

            Rectangle {
                id: trackShell
                anchors.fill: parent
                radius: height / 2
                clip: true
                color: sliderHover.hovered ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.06)
                border.width: 1
                border.color: sliderHover.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.11)

                Behavior on color { ColorAnimation { duration: 100 } }
                Behavior on border.color { ColorAnimation { duration: 100 } }

                // Dark translucent frosted grey active fill
                Rectangle {
                    id: fillBar
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    radius: height / 2
                    visible: sliderRoot.ratio > 0.001
                    width: sliderRoot.ratio > 0.001
                        ? Math.max(height, Math.min(parent.width, parent.width * sliderRoot.ratio))
                        : 0
                    color: sliderArea.pressed
                        ? Qt.rgba(1, 1, 1, Math.min(0.42, root.cfgActiveFillOpacity + 0.06))
                        : Qt.rgba(1, 1, 1, root.cfgActiveFillOpacity)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, Math.min(0.45, root.cfgActiveFillOpacity + 0.09))

                    Behavior on color { ColorAnimation { duration: 90 } }
                }

                // Embedded left icon button (click to mute / open settings)
                Item {
                    id: leftIconBtn
                    anchors.left: parent.left
                    anchors.leftMargin: 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.height - 4
                    height: width
                    z: 3

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: Math.min(20, parent.width - 4)
                        height: width
                        roundToIconSize: false
                        smooth: true
                        source: sliderRoot.iconName
                        isMask: true
                        color: iconHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.88)
                    }

                    HoverHandler { id: iconHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sliderRoot.iconClicked()
                    }

                }
            }

            HoverHandler { id: sliderHover }

            MouseArea {
                id: sliderArea
                anchors.fill: parent
                anchors.leftMargin: leftIconBtn.width + 4
                enabled: sliderRoot.enabledControl
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                function updateFromX(mx) {
                    const globalX = mx + leftIconBtn.width + 4;
                    const norm = Math.max(0.0, Math.min(1.0, globalX / Math.max(1, sliderRoot.width)));
                    sliderRoot.movedValue(sliderRoot.from + norm * (sliderRoot.to - sliderRoot.from));
                }

                onPressed: (mouse) => updateFromX(mouse.x)
                onPositionChanged: (mouse) => {
                    if (pressed) updateFromX(mouse.x);
                }
                onWheel: (wheel) => {
                    const step = (sliderRoot.to - sliderRoot.from) * 0.05;
                    const next = sliderRoot.value + (wheel.angleDelta.y > 0 ? step : -step);
                    sliderRoot.movedValue(Math.max(sliderRoot.from, Math.min(sliderRoot.to, next)));
                }
            }
        }

        // Left-column compact Mac row (circular icon well + label + optional chevron)
        component MacRowItem: Item {
            id: rowRoot
            property bool active: false
            property string iconName: ""
            property int iconSize: 20
            property string title: ""
            property string subtitle: ""
            property string tooltipText: ""
            property bool showChevron: false
            signal clicked()
            signal secondaryClicked()
            signal chevronClicked()

            Layout.fillWidth: true
            implicitHeight: 48

            Rectangle {
                anchors.fill: parent
                radius: 12
                color: rowHover.hovered ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                Behavior on color { ColorAnimation { duration: 100 } }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 7
                anchors.rightMargin: rowRoot.showChevron ? 4 : 7
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: 17
                    color: rowRoot.active ? Qt.rgba(1, 1, 1, Math.min(0.38, root.cfgActiveFillOpacity + 0.02)) : Qt.rgba(1, 1, 1, 0.07)
                    border.width: 1
                    border.color: rowRoot.active ? Qt.rgba(1, 1, 1, Math.min(0.46, root.cfgActiveFillOpacity + 0.14)) : Qt.rgba(1, 1, 1, 0.10)
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: rowRoot.iconSize
                        height: rowRoot.iconSize
                        roundToIconSize: false
                        smooth: true
                        source: rowRoot.iconName
                        isMask: true
                        color: rowRoot.active ? "#ffffff" : Qt.rgba(1, 1, 1, 0.78)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: rowRoot.title
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: root.uiFont
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: rowRoot.active ? "#ffffff" : Qt.rgba(1, 1, 1, 0.88)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: rowRoot.subtitle
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: root.regularUiFont
                        font.pixelSize: 11
                        color: rowRoot.active ? Qt.rgba(1, 1, 1, 0.80) : Qt.rgba(1, 1, 1, 0.56)
                    }
                }

                Item {
                    visible: rowRoot.showChevron
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 30
                    z: 2

                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: chevHover.hovered ? Qt.rgba(1, 1, 1, 0.14) : "transparent"
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 12
                        height: 12
                        source: "go-next"
                        isMask: true
                        color: chevHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.60)
                    }

                    HoverHandler { id: chevHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (mouse) => {
                            mouse.accepted = true;
                            rowRoot.chevronClicked();
                        }
                    }
                }
            }

            HoverHandler { id: rowHover }
            MouseArea {
                anchors.fill: parent
                anchors.rightMargin: rowRoot.showChevron ? 28 : 0
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton) rowRoot.secondaryClicked();
                    else rowRoot.clicked();
                }
            }

        }

        // Circular Translucent Icon Button (sub-view headers & dismiss)
        component GlassCircleBtn: Item {
            id: cBtn
            property string iconName: ""
            property bool active: false
            property string tip: ""
            property int boxSize: 28
            signal clicked()

            Layout.preferredWidth: boxSize
            Layout.preferredHeight: boxSize

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: cBtn.active
                    ? Qt.rgba(1, 1, 1, 0.21)
                    : (cHover.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
                border.width: 1
                border.color: cBtn.active
                    ? Qt.rgba(1, 1, 1, 0.34)
                    : (cHover.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10))
                Behavior on color { ColorAnimation { duration: 100 } }
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: Math.min(14, cBtn.boxSize - 12)
                height: width
                source: cBtn.iconName
                isMask: true
                color: cBtn.active || cHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.82)
            }

            HoverHandler { id: cHover }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: cBtn.clicked()
            }

        }

        // Dark Translucent Switch
        component GlassSwitch: Item {
            id: swRoot
            property bool checked: false
            signal toggled()

            Layout.preferredWidth: 36
            Layout.preferredHeight: 20

            Rectangle {
                anchors.fill: parent
                radius: 10
                color: swRoot.checked ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: swRoot.checked ? Qt.rgba(1, 1, 1, 0.36) : Qt.rgba(1, 1, 1, 0.14)
                Behavior on color { ColorAnimation { duration: 130 } }

                Rectangle {
                    width: 14
                    height: 14
                    radius: 7
                    anchors.verticalCenter: parent.verticalCenter
                    x: swRoot.checked ? parent.width - width - 3 : 3
                    color: swRoot.checked ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(1, 1, 1, 0.62)
                    Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: swRoot.toggled()
            }
        }

        // =====================================================================
        // Main Content Container
        // =====================================================================
        Item {
            id: mainStack
            clip: true
            anchors.fill: parent
            anchors.margins: 4

            implicitHeight: root.currentView === "home"
                ? homeView.implicitHeight
                : (root.currentView === "audio"
                    ? audioView.implicitHeight
                    : (root.currentView === "bt"
                        ? btView.implicitHeight
                        : (root.currentView === "power"
                            ? powerView.implicitHeight
                            : (root.currentView === "notif"
                                ? notifView.implicitHeight
                                : (root.currentView === "clip"
                                    ? clipView.implicitHeight
                                    : trayAppsView.implicitHeight)))))

            // -----------------------------------------------------------------
            // VIEW 1: HOME (Style 1 - Mac Modular Asymmetric Grid)
            // -----------------------------------------------------------------
            ColumnLayout {
                id: homeView
                visible: root.currentView === "home" || root.viewTransitionFrom === "home"
                enabled: root.currentView === "home"
                opacity: root.currentView === "home" ? 1 : 0
                transform: Translate {
                    x: root.currentView === "home" ? 0
                        : (root.viewTransitionFrom === "home"
                            ? (root.viewTransitionDir > 0 ? -12 : 12)
                            : (root.viewTransitionDir > 0 ? 14 : -14))
                    Behavior on x {
                        enabled: root.currentView === "home" || root.viewTransitionFrom === "home"
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                anchors.fill: parent
                spacing: 12

                // Top Asymmetric Mac Row (Left tall 3-item module + Right Focus & Twin Squares)
                RowLayout {
                    readonly property bool hasLeftCol: root.cfgShowBluetooth || root.cfgShowNightLight || root.cfgShowPower
                    readonly property bool hasRightCol: root.cfgShowFocus || root.cfgShowNotifications || root.cfgShowClipboard
                    visible: hasLeftCol || hasRightCol
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12

                    // Left Tall Glass Module: Bluetooth, Night Light, Power
                    Rectangle {
                        visible: parent.hasLeftCol
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        implicitHeight: leftCol.implicitHeight + 16
                        radius: root.cfgModuleRadius
                        color: Qt.rgba(1, 1, 1, root.cfgModuleOpacity)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, Math.min(0.22, root.cfgModuleOpacity + 0.04))

                        ColumnLayout {
                            id: leftCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 3

                            MacRowItem {
                                visible: root.cfgShowBluetooth
                                Layout.fillHeight: true
                                active: root.btActive
                                iconName: "bluetooth-active-symbolic"
                                title: "Bluetooth"
                                subtitle: root.btSubtext
                                tooltipText: "Click to toggle, right-click for settings"
                                showChevron: true
                                onClicked: root.toggleBluetooth()
                                onChevronClicked: root.navigateTo("bt")
                                onSecondaryClicked: KCM.KCMLauncher.openSystemSettings("kcm_bluetooth")
                            }

                            MacRowItem {
                                visible: root.cfgShowNightLight
                                Layout.fillHeight: true
                                active: root.nightActive
                                iconName: "redshift-status-on-symbolic"
                                title: "Night Light"
                                subtitle: root.nightSubtext
                                tooltipText: root.nightEnabled
                                    ? "Click to pause/resume, right-click for settings"
                                    : "Click to configure Night Light"
                                onClicked: root.toggleNightLight()
                                onSecondaryClicked: KCM.KCMLauncher.openSystemSettings("kcm_nightlight")
                            }

                            MacRowItem {
                                visible: root.cfgShowPower
                                Layout.fillHeight: true
                                active: powerProfiles.activeProfile === "performance"
                                iconName: "quickopen"
                                iconSize: 22
                                title: "Power"
                                subtitle: root.powerSubtext
                                tooltipText: "Click to cycle profile, arrow for battery, right-click for settings"
                                showChevron: true
                                onClicked: root.cyclePowerProfile()
                                onChevronClicked: root.navigateTo("power")
                                onSecondaryClicked: KCM.KCMLauncher.openSystemSettings("kcm_powerdevilprofilesconfig")
                            }
                        }
                    }

                    // Right Stacked Column: Focus / DND + Twin Squares (Notif & Clip)
                    ColumnLayout {
                        visible: parent.hasRightCol
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.fillHeight: true
                        spacing: 12

                        // Top Right: Focus / Do Not Disturb Module
                        Item {
                            visible: root.cfgShowFocus
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            implicitHeight: 78

                            Rectangle {
                                anchors.fill: parent
                                radius: root.cfgModuleRadius
                                color: root.dndActive
                                    ? (dndHover.hovered ? Qt.rgba(1, 1, 1, Math.min(0.40, root.cfgActiveFillOpacity + 0.04)) : Qt.rgba(1, 1, 1, Math.max(0.12, root.cfgActiveFillOpacity - 0.02)))
                                    : (dndHover.hovered ? Qt.rgba(1, 1, 1, root.cfgModuleOpacity + 0.05) : Qt.rgba(1, 1, 1, root.cfgModuleOpacity))
                                border.width: 1
                                border.color: root.dndActive
                                    ? Qt.rgba(1, 1, 1, Math.min(0.46, root.cfgActiveFillOpacity + 0.11))
                                    : (dndHover.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, Math.min(0.22, root.cfgModuleOpacity + 0.04)))
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 13
                                anchors.rightMargin: 13
                                spacing: 11

                                Rectangle {
                                    Layout.preferredWidth: 36
                                    Layout.preferredHeight: 36
                                    radius: 18
                                    color: root.dndActive ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.07)
                                    border.width: 1
                                    border.color: root.dndActive ? Qt.rgba(1, 1, 1, 0.34) : Qt.rgba(1, 1, 1, 0.10)
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        anchors.horizontalCenterOffset: 1
                                        width: 20
                                        height: 20
                                        roundToIconSize: false
                                        smooth: true
                                        source: "weather-clear-night-100"
                                        isMask: true
                                        color: root.dndActive ? "#ffffff" : Qt.rgba(1, 1, 1, 0.82)
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        text: "Focus"
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        font.family: root.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        color: root.dndActive ? "#ffffff" : Qt.rgba(1, 1, 1, 0.90)
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.dndSubtext
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        font.family: root.regularUiFont
                                        font.pixelSize: 12
                                        color: root.dndActive ? Qt.rgba(1, 1, 1, 0.82) : Qt.rgba(1, 1, 1, 0.56)
                                    }
                                }
                            }

                            HoverHandler { id: dndHover }
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    if (mouse.button === Qt.RightButton) KCM.KCMLauncher.openSystemSettings("kcm_notifications");
                                    else root.toggleDnd();
                                }
                            }

                        }

                        // Bottom Right: Twin Square Shortcuts (Notif & Clip)
                        RowLayout {
                            visible: root.cfgShowNotifications || root.cfgShowClipboard
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 12

                            // Notifications Square
                            Item {
                                visible: root.cfgShowNotifications
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                implicitHeight: 74

                                Rectangle {
                                    anchors.fill: parent
                                    radius: root.cfgModuleRadius
                                    color: notifSqHover.hovered ? Qt.rgba(1, 1, 1, root.cfgModuleOpacity + 0.06) : Qt.rgba(1, 1, 1, root.cfgModuleOpacity)
                                    border.width: 1
                                    border.color: notifSqHover.hovered ? Qt.rgba(1, 1, 1, 0.17) : Qt.rgba(1, 1, 1, Math.min(0.22, root.cfgModuleOpacity + 0.04))
                                    Behavior on color { ColorAnimation { duration: 110 } }
                                }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Kirigami.Icon {
                                        Layout.alignment: Qt.AlignHCenter
                                        Layout.preferredWidth: 21
                                        Layout.preferredHeight: 21
                                        roundToIconSize: false
                                        smooth: true
                                        source: root.dndActive ? "notifications-disabled" : "notifications"
                                        isMask: true
                                        color: Qt.rgba(1, 1, 1, 0.90)
                                    }

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: "Notif"
                                        textFormat: Text.PlainText
                                        font.family: root.regularUiFont
                                        font.pixelSize: 12
                                        color: Qt.rgba(1, 1, 1, 0.84)
                                    }
                                }

                                HoverHandler { id: notifSqHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.navigateTo("notif")
                                }
                            }

                            // Clipboard Square
                            Item {
                                visible: root.cfgShowClipboard
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                implicitHeight: 74

                                Rectangle {
                                    anchors.fill: parent
                                    radius: root.cfgModuleRadius
                                    color: clipSqHover.hovered ? Qt.rgba(1, 1, 1, root.cfgModuleOpacity + 0.06) : Qt.rgba(1, 1, 1, root.cfgModuleOpacity)
                                    border.width: 1
                                    border.color: clipSqHover.hovered ? Qt.rgba(1, 1, 1, 0.17) : Qt.rgba(1, 1, 1, Math.min(0.22, root.cfgModuleOpacity + 0.04))
                                    Behavior on color { ColorAnimation { duration: 110 } }
                                }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Kirigami.Icon {
                                        Layout.alignment: Qt.AlignHCenter
                                        Layout.preferredWidth: 21
                                        Layout.preferredHeight: 21
                                        roundToIconSize: false
                                        smooth: true
                                        source: "clipboard-text-outline-symbolic"
                                        isMask: true
                                        color: Qt.rgba(1, 1, 1, 0.90)
                                    }

                                    Text {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: "Clip"
                                        textFormat: Text.PlainText
                                        font.family: root.regularUiFont
                                        font.pixelSize: 12
                                        color: Qt.rgba(1, 1, 1, 0.84)
                                    }
                                }

                                HoverHandler { id: clipSqHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.navigateTo("clip")
                                }
                            }
                        }
                    }
                }

                // Matched 2-Column Utility Row: Background Apps (below Power) + Screen Record (below Notif/Clip)
                RowLayout {
                    visible: root.cfgShowApps || root.cfgShowRecord
                    Layout.fillWidth: true
                    spacing: 12

                    // Left Half: Background Apps
                    Item {
                        visible: root.cfgShowApps
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: 54

                        Rectangle {
                            anchors.fill: parent
                            radius: root.cfgModuleRadius
                            color: appsTileHover.hovered
                                ? Qt.rgba(1, 1, 1, root.cfgModuleOpacity + 0.06)
                                : Qt.rgba(1, 1, 1, root.cfgModuleOpacity)
                            border.width: 1
                            border.color: appsTileHover.hovered
                                ? Qt.rgba(1, 1, 1, 0.17)
                                : Qt.rgba(1, 1, 1, Math.min(0.22, root.cfgModuleOpacity + 0.04))
                            Behavior on color { ColorAnimation { duration: 110 } }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 11
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                radius: 17
                                color: Qt.rgba(1, 1, 1, 0.07)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.10)

                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: 18
                                    height: 18
                                    roundToIconSize: false
                                    smooth: true
                                    source: "view-grid-symbolic"
                                    isMask: true
                                    color: Qt.rgba(1, 1, 1, 0.86)
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "Apps"
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: root.uiFont
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Qt.rgba(1, 1, 1, 0.92)
                            }

                            Kirigami.Icon {
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                                source: "go-next"
                                isMask: true
                                color: appsTileHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.56)
                            }
                        }

                        HoverHandler { id: appsTileHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.navigateTo("apps")
                        }
                    }

                    // Right Half: Native Spectacle Screen Record (Region / Screen / Window + Live Stop)
                    Item {
                        visible: root.cfgShowRecord
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: 54

                        Rectangle {
                            anchors.fill: parent
                            radius: root.cfgModuleRadius
                            color: root.recordingActive
                                ? (recTileHover.hovered
                                    ? Qt.rgba(1, 1, 1, Math.min(0.40, root.cfgActiveFillOpacity + 0.04))
                                    : Qt.rgba(1, 1, 1, Math.max(0.12, root.cfgActiveFillOpacity - 0.02)))
                                : (recTileHover.hovered
                                    ? Qt.rgba(1, 1, 1, root.cfgModuleOpacity + 0.06)
                                    : Qt.rgba(1, 1, 1, root.cfgModuleOpacity))
                            border.width: 1
                            border.color: root.recordingActive
                                ? Qt.rgba(1, 1, 1, Math.min(0.46, root.cfgActiveFillOpacity + 0.11))
                                : (recTileHover.hovered
                                    ? Qt.rgba(1, 1, 1, 0.17)
                                    : Qt.rgba(1, 1, 1, Math.min(0.22, root.cfgModuleOpacity + 0.04)))
                            Behavior on color { ColorAnimation { duration: 110 } }
                            Behavior on border.color { ColorAnimation { duration: 110 } }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 11
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                radius: 17
                                color: root.recordingActive ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.07)
                                border.width: 1
                                border.color: root.recordingActive ? Qt.rgba(1, 1, 1, 0.34) : Qt.rgba(1, 1, 1, 0.10)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: root.recordingActive ? 15 : 18
                                    height: width
                                    roundToIconSize: false
                                    smooth: true
                                    source: root.recordingActive ? "media-playback-stop" : "media-record"
                                    isMask: true
                                    color: root.recordingActive ? "#ffffff" : Qt.rgba(1, 1, 1, 0.86)
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    text: root.recordingActive ? "Recording" : "Record"
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.family: root.uiFont
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    color: root.recordingActive ? "#ffffff" : Qt.rgba(1, 1, 1, 0.92)
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: root.recordingActive
                                        ? root.formatRecordingDuration(root.recordingElapsedSec)
                                        : root.recordModeLabel
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.family: root.regularUiFont
                                    font.pixelSize: 11
                                    font.features: root.recordingActive ? ({ "tnum": 1 }) : ({})
                                    color: root.recordingActive ? Qt.rgba(1, 1, 1, 0.84) : Qt.rgba(1, 1, 1, 0.56)
                                }
                            }
                        }

                        HoverHandler { id: recTileHover }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                if (root.recordingActive && mouse.button === Qt.LeftButton) {
                                    root.stopRecording();
                                    return;
                                }
                                root.expanded = false;
                                if (mouse.button === Qt.RightButton) {
                                    trayBackend.openSpectacleApp();
                                } else {
                                    trayBackend.launchScreenRecord(root.cfgRecordMode);
                                }
                            }
                        }

                    }
                }

                // Middle Full-Width Module: Display Brightness (Thick Pill Slider)
                Repeater {
                    model: (root.cfgShowDisplaySlider && screenBrightness.isBrightnessAvailable) ? screenBrightness.displays : null

                    delegate: Rectangle {
                        required property string displayName
                        required property string label
                        required property int brightness
                        required property int maxBrightness
                        required property int index

                        visible: index === 0 && maxBrightness > 0
                        Layout.fillWidth: true
                        implicitHeight: dispCol.implicitHeight + 24
                        radius: root.cfgModuleRadius
                        color: Qt.rgba(1, 1, 1, root.cfgModuleOpacity)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, Math.min(0.22, root.cfgModuleOpacity + 0.04))

                        ColumnLayout {
                            id: dispCol
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.topMargin: 11
                            anchors.bottomMargin: 13
                            spacing: 9

                            RowLayout {
                                Layout.fillWidth: true

                                Text {
                                    text: "Display"
                                    textFormat: Text.PlainText
                                    font.family: root.uiFont
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    color: Qt.rgba(1, 1, 1, 0.92)
                                }

                                Item { Layout.fillWidth: true }

                                Text {
                                    text: Math.round((brightness / Math.max(1, maxBrightness)) * 100) + "%"
                                    textFormat: Text.PlainText
                                    font.family: root.regularUiFont
                                    font.pixelSize: 12
                                    color: Qt.rgba(1, 1, 1, 0.74)
                                }
                            }

                            MonoThickSlider {
                                from: 0
                                to: maxBrightness
                                value: brightness
                                barHeight: root.cfgSliderHeight
                                iconName: "brightness-high"
                                iconTip: "Display settings"
                                onIconClicked: KCM.KCMLauncher.openSystemSettings("kcm_kscreen")
                                onMovedValue: (v) => screenBrightness.setBrightness(displayName, Math.round(v))
                            }
                        }
                    }
                }

                // Bottom Full-Width Module: Sound (Thick Pill Slider + Mixer Drill-Down)
                Rectangle {
                    visible: root.cfgShowSoundSlider
                    Layout.fillWidth: true
                    implicitHeight: soundCol.implicitHeight + 24
                    radius: root.cfgModuleRadius
                    color: Qt.rgba(1, 1, 1, root.cfgModuleOpacity)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, Math.min(0.22, root.cfgModuleOpacity + 0.04))

                    ColumnLayout {
                        id: soundCol
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.topMargin: 11
                        anchors.bottomMargin: 13
                        spacing: 9

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: "Sound"
                                textFormat: Text.PlainText
                                font.family: root.uiFont
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Qt.rgba(1, 1, 1, 0.92)
                            }

                            Item { Layout.fillWidth: true }

                            Item {
                                implicitWidth: soundDrillRow.implicitWidth + 10
                                implicitHeight: 24

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: soundDrillHover.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                                }

                                RowLayout {
                                    id: soundDrillRow
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Text {
                                        text: root.activeSink
                                            ? (root.masterMuted ? "Muted" : (root.masterVolumePercent + "%"))
                                            : "No output"
                                        textFormat: Text.PlainText
                                        font.family: root.regularUiFont
                                        font.pixelSize: 12
                                        color: soundDrillHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.76)
                                    }

                                    Kirigami.Icon {
                                        Layout.preferredWidth: 13
                                        Layout.preferredHeight: 13
                                        source: "go-next"
                                        isMask: true
                                        color: soundDrillHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.65)
                                    }
                                }

                                HoverHandler { id: soundDrillHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.navigateTo("audio")
                                }

                            }
                        }

                        MonoThickSlider {
                            from: 0
                            to: audioConfig.raiseMaximumVolume ? 150 : 100
                            value: root.masterMuted ? 0 : root.masterVolumePercent
                            barHeight: root.cfgSliderHeight
                            enabledControl: root.activeSink !== null && root.activeSink !== undefined
                            iconName: root.masterMuted
                                ? "audio-volume-muted"
                                : (root.masterVolumePercent > 65
                                    ? "audio-volume-high"
                                    : (root.masterVolumePercent > 25 ? "audio-volume-medium" : "audio-volume-low"))
                            iconTip: root.masterMuted ? "Unmute" : "Mute"
                            onIconClicked: root.toggleMasterMute()
                            onMovedValue: (v) => root.setMasterVolumePercent(v)
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // VIEW 2: AUDIO & MIXER SUB-VIEW
            // -----------------------------------------------------------------
            ColumnLayout {
                id: audioView
                visible: root.currentView === "audio" || root.viewTransitionFrom === "audio"
                enabled: root.currentView === "audio"
                opacity: root.currentView === "audio" ? 1 : 0
                transform: Translate {
                    x: root.currentView === "audio" ? 0
                        : (root.viewTransitionFrom === "audio"
                            ? (root.viewTransitionDir > 0 ? -12 : 12)
                            : (root.viewTransitionDir > 0 ? 14 : -14))
                    Behavior on x {
                        enabled: root.currentView === "audio" || root.viewTransitionFrom === "audio"
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                anchors.fill: parent
                spacing: 10
                implicitHeight: Math.min(480, audioHeader.implicitHeight + audioScroll.contentHeight + 24)

                RowLayout {
                    id: audioHeader
                    Layout.fillWidth: true
                    spacing: 8

                    GlassCircleBtn {
                        boxSize: 30
                        iconName: "go-previous"
                        tip: "Back"
                        onClicked: root.navigateTo("home")
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Sound & Mixer"
                        textFormat: Text.PlainText
                        font.family: root.uiFont
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: "#ffffff"
                    }

                    GlassCircleBtn {
                        boxSize: 30
                        iconName: "configure"
                        tip: "Audio settings"
                        onClicked: KCM.KCMLauncher.openSystemSettings("kcm_pulseaudio")
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(1, 1, 1, 0.10)
                }

                Flickable {
                    id: audioScroll
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: Math.min(410, audioContentCol.implicitHeight)
                    contentWidth: width
                    contentHeight: audioContentCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: audioContentCol
                        width: audioScroll.width
                        spacing: 12

                        // Output Devices
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: "Output Devices"
                                textFormat: Text.PlainText
                                font.family: root.regularUiFont
                                font.pixelSize: 11
                                color: Qt.rgba(1, 1, 1, 0.60)
                            }

                            Text {
                                visible: sinkModel.count === 0
                                text: "No output devices"
                                textFormat: Text.PlainText
                                font.family: root.regularUiFont
                                font.pixelSize: 12
                                color: Qt.rgba(1, 1, 1, 0.48)
                            }

                            Repeater {
                                model: sinkModel
                                delegate: Item {
                                    required property var model
                                    readonly property var dev: model.PulseObject
                                    readonly property bool isDefault: dev ? dev.default : false

                                    Layout.fillWidth: true
                                    implicitHeight: 36

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 11
                                        color: isDefault
                                            ? Qt.rgba(1, 1, 1, 0.15)
                                            : (devHover.hovered ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.03))
                                        border.width: 1
                                        border.color: isDefault ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.07)
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 11
                                        anchors.rightMargin: 11
                                        spacing: 8

                                        Text {
                                            Layout.fillWidth: true
                                            text: dev ? (dev.description || dev.name || "Output") : "Output"
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            font.family: isDefault ? root.uiFont : root.regularUiFont
                                            font.pixelSize: 12
                                            color: isDefault ? "#ffffff" : Qt.rgba(1, 1, 1, 0.80)
                                        }

                                        Text {
                                            text: isDefault ? "Active" : "Select"
                                            textFormat: Text.PlainText
                                            font.family: root.regularUiFont
                                            font.pixelSize: 11
                                            color: isDefault ? Qt.rgba(1, 1, 1, 0.90) : Qt.rgba(1, 1, 1, 0.50)
                                        }
                                    }

                                    HoverHandler { id: devHover }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (dev) dev.default = true;
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: Qt.rgba(1, 1, 1, 0.08)
                        }

                        // Microphone Input
                        ColumnLayout {
                            visible: root.activeSource !== null && root.activeSource !== undefined
                            Layout.fillWidth: true
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true

                                Text {
                                    Layout.fillWidth: true
                                    text: root.activeSource ? (root.activeSource.description || "Microphone") : "Microphone"
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.family: root.regularUiFont
                                    font.pixelSize: 11
                                    color: Qt.rgba(1, 1, 1, 0.62)
                                }

                                Text {
                                    text: root.micMuted ? "Muted" : (root.micVolumePercent + "%")
                                    textFormat: Text.PlainText
                                    font.family: root.regularUiFont
                                    font.pixelSize: 11
                                    color: Qt.rgba(1, 1, 1, 0.78)
                                }
                            }

                            MonoThickSlider {
                                from: 0
                                to: 100
                                value: root.micMuted ? 0 : root.micVolumePercent
                                barHeight: 26
                                iconName: root.micMuted ? "mic-off" : "mic-on"
                                iconTip: root.micMuted ? "Unmute mic" : "Mute mic"
                                onIconClicked: {
                                    if (root.activeSource) root.activeSource.muted = !root.activeSource.muted;
                                }
                                onMovedValue: (v) => {
                                    if (!root.activeSource) return;
                                    const c = Math.max(0, Math.min(100, Math.round(v)));
                                    root.activeSource.volume = Math.round((c / 100.0) * root.paNormalVolume);
                                    if (c > 0 && root.activeSource.muted) root.activeSource.muted = false;
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: Qt.rgba(1, 1, 1, 0.08)
                        }

                        // Applications Mixer
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "Applications"
                                textFormat: Text.PlainText
                                font.family: root.regularUiFont
                                font.pixelSize: 11
                                color: Qt.rgba(1, 1, 1, 0.60)
                            }

                            Text {
                                visible: sinkInputModel.count === 0
                                text: "No active audio streams"
                                textFormat: Text.PlainText
                                font.family: root.regularUiFont
                                font.pixelSize: 12
                                color: Qt.rgba(1, 1, 1, 0.48)
                            }

                            Repeater {
                                model: sinkInputModel
                                delegate: ColumnLayout {
                                    required property var model
                                    readonly property var stream: model.PulseObject
                                    readonly property int streamPct: stream ? Math.round((stream.volume / root.paNormalVolume) * 100) : 0

                                    Layout.fillWidth: true
                                    spacing: 5

                                    RowLayout {
                                        Layout.fillWidth: true

                                        Text {
                                            Layout.fillWidth: true
                                            text: stream ? (stream.client ? stream.client.name : (stream.name || "Application")) : "Application"
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            font.family: root.regularUiFont
                                            font.pixelSize: 12
                                            color: Qt.rgba(1, 1, 1, 0.88)
                                        }

                                        Text {
                                            text: (stream && stream.muted) ? "Muted" : (streamPct + "%")
                                            textFormat: Text.PlainText
                                            font.family: root.regularUiFont
                                            font.pixelSize: 11
                                            color: Qt.rgba(1, 1, 1, 0.72)
                                        }
                                    }

                                    MonoThickSlider {
                                        from: 0
                                        to: audioConfig.raiseMaximumVolume ? 150 : 100
                                        value: (stream && !stream.muted) ? streamPct : 0
                                        barHeight: 24
                                        iconName: (stream && stream.muted) ? "audio-volume-muted" : "audio-volume-high"
                                        iconTip: (stream && stream.muted) ? "Unmute" : "Mute"
                                        onIconClicked: {
                                            if (stream) stream.muted = !stream.muted;
                                        }
                                        onMovedValue: (v) => {
                                            if (!stream) return;
                                            const maxPct = audioConfig.raiseMaximumVolume ? 150 : 100;
                                            const c = Math.max(0, Math.min(maxPct, Math.round(v)));
                                            stream.volume = Math.round((c / 100.0) * root.paNormalVolume);
                                            if (c > 0 && stream.muted) stream.muted = false;
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: Qt.rgba(1, 1, 1, 0.08)
                        }

                        // Raise maximum volume toggle
                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                Layout.fillWidth: true
                                text: "Raise maximum volume (150%)"
                                textFormat: Text.PlainText
                                font.family: root.regularUiFont
                                font.pixelSize: 12
                                color: Qt.rgba(1, 1, 1, 0.82)
                            }

                            GlassSwitch {
                                checked: audioConfig.raiseMaximumVolume
                                onToggled: audioConfig.raiseMaximumVolume = !audioConfig.raiseMaximumVolume
                            }
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // VIEW 2B: BLUETOOTH DEVICES SUB-VIEW
            // -----------------------------------------------------------------
            ColumnLayout {
                id: btView
                visible: root.currentView === "bt" || root.viewTransitionFrom === "bt"
                enabled: root.currentView === "bt"
                opacity: root.currentView === "bt" ? 1 : 0
                transform: Translate {
                    x: root.currentView === "bt" ? 0
                        : (root.viewTransitionFrom === "bt"
                            ? (root.viewTransitionDir > 0 ? -12 : 12)
                            : (root.viewTransitionDir > 0 ? 14 : -14))
                    Behavior on x {
                        enabled: root.currentView === "bt" || root.viewTransitionFrom === "bt"
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                anchors.fill: parent
                spacing: 10
                implicitHeight: Math.min(480, Math.max(240, btHeader.implicitHeight + (root.btActive && root.pairedBtDevices.length > 0 ? btList.contentHeight : 145) + 34))

                RowLayout {
                    id: btHeader
                    Layout.fillWidth: true
                    spacing: 8

                    GlassCircleBtn {
                        boxSize: 30
                        iconName: "go-previous"
                        tip: "Back"
                        onClicked: root.navigateTo("home")
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Bluetooth"
                        textFormat: Text.PlainText
                        font.family: root.uiFont
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: "#ffffff"
                    }

                    GlassSwitch {
                        visible: root.btAvailable
                        checked: root.btActive
                        onToggled: root.toggleBluetooth()
                    }

                    GlassCircleBtn {
                        boxSize: 30
                        iconName: "configure"
                        tip: "Bluetooth settings"
                        onClicked: {
                            root.expanded = false;
                            KCM.KCMLauncher.openSystemSettings("kcm_bluetooth");
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(1, 1, 1, 0.10)
                }

                // Bluetooth Off State
                Item {
                    visible: !root.btActive
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: 140

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 8

                        Kirigami.Icon {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            source: "bluetooth-disabled-symbolic"
                            isMask: true
                            color: Qt.rgba(1, 1, 1, 0.45)
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.btAvailable ? "Bluetooth is off" : "No Bluetooth adapter"
                            textFormat: Text.PlainText
                            font.family: root.uiFont
                            font.pixelSize: 13
                            color: Qt.rgba(1, 1, 1, 0.86)
                        }

                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            implicitWidth: turnOnTxt.implicitWidth + 24
                            implicitHeight: 30

                            Rectangle {
                                anchors.fill: parent
                                radius: 15
                                color: turnOnHover.hovered
                                    ? Qt.rgba(1, 1, 1, Math.min(0.38, root.cfgActiveFillOpacity + 0.05))
                                    : Qt.rgba(1, 1, 1, root.cfgActiveFillOpacity)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, Math.min(0.45, root.cfgActiveFillOpacity + 0.12))
                            }

                            Text {
                                id: turnOnTxt
                                anchors.centerIn: parent
                                text: root.btAvailable ? "Turn On" : "Bluetooth Settings"
                                textFormat: Text.PlainText
                                font.family: root.regularUiFont
                                font.pixelSize: 12
                                color: "#ffffff"
                            }

                            HoverHandler { id: turnOnHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleBluetooth()
                            }
                        }
                    }
                }

                // Empty Paired Devices State
                Item {
                    visible: root.btActive && root.pairedBtDevices.length === 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: 140

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 8

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "No paired devices"
                            textFormat: Text.PlainText
                            font.family: root.uiFont
                            font.pixelSize: 13
                            color: Qt.rgba(1, 1, 1, 0.86)
                        }

                        Item {
                            Layout.alignment: Qt.AlignHCenter
                            implicitWidth: pairBtnTxt.implicitWidth + 24
                            implicitHeight: 30

                            Rectangle {
                                anchors.fill: parent
                                radius: 15
                                color: pairBtnHover.hovered
                                    ? Qt.rgba(1, 1, 1, Math.min(0.38, root.cfgActiveFillOpacity + 0.05))
                                    : Qt.rgba(1, 1, 1, root.cfgActiveFillOpacity)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, Math.min(0.45, root.cfgActiveFillOpacity + 0.12))
                            }

                            Text {
                                id: pairBtnTxt
                                anchors.centerIn: parent
                                text: "Pair New Device"
                                textFormat: Text.PlainText
                                font.family: root.regularUiFont
                                font.pixelSize: 12
                                color: "#ffffff"
                            }

                            HoverHandler { id: pairBtnHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.expanded = false;
                                    KCM.KCMLauncher.openSystemSettings("kcm_bluetooth");
                                }
                            }
                        }
                    }
                }

                // Paired & Connected Devices List
                ListView {
                    id: btList
                    visible: root.btActive && root.pairedBtDevices.length > 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: Math.min(370, contentHeight)
                    clip: true
                    spacing: 6
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.pairedBtDevices

                    delegate: Item {
                        required property var modelData
                        readonly property var dev: modelData
                        readonly property bool isConnected: dev ? dev.connected : false
                        readonly property bool isBusy: dev && root.btBusyAddress === String(dev.address || "")
                        readonly property bool isError: dev && root.btErrorAddress === String(dev.address || "") && root.btErrorText.length > 0
                        readonly property int devBat: (dev && dev.battery && dev.battery.percentage !== undefined) ? dev.battery.percentage : -1

                        width: btList.width
                        implicitHeight: 50

                        Rectangle {
                            anchors.fill: parent
                            radius: 13
                            color: isConnected
                                ? Qt.rgba(1, 1, 1, btRowHover.hovered ? Math.min(0.36, root.cfgActiveFillOpacity + 0.02) : root.cfgActiveFillOpacity * 0.78)
                                : (btRowHover.hovered ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.04))
                            border.width: 1
                            border.color: isConnected
                                ? Qt.rgba(1, 1, 1, Math.min(0.42, root.cfgActiveFillOpacity + 0.10))
                                : Qt.rgba(1, 1, 1, 0.08)
                            Behavior on color { ColorAnimation { duration: 110 } }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                radius: 16
                                color: isConnected ? Qt.rgba(1, 1, 1, Math.min(0.36, root.cfgActiveFillOpacity + 0.03)) : Qt.rgba(1, 1, 1, 0.07)
                                border.width: 1
                                border.color: isConnected ? Qt.rgba(1, 1, 1, Math.min(0.44, root.cfgActiveFillOpacity + 0.12)) : Qt.rgba(1, 1, 1, 0.10)

                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: 19
                                    height: 19
                                    roundToIconSize: false
                                    smooth: true
                                    source: (dev && dev.icon)
                                        ? (dev.icon.endsWith("-symbolic") ? dev.icon : dev.icon + "-symbolic")
                                        : "bluetooth-active-symbolic"
                                    fallback: "bluetooth-active-symbolic"
                                    isMask: true
                                    color: isConnected ? "#ffffff" : Qt.rgba(1, 1, 1, 0.80)
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                Text {
                                    Layout.fillWidth: true
                                    text: dev ? (dev.friendlyName || dev.name || dev.address || "Device") : "Device"
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.family: isConnected ? root.uiFont : root.regularUiFont
                                    font.pixelSize: 12
                                    font.weight: isConnected ? Font.DemiBold : Font.Normal
                                    color: isConnected ? "#ffffff" : Qt.rgba(1, 1, 1, 0.88)
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: {
                                        if (isBusy) return isConnected ? "Disconnecting..." : "Connecting...";
                                        if (isError) return root.btErrorText;
                                        if (isConnected) {
                                            return devBat >= 0 ? ("Connected · " + devBat + "%") : "Connected";
                                        }
                                        return "Paired";
                                    }
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.family: root.regularUiFont
                                    font.pixelSize: 11
                                    color: isConnected ? Qt.rgba(1, 1, 1, 0.76) : (isError ? Qt.rgba(1, 1, 1, 0.84) : Qt.rgba(1, 1, 1, 0.52))
                                }
                            }

                            Text {
                                text: isBusy ? "..." : (isConnected ? "Disconnect" : "Connect")
                                textFormat: Text.PlainText
                                font.family: root.regularUiFont
                                font.pixelSize: 11
                                color: btRowHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.72)
                            }
                        }

                        HoverHandler { id: btRowHover }
                        MouseArea {
                            anchors.fill: parent
                            enabled: !isBusy
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.toggleBtDevice(dev)
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // VIEW 3: NOTIFICATIONS SUB-VIEW
            // -----------------------------------------------------------------
            ColumnLayout {
                id: notifView
                visible: root.currentView === "notif" || root.viewTransitionFrom === "notif"
                enabled: root.currentView === "notif"
                opacity: root.currentView === "notif" ? 1 : 0
                transform: Translate {
                    x: root.currentView === "notif" ? 0
                        : (root.viewTransitionFrom === "notif"
                            ? (root.viewTransitionDir > 0 ? -12 : 12)
                            : (root.viewTransitionDir > 0 ? 14 : -14))
                    Behavior on x {
                        enabled: root.currentView === "notif" || root.viewTransitionFrom === "notif"
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                anchors.fill: parent
                spacing: 10
                implicitHeight: Math.min(480, Math.max(240, notifHeader.implicitHeight + notifDndRow.implicitHeight + notifList.contentHeight + 44))
                property bool clearing: false

                Timer {
                    id: notifClearTimer
                    interval: 170
                    onTriggered: {
                        for (let i = notifModel.count - 1; i >= 0; i--) {
                            notifModel.close(notifModel.index(i, 0));
                        }
                        notifModel.clear(NotificationManager.Notifications.ClearExpired);
                        if (notifModel.count === 0) {
                            notifView.clearing = false;
                        } else {
                            notifClearSafetyTimer.restart();
                        }
                    }
                }

                Timer {
                    id: notifClearSafetyTimer
                    interval: 1200
                    onTriggered: {
                        if (notifView.clearing) notifView.clearing = false;
                    }
                }

                Connections {
                    target: notifModel
                    function onCountChanged() {
                        if (notifView.clearing && notifModel.count === 0) {
                            notifClearSafetyTimer.stop();
                            notifView.clearing = false;
                        }
                    }
                }

                RowLayout {
                    id: notifHeader
                    Layout.fillWidth: true
                    spacing: 8

                    GlassCircleBtn {
                        boxSize: 30
                        iconName: "go-previous"
                        tip: "Back"
                        onClicked: root.navigateTo("home")
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Notifications"
                        textFormat: Text.PlainText
                        font.family: root.uiFont
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: "#ffffff"
                    }

                    Item {
                        visible: notifModel.count > 0
                        opacity: notifView.clearing ? 0 : 1
                        enabled: !notifView.clearing
                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        implicitWidth: clearNotifTxt.implicitWidth + 16
                        implicitHeight: 28

                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: clearNotifHover.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.12)
                        }

                        Text {
                            id: clearNotifTxt
                            anchors.centerIn: parent
                            text: "Clear"
                            textFormat: Text.PlainText
                            font.family: root.regularUiFont
                            font.pixelSize: 11
                            color: Qt.rgba(1, 1, 1, 0.90)
                        }

                        HoverHandler { id: clearNotifHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (notifView.clearing) return;
                                notifView.clearing = true;
                                notifClearTimer.restart();
                            }
                        }
                    }

                    GlassCircleBtn {
                        boxSize: 30
                        iconName: "configure"
                        tip: "Notification settings"
                        onClicked: KCM.KCMLauncher.openSystemSettings("kcm_notifications")
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(1, 1, 1, 0.10)
                }

                RowLayout {
                    id: notifDndRow
                    Layout.fillWidth: true
                    spacing: 8

                    Kirigami.Icon {
                        Layout.preferredWidth: 14
                        Layout.preferredHeight: 14
                        source: "weather-clear-night-100"
                        isMask: true
                        color: Qt.rgba(1, 1, 1, 0.80)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Do Not Disturb"
                        textFormat: Text.PlainText
                        font.family: root.regularUiFont
                        font.pixelSize: 12
                        color: Qt.rgba(1, 1, 1, 0.88)
                    }

                    GlassSwitch {
                        checked: root.dndActive
                        onToggled: root.toggleDnd()
                    }
                }

                Item {
                    visible: notifModel.count === 0
                    opacity: (notifModel.count === 0 && !notifView.clearing) ? 1 : 0
                    transform: Translate {
                        y: notifView.clearing ? 6 : 0
                        Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    }
                    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: 130

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "No notifications"
                            textFormat: Text.PlainText
                            font.family: root.uiFont
                            font.pixelSize: 13
                            color: Qt.rgba(1, 1, 1, 0.86)
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.dndActive ? "Do Not Disturb is active" : "You are all caught up"
                            textFormat: Text.PlainText
                            font.family: root.regularUiFont
                            font.pixelSize: 11
                            color: Qt.rgba(1, 1, 1, 0.54)
                        }
                    }
                }

                ListView {
                    id: notifList
                    visible: notifModel.count > 0
                    enabled: !notifView.clearing
                    opacity: (notifModel.count > 0 && !notifView.clearing) ? 1 : 0
                    transform: Translate {
                        y: notifView.clearing ? 6 : 0
                        Behavior on y { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    }
                    Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: Math.min(360, contentHeight)
                    clip: true
                    spacing: 6
                    boundsBehavior: Flickable.StopAtBounds
                    model: notifModel
                    displaced: Transition {
                        NumberAnimation { properties: "x,y"; duration: 160; easing.type: Easing.OutCubic }
                    }

                    delegate: Item {
                        id: notifDelegateItem
                        required property int index
                        required property var model
                        property bool removing: false
                        property var persistentIndex: null

                        function animateDismiss() {
                            if (removing) return;
                            removing = true;
                            persistentIndex = notifModel.makePersistentModelIndex(notifModel.index(index, 0));
                            notifDismissTimer.restart();
                        }

                        Timer {
                            id: notifDismissTimer
                            interval: 145
                            onTriggered: {
                                const idx = root.resolveModelIndex(notifModel, notifDelegateItem.index, notifDelegateItem.persistentIndex);
                                if (idx) notifModel.close(idx);
                            }
                        }

                        width: notifList.width
                        implicitHeight: notifRowCol.implicitHeight + 16
                        enabled: !removing && !notifView.clearing
                        opacity: removing ? 0 : 1
                        transform: Translate {
                            x: removing ? 14 : 0
                            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        }
                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                        Rectangle {
                            anchors.fill: parent
                            radius: 13
                            color: notifItemHover.hovered ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.05)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.09)
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 9
                            spacing: 8

                            ColumnLayout {
                                id: notifRowCol
                                Layout.fillWidth: true
                                spacing: 2

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        text: model.applicationName || "System"
                                        textFormat: Text.PlainText
                                        font.family: root.uiFont
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        color: Qt.rgba(1, 1, 1, 0.92)
                                    }

                                    Text {
                                        text: root.formatRelativeTime(model.created, root.notifTimeTick)
                                        textFormat: Text.PlainText
                                        font.family: root.regularUiFont
                                        font.pixelSize: 11
                                        color: Qt.rgba(1, 1, 1, 0.50)
                                    }

                                    Item { Layout.fillWidth: true }
                                }

                                Text {
                                    readonly property string cleanSum: root.cleanNotifText(model.summary)
                                    visible: cleanSum.length > 0
                                        && cleanSum.toLowerCase() !== (model.applicationName || "").toLowerCase()
                                    Layout.fillWidth: true
                                    text: cleanSum
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.family: root.regularUiFont
                                    font.pixelSize: 12
                                    color: Qt.rgba(1, 1, 1, 0.88)
                                }

                                Text {
                                    readonly property string cleanBody: root.cleanNotifText(model.body)
                                    visible: cleanBody.length > 0
                                    Layout.fillWidth: true
                                    text: cleanBody
                                    textFormat: Text.PlainText
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    font.family: root.regularUiFont
                                    font.pixelSize: 11
                                    color: Qt.rgba(1, 1, 1, 0.64)
                                }
                            }

                            GlassCircleBtn {
                                Layout.alignment: Qt.AlignTop
                                boxSize: 24
                                iconName: "window-close-symbolic"
                                tip: "Dismiss"
                                enabled: !notifDelegateItem.removing && !notifView.clearing
                                onClicked: notifDelegateItem.animateDismiss()
                            }
                        }

                        HoverHandler { id: notifItemHover }
                        MouseArea {
                            anchors.fill: parent
                            anchors.rightMargin: 34
                            cursorShape: (model.hasDefaultAction
                                || (model.urls || []).length > 0
                                || (model.desktopEntry || "").length > 0
                                || (model.applicationName || "").length > 0)
                                ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                root.activateNotification(notifModel, index, notifList.Window.window, model);
                                root.expanded = false;
                            }
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // VIEW 4: CLIPBOARD SUB-VIEW
            // -----------------------------------------------------------------
            ColumnLayout {
                id: clipView
                visible: root.currentView === "clip" || root.viewTransitionFrom === "clip"
                enabled: root.currentView === "clip"
                opacity: root.currentView === "clip" ? 1 : 0
                transform: Translate {
                    x: root.currentView === "clip" ? 0
                        : (root.viewTransitionFrom === "clip"
                            ? (root.viewTransitionDir > 0 ? -12 : 12)
                            : (root.viewTransitionDir > 0 ? 14 : -14))
                    Behavior on x {
                        enabled: root.currentView === "clip" || root.viewTransitionFrom === "clip"
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                anchors.fill: parent
                spacing: 10
                implicitHeight: Math.min(480, Math.max(240, clipHeader.implicitHeight + clipList.contentHeight + 30))
                property bool clearing: false

                Timer {
                    id: clipClearTimer
                    interval: 170
                    onTriggered: {
                        clipboardModel.clearHistory();
                        Qt.callLater(function() { clipView.clearing = false; });
                    }
                }

                RowLayout {
                    id: clipHeader
                    Layout.fillWidth: true
                    spacing: 8

                    GlassCircleBtn {
                        boxSize: 30
                        iconName: "go-previous"
                        tip: "Back"
                        onClicked: root.navigateTo("home")
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Clipboard"
                        textFormat: Text.PlainText
                        font.family: root.uiFont
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: "#ffffff"
                    }

                    Item {
                        visible: clipboardModel.count > 0
                        opacity: clipView.clearing ? 0 : 1
                        enabled: !clipView.clearing
                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        implicitWidth: clearClipTxt.implicitWidth + 16
                        implicitHeight: 28

                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: clearClipHover.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.12)
                        }

                        Text {
                            id: clearClipTxt
                            anchors.centerIn: parent
                            text: "Clear"
                            textFormat: Text.PlainText
                            font.family: root.regularUiFont
                            font.pixelSize: 11
                            color: Qt.rgba(1, 1, 1, 0.90)
                        }

                        HoverHandler { id: clearClipHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (clipView.clearing) return;
                                clipView.clearing = true;
                                clipClearTimer.restart();
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(1, 1, 1, 0.10)
                }

                Item {
                    visible: clipboardModel.count === 0
                    opacity: (clipboardModel.count === 0 && !clipView.clearing) ? 1 : 0
                    transform: Translate {
                        y: clipView.clearing ? 6 : 0
                        Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    }
                    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    implicitHeight: 130

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "Clipboard empty"
                            textFormat: Text.PlainText
                            font.family: root.uiFont
                            font.pixelSize: 13
                            color: Qt.rgba(1, 1, 1, 0.86)
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "Copy text or links to save them here"
                            textFormat: Text.PlainText
                            font.family: root.regularUiFont
                            font.pixelSize: 11
                            color: Qt.rgba(1, 1, 1, 0.54)
                        }
                    }
                }

                ListView {
                    id: clipList
                    visible: clipboardModel.count > 0
                    enabled: !clipView.clearing
                    opacity: (clipboardModel.count > 0 && !clipView.clearing) ? 1 : 0
                    transform: Translate {
                        y: clipView.clearing ? 6 : 0
                        Behavior on y { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    }
                    Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: Math.min(410, contentHeight)
                    clip: true
                    spacing: 7
                    boundsBehavior: Flickable.StopAtBounds
                    model: clipboardModel
                    displaced: Transition {
                        NumberAnimation { properties: "x,y"; duration: 160; easing.type: Easing.OutCubic }
                    }

                    delegate: Item {
                        id: clipDelegateItem
                        required property int index
                        required property var model
                        property bool removing: false
                        property string pendingUuid: ""

                        function animateRemove() {
                            if (removing) return;
                            pendingUuid = String(model.uuid || "");
                            if (pendingUuid.length === 0) return;
                            removing = true;
                            clipRemoveTimer.restart();
                        }

                        Timer {
                            id: clipRemoveTimer
                            interval: 145
                            onTriggered: {
                                if (clipDelegateItem.pendingUuid.length > 0) {
                                    clipboardModel.remove(clipDelegateItem.pendingUuid);
                                }
                            }
                        }

                        readonly property bool isImage: root.cfgShowClipboardImages && Number(model.type) === 4

                        width: clipList.width
                        implicitHeight: isImage ? 104 : 42
                        enabled: !removing && !clipView.clearing
                        opacity: removing ? 0 : 1
                        transform: Translate {
                            x: removing ? 14 : 0
                            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        }
                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                        Rectangle {
                            anchors.fill: parent
                            radius: 12
                            color: index === 0
                                ? Qt.rgba(1, 1, 1, 0.15)
                                : (clipItemHover.hovered ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.05))
                            border.width: 1
                            border.color: index === 0 ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(1, 1, 1, 0.08)
                        }

                        // Image clipboard item: real thumbnail preview + dimensions
                        RowLayout {
                            visible: isImage
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 10

                            Item {
                                Layout.preferredWidth: 146
                                Layout.fillHeight: true

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 8
                                    color: Qt.rgba(0, 0, 0, 0.32)
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.10)
                                }

                                Image {
                                    id: clipThumb
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    visible: false
                                    cache: false
                                    asynchronous: true
                                    source: isImage ? model.decoration : ""
                                    sourceSize.height: 160
                                    fillMode: Image.PreserveAspectCrop
                                    smooth: true
                                }

                                Rectangle {
                                    id: clipThumbMask
                                    anchors.fill: clipThumb
                                    radius: 7
                                    visible: false
                                    layer.enabled: true
                                }

                                MultiEffect {
                                    anchors.fill: clipThumb
                                    source: clipThumb
                                    visible: clipThumb.status === Image.Ready
                                    maskEnabled: true
                                    maskSource: clipThumbMask
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    text: "Image"
                                    textFormat: Text.PlainText
                                    font.family: root.uiFont
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: index === 0 ? "#ffffff" : Qt.rgba(1, 1, 1, 0.88)
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: (model.imageSize && model.imageSize.width > 0)
                                        ? (model.imageSize.width + " x " + model.imageSize.height)
                                        : String(model.display || "").trim()
                                    textFormat: Text.PlainText
                                    font.family: root.regularUiFont
                                    font.pixelSize: 11
                                    color: Qt.rgba(1, 1, 1, 0.64)
                                }

                                Text {
                                    visible: index === 0
                                    text: "Active"
                                    textFormat: Text.PlainText
                                    font.family: root.regularUiFont
                                    font.pixelSize: 10
                                    color: Qt.rgba(1, 1, 1, 0.80)
                                }
                            }

                            GlassCircleBtn {
                                Layout.alignment: Qt.AlignTop
                                boxSize: 24
                                iconName: "window-close-symbolic"
                                tip: "Remove"
                                enabled: !clipDelegateItem.removing && !clipView.clearing
                                onClicked: clipDelegateItem.animateRemove()
                            }
                        }

                        // Text / URL clipboard item
                        RowLayout {
                            visible: !isImage
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 8
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: String(model.display || "").replace(/\s+/g, " ").trim()
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: root.regularUiFont
                                font.pixelSize: 12
                                color: index === 0 ? "#ffffff" : Qt.rgba(1, 1, 1, 0.84)
                            }

                            Text {
                                visible: index === 0
                                text: "Active"
                                textFormat: Text.PlainText
                                font.family: root.regularUiFont
                                font.pixelSize: 10
                                color: Qt.rgba(1, 1, 1, 0.78)
                            }

                            GlassCircleBtn {
                                boxSize: 24
                                iconName: "window-close-symbolic"
                                tip: "Remove"
                                enabled: !clipDelegateItem.removing && !clipView.clearing
                                onClicked: clipDelegateItem.animateRemove()
                            }
                        }

                        HoverHandler { id: clipItemHover }
                        MouseArea {
                            anchors.fill: parent
                            anchors.rightMargin: 34
                            cursorShape: Qt.PointingHandCursor
                            onClicked: clipboardModel.moveToTop(model.uuid)
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // VIEW 6 & 7: BACKGROUND APPS & DBUS MENU (Modular Component)
            // -----------------------------------------------------------------
            TrayAppsView {
                id: trayAppsView
                visible: root.currentView === "apps" || root.currentView === "app-menu"
                    || root.viewTransitionFrom === "apps" || root.viewTransitionFrom === "app-menu"
                enabled: root.currentView === "apps" || root.currentView === "app-menu"
                opacity: (root.currentView === "apps" || root.currentView === "app-menu") ? 1 : 0
                transform: Translate {
                    x: (root.currentView === "apps" || root.currentView === "app-menu") ? 0
                        : ((root.viewTransitionFrom === "apps" || root.viewTransitionFrom === "app-menu")
                            ? (root.viewTransitionDir > 0 ? -12 : 12)
                            : (root.viewTransitionDir > 0 ? 14 : -14))
                    Behavior on x {
                        enabled: root.currentView === "apps" || root.currentView === "app-menu"
                            || root.viewTransitionFrom === "apps" || root.viewTransitionFrom === "app-menu"
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                anchors.fill: parent
                backend: trayBackend
                uiFont: root.uiFont
                regularUiFont: root.regularUiFont
                moduleRadius: root.cfgModuleRadius
                moduleOpacity: root.cfgModuleOpacity
                activeFillOpacity: root.cfgActiveFillOpacity
                showingMenu: root.currentView === "app-menu"
                onBackToHome: {
                    trayBackend.clearMenuState();
                    root.navigateTo("home");
                }
                onOpenMenuRequested: root.navigateTo("app-menu")
                onBackToAppsList: {
                    trayBackend.clearMenuState();
                    root.navigateTo("apps");
                }
                onClosePopup: root.expanded = false
            }

            // -----------------------------------------------------------------
            // VIEW 8: POWER & BATTERY (Modular Component)
            // -----------------------------------------------------------------
            PowerView {
                id: powerView
                visible: root.currentView === "power" || root.viewTransitionFrom === "power"
                enabled: root.currentView === "power"
                opacity: root.currentView === "power" ? 1 : 0
                transform: Translate {
                    x: root.currentView === "power" ? 0
                        : (root.viewTransitionFrom === "power"
                            ? (root.viewTransitionDir > 0 ? -12 : 12)
                            : (root.viewTransitionDir > 0 ? 14 : -14))
                    Behavior on x {
                        enabled: root.currentView === "power" || root.viewTransitionFrom === "power"
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                anchors.fill: parent
                batteryControl: batteryModel
                profilesControl: powerProfiles
                inhibition: inhibitionControl
                uiFont: root.uiFont
                regularUiFont: root.regularUiFont
                moduleRadius: root.cfgModuleRadius
                moduleOpacity: root.cfgModuleOpacity
                activeFillOpacity: root.cfgActiveFillOpacity
                onBackToHome: root.navigateTo("home")
                onClosePopup: root.expanded = false
            }
        }
    }
}
