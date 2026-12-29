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
import org.kde.plasma.private.kicker as Kicker
import org.kde.plasma.private.sessions as Sessions

PlasmoidItem {
    id: root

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
    property bool sessionMenuOpen: false
    property string viewMode: Plasmoid.configuration.viewMode || "grid"

    readonly property bool isSearching: searchQuery.trim().length > 0

    readonly property string defaultLauncherIcon: {
        const localIcon = StandardPaths.locate(StandardPaths.GenericDataLocation, "monochrome-plasma/launcher-icon.png");
        return localIcon && localIcon.toString().length > 0 ? localIcon : "monochrome-plasma";
    }

    readonly property string uiFont: semiboldFont.status === FontLoader.Ready
        ? semiboldFont.name
        : (regularFont.status === FontLoader.Ready ? regularFont.name : "Inter")

    readonly property string regularUiFont: regularFont.status === FontLoader.Ready
        ? regularFont.name
        : "Inter"

    FontLoader {
        id: regularFont
        source: Qt.resolvedUrl("../../../../shells/org.kde.plasma.desktop/contents/lockscreen/assets/fonts/OpenRunde-Regular.otf")
    }

    FontLoader {
        id: semiboldFont
        source: Qt.resolvedUrl("../../../../shells/org.kde.plasma.desktop/contents/lockscreen/assets/fonts/OpenRunde-Semibold.otf")
    }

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

    function selectSection(section, title, catRow) {
        root.searchQuery = "";
        root.sessionMenuOpen = false;
        root.activeSection = section;
        root.activeSectionTitle = title;
        root.activeCategoryRow = (catRow !== undefined) ? catRow : -1;
    }

    function toggleViewMode() {
        root.viewMode = (root.viewMode === "grid") ? "list" : "grid";
        Plasmoid.configuration.viewMode = root.viewMode;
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
            root.sessionMenuOpen = false;
            root.searchQuery = "";
            if (rootModel.count === 0) {
                rootModel.refresh();
            }
            focusSearchTimer.restart();
        } else {
            root.sessionMenuOpen = false;
            root.searchQuery = "";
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

        // Context menu for right-click Pin/Unpin + Desktop actions
        QQC2.Menu {
            id: appContextMenu
            property var targetModel: null
            property int targetRow: -1
            property string targetFavId: ""
            property var extraActions: []

            background: Rectangle {
                implicitWidth: 200
                radius: 12
                color: Qt.rgba(0.08, 0.08, 0.09, 0.96)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.14)
            }

            QQC2.MenuItem {
                visible: appContextMenu.targetFavId.length > 0
                height: visible ? implicitHeight : 0
                text: root.isAppPinned(appContextMenu.targetFavId) ? "Unpin from Pinned" : "Pin to Pinned"
                icon.name: root.isAppPinned(appContextMenu.targetFavId) ? "window-unpin" : "pin"
                onTriggered: root.togglePin(appContextMenu.targetFavId)
            }

            Repeater {
                model: appContextMenu.extraActions || []
                delegate: QQC2.MenuItem {
                    visible: modelData && modelData.type !== "separator" && modelData.text && modelData.actionId !== "_kicker_favorite_remove" && modelData.actionId !== "_kicker_favorite_add" && modelData.actionId !== "_kicker_favorite_add_to_activity"
                    height: visible ? implicitHeight : 0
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

        function openAppContextMenu(parentItem, modelObj, rowIdx, favId, actions) {
            appContextMenu.targetModel = modelObj;
            appContextMenu.targetRow = rowIdx;
            appContextMenu.targetFavId = favId || "";
            appContextMenu.extraActions = actions || [];
            appContextMenu.popup(parentItem);
        }

        // Main Split Row
        RowLayout {
            anchors.fill: parent
            spacing: 0

            // =================================================================
            // LEFT RAIL: User Profile + Categories + Power/Session Cluster
            // =================================================================
            Rectangle {
                id: leftRail
                Layout.preferredWidth: 192
                Layout.fillHeight: true
                color: Qt.rgba(1, 1, 1, 0.025)

                // Hairline right divider
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: 1
                    color: Qt.rgba(1, 1, 1, 0.08)
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 11
                    anchors.topMargin: 12
                    anchors.bottomMargin: 10
                    spacing: 8

                    // 1. User Profile Card (click opens Session menu)
                    Rectangle {
                        id: userCard
                        Layout.fillWidth: true
                        Layout.preferredHeight: 46
                        radius: 12
                        color: userHover.hovered || root.sessionMenuOpen
                            ? Qt.rgba(1, 1, 1, 0.08)
                            : "transparent"
                        border.width: 1
                        border.color: userHover.hovered || root.sessionMenuOpen
                            ? Qt.rgba(1, 1, 1, 0.10)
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

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    Layout.fillWidth: true
                                    text: (kuser.fullName && kuser.fullName.length > 0) ? kuser.fullName : (kuser.loginName || "User")
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.family: root.uiFont
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    color: Qt.rgba(1, 1, 1, 0.95)
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: (kuser.os && kuser.os.length > 0) ? kuser.os : "Linux"
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.family: root.regularUiFont
                                    font.pixelSize: 11
                                    color: Qt.rgba(1, 1, 1, 0.44)
                                }
                            }
                        }

                        HoverHandler { id: userHover }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.sessionMenuOpen = !root.sessionMenuOpen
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
                                radius: 9
                                color: active
                                    ? Qt.rgba(1, 1, 1, 0.13)
                                    : (itemHover.hovered ? Qt.rgba(1, 1, 1, 0.06) : "transparent")
                                border.width: 1
                                border.color: active ? Qt.rgba(1, 1, 1, 0.14) : "transparent"

                                Behavior on color { ColorAnimation { duration: 100 } }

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
                                    }

                                    Rectangle {
                                        visible: active
                                        width: 4
                                        height: 4
                                        radius: 2
                                        color: Qt.rgba(1, 1, 1, 0.72)
                                    }
                                }

                                HoverHandler { id: itemHover }

                                MouseArea {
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
                            radius: 10
                            opacity: enabledAction ? 1.0 : 0.30
                            color: highlighted
                                ? Qt.rgba(1, 1, 1, 0.16)
                                : (pHover.hovered && enabledAction ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.04))
                            border.width: 1
                            border.color: highlighted || (pHover.hovered && enabledAction)
                                ? Qt.rgba(1, 1, 1, 0.15)
                                : Qt.rgba(1, 1, 1, 0.06)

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

                            QQC2.ToolTip.visible: pHover.hovered && tipText.length > 0
                            QQC2.ToolTip.delay: 400
                            QQC2.ToolTip.text: tipText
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
                            iconName: "application-menu"
                            tipText: "Session"
                            highlighted: root.sessionMenuOpen
                            onTriggered: root.sessionMenuOpen = !root.sessionMenuOpen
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
                                        if (root.sessionMenuOpen) {
                                            root.sessionMenuOpen = false;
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

                            Behavior on color { ColorAnimation { duration: 100 } }

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 15
                                height: 15
                                source: root.viewMode === "grid" ? "view-list-symbolic" : "view-grid-symbolic"
                                isMask: true
                                color: Qt.rgba(1, 1, 1, 0.80)
                            }

                            HoverHandler { id: viewToggleHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleViewMode()
                            }

                            QQC2.ToolTip.visible: viewToggleHover.hovered
                            QQC2.ToolTip.delay: 400
                            QQC2.ToolTip.text: root.viewMode === "grid" ? "Switch to List View" : "Switch to Grid View"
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
                        Row {
                            visible: !root.isSearching && root.activeSection === "places"
                            spacing: 4

                            Repeater {
                                model: [
                                    { id: "computer", label: "Computer" },
                                    { id: "history", label: "History" }
                                ]
                                delegate: Rectangle {
                                    readonly property bool sel: root.placesSubTab === modelData.id
                                    height: 22
                                    width: subLbl.implicitWidth + 16
                                    radius: 11
                                    color: sel ? Qt.rgba(1, 1, 1, 0.14) : (subHov.hovered ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
                                    border.width: 1
                                    border.color: sel ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.06)

                                    Text {
                                        id: subLbl
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        textFormat: Text.PlainText
                                        font.family: sel ? root.uiFont : root.regularUiFont
                                        font.pixelSize: 11
                                        color: sel ? Qt.rgba(1, 1, 1, 0.95) : Qt.rgba(1, 1, 1, 0.52)
                                    }

                                    HoverHandler { id: subHov }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.placesSubTab = modelData.id
                                    }
                                }
                            }
                        }
                    }

                    // =========================================================
                    // CONTENT STACK: Search List | Places | App Grid | App List
                    // =========================================================
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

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
                                width: searchListView.width - 4
                                height: 48
                                radius: 12
                                color: (searchItemHover.hovered || ListView.isCurrentItem)
                                    ? Qt.rgba(1, 1, 1, 0.10)
                                    : "transparent"
                                border.width: 1
                                border.color: (searchItemHover.hovered || ListView.isCurrentItem)
                                    ? Qt.rgba(1, 1, 1, 0.12)
                                    : "transparent"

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

                        // 3. APP GRID VIEW (4-Column Large MonoPlasma Cards)
                        GridView {
                            id: appGridView
                            anchors.fill: parent
                            visible: !root.isSearching && root.activeSection !== "places" && root.viewMode === "grid"
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            model: (!root.isSearching && root.activeSection !== "places") ? root.activeAppModel : null

                            readonly property int cols: 4
                            cellWidth: Math.floor((width - 6) / cols)
                            cellHeight: 114

                            QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                                policy: QQC2.ScrollBar.AsNeeded
                            }

                            delegate: Item {
                                width: appGridView.cellWidth
                                height: appGridView.cellHeight

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    radius: 14
                                    color: gridHover.hovered ? Qt.rgba(1, 1, 1, 0.09) : "transparent"
                                    border.width: 1
                                    border.color: gridHover.hovered ? Qt.rgba(1, 1, 1, 0.11) : "transparent"

                                    Behavior on color { ColorAnimation { duration: 100 } }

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
                                            scale: gridHover.hovered ? 1.06 : 1.0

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
                                            color: gridHover.hovered ? Qt.rgba(1, 1, 1, 0.98) : Qt.rgba(1, 1, 1, 0.82)
                                        }
                                    }

                                    HoverHandler { id: gridHover }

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
                            }
                        }

                        // 4. APP LIST VIEW (Sleek 1-Column Detail List)
                        ListView {
                            id: appListView
                            anchors.fill: parent
                            visible: !root.isSearching && root.activeSection !== "places" && root.viewMode === "list"
                            clip: true
                            spacing: 3
                            boundsBehavior: Flickable.StopAtBounds
                            model: (!root.isSearching && root.activeSection !== "places") ? root.activeAppModel : null

                            QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                                policy: QQC2.ScrollBar.AsNeeded
                            }

                            delegate: Rectangle {
                                width: appListView.width - 4
                                height: 48
                                radius: 12
                                color: listHover.hovered ? Qt.rgba(1, 1, 1, 0.09) : "transparent"
                                border.width: 1
                                border.color: listHover.hovered ? Qt.rgba(1, 1, 1, 0.11) : "transparent"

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
                                        opacity: listHover.hovered ? 0.65 : 0.0
                                        color: "#ffffff"
                                        Behavior on opacity { NumberAnimation { duration: 100 } }
                                    }
                                }

                                HoverHandler { id: listHover }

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
                        }
                    }
                }
            }
        }

        // =====================================================================
        // FLOATING SESSION POPUP OVERLAY (Option 1: Lock, Log Out, Switch User)
        // =====================================================================
        MouseArea {
            anchors.fill: parent
            visible: root.sessionMenuOpen
            z: 20
            onClicked: root.sessionMenuOpen = false
        }

        Rectangle {
            id: sessionPopover
            visible: root.sessionMenuOpen
            z: 25
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.bottomMargin: 52
            width: 174
            height: sessionCol.implicitHeight + 12
            radius: 14
            color: Qt.rgba(0.08, 0.08, 0.09, 0.96)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.15)

            ColumnLayout {
                id: sessionCol
                anchors.fill: parent
                anchors.margins: 6
                spacing: 2

                component SessionAction: Rectangle {
                    property string label: ""
                    property string iconName: ""
                    property bool enabledAction: true
                    signal triggered()

                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 9
                    opacity: enabledAction ? 1.0 : 0.32
                    color: sHover.hovered && enabledAction ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        Kirigami.Icon {
                            Layout.preferredWidth: 15
                            Layout.preferredHeight: 15
                            source: iconName
                            isMask: true
                            color: Qt.rgba(1, 1, 1, 0.85)
                        }

                        Text {
                            Layout.fillWidth: true
                            text: label
                            textFormat: Text.PlainText
                            font.family: root.regularUiFont
                            font.pixelSize: 12
                            color: Qt.rgba(1, 1, 1, 0.92)
                        }
                    }

                    HoverHandler { id: sHover }
                    MouseArea {
                        anchors.fill: parent
                        enabled: parent.enabledAction
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            root.sessionMenuOpen = false;
                            parent.triggered();
                        }
                    }
                }

                SessionAction {
                    label: "Lock Screen"
                    iconName: "system-lock-screen-symbolic"
                    enabledAction: session.canLock
                    onTriggered: {
                        root.expanded = false;
                        session.lock();
                    }
                }

                SessionAction {
                    label: "Log Out"
                    iconName: "system-log-out-symbolic"
                    enabledAction: session.canLogout
                    onTriggered: {
                        root.expanded = false;
                        session.requestLogout();
                    }
                }

                SessionAction {
                    label: "Switch User"
                    iconName: "system-switch-user-symbolic"
                    enabledAction: session.canSwitchUser
                    onTriggered: {
                        root.expanded = false;
                        session.switchUser();
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.leftMargin: 6
                    Layout.rightMargin: 6
                    Layout.topMargin: 2
                    Layout.bottomMargin: 2
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.08)
                }

                SessionAction {
                    label: "Edit Applications..."
                    iconName: "document-edit-symbolic"
                    onTriggered: {
                        root.expanded = false;
                        processRunner.runMenuEditor();
                    }
                }
            }
        }
    }
}
