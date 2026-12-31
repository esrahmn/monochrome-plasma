/*
    Monochrome Plasma — Split Command Dock Launcher Plasmoid (C + Option 1)
    Slim left category rail with user profile & power/session cluster,
    paired with pill search, Grid/List toggle, Pinned Favorites, All Apps,
    Categories, and integrated Places view.
*/

import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Effects
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami
import org.kde.coreaddons as KCoreAddons
import org.kde.kcmutils as KCM
import org.kde.plasma.private.kicker as Kicker
import org.kde.plasma.private.sessions as Sessions

PlasmoidItem {
    id: root

    toolTipMainText: ""
    toolTipSubText: ""

    // Active rail selection:
    //   "pinned"   -> favoritesModel
    //   "all"      -> rootModel's "All Applications" submodel
    //   "places"   -> computerModel (Places & Storage)
    //   "cat:<idx>"-> category submodel from rootModel at index <idx>
    property string activeSection: "pinned"
    property int activeCategoryRow: -1
    property string activeSectionTitle: "Pinned"
    property string placesSubTab: "computer" // "computer" or "history"
    property string searchQuery: ""
    property string viewMode: Plasmoid.configuration.viewMode || "grid"
    property var activeRailItem: null
    property var activePlacesTabItem: null

    readonly property bool isSearching: searchQuery.trim().length > 0

    readonly property string defaultLauncherIcon: {
        const localIcon = StandardPaths.locate(StandardPaths.GenericDataLocation, "monochrome-plasma/launcher-icon.png");
        return localIcon && localIcon.toString().length > 0 ? localIcon : "monochrome-plasma";
    }

    readonly property string uiFont: "Inter"
    readonly property string regularUiFont: "Inter"

    // =========================================================================
    // KDE Native Backends (User, Session/Power, Apps, Favorites, Places, Search)
    // =========================================================================
    KCoreAddons.KUser {
        id: kuser
    }

    Sessions.SessionManagement {
        id: session
    }

    Kicker.ProcessRunner {
        id: processRunner
    }

    Kicker.RootModel {
        id: rootModel

        autoPopulate: false
        appletInterface: root
        flat: false
        sorted: true
        showSeparators: false
        showAllApps: true
        showAllAppsCategorized: false
        showRecentApps: false
        showRecentDocs: false
        showRecentFolders: false
        showPowerSession: false
        showFavoritesPlaceholder: false
        showRootSeparator: false
        highlightNewlyInstalledApps: false

        Component.onCompleted: {
            favoritesModel.initForClient("org.kde.plasma.favorites.applications");
            rootModel.refresh();
        }
    }

    Kicker.ComputerModel {
        id: computerModel
        appletInterface: root
        systemApplications: ["systemsettings.desktop", "org.kde.kinfocenter.desktop", "org.kde.discover.desktop"]
    }

    Kicker.RecentUsageModel {
        id: recentUsageModel
    }

    Kicker.RunnerModel {
        id: runnerModel
        appletInterface: root
        favoritesModel: rootModel.favoritesModel
        mergeResults: true
        query: root.searchQuery
    }

    // Locate the "All Applications" row inside rootModel (usually row 0 when showAllApps: true)
    function findAllAppsRow() {
        const total = rootModel.count || 0;
        for (let i = 0; i < total; ++i) {
            const idx = rootModel.index(i, 0);
            const title = String(rootModel.data(idx, Qt.DisplayRole) || "");
            if (title.toLowerCase() === "all applications" || title.toLowerCase() === "semua aplikasi") {
                return i;
            }
        }
        return total > 0 ? 0 : -1;
    }

    // Resolve the currently active QAbstractItemModel for the right pane
    readonly property var activeAppModel: {
        // Bind to rootModel.count so we re-evaluate once populated
        const _rc = rootModel.count;
        if (root.isSearching) {
            return (runnerModel.count > 0) ? runnerModel.modelForRow(0) : null;
        }
        if (root.activeSection === "pinned") {
            return rootModel.favoritesModel;
        }
        if (root.activeSection === "all") {
            const allRow = findAllAppsRow();
            return allRow >= 0 ? rootModel.modelForRow(allRow) : null;
        }
        if (root.activeSection === "category" && root.activeCategoryRow >= 0 && root.activeCategoryRow < _rc) {
            return rootModel.modelForRow(root.activeCategoryRow);
        }
        return null;
    }

    function sectionOrder(section, catRow) {
        if (section === "pinned") return 0;
        if (section === "all") return 1;
        if (section === "places") return 2;
        return 3 + (catRow !== undefined && catRow >= 0 ? catRow : 0);
    }

    function selectSection(section, title, catRow) {
        const oldOrder = root.sectionOrder(root.activeSection, root.activeCategoryRow);
        root.searchQuery = "";
        if (root.fullRepresentationItem && root.fullRepresentationItem.closeMenus) {
            root.fullRepresentationItem.closeMenus();
        }
        root.activeSection = section;
        root.activeSectionTitle = title;
        const nextRow = (catRow !== undefined) ? catRow : -1;
        root.activeCategoryRow = nextRow;
        const newOrder = root.sectionOrder(section, nextRow);
        if (root.fullRepresentationItem && root.fullRepresentationItem.animateContent) {
            root.fullRepresentationItem.animateContent("slide", newOrder >= oldOrder ? 1 : -1);
        }
    }

    function selectPlacesSubTab(tab) {
        if (root.placesSubTab === tab) return;
        const oldIdx = root.placesSubTab === "history" ? 1 : 0;
        root.placesSubTab = tab;
        const newIdx = tab === "history" ? 1 : 0;
        if (root.fullRepresentationItem && root.fullRepresentationItem.animateContent) {
            root.fullRepresentationItem.animateContent("subtab", newIdx >= oldIdx ? 1 : -1);
        }
    }

    function toggleViewMode() {
        root.viewMode = (root.viewMode === "grid") ? "list" : "grid";
        Plasmoid.configuration.viewMode = root.viewMode;
        if (root.fullRepresentationItem && root.fullRepresentationItem.animateContent) {
            root.fullRepresentationItem.animateContent("mode", 0);
        }
    }

    onIsSearchingChanged: {
        if (root.fullRepresentationItem && root.fullRepresentationItem.animateContent) {
            if (root.isSearching) {
                root.fullRepresentationItem.animateContent("pop", 1);
            } else {
                root.fullRepresentationItem.animateContent("slide", -1);
            }
        }
    }

    function launchFromModel(targetModel, rowIdx) {
        if (!targetModel) return;
        const ok = targetModel.trigger(rowIdx, "", null);
        if (ok) {
            root.expanded = false;
        }
    }

    function isAppPinned(favId) {
        if (!favId || !rootModel.favoritesModel) return false;
        return rootModel.favoritesModel.isFavorite(favId);
    }

    function togglePin(favId) {
        if (!favId || !rootModel.favoritesModel) return;
        if (rootModel.favoritesModel.isFavorite(favId)) {
            rootModel.favoritesModel.removeFavorite(favId);
        } else {
            rootModel.favoritesModel.addFavorite(favId);
        }
    }

    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground
    preferredRepresentation: compactRepresentation

    onExpandedChanged: {
        if (root.expanded) {
            root.searchQuery = "";
            if (rootModel.count === 0) {
                rootModel.refresh();
            }
            focusSearchTimer.restart();
        } else {
            root.searchQuery = "";
            if (root.fullRepresentationItem && root.fullRepresentationItem.closeMenus) {
                root.fullRepresentationItem.closeMenus();
            }
        }
    }

    Timer {
        id: focusSearchTimer
        interval: 30
        repeat: false
        onTriggered: {
            if (root.fullRepresentationItem && root.fullRepresentationItem.focusSearch) {
                root.fullRepresentationItem.focusSearch();
            }
        }
    }

    // =========================================================================
    // Compact Representation — Top-Left Panel Launcher Icon (full panel height)
    // =========================================================================
    compactRepresentation: Item {
        id: compactRoot

        Layout.minimumWidth: height
        Layout.preferredWidth: height
        Layout.maximumWidth: height
        Layout.fillHeight: true

        Kirigami.Icon {
            anchors.fill: parent
            source: Plasmoid.configuration.icon || root.defaultLauncherIcon
            active: compactHover.hovered || root.expanded
            smooth: true
            roundToIconSize: false
        }

        HoverHandler {
            id: compactHover
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.expanded = !root.expanded
        }
    }

    // =========================================================================
    // Full Representation — C. Split Command Dock + Option 1
    // =========================================================================
    fullRepresentation: Item {
        id: fullRoot

        Layout.minimumWidth: 640
        Layout.preferredWidth: 680
        Layout.maximumWidth: 760
        Layout.minimumHeight: 540
        Layout.preferredHeight: 570
        Layout.maximumHeight: 660

        function focusSearch() {
            searchInput.forceActiveFocus();
        }

        function closeMenus() {
            if (sessionMenu.visible) sessionMenu.close();
            if (appContextMenu.visible) appContextMenu.close();
        }

        property Item pinnedDragView: null

        function beginPinnedExternalDrag(view, url, previewItem) {
            if (!url || url.toString().length === 0 || pinnedDragView !== null) {
                return;
            }
            view.externalDrag = true;
            pinnedDragView = view;
            externalDragSource.dragUrl = url;
            externalDragSource.dragImage = "";
            if (previewItem) {
                externalDragSource.Drag.hotSpot.x = previewItem.width / 2;
                externalDragSource.Drag.hotSpot.y = previewItem.height / 2;
                previewItem.grabToImage(function(result) {
                    if (!view.externalDrag || !view.isDragging) {
                        view.externalDrag = false;
                        pinnedDragView = null;
                        return;
                    }
                    externalDragSource.dragImage = result.url;
                    view.isDragging = false;
                    view.dragIndex = -1;
                    view.hoverIndex = -1;
                    externalDragSource.Drag.active = true;
                });
            } else {
                view.isDragging = false;
                view.dragIndex = -1;
                view.hoverIndex = -1;
                externalDragSource.Drag.active = true;
            }
        }

        function toggleSessionMenu(anchorItem, xOff, yOff) {
            if (sessionMenu.visible) {
                sessionMenu.close();
                return;
            }
            if (Date.now() - sessionMenu.lastClosedMs < 220) {
                return;
            }
            sessionMenu.popup(anchorItem, xOff, yOff);
        }

        // Minimal borderless translucent hover hint

        // Native Plasma context menu for right-click Pin/Unpin + Desktop actions
        PlasmaComponents3.Menu {
            id: appContextMenu
            property var targetModel: null
            property int targetRow: -1
            property string targetFavId: ""
            property var extraActions: []

            PlasmaComponents3.MenuItem {
                visible: appContextMenu.targetFavId.length > 0
                text: root.isAppPinned(appContextMenu.targetFavId) ? "Unpin from Pinned" : "Pin to Pinned"
                icon.name: root.isAppPinned(appContextMenu.targetFavId) ? "window-unpin" : "pin"
                onTriggered: root.togglePin(appContextMenu.targetFavId)
            }

            Repeater {
                model: appContextMenu.extraActions || []
                delegate: PlasmaComponents3.MenuItem {
                    visible: modelData && modelData.type !== "separator" && modelData.text && modelData.actionId !== "_kicker_favorite_remove" && modelData.actionId !== "_kicker_favorite_add" && modelData.actionId !== "_kicker_favorite_add_to_activity"
                    text: modelData ? (modelData.text || "") : ""
                    icon.name: modelData ? (modelData.icon || "") : ""
                    onTriggered: {
                        if (appContextMenu.targetModel && modelData) {
                            const ok = appContextMenu.targetModel.trigger(appContextMenu.targetRow, modelData.actionId || "", modelData.actionArgument || null);
                            if (ok) root.expanded = false;
                        }
                    }
                }
            }
        }

        // Native Plasma Session menu (Lock, Log Out, Switch User, Edit Applications)
        PlasmaComponents3.Menu {
            id: sessionMenu
            property double lastClosedMs: 0
            closePolicy: QQC2.Popup.CloseOnEscape | QQC2.Popup.CloseOnPressOutside
            onClosed: lastClosedMs = Date.now()

            PlasmaComponents3.MenuItem {
                text: "Lock Screen"
                icon.name: "system-lock-screen-symbolic"
                enabled: session.canLock
                onTriggered: {
                    root.expanded = false;
                    session.lock();
                }
            }

            PlasmaComponents3.MenuItem {
                text: "Log Out"
                icon.name: "system-log-out-symbolic"
                enabled: session.canLogout
                onTriggered: {
                    root.expanded = false;
                    session.requestLogout();
                }
            }

            PlasmaComponents3.MenuItem {
                text: "Switch User"
                icon.name: "system-switch-user-symbolic"
                enabled: session.canSwitchUser
                onTriggered: {
                    root.expanded = false;
                    session.switchUser();
                }
            }

            PlasmaComponents3.MenuSeparator {}

            PlasmaComponents3.MenuItem {
                text: "Edit Applications..."
                icon.name: "document-edit-symbolic"
                onTriggered: {
                    root.expanded = false;
                    processRunner.runMenuEditor();
                }
            }
        }

        function openAppContextMenu(parentItem, modelObj, rowIdx, favId, actions) {
            appContextMenu.targetModel = modelObj;
            appContextMenu.targetRow = rowIdx;
            appContextMenu.targetFavId = favId || "";
            appContextMenu.extraActions = actions || [];
            appContextMenu.popup(parentItem);
        }

        ParallelAnimation {
            id: contentTransitionAnim
            NumberAnimation { target: contentStack; property: "slideOffsetX"; to: 0; duration: 200; easing.type: Easing.OutCubic }
            NumberAnimation { target: contentStack; property: "slideOffsetY"; to: 0; duration: 180; easing.type: Easing.OutCubic }
            NumberAnimation { target: contentStack; property: "slideScale"; to: 1; duration: 190; easing.type: Easing.OutCubic }
            NumberAnimation { target: contentStack; property: "slideOpacity"; to: 1; duration: 170; easing.type: Easing.OutCubic }
        }

        function animateContent(style, dir) {
            contentTransitionAnim.stop();
            if (style === "slide") {
                contentStack.slideOffsetX = dir >= 0 ? 22 : -22;
                contentStack.slideOffsetY = 0;
                contentStack.slideScale = 1;
                contentStack.slideOpacity = 0.35;
            } else if (style === "subtab") {
                contentStack.slideOffsetX = dir >= 0 ? 18 : -18;
                contentStack.slideOffsetY = 0;
                contentStack.slideScale = 1;
                contentStack.slideOpacity = 0.55;
            } else if (style === "mode") {
                contentStack.slideOffsetX = 0;
                contentStack.slideOffsetY = 4;
                contentStack.slideScale = 0.95;
                contentStack.slideOpacity = 0.4;
            } else {
                contentStack.slideOffsetX = 0;
                contentStack.slideOffsetY = 10;
                contentStack.slideScale = 0.97;
                contentStack.slideOpacity = 0.35;
            }
            contentTransitionAnim.restart();
        }

        // Main Split Row
        RowLayout {
            anchors.fill: parent
            spacing: 0

            // =================================================================
            // LEFT RAIL: User Profile + Categories + Power/Session Cluster
            // =================================================================
            Item {
                id: leftRail
                Layout.preferredWidth: 192
                Layout.fillHeight: true

                // Subtle inset vertical hairline divider
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.topMargin: 10
                    anchors.bottomMargin: 10
                    anchors.right: parent.right
                    width: 1
                    color: Qt.rgba(1, 1, 1, 0.07)
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 10
                    anchors.topMargin: 10
                    anchors.bottomMargin: 10
                    spacing: 8

                    // 1. User Profile Card (click opens System Settings -> Users)
                    Rectangle {
                        id: userCard
                        Layout.fillWidth: true
                        Layout.preferredHeight: 46
                        radius: 8
                        color: userHover.hovered
                            ? Qt.rgba(1, 1, 1, 0.08)
                            : "transparent"

                        Behavior on color { ColorAnimation { duration: 110 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 10

                            // Circular Avatar
                            Item {
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 15
                                    color: Qt.rgba(1, 1, 1, 0.12)
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.20)
                                }

                                Image {
                                    id: avatarImg
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    source: kuser.faceIconUrl
                                    fillMode: Image.PreserveAspectCrop
                                    visible: false
                                    sourceSize: Qt.size(60, 60)
                                }

                                Rectangle {
                                    id: avatarMask
                                    anchors.fill: parent
                                    radius: 15
                                    visible: false
                                    layer.enabled: true
                                }

                                MultiEffect {
                                    anchors.fill: parent
                                    source: avatarImg
                                    visible: avatarImg.status === Image.Ready
                                    maskEnabled: true
                                    maskSource: avatarMask
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: avatarImg.status !== Image.Ready
                                    text: (kuser.loginName || "U").charAt(0).toUpperCase()
                                    font.family: root.uiFont
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    color: Qt.rgba(1, 1, 1, 0.92)
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: (kuser.fullName && kuser.fullName.length > 0) ? kuser.fullName : (kuser.loginName || "User")
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: root.uiFont
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                color: Qt.rgba(1, 1, 1, 0.95)
                            }
                        }

                        HoverHandler { id: userHover }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.expanded = false;
                                KCM.KCMLauncher.openSystemSettings("kcm_users");
                            }
                        }

                    }

                    // Hairline below profile
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.leftMargin: 6
                        Layout.rightMargin: 6
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.07)
                    }

                    // 2. Scrollable Category Rail (Pinned, All Apps, Places + Dynamic Categories)
                    Flickable {
                        id: railFlick
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentWidth: width
                        contentHeight: railCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Rectangle {
                            id: railIndicator
                            x: 0
                            y: root.activeRailItem ? root.activeRailItem.y : 0
                            width: railCol.width
                            height: root.activeRailItem ? root.activeRailItem.height : 0
                            radius: 8
                            color: Qt.rgba(1, 1, 1, 0.11)
                            opacity: root.activeRailItem !== null ? 1 : 0
                            Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                            Behavior on height { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }

                        ColumnLayout {
                            id: railCol
                            width: railFlick.width
                            spacing: 2

                            // Helper inline component for rail buttons
                            component RailItem: Rectangle {
                                property string label: ""
                                property string iconSource: ""
                                property bool active: false
                                signal triggered()

                                Layout.fillWidth: true
                                Layout.preferredHeight: 30
                                radius: 8
                                color: active
                                    ? "transparent"
                                    : (itemHover.hovered ? Qt.rgba(1, 1, 1, 0.05) : "transparent")
                                scale: itemPress.pressed ? 0.97 : 1.0

                                Behavior on color { ColorAnimation { duration: 100 } }
                                Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                                onActiveChanged: {
                                    if (active) root.activeRailItem = this;
                                    else if (root.activeRailItem === this) root.activeRailItem = null;
                                }
                                Component.onCompleted: if (active) root.activeRailItem = this;

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 9

                                    Kirigami.Icon {
                                        Layout.preferredWidth: 16
                                        Layout.preferredHeight: 16
                                        source: iconSource
                                        smooth: true
                                        opacity: active ? 1.0 : 0.72
                                        scale: active ? 1.08 : 1.0
                                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                        Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: label
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        font.family: active ? root.uiFont : root.regularUiFont
                                        font.pixelSize: 13
                                        font.weight: active ? Font.Medium : Font.Normal
                                        color: active ? Qt.rgba(1, 1, 1, 0.96) : Qt.rgba(1, 1, 1, 0.68)
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                    }
                                }

                                HoverHandler { id: itemHover }

                                MouseArea {
                                    id: itemPress
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: parent.triggered()
                                }
                            }

                            RailItem {
                                label: "Pinned"
                                iconSource: "bookmarks"
                                active: !root.isSearching && root.activeSection === "pinned"
                                onTriggered: root.selectSection("pinned", "Pinned")
                            }

                            RailItem {
                                label: "All Apps"
                                iconSource: "view-grid-symbolic"
                                active: !root.isSearching && root.activeSection === "all"
                                onTriggered: root.selectSection("all", "All Applications")
                            }

                            RailItem {
                                label: "Places"
                                iconSource: "compass"
                                active: !root.isSearching && root.activeSection === "places"
                                onTriggered: root.selectSection("places", "Places")
                            }

                            // Divider before App Categories
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.topMargin: 5
                                Layout.bottomMargin: 5
                                Layout.leftMargin: 8
                                Layout.rightMargin: 8
                                height: 1
                                color: Qt.rgba(1, 1, 1, 0.07)
                            }

                            // Dynamic KDE Application Categories
                            Repeater {
                                model: rootModel

                                delegate: RailItem {
                                    readonly property string rawTitle: String(model.display || "")
                                    readonly property bool isAllAppsRow: rawTitle.toLowerCase() === "all applications" || rawTitle.toLowerCase() === "semua aplikasi"
                                    visible: !isAllAppsRow && !model.isSeparator && rawTitle.length > 0
                                    Layout.preferredHeight: visible ? 29 : 0
                                    label: rawTitle
                                    iconSource: {
                                        const dec = String(model.decoration || "");
                                        if (dec.toLowerCase() === "wine") return "applications-other-symbolic";
                                        return dec || "applications-other-symbolic";
                                    }
                                    active: !root.isSearching && root.activeSection === "category" && root.activeCategoryRow === index
                                    onTriggered: root.selectSection("category", rawTitle, index)
                                }
                            }
                        }
                    }

                    // Hairline above Power Cluster
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.leftMargin: 6
                        Layout.rightMargin: 6
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.08)
                    }

                    // 3. Bottom-Left Power & Session Cluster (Option 1)
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4
                        spacing: 6

                        component PowerBtn: Rectangle {
                            property string iconName: ""
                            property string tipText: ""
                            property bool highlighted: false
                            property bool enabledAction: true
                            signal triggered()

                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 8
                            opacity: enabledAction ? 1.0 : 0.30
                            color: highlighted
                                ? Qt.rgba(1, 1, 1, 0.14)
                                : (pHover.hovered && enabledAction ? Qt.rgba(1, 1, 1, 0.09) : "transparent")

                            Behavior on color { ColorAnimation { duration: 100 } }

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 15
                                height: 15
                                source: iconName
                                isMask: true
                                color: pHover.hovered || highlighted ? Qt.rgba(1, 1, 1, 0.98) : Qt.rgba(1, 1, 1, 0.72)
                            }

                            HoverHandler { id: pHover }

                            MouseArea {
                                anchors.fill: parent
                                enabled: parent.enabledAction
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: parent.triggered()
                            }

                        }

                        PowerBtn {
                            iconName: "system-suspend"
                            tipText: "Sleep"
                            enabledAction: session.canSuspend
                            onTriggered: {
                                root.expanded = false;
                                session.suspend();
                            }
                        }

                        PowerBtn {
                            iconName: "system-reboot"
                            tipText: "Restart"
                            enabledAction: session.canReboot
                            onTriggered: {
                                root.expanded = false;
                                session.requestReboot();
                            }
                        }

                        PowerBtn {
                            iconName: "system-shutdown"
                            tipText: "Shut Down"
                            enabledAction: session.canShutdown
                            onTriggered: {
                                root.expanded = false;
                                session.requestShutdown();
                            }
                        }

                        PowerBtn {
                            id: sessionBtn
                            iconName: "application-menu"
                            tipText: "Session"
                            highlighted: sessionMenu.visible
                            onTriggered: fullRoot.toggleSessionMenu(sessionBtn, 0, -sessionMenu.implicitHeight - 6)
                        }
                    }
                }
            }

            // =================================================================
            // RIGHT MAIN CANVAS: Search + View Toggle + Grid / List / Places
            // =================================================================
            Item {
                id: rightPane
                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 12

                    // Top Search Pill + Grid/List Toggle
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 34
                            radius: 17
                            color: Qt.rgba(1, 1, 1, searchInput.activeFocus ? 0.09 : 0.06)
                            border.width: 1
                            border.color: searchInput.activeFocus
                                ? Qt.rgba(1, 1, 1, 0.24)
                                : Qt.rgba(1, 1, 1, 0.10)

                            Behavior on color { ColorAnimation { duration: 110 } }
                            Behavior on border.color { ColorAnimation { duration: 110 } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10
                                spacing: 8

                                Kirigami.Icon {
                                    Layout.preferredWidth: 14
                                    Layout.preferredHeight: 14
                                    source: "search"
                                    isMask: true
                                    color: Qt.rgba(1, 1, 1, 0.48)
                                }

                                TextInput {
                                    id: searchInput
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    text: root.searchQuery
                                    onTextEdited: root.searchQuery = text
                                    font.family: root.regularUiFont
                                    font.pixelSize: 13
                                    color: Qt.rgba(1, 1, 1, 0.95)
                                    selectionColor: Qt.rgba(1, 1, 1, 0.26)
                                    selectedTextColor: "#ffffff"
                                    clip: true

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: !searchInput.text && !searchInput.inputMethodComposing
                                        text: "Search apps..."
                                        font.family: root.regularUiFont
                                        font.pixelSize: 13
                                        color: Qt.rgba(1, 1, 1, 0.38)
                                    }

                                    Keys.onEscapePressed: {
                                        if (sessionMenu.visible) {
                                            sessionMenu.close();
                                        } else if (root.searchQuery.length > 0) {
                                            root.searchQuery = "";
                                        } else {
                                            root.expanded = false;
                                        }
                                    }

                                    Keys.onReturnPressed: {
                                        if (root.isSearching && root.activeAppModel && root.activeAppModel.count > 0) {
                                            root.launchFromModel(root.activeAppModel, searchListView.currentIndex >= 0 ? searchListView.currentIndex : 0);
                                        }
                                    }

                                    Keys.onEnterPressed: Keys.onReturnPressed(event)

                                    Keys.onDownPressed: {
                                        if (root.isSearching && searchListView.count > 0) {
                                            searchListView.currentIndex = Math.min(searchListView.count - 1, searchListView.currentIndex + 1);
                                        }
                                    }

                                    Keys.onUpPressed: {
                                        if (root.isSearching && searchListView.count > 0) {
                                            searchListView.currentIndex = Math.max(0, searchListView.currentIndex - 1);
                                        }
                                    }
                                }

                                Item {
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    visible: root.searchQuery.length > 0

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        width: 12
                                        height: 12
                                        source: "edit-clear-symbolic"
                                        isMask: true
                                        color: clearHover.hovered ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(1, 1, 1, 0.50)
                                    }

                                    HoverHandler { id: clearHover }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.searchQuery = "";
                                            searchInput.forceActiveFocus();
                                        }
                                    }
                                }
                            }
                        }

                        // Grid / List View Toggle Pill
                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            radius: 17
                            visible: !root.isSearching && root.activeSection !== "places"
                            color: viewToggleHover.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.05)
                            border.width: 1
                            border.color: viewToggleHover.hovered ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.09)
                            scale: viewTogglePress.pressed ? 0.94 : 1.0

                            Behavior on color { ColorAnimation { duration: 100 } }
                            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 15
                                height: 15
                                source: root.viewMode === "grid" ? "view-list-symbolic" : "view-grid-symbolic"
                                isMask: true
                                color: Qt.rgba(1, 1, 1, 0.80)
                                scale: viewToggleHover.hovered ? 1.08 : 1.0
                                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }
                            }

                            HoverHandler { id: viewToggleHover }
                            MouseArea {
                                id: viewTogglePress
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleViewMode()
                            }

                        }
                    }

                    // Section Title + Count Row
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 4
                        Layout.rightMargin: 4

                        Text {
                            text: root.isSearching
                                ? "Search Results"
                                : root.activeSectionTitle
                            textFormat: Text.PlainText
                            font.family: root.uiFont
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Qt.rgba(1, 1, 1, 0.52)
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            visible: !root.isSearching && root.activeSection !== "places" && root.activeAppModel !== null
                            text: root.activeAppModel ? (root.activeAppModel.count + " apps") : ""
                            textFormat: Text.PlainText
                            font.family: root.regularUiFont
                            font.pixelSize: 11
                            color: Qt.rgba(1, 1, 1, 0.34)
                        }

                        // Sub-tab switch inside Places (Computer & Places | History)
                        Item {
                            visible: !root.isSearching && root.activeSection === "places"
                            Layout.preferredWidth: placesSubRow.implicitWidth
                            Layout.preferredHeight: 22

                            Rectangle {
                                id: placesSubIndicator
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.activePlacesTabItem ? root.activePlacesTabItem.x : 0
                                width: root.activePlacesTabItem ? root.activePlacesTabItem.width : 0
                                height: 22
                                radius: 11
                                color: Qt.rgba(1, 1, 1, 0.14)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.18)
                                opacity: root.activePlacesTabItem !== null ? 1 : 0
                                Behavior on x { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                                Behavior on width { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                                Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                            }

                            Row {
                                id: placesSubRow
                                spacing: 4

                                Repeater {
                                    model: [
                                        { id: "computer", label: "Computer" },
                                        { id: "history", label: "History" }
                                    ]
                                    delegate: Rectangle {
                                        id: placesTabItem
                                        readonly property bool sel: root.placesSubTab === modelData.id
                                        height: 22
                                        width: subLbl.implicitWidth + 16
                                        radius: 11
                                        color: subHov.hovered ? Qt.rgba(1, 1, 1, 0.07) : "transparent"
                                        border.width: 1
                                        border.color: subHov.hovered ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                                        scale: subPress.pressed ? 0.96 : 1.0
                                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                        Behavior on color { ColorAnimation { duration: 100 } }
                                        Behavior on border.color { ColorAnimation { duration: 100 } }

                                        onSelChanged: {
                                            if (sel) root.activePlacesTabItem = this;
                                            else if (root.activePlacesTabItem === this) root.activePlacesTabItem = null;
                                        }
                                        Component.onCompleted: if (sel) root.activePlacesTabItem = this;

                                        Text {
                                            id: subLbl
                                            anchors.centerIn: parent
                                            text: modelData.label
                                            textFormat: Text.PlainText
                                            font.family: sel ? root.uiFont : root.regularUiFont
                                            font.pixelSize: 11
                                            color: sel ? Qt.rgba(1, 1, 1, 0.95) : Qt.rgba(1, 1, 1, 0.52)
                                            Behavior on color { ColorAnimation { duration: 110 } }
                                        }

                                        HoverHandler { id: subHov }
                                        MouseArea {
                                            id: subPress
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.selectPlacesSubTab(modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // =========================================================
                    // CONTENT STACK: Search List | Places | App Grid | App List
                    // =========================================================
                    Item {
                        id: contentStack
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        transformOrigin: Item.Center
                        property real slideOffsetX: 0
                        property real slideOffsetY: 0
                        property real slideScale: 1
                        property real slideOpacity: 1
                        transform: Translate { x: contentStack.slideOffsetX; y: contentStack.slideOffsetY }
                        scale: contentStack.slideScale
                        opacity: contentStack.slideOpacity

                        // 1. SEARCH RESULTS VIEW
                        ListView {
                            id: searchListView
                            anchors.fill: parent
                            visible: root.isSearching
                            clip: true
                            spacing: 3
                            model: root.isSearching ? root.activeAppModel : null
                            boundsBehavior: Flickable.StopAtBounds
                            currentIndex: 0

                            onModelChanged: currentIndex = 0

                            QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                                policy: QQC2.ScrollBar.AsNeeded
                            }

                            delegate: Rectangle {
                                id: searchTile
                                width: searchListView.width - 4
                                height: 48
                                radius: 12
                                readonly property url appUrl: model.url || ""
                                property real reveal: 0
                                opacity: reveal
                                transformOrigin: Item.Center
                                transform: Translate {
                                    y: (1 - searchTile.reveal) * 10
                                    Behavior on y { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                                }
                                scale: 0.97 + 0.03 * searchTile.reveal
                                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }

                                Timer {
                                    id: searchRevealTimer
                                    interval: Math.max(0, Math.min(index, 8)) * 18
                                    onTriggered: searchTile.reveal = 1
                                }
                                Component.onCompleted: {
                                    if (index >= 8) {
                                        searchTile.reveal = 1;
                                    } else {
                                        searchRevealTimer.restart();
                                    }
                                }
                                color: (searchItemHover.hovered || ListView.isCurrentItem)
                                    ? Qt.rgba(1, 1, 1, 0.10)
                                    : "transparent"
                                border.width: 1
                                border.color: (searchItemHover.hovered || ListView.isCurrentItem)
                                    ? Qt.rgba(1, 1, 1, 0.12)
                                    : "transparent"

                                Drag.dragType: Drag.Automatic
                                Drag.supportedActions: Qt.CopyAction
                                Drag.mimeData: {
                                    const url = searchTile.appUrl;
                                    return url.toString().length > 0 ? { "text/uri-list": [url] } : {};
                                }
                                DragHandler {
                                    id: searchExternalDrag
                                    target: null
                                    enabled: searchTile.appUrl.toString().length > 0
                                    dragThreshold: 8
                                    onActiveChanged: {
                                        if (active) {
                                            searchTile.grabToImage(function(result) {
                                                if (!searchExternalDrag.active) return;
                                                searchTile.Drag.imageSource = result.url;
                                                searchTile.Drag.hotSpot.x = searchTile.width / 2;
                                                searchTile.Drag.hotSpot.y = searchTile.height / 2;
                                                searchTile.Drag.active = true;
                                            });
                                        } else {
                                            searchTile.Drag.active = false;
                                        }
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 12
                                    spacing: 12

                                    Kirigami.Icon {
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        source: model.decoration
                                        smooth: true
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            Layout.fillWidth: true
                                            text: model.display || ""
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            font.family: root.uiFont
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                            color: Qt.rgba(1, 1, 1, 0.94)
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            visible: text.length > 0
                                            text: model.description || model.group || ""
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            font.family: root.regularUiFont
                                            font.pixelSize: 11
                                            color: Qt.rgba(1, 1, 1, 0.44)
                                        }
                                    }
                                }

                                HoverHandler {
                                    id: searchItemHover
                                    onHoveredChanged: if (hovered) searchListView.currentIndex = index
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            fullRoot.openAppContextMenu(parent, root.activeAppModel, index, model.favoriteId, model.hasActionList ? model.actionList : []);
                                        } else {
                                            root.launchFromModel(root.activeAppModel, index);
                                        }
                                    }
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: root.isSearching && searchListView.count === 0 && !runnerModel.querying
                                text: "No matches for \"" + root.searchQuery + "\""
                                font.family: root.regularUiFont
                                font.pixelSize: 13
                                color: Qt.rgba(1, 1, 1, 0.40)
                            }
                        }

                        // 2. PLACES VIEW (Flat ComputerModel grouped by section, or RecentUsageModel History)
                        ListView {
                            id: placesListView
                            anchors.fill: parent
                            visible: !root.isSearching && root.activeSection === "places"
                            clip: true
                            spacing: 2
                            boundsBehavior: Flickable.StopAtBounds
                            model: (!root.isSearching && root.activeSection === "places")
                                ? (root.placesSubTab === "computer" ? computerModel : recentUsageModel)
                                : null

                            section.property: "group"
                            section.criteria: ViewSection.FullString
                            section.delegate: Item {
                                width: placesListView.width - 4
                                height: section.length > 0 ? 28 : 0
                                visible: section.length > 0

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 6
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 4
                                    text: section
                                    textFormat: Text.PlainText
                                    font.family: root.uiFont
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    color: Qt.rgba(1, 1, 1, 0.42)
                                }
                            }

                            QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                                policy: QQC2.ScrollBar.AsNeeded
                            }

                            delegate: Rectangle {
                                width: placesListView.width - 4
                                height: 42
                                radius: 10
                                color: placeRowHover.hovered ? Qt.rgba(1, 1, 1, 0.09) : "transparent"
                                border.width: 1
                                border.color: placeRowHover.hovered ? Qt.rgba(1, 1, 1, 0.11) : "transparent"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 12
                                    spacing: 12

                                    Kirigami.Icon {
                                        Layout.preferredWidth: 24
                                        Layout.preferredHeight: 24
                                        source: model.decoration
                                        smooth: true
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0

                                        Text {
                                            Layout.fillWidth: true
                                            text: model.display || ""
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            font.family: root.uiFont
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                            color: Qt.rgba(1, 1, 1, 0.92)
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            visible: text.length > 0
                                            text: model.description || ""
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            font.family: root.regularUiFont
                                            font.pixelSize: 11
                                            color: Qt.rgba(1, 1, 1, 0.42)
                                        }
                                    }
                                }

                                HoverHandler { id: placeRowHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.launchFromModel(placesListView.model, index)
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: placesListView.visible && placesListView.count === 0
                                text: root.placesSubTab === "history" ? "No recent files or apps yet" : "No places found"
                                font.family: root.regularUiFont
                                font.pixelSize: 12
                                color: Qt.rgba(1, 1, 1, 0.38)
                            }
                        }

                        // 3. APP GRID VIEW (4-Column Large MonoPlasma Cards + Drag Reorder on Pinned)
                        GridView {
                            id: appGridView
                            anchors.fill: parent
                            visible: !root.isSearching && root.activeSection !== "places" && root.viewMode === "grid"
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            model: (!root.isSearching && root.activeSection !== "places") ? root.activeAppModel : null

                            readonly property bool canReorder: !root.isSearching && root.activeSection === "pinned"
                            property int dragIndex: -1
                            property bool isDragging: false
                            property bool externalDrag: false
                            property int hoverIndex: -1
                            property var dragIcon: ""
                            property string dragLabel: ""
                            property url dragUrl: ""
                            property real ghostX: 0
                            property real ghostY: 0

                            interactive: !isDragging
                            readonly property int cols: 4
                            cellWidth: Math.floor((width - 6) / cols)
                            cellHeight: 114

                            onVisibleChanged: {
                                if (!visible) {
                                    isDragging = false;
                                    externalDrag = false;
                                    dragIndex = -1;
                                    hoverIndex = -1;
                                    dragUrl = "";
                                }
                            }

                            move: Transition {
                                NumberAnimation { properties: "x,y"; duration: 140; easing.type: Easing.OutCubic }
                            }
                            displaced: Transition {
                                NumberAnimation { properties: "x,y"; duration: 140; easing.type: Easing.OutCubic }
                            }

                            QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                                policy: QQC2.ScrollBar.AsNeeded
                            }

                            delegate: Item {
                                id: gridTile
                                width: appGridView.cellWidth
                                height: appGridView.cellHeight

                                readonly property var appDecoration: model.decoration
                                readonly property string appDisplay: model.display || ""
                                readonly property string appFavoriteId: model.favoriteId || ""
                                readonly property url appUrl: model.url || ""
                                readonly property var appActions: model.hasActionList ? model.actionList : []
                                readonly property bool isDraggedSlot: appGridView.isDragging && appGridView.dragIndex === index
                                readonly property bool tileHovered: appGridView.canReorder
                                    ? (!appGridView.isDragging && appGridView.hoverIndex === index)
                                    : gridHover.hovered

                                opacity: isDraggedSlot ? 0.0 : 1.0

                                Drag.dragType: Drag.Automatic
                                Drag.supportedActions: Qt.CopyAction
                                Drag.mimeData: {
                                    const url = gridTile.appUrl;
                                    return url.toString().length > 0 ? { "text/uri-list": [url] } : {};
                                }
                                DragHandler {
                                    id: gridExternalDrag
                                    target: null
                                    enabled: !appGridView.canReorder && gridTile.appUrl.toString().length > 0
                                    dragThreshold: 8
                                    onActiveChanged: {
                                        if (active) {
                                            gridTile.grabToImage(function(result) {
                                                if (!gridExternalDrag.active) return;
                                                gridTile.Drag.imageSource = result.url;
                                                gridTile.Drag.hotSpot.x = gridTile.width / 2;
                                                gridTile.Drag.hotSpot.y = gridTile.height / 2;
                                                gridTile.Drag.active = true;
                                            });
                                        } else {
                                            gridTile.Drag.active = false;
                                        }
                                    }
                                }
                                Behavior on opacity { NumberAnimation { duration: 100 } }

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    radius: 14
                                    color: tileHovered ? Qt.rgba(1, 1, 1, 0.09) : "transparent"
                                    border.width: 1
                                    border.color: tileHovered ? Qt.rgba(1, 1, 1, 0.11) : "transparent"
                                    scale: gridPress.pressed ? 0.96 : 1.0
                                    transformOrigin: Item.Center

                                    Behavior on color { ColorAnimation { duration: 100 } }
                                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 6
                                        anchors.topMargin: 10
                                        anchors.bottomMargin: 8
                                        spacing: 8

                                        Kirigami.Icon {
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.preferredWidth: 58
                                            Layout.preferredHeight: 58
                                            source: model.decoration
                                            smooth: true
                                            scale: tileHovered ? 1.06 : 1.0

                                            Behavior on scale {
                                                NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                                            }
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            Layout.alignment: Qt.AlignHCenter
                                            horizontalAlignment: Text.AlignHCenter
                                            text: model.display || ""
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            maximumLineCount: 2
                                            wrapMode: Text.Wrap
                                            font.family: root.regularUiFont
                                            font.pixelSize: 12
                                            color: tileHovered ? Qt.rgba(1, 1, 1, 0.98) : Qt.rgba(1, 1, 1, 0.82)
                                        }
                                    }

                                    HoverHandler {
                                        id: gridHover
                                        enabled: !appGridView.canReorder
                                    }

                                    MouseArea {
                                        id: gridPress
                                        anchors.fill: parent
                                        enabled: !appGridView.canReorder
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: (mouse) => {
                                            if (mouse.button === Qt.RightButton) {
                                                fullRoot.openAppContextMenu(parent, root.activeAppModel, index, model.favoriteId, model.hasActionList ? model.actionList : []);
                                            } else {
                                                root.launchFromModel(root.activeAppModel, index);
                                            }
                                        }
                                    }
                                }
                            }

                            // View-level drag controller for Pinned Grid (immune to delegate recycling on moveRow)
                            MouseArea {
                                id: gridDragArea
                                anchors.fill: parent
                                anchors.rightMargin: 10
                                visible: appGridView.canReorder
                                enabled: appGridView.canReorder
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: appGridView.isDragging ? Qt.ClosedHandCursor : (appGridView.hoverIndex >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor)
                                z: 10

                                property int pressIndex: -1
                                property real pressX: 0
                                property real pressY: 0

                                onWheel: (wheel) => { wheel.accepted = false; }

                                onExited: {
                                    if (!appGridView.isDragging) {
                                        appGridView.hoverIndex = -1;
                                    }
                                }

                                onPressed: (mouse) => {
                                    const idx = appGridView.indexAt(mouse.x + appGridView.contentX, mouse.y + appGridView.contentY);
                                    if (mouse.button === Qt.RightButton) {
                                        if (idx >= 0) {
                                            const item = appGridView.itemAtIndex(idx);
                                            if (item) {
                                                fullRoot.openAppContextMenu(item, root.activeAppModel, idx, item.appFavoriteId, item.appActions);
                                            }
                                        }
                                        pressIndex = -1;
                                        return;
                                    }
                                    pressIndex = idx;
                                    pressX = mouse.x;
                                    pressY = mouse.y;
                                    appGridView.isDragging = false;
                                    appGridView.dragIndex = idx;
                                    appGridView.dragUrl = "";
                                    if (idx >= 0) {
                                        const item = appGridView.itemAtIndex(idx);
                                        if (item) {
                                            appGridView.dragIcon = item.appDecoration;
                                            appGridView.dragLabel = item.appDisplay;
                                            appGridView.dragUrl = item.appUrl || "";
                                        }
                                    }
                                }

                                onPositionChanged: (mouse) => {
                                    const idx = appGridView.indexAt(mouse.x + appGridView.contentX, mouse.y + appGridView.contentY);
                                    if (!(mouse.buttons & Qt.LeftButton)) {
                                        appGridView.hoverIndex = idx;
                                        return;
                                    }
                                    if (pressIndex < 0) return;

                                    if (!appGridView.isDragging) {
                                        const dist = Math.hypot(mouse.x - pressX, mouse.y - pressY);
                                        if (dist < 8) return;
                                        appGridView.isDragging = true;
                                    }

                                    appGridView.ghostX = mouse.x - appGridView.cellWidth / 2;
                                    appGridView.ghostY = mouse.y - appGridView.cellHeight / 2;

                                    const local = gridDragArea.mapToItem(fullRoot, mouse.x, mouse.y);
                                    if (local.x < 0 || local.y < 0 || local.x > fullRoot.width || local.y > fullRoot.height) {
                                        const url = appGridView.dragUrl;
                                        pressIndex = -1;
                                        if (url.toString().length > 0) {
                                            fullRoot.beginPinnedExternalDrag(appGridView, url, gridGhost);
                                        } else {
                                            appGridView.isDragging = false;
                                            appGridView.dragIndex = -1;
                                        }
                                        return;
                                    }

                                    if (idx >= 0 && idx !== appGridView.dragIndex && rootModel.favoritesModel) {
                                        rootModel.favoritesModel.moveRow(appGridView.dragIndex, idx);
                                        appGridView.dragIndex = idx;
                                    }
                                }

                                onReleased: (mouse) => {
                                    if (mouse.button !== Qt.LeftButton) return;
                                    const wasDragging = appGridView.isDragging;
                                    const launchIdx = pressIndex;
                                    appGridView.isDragging = false;
                                    appGridView.dragIndex = -1;
                                    appGridView.dragUrl = "";
                                    pressIndex = -1;
                                    if (!wasDragging && launchIdx >= 0) {
                                        root.launchFromModel(root.activeAppModel, launchIdx);
                                    }
                                }

                                onCanceled: {
                                    appGridView.isDragging = false;
                                    appGridView.dragIndex = -1;
                                    appGridView.dragUrl = "";
                                    pressIndex = -1;
                                }
                            }

                            // Clean borderless floating icon + label while dragging
                            Item {
                                id: gridGhost
                                visible: appGridView.isDragging
                                z: 20
                                x: appGridView.ghostX
                                y: appGridView.ghostY
                                width: appGridView.cellWidth - 6
                                height: appGridView.cellHeight - 6
                                scale: 1.08
                                opacity: 0.90

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    anchors.topMargin: 10
                                    anchors.bottomMargin: 8
                                    spacing: 8

                                    Kirigami.Icon {
                                        Layout.alignment: Qt.AlignHCenter
                                        Layout.preferredWidth: 58
                                        Layout.preferredHeight: 58
                                        source: appGridView.dragIcon
                                        smooth: true
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignHCenter
                                        horizontalAlignment: Text.AlignHCenter
                                        text: appGridView.dragLabel
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        maximumLineCount: 2
                                        wrapMode: Text.Wrap
                                        font.family: root.regularUiFont
                                        font.pixelSize: 12
                                        color: Qt.rgba(1, 1, 1, 0.96)
                                    }
                                }
                            }
                        }

                        // 4. APP LIST VIEW (Sleek 1-Column Detail List + Drag Reorder on Pinned)
                        ListView {
                            id: appListView
                            anchors.fill: parent
                            visible: !root.isSearching && root.activeSection !== "places" && root.viewMode === "list"
                            clip: true
                            spacing: 3
                            boundsBehavior: Flickable.StopAtBounds
                            model: (!root.isSearching && root.activeSection !== "places") ? root.activeAppModel : null

                            readonly property bool canReorder: !root.isSearching && root.activeSection === "pinned"
                            property int dragIndex: -1
                            property bool isDragging: false
                            property bool externalDrag: false
                            property int hoverIndex: -1
                            property var dragIcon: ""
                            property string dragLabel: ""
                            property url dragUrl: ""
                            property real ghostY: 0

                            interactive: !isDragging

                            onVisibleChanged: {
                                if (!visible) {
                                    isDragging = false;
                                    externalDrag = false;
                                    dragIndex = -1;
                                    hoverIndex = -1;
                                    dragUrl = "";
                                }
                            }

                            move: Transition {
                                NumberAnimation { properties: "y"; duration: 140; easing.type: Easing.OutCubic }
                            }
                            displaced: Transition {
                                NumberAnimation { properties: "y"; duration: 140; easing.type: Easing.OutCubic }
                            }

                            QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                                policy: QQC2.ScrollBar.AsNeeded
                            }

                            delegate: Rectangle {
                                id: listTile
                                width: appListView.width - 4
                                height: 48
                                radius: 12

                                readonly property var appDecoration: model.decoration
                                readonly property string appDisplay: model.display || ""
                                readonly property string appFavoriteId: model.favoriteId || ""
                                readonly property url appUrl: model.url || ""
                                readonly property var appActions: model.hasActionList ? model.actionList : []
                                readonly property bool isDraggedSlot: appListView.isDragging && appListView.dragIndex === index
                                readonly property bool rowHovered: appListView.canReorder
                                    ? (!appListView.isDragging && appListView.hoverIndex === index)
                                    : listHover.hovered

                                opacity: isDraggedSlot ? 0.0 : 1.0

                                Drag.dragType: Drag.Automatic
                                Drag.supportedActions: Qt.CopyAction
                                Drag.mimeData: {
                                    const url = listTile.appUrl;
                                    return url.toString().length > 0 ? { "text/uri-list": [url] } : {};
                                }
                                DragHandler {
                                    id: listExternalDrag
                                    target: null
                                    enabled: !appListView.canReorder && listTile.appUrl.toString().length > 0
                                    dragThreshold: 8
                                    onActiveChanged: {
                                        if (active) {
                                            listTile.grabToImage(function(result) {
                                                if (!listExternalDrag.active) return;
                                                listTile.Drag.imageSource = result.url;
                                                listTile.Drag.hotSpot.x = listTile.width / 2;
                                                listTile.Drag.hotSpot.y = listTile.height / 2;
                                                listTile.Drag.active = true;
                                            });
                                        } else {
                                            listTile.Drag.active = false;
                                        }
                                    }
                                }
                                color: rowHovered ? Qt.rgba(1, 1, 1, 0.09) : "transparent"
                                border.width: 1
                                border.color: rowHovered ? Qt.rgba(1, 1, 1, 0.11) : "transparent"

                                Behavior on color { ColorAnimation { duration: 100 } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 12
                                    spacing: 12

                                    Kirigami.Icon {
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        source: model.decoration
                                        smooth: true
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            Layout.fillWidth: true
                                            text: model.display || ""
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            font.family: root.uiFont
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                            color: Qt.rgba(1, 1, 1, 0.94)
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            visible: text.length > 0
                                            text: model.description || ""
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            font.family: root.regularUiFont
                                            font.pixelSize: 11
                                            color: Qt.rgba(1, 1, 1, 0.44)
                                        }
                                    }

                                    Kirigami.Icon {
                                        Layout.preferredWidth: 14
                                        Layout.preferredHeight: 14
                                        source: "go-next"
                                        isMask: true
                                        opacity: rowHovered ? 0.65 : 0.0
                                        color: "#ffffff"
                                        Behavior on opacity { NumberAnimation { duration: 100 } }
                                    }
                                }

                                HoverHandler {
                                    id: listHover
                                    enabled: !appListView.canReorder
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !appListView.canReorder
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            fullRoot.openAppContextMenu(parent, root.activeAppModel, index, model.favoriteId, model.hasActionList ? model.actionList : []);
                                        } else {
                                            root.launchFromModel(root.activeAppModel, index);
                                        }
                                    }
                                }
                            }

                            // View-level drag controller for Pinned List
                            MouseArea {
                                id: listDragArea
                                anchors.fill: parent
                                anchors.rightMargin: 10
                                visible: appListView.canReorder
                                enabled: appListView.canReorder
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: appListView.isDragging ? Qt.ClosedHandCursor : (appListView.hoverIndex >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor)
                                z: 10

                                property int pressIndex: -1
                                property real pressX: 0
                                property real pressY: 0

                                onWheel: (wheel) => { wheel.accepted = false; }

                                onExited: {
                                    if (!appListView.isDragging) {
                                        appListView.hoverIndex = -1;
                                    }
                                }

                                onPressed: (mouse) => {
                                    const idx = appListView.indexAt(10, mouse.y + appListView.contentY);
                                    if (mouse.button === Qt.RightButton) {
                                        if (idx >= 0) {
                                            const item = appListView.itemAtIndex(idx);
                                            if (item) {
                                                fullRoot.openAppContextMenu(item, root.activeAppModel, idx, item.appFavoriteId, item.appActions);
                                            }
                                        }
                                        pressIndex = -1;
                                        return;
                                    }
                                    pressIndex = idx;
                                    pressX = mouse.x;
                                    pressY = mouse.y;
                                    appListView.isDragging = false;
                                    appListView.dragIndex = idx;
                                    appListView.dragUrl = "";
                                    if (idx >= 0) {
                                        const item = appListView.itemAtIndex(idx);
                                        if (item) {
                                            appListView.dragIcon = item.appDecoration;
                                            appListView.dragLabel = item.appDisplay;
                                            appListView.dragUrl = item.appUrl || "";
                                        }
                                    }
                                }

                                onPositionChanged: (mouse) => {
                                    const idx = appListView.indexAt(10, mouse.y + appListView.contentY);
                                    if (!(mouse.buttons & Qt.LeftButton)) {
                                        appListView.hoverIndex = idx;
                                        return;
                                    }
                                    if (pressIndex < 0) return;

                                    if (!appListView.isDragging) {
                                        if (Math.hypot(mouse.x - pressX, mouse.y - pressY) < 8) return;
                                        appListView.isDragging = true;
                                    }

                                    appListView.ghostY = mouse.y - 24;

                                    const local = listDragArea.mapToItem(fullRoot, mouse.x, mouse.y);
                                    if (local.x < 0 || local.y < 0 || local.x > fullRoot.width || local.y > fullRoot.height) {
                                        const url = appListView.dragUrl;
                                        pressIndex = -1;
                                        if (url.toString().length > 0) {
                                            fullRoot.beginPinnedExternalDrag(appListView, url, listGhost);
                                        } else {
                                            appListView.isDragging = false;
                                            appListView.dragIndex = -1;
                                        }
                                        return;
                                    }

                                    if (idx >= 0 && idx !== appListView.dragIndex && rootModel.favoritesModel) {
                                        rootModel.favoritesModel.moveRow(appListView.dragIndex, idx);
                                        appListView.dragIndex = idx;
                                    }
                                }

                                onReleased: (mouse) => {
                                    if (mouse.button !== Qt.LeftButton) return;
                                    const wasDragging = appListView.isDragging;
                                    const launchIdx = pressIndex;
                                    appListView.isDragging = false;
                                    appListView.dragIndex = -1;
                                    appListView.dragUrl = "";
                                    pressIndex = -1;
                                    if (!wasDragging && launchIdx >= 0) {
                                        root.launchFromModel(root.activeAppModel, launchIdx);
                                    }
                                }

                                onCanceled: {
                                    appListView.isDragging = false;
                                    appListView.dragIndex = -1;
                                    appListView.dragUrl = "";
                                    pressIndex = -1;
                                }
                            }

                            Rectangle {
                                id: listGhost
                                visible: appListView.isDragging
                                z: 20
                                x: 0
                                y: appListView.ghostY
                                width: appListView.width - 4
                                height: 48
                                radius: 12
                                color: Qt.rgba(1, 1, 1, 0.08)
                                opacity: 0.90

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 12
                                    spacing: 12

                                    Kirigami.Icon {
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        source: appListView.dragIcon
                                        smooth: true
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: appListView.dragLabel
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        font.family: root.uiFont
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                        color: Qt.rgba(1, 1, 1, 0.96)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: externalDragSource
            width: 1
            height: 1
            opacity: 0

            property url dragUrl: ""
            property url dragImage: ""

            Drag.dragType: Drag.Automatic
            Drag.supportedActions: Qt.CopyAction
            Drag.mimeData: dragUrl.toString().length > 0 ? { "text/uri-list": [dragUrl] } : {}
            Drag.imageSource: dragImage

            Drag.onActiveChanged: {
                if (!Drag.active) {
                    const view = fullRoot.pinnedDragView;
                    if (view) {
                        view.externalDrag = false;
                        view.isDragging = false;
                        view.dragIndex = -1;
                        view.hoverIndex = -1;
                    }
                    fullRoot.pinnedDragView = null;
                    externalDragSource.dragUrl = "";
                    externalDragSource.dragImage = "";
                }
            }
        }

    }
}
