/*
    Monochrome Plasma — Minimal Glass Sheet Network Plasmoid (Option A)
    Pure native KDE Plasma glass, zero overlay boxes or artificial borders,
    backed by org.kde.plasma.networkmanagement (NetworkManager).
*/

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.plasma.networkmanagement as PlasmaNM

PlasmoidItem {
    id: root

    toolTipMainText: ""
    toolTipSubText: ""

    // Configuration bindings
    readonly property int cfgPopupWidth: Plasmoid.configuration.popupWidth !== undefined ? Plasmoid.configuration.popupWidth : 350
    readonly property bool cfgShowSpeed: Plasmoid.configuration.showSpeed !== false
    readonly property bool cfgShowQuickPills: Plasmoid.configuration.showQuickPills !== false
    readonly property bool cfgShowSearch: Plasmoid.configuration.showSearch === true
    readonly property bool cfgAutoScanOnOpen: Plasmoid.configuration.autoScanOnOpen !== false

    readonly property string uiFont: "Inter"
    readonly property string regularUiFont: "Inter"

    // Native KDE NetworkManager backend objects
    PlasmaNM.Handler {
        id: handler
    }

    PlasmaNM.EnabledConnections {
        id: enabledConnections
    }

    PlasmaNM.AvailableDevices {
        id: availableDevices
    }

    PlasmaNM.ConnectionIcon {
        id: connectionIconProvider
    }

    PlasmaNM.NetworkModel {
        id: networkModel
    }

    PlasmaNM.AppletProxyModel {
        id: appletProxyModel
        sourceModel: networkModel
    }

    property string searchQuery: ""
    property string passwordTargetKey: ""
    property string expandedDetailsKey: ""
    property int listRevealToken: 0

    readonly property bool wifiAvailable: availableDevices.wirelessDeviceAvailable
    readonly property bool wifiEnabled: enabledConnections.wirelessEnabled
    readonly property bool wifiHwEnabled: enabledConnections.wirelessHwEnabled
    readonly property bool airplaneEnabled: PlasmaNM.Configuration.airplaneModeEnabled

    function formatSpeed(bytesPerSec) {
        const bps = Math.max(0, bytesPerSec || 0);
        if (bps >= 1048576) {
            return (bps / 1048576).toFixed(1) + " MB/s";
        }
        if (bps >= 1024) {
            return Math.round(bps / 1024) + " KB/s";
        }
        return Math.round(bps) + " B/s";
    }

    function toggleAirplaneMode() {
        const next = !root.airplaneEnabled;
        PlasmaNM.Configuration.airplaneModeEnabled = next;
        handler.enableAirplaneMode(next);
    }

    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground
    preferredRepresentation: compactRepresentation

    onExpandedChanged: {
        if (root.expanded) {
            root.listRevealToken++;
            root.passwordTargetKey = "";
            root.expandedDetailsKey = "";
            root.searchQuery = "";
            if (root.cfgAutoScanOnOpen && root.wifiAvailable && root.wifiEnabled && !root.airplaneEnabled) {
                handler.requestScan();
            }
        } else {
            root.passwordTargetKey = "";
            root.expandedDetailsKey = "";
            root.searchQuery = "";
        }
    }

    // =========================================================================
    // Compact Representation — Borderless Native Top Bar Icon
    // =========================================================================
    compactRepresentation: Item {
        id: compactRoot

        readonly property int iconBox: Math.min(Math.max(22, height - 2), 28)

        Layout.minimumWidth: iconBox
        Layout.preferredWidth: iconBox
        Layout.maximumWidth: iconBox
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

        Kirigami.Icon {
            anchors.centerIn: parent
            width: Math.min(22, compactRoot.iconBox)
            height: width
            roundToIconSize: false
            source: root.airplaneEnabled
                ? "network-flightmode-on"
                : (connectionIconProvider.connectionIcon || "network-wireless-disconnected")
            smooth: true
            opacity: connectionIconProvider.connecting ? 0.65 : 1.0
        }

        HoverHandler { id: compactHover }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded
        }
    }

    // =========================================================================
    // Full Representation — A. Minimal Glass Sheet (Native Plasma Glass)
    // =========================================================================
    fullRepresentation: Item {
        id: fullRoot

        Layout.minimumWidth: Math.max(320, root.cfgPopupWidth - 10)
        Layout.preferredWidth: root.cfgPopupWidth
        Layout.maximumWidth: root.cfgPopupWidth + 40
        Layout.minimumHeight: 200
        Layout.preferredHeight: Math.min(500, Math.max(200, headerArea.implicitHeight + netList.contentHeight + 30))
        Layout.maximumHeight: 540

        // Minimal borderless translucent hover hint (matches Monochrome Launcher)

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 8
            anchors.bottomMargin: 8
            spacing: 11

            // Top Header + Quick Pills + Optional Search
            ColumnLayout {
                id: headerArea
                Layout.fillWidth: true
                spacing: 10

                // 1. Header row: Wi-Fi Title + Monochrome Switch + Scan & Settings
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: root.wifiAvailable ? "Wi-Fi" : "Networks"
                        textFormat: Text.PlainText
                        font.family: root.uiFont
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        color: Qt.rgba(1, 1, 1, 0.96)
                    }

                    // Dark translucent monochrome toggle switch
                    Item {
                        visible: root.wifiAvailable
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 20
                        Layout.alignment: Qt.AlignVCenter
                        opacity: root.wifiHwEnabled ? 1.0 : 0.35

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: root.wifiEnabled
                                ? Qt.rgba(1, 1, 1, 0.24)
                                : Qt.rgba(1, 1, 1, 0.07)
                            border.width: 1
                            border.color: root.wifiEnabled
                                ? Qt.rgba(1, 1, 1, 0.36)
                                : Qt.rgba(1, 1, 1, 0.14)

                            Behavior on color { ColorAnimation { duration: 140 } }
                            Behavior on border.color { ColorAnimation { duration: 140 } }

                            Rectangle {
                                width: 14
                                height: 14
                                radius: 7
                                anchors.verticalCenter: parent.verticalCenter
                                x: root.wifiEnabled ? parent.width - width - 3 : 3
                                color: root.wifiEnabled ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(1, 1, 1, 0.62)

                                Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 140 } }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: root.wifiHwEnabled
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: handler.enableWireless(!root.wifiEnabled)
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Scan button (circular glass matching Clock & Control Center)
                    Item {
                        visible: root.wifiAvailable && root.wifiEnabled && !root.airplaneEnabled
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        scale: scanPress.pressed ? 0.92 : 1.0
                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: scanHover.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                            border.width: 1
                            border.color: scanHover.hovered ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10)
                            Behavior on color { ColorAnimation { duration: 100 } }
                        }

                        Kirigami.Icon {
                            id: scanIcon
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            source: "view-refresh-symbolic"
                            isMask: true
                            color: scanHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.80)
                            scale: scanHover.hovered ? 1.08 : 1.0
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

                            RotationAnimation on rotation {
                                from: 0
                                to: 360
                                duration: 900
                                loops: Animation.Infinite
                                running: handler.scanning
                                onRunningChanged: if (!running) scanIcon.rotation = 0
                            }
                        }

                        HoverHandler { id: scanHover }
                        MouseArea {
                            id: scanPress
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: handler.requestScan()
                        }

                    }

                    // Open System Settings -> Wi-Fi & Networking (circular glass)
                    Item {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        scale: cfgPress.pressed ? 0.92 : 1.0
                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: cfgHover.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                            border.width: 1
                            border.color: cfgHover.hovered ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10)
                            Behavior on color { ColorAnimation { duration: 100 } }
                        }

                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            source: "configure"
                            isMask: true
                            color: cfgHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.80)
                        }

                        HoverHandler { id: cfgHover }
                        MouseArea {
                            id: cfgPress
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.expanded = false;
                                KCM.KCMLauncher.openSystemSettings("kcm_networkmanagement");
                            }
                        }

                    }
                }

                // 2. Quick Pills: Hotspot & Airplane Mode (borderless flat monochrome pills)
                RowLayout {
                    Layout.fillWidth: true
                    visible: root.cfgShowQuickPills && root.wifiAvailable
                    spacing: 8

                    // Hotspot pill
                    Rectangle {
                        visible: handler.hotspotSupported
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: 12
                        readonly property bool active: handler.hotspotActive
                        color: active
                            ? (hsHover.hovered ? Qt.rgba(1, 1, 1, 0.23) : Qt.rgba(1, 1, 1, 0.18))
                            : (hsHover.hovered ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.06))
                        border.width: 1
                        border.color: active
                            ? Qt.rgba(1, 1, 1, 0.32)
                            : (hsHover.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))
                        scale: hsPress.pressed ? 0.96 : 1.0

                        Behavior on color { ColorAnimation { duration: 120 } }
                        Behavior on border.color { ColorAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            Kirigami.Icon {
                                Layout.preferredWidth: 14
                                Layout.preferredHeight: 14
                                source: "network-wireless-hotspot"
                                isMask: true
                                color: parent.parent.active ? "#ffffff" : Qt.rgba(1, 1, 1, 0.78)
                                scale: parent.parent.active ? 1.1 : 1.0
                                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
                            }

                            Text {
                                text: "Hotspot"
                                textFormat: Text.PlainText
                                font.family: parent.parent.active ? root.uiFont : root.regularUiFont
                                font.pixelSize: 12
                                font.weight: parent.parent.active ? Font.Medium : Font.Normal
                                color: parent.parent.active ? "#ffffff" : Qt.rgba(1, 1, 1, 0.80)
                            }
                        }

                        HoverHandler { id: hsHover }
                        MouseArea {
                            id: hsPress
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: handler.hotspotActive ? handler.stopHotspot() : handler.createHotspot()
                        }
                    }

                    // Airplane Mode pill
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: 12
                        readonly property bool active: root.airplaneEnabled
                        color: active
                            ? (apHover.hovered ? Qt.rgba(1, 1, 1, 0.23) : Qt.rgba(1, 1, 1, 0.18))
                            : (apHover.hovered ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.06))
                        border.width: 1
                        border.color: active
                            ? Qt.rgba(1, 1, 1, 0.32)
                            : (apHover.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))
                        scale: apPress.pressed ? 0.96 : 1.0

                        Behavior on color { ColorAnimation { duration: 120 } }
                        Behavior on border.color { ColorAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            Kirigami.Icon {
                                Layout.preferredWidth: 14
                                Layout.preferredHeight: 14
                                source: "network-flightmode-on"
                                isMask: true
                                color: parent.parent.active ? "#ffffff" : Qt.rgba(1, 1, 1, 0.78)
                                scale: parent.parent.active ? 1.1 : 1.0
                                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
                            }

                            Text {
                                text: "Airplane"
                                textFormat: Text.PlainText
                                font.family: parent.parent.active ? root.uiFont : root.regularUiFont
                                font.pixelSize: 12
                                font.weight: parent.parent.active ? Font.Medium : Font.Normal
                                color: parent.parent.active ? "#ffffff" : Qt.rgba(1, 1, 1, 0.80)
                            }
                        }

                        HoverHandler { id: apHover }
                        MouseArea {
                            id: apPress
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleAirplaneMode()
                        }
                    }
                }

                // 3. Optional search filter (borderless translucent pill)
                Rectangle {
                    visible: root.cfgShowSearch
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: 15
                    color: Qt.rgba(1, 1, 1, searchField.activeFocus ? 0.10 : 0.06)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 11
                        anchors.rightMargin: 10
                        spacing: 7

                        Kirigami.Icon {
                            Layout.preferredWidth: 13
                            Layout.preferredHeight: 13
                            source: "search"
                            isMask: true
                            color: Qt.rgba(1, 1, 1, 0.48)
                        }

                        TextInput {
                            id: searchField
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            text: root.searchQuery
                            onTextEdited: root.searchQuery = text
                            font.family: root.regularUiFont
                            font.pixelSize: 12
                            color: Qt.rgba(1, 1, 1, 0.94)
                            selectionColor: Qt.rgba(1, 1, 1, 0.25)
                            selectedTextColor: "#ffffff"
                            clip: true

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !searchField.text && !searchField.inputMethodComposing
                                text: "Search networks..."
                                font.family: root.regularUiFont
                                font.pixelSize: 12
                                color: Qt.rgba(1, 1, 1, 0.38)
                            }
                        }
                    }
                }

                // Hairline separator
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(1, 1, 1, 0.07)
                }
            }

            // Network List (Connected + Other Networks)
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: netList
                    anchors.fill: parent
                    clip: true
                    spacing: 3
                    boundsBehavior: Flickable.StopAtBounds
                    model: appletProxyModel
                    visible: !emptyState.visible
                    opacity: emptyState.visible ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

                    section.property: "Section"
                    section.delegate: Item {
                        width: netList.width
                        height: 24
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 4
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 4
                            text: section === "Previous" ? "Connected" : (section === "Available" ? "Other Networks" : section)
                            textFormat: Text.PlainText
                            font.family: root.regularUiFont
                            font.pixelSize: 11
                            color: Qt.rgba(1, 1, 1, 0.46)
                        }
                    }

                    delegate: Item {
                        id: netDelegate

                        readonly property string itemName: String(model.ItemUniqueName || model.Name || "")
                        readonly property string itemKey: String(model.SpecificPath || model.ConnectionPath || itemName)
                        readonly property var connectionDetailsList: model.ConnectionDetails || []
                        readonly property bool isConnected: model.ConnectionState === PlasmaNM.Enums.Activated
                        readonly property bool isConnecting: model.ConnectionState === PlasmaNM.Enums.Activating
                        readonly property bool isSaved: String(model.Uuid || "").length > 0
                        readonly property bool isWireless: model.Type === PlasmaNM.Enums.Wireless
                        readonly property bool isSecured: model.SecurityType !== PlasmaNM.Enums.NoneSecurity
                            && model.SecurityType !== PlasmaNM.Enums.UnknownSecurity
                            && model.SecurityType !== PlasmaNM.Enums.OWE
                        readonly property bool needsInlinePassword: !isSaved && isWireless && (
                            model.SecurityType === PlasmaNM.Enums.StaticWep
                            || model.SecurityType === PlasmaNM.Enums.WpaPsk
                            || model.SecurityType === PlasmaNM.Enums.Wpa2Psk
                            || model.SecurityType === PlasmaNM.Enums.SAE
                        )
                        readonly property bool matchesSearch: root.searchQuery.trim().length === 0
                            || itemName.toLowerCase().indexOf(root.searchQuery.trim().toLowerCase()) !== -1
                        readonly property bool showingPassword: root.passwordTargetKey === itemKey && !isConnected
                        readonly property bool showingDetails: root.expandedDetailsKey === itemKey && isConnected
                        property bool passwordRendered: showingPassword
                        property real passwordProgress: showingPassword ? 1 : 0
                        property int revealToken: root.listRevealToken
                        property real reveal: 1
                        property bool revealAnimating: false

                        // Live traffic speed calculation for active connection
                        property real rxSpeed: 0
                        property real txSpeed: 0
                        property double prevRx: 0
                        property double prevTx: 0

                        Timer {
                            interval: 2000
                            repeat: true
                            running: netDelegate.isConnected && root.expanded && root.cfgShowSpeed
                            triggeredOnStart: true
                            onTriggered: {
                                const rx = Number(model.RxBytes || 0);
                                const tx = Number(model.TxBytes || 0);
                                if (netDelegate.prevRx > 0 && rx >= netDelegate.prevRx) {
                                    netDelegate.rxSpeed = (rx - netDelegate.prevRx) * 1000 / interval;
                                } else {
                                    netDelegate.rxSpeed = 0;
                                }
                                if (netDelegate.prevTx > 0 && tx >= netDelegate.prevTx) {
                                    netDelegate.txSpeed = (tx - netDelegate.prevTx) * 1000 / interval;
                                } else {
                                    netDelegate.txSpeed = 0;
                                }
                                netDelegate.prevRx = rx;
                                netDelegate.prevTx = tx;
                            }
                        }

                        visible: matchesSearch
                        width: netList.width
                        height: visible ? delegateCol.implicitHeight : 0
                        opacity: reveal
                        transformOrigin: Item.Center
                        transform: Translate {
                            y: (1 - netDelegate.reveal) * 8
                            Behavior on y {
                                enabled: netDelegate.revealAnimating
                                NumberAnimation { duration: 170; easing.type: Easing.OutCubic }
                            }
                        }
                        scale: 0.985 + 0.015 * netDelegate.reveal
                        Behavior on opacity {
                            enabled: netDelegate.revealAnimating
                            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                        }
                        Behavior on scale {
                            enabled: netDelegate.revealAnimating
                            NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
                        }

                        Timer {
                            id: netRevealTimer
                            interval: Math.max(0, Math.min(index, 8)) * 16
                            onTriggered: {
                                netDelegate.revealAnimating = true;
                                netDelegate.reveal = 1;
                            }
                        }
                        onRevealTokenChanged: {
                            if (!root.expanded) return;
                            revealAnimating = false;
                            reveal = 0;
                            netRevealTimer.restart();
                        }
                        Component.onCompleted: {
                            revealAnimating = false;
                            if (root.expanded) {
                                reveal = 0;
                                netRevealTimer.restart();
                            } else {
                                reveal = 1;
                            }
                        }

                        function activateOrPrompt() {
                            if (isConnected) {
                                root.expandedDetailsKey = (root.expandedDetailsKey === itemKey) ? "" : itemKey;
                                return;
                            }
                            if (isSaved) {
                                root.passwordTargetKey = "";
                                handler.activateConnection(model.ConnectionPath, model.DevicePath, model.SpecificPath);
                            } else if (needsInlinePassword) {
                                if (root.passwordTargetKey === itemKey) {
                                    root.passwordTargetKey = "";
                                } else {
                                    root.passwordTargetKey = itemKey;
                                    pwField.text = "";
                                    pwFocusTimer.restart();
                                }
                            } else {
                                root.passwordTargetKey = "";
                                handler.addAndActivateConnection(model.DevicePath, model.SpecificPath);
                            }
                        }

                        function submitPassword() {
                            if (pwField.text.length === 0) return;
                            handler.addAndActivateConnection(model.DevicePath, model.SpecificPath, pwField.text);
                            pwField.text = "";
                            root.passwordTargetKey = "";
                        }

                        Timer {
                            id: pwFocusTimer
                            interval: 20
                            onTriggered: {
                                if (netDelegate.showingPassword) pwField.forceActiveFocus();
                            }
                        }

                        NumberAnimation {
                            id: pwRevealAnim
                            target: netDelegate
                            property: "passwordProgress"
                            to: 1
                            duration: 150
                            easing.type: Easing.OutBack
                            easing.overshoot: 1.03
                        }
                        NumberAnimation {
                            id: pwCloseAnim
                            target: netDelegate
                            property: "passwordProgress"
                            to: 0
                            duration: 110
                            easing.type: Easing.InCubic
                            onFinished: if (!netDelegate.showingPassword) netDelegate.passwordRendered = false
                        }
                        onShowingPasswordChanged: {
                            if (showingPassword) {
                                pwCloseAnim.stop();
                                passwordRendered = true;
                                passwordProgress = 0;
                                pwRevealAnim.restart();
                            } else if (passwordRendered) {
                                pwRevealAnim.stop();
                                if (root.passwordTargetKey.length > 0) {
                                    pwCloseAnim.stop();
                                    passwordProgress = 0;
                                    passwordRendered = false;
                                } else {
                                    pwCloseAnim.restart();
                                }
                            }
                        }
                        Connections {
                            target: root
                            function onPasswordTargetKeyChanged() {
                                if (netDelegate.showingPassword) return;
                                if (netDelegate.passwordRendered && root.passwordTargetKey.length > 0) {
                                    pwRevealAnim.stop();
                                    pwCloseAnim.stop();
                                    netDelegate.passwordProgress = 0;
                                    netDelegate.passwordRendered = false;
                                }
                            }
                        }

                        ColumnLayout {
                            id: delegateCol
                            width: parent.width
                            spacing: 4

                            // Main row
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: netDelegate.isConnected ? 54 : 40
                                radius: netDelegate.isConnected ? 13 : 11
                                color: netDelegate.isConnected
                                    ? Qt.rgba(1, 1, 1, rowHover.hovered ? 0.11 : 0.07)
                                    : (rowHover.hovered || netDelegate.showingPassword ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                                border.width: netDelegate.isConnected ? 1 : 0
                                border.color: rowHover.hovered ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.11)
                                scale: rowPress.pressed ? 0.985 : 1.0
                                transformOrigin: Item.Center

                                Behavior on color { ColorAnimation { duration: 160 } }
                                Behavior on border.color { ColorAnimation { duration: 160 } }
                                Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    // Left icon (dark translucent circle when connected, crisp 22px Wi-Fi icon otherwise)
                                    Item {
                                        Layout.preferredWidth: netDelegate.isConnected ? 34 : 24
                                        Layout.preferredHeight: netDelegate.isConnected ? 34 : 24
                                        Layout.alignment: Qt.AlignVCenter

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 17
                                            visible: netDelegate.isConnected
                                            color: Qt.rgba(1, 1, 1, 0.19)
                                            border.width: 1
                                            border.color: Qt.rgba(1, 1, 1, 0.30)
                                        }

                                        Kirigami.Icon {
                                            anchors.centerIn: parent
                                            width: netDelegate.isConnected ? 18 : 22
                                            height: width
                                            roundToIconSize: false
                                            visible: !netDelegate.isConnecting
                                            source: model.ConnectionIcon || "network-wireless-connected-100"
                                            isMask: netDelegate.isConnected
                                            color: netDelegate.isConnected ? "#ffffff" : Qt.rgba(1, 1, 1, 0.88)
                                            smooth: true
                                            scale: netDelegate.isConnected ? 1.06 : 1.0
                                            Behavior on scale { NumberAnimation { duration: 170; easing.type: Easing.OutBack; easing.overshoot: 1.25 } }
                                        }

                                        QQC2.BusyIndicator {
                                            anchors.fill: parent
                                            visible: netDelegate.isConnecting
                                            running: visible
                                        }
                                    }

                                    // SSID + subtitle
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        spacing: 1

                                        Text {
                                            Layout.fillWidth: true
                                            text: netDelegate.itemName
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            font.family: netDelegate.isConnected ? root.uiFont : root.regularUiFont
                                            font.pixelSize: 13
                                            font.weight: netDelegate.isConnected ? Font.DemiBold : Font.Normal
                                            color: Qt.rgba(1, 1, 1, netDelegate.isConnected ? 0.97 : 0.88)
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            visible: text.length > 0
                                            text: {
                                                if (netDelegate.isConnecting) return "Connecting...";
                                                if (netDelegate.isConnected) {
                                                    if (root.cfgShowSpeed) {
                                                        return "↓ " + root.formatSpeed(netDelegate.rxSpeed) + "  ·  ↑ " + root.formatSpeed(netDelegate.txSpeed);
                                                    }
                                                    return "Connected";
                                                }
                                                if (netDelegate.isSaved) return "Saved";
                                                return "";
                                            }
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            font.family: root.regularUiFont
                                            font.pixelSize: 11
                                            font.features: ({ "tnum": 1 })
                                            color: Qt.rgba(1, 1, 1, netDelegate.isConnected ? 0.58 : 0.40)
                                        }
                                    }

                                    // Right action: Disconnect for connected, subtle lock for secured available
                                    Rectangle {
                                        visible: netDelegate.isConnected || netDelegate.isConnecting
                                        Layout.preferredWidth: discLabel.implicitWidth + 18
                                        Layout.preferredHeight: 26
                                        Layout.alignment: Qt.AlignVCenter
                                        radius: 13
                                        color: discHover.hovered ? Qt.rgba(1, 1, 1, 0.14) : "transparent"

                                        Behavior on color { ColorAnimation { duration: 100 } }

                                        Text {
                                            id: discLabel
                                            anchors.centerIn: parent
                                            text: netDelegate.isConnecting ? "Cancel" : "Disconnect"
                                            textFormat: Text.PlainText
                                            font.family: root.regularUiFont
                                            font.pixelSize: 11
                                            color: discHover.hovered ? Qt.rgba(1, 1, 1, 0.96) : Qt.rgba(1, 1, 1, 0.72)
                                        }

                                        HoverHandler { id: discHover }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: (mouse) => {
                                                mouse.accepted = true;
                                                handler.deactivateConnection(model.ConnectionPath, model.DevicePath);
                                            }
                                        }
                                    }

                                    Kirigami.Icon {
                                        visible: !netDelegate.isConnected && !netDelegate.isConnecting && netDelegate.isSecured
                                        Layout.preferredWidth: 13
                                        Layout.preferredHeight: 13
                                        Layout.alignment: Qt.AlignVCenter
                                        source: "object-locked"
                                        isMask: true
                                        color: Qt.rgba(1, 1, 1, 0.50)
                                    }
                                }

                                HoverHandler { id: rowHover }
                                MouseArea {
                                    id: rowPress
                                    anchors.fill: parent
                                    z: -1
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: netDelegate.activateOrPrompt()
                                }
                            }

                            // Expandable connection details for active connection (IP, security, band)
                            Item {
                                visible: netDelegate.showingDetails && detailsRepeater.count > 0
                                opacity: visible ? 1 : 0
                                transform: Translate {
                                    y: visible ? 0 : -6
                                    Behavior on y { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                                }
                                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                Layout.fillWidth: true
                                Layout.preferredHeight: visible ? detailsCol.implicitHeight + 8 : 0

                                ColumnLayout {
                                    id: detailsCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    anchors.top: parent.top
                                    anchors.topMargin: 2
                                    spacing: 3

                                    Repeater {
                                        id: detailsRepeater
                                        model: {
                                            const raw = netDelegate.connectionDetailsList || [];
                                            const pairs = [];
                                            for (let i = 0; i + 1 < raw.length && pairs.length < 4; i += 2) {
                                                pairs.push({ k: raw[i], v: raw[i + 1] });
                                            }
                                            return pairs;
                                        }
                                        delegate: RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                text: modelData.k
                                                textFormat: Text.PlainText
                                                font.family: root.regularUiFont
                                                font.pixelSize: 11
                                                color: Qt.rgba(1, 1, 1, 0.42)
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text {
                                                text: modelData.v
                                                textFormat: Text.PlainText
                                                font.family: root.regularUiFont
                                                font.pixelSize: 11
                                                color: Qt.rgba(1, 1, 1, 0.78)
                                            }
                                        }
                                    }
                                }
                            }

                            // Inline borderless password prompt when clicking an unsaved locked Wi-Fi
                            RowLayout {
                                visible: netDelegate.passwordRendered
                                opacity: Math.max(0, Math.min(1, netDelegate.passwordProgress))
                                scale: 0.94 + 0.06 * netDelegate.passwordProgress
                                transformOrigin: Item.Center
                                transform: Translate {
                                    y: (1 - netDelegate.passwordProgress) * 8
                                }
                                Layout.fillWidth: true
                                Layout.leftMargin: 8
                                Layout.rightMargin: 8
                                Layout.bottomMargin: 4
                                spacing: 6

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 30
                                    radius: 8
                                    color: Qt.rgba(1, 1, 1, 0.08)

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 8
                                        spacing: 6

                                        TextInput {
                                            id: pwField
                                            property bool reveal: false
                                            Layout.fillWidth: true
                                            Layout.alignment: Qt.AlignVCenter
                                            echoMode: reveal ? TextInput.Normal : TextInput.Password
                                            font.family: root.regularUiFont
                                            font.pixelSize: 12
                                            color: Qt.rgba(1, 1, 1, 0.95)
                                            selectionColor: Qt.rgba(1, 1, 1, 0.25)
                                            selectedTextColor: "#ffffff"
                                            clip: true

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: !pwField.text && !pwField.inputMethodComposing
                                                text: "Password..."
                                                font.family: root.regularUiFont
                                                font.pixelSize: 12
                                                color: Qt.rgba(1, 1, 1, 0.38)
                                            }

                                            Keys.onReturnPressed: netDelegate.submitPassword()
                                            Keys.onEnterPressed: netDelegate.submitPassword()
                                            Keys.onEscapePressed: root.passwordTargetKey = ""
                                        }

                                        Kirigami.Icon {
                                            Layout.preferredWidth: 14
                                            Layout.preferredHeight: 14
                                            source: pwField.reveal ? "password-show-off" : "password-show-on"
                                            isMask: true
                                            color: Qt.rgba(1, 1, 1, 0.55)

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: pwField.reveal = !pwField.reveal
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 52
                                    Layout.preferredHeight: 30
                                    radius: 8
                                    color: pwField.text.length > 0
                                        ? (joinHover.hovered ? Qt.rgba(1, 1, 1, 0.26) : Qt.rgba(1, 1, 1, 0.20))
                                        : Qt.rgba(1, 1, 1, 0.08)
                                    border.width: 1
                                    border.color: pwField.text.length > 0
                                        ? Qt.rgba(1, 1, 1, 0.34)
                                        : Qt.rgba(1, 1, 1, 0.12)
                                    scale: joinPress.pressed ? 0.95 : 1.0
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    Behavior on border.color { ColorAnimation { duration: 120 } }
                                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "Join"
                                        textFormat: Text.PlainText
                                        font.family: root.uiFont
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        color: pwField.text.length > 0 ? "#ffffff" : Qt.rgba(1, 1, 1, 0.38)
                                    }

                                    HoverHandler { id: joinHover }
                                    MouseArea {
                                        id: joinPress
                                        anchors.fill: parent
                                        enabled: pwField.text.length > 0
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: netDelegate.submitPassword()
                                    }
                                }
                            }
                        }
                    }
                }

                // Clean empty / disabled states
                ColumnLayout {
                    id: emptyState
                    anchors.centerIn: parent
                    spacing: 8
                    visible: root.airplaneEnabled
                        || (root.wifiAvailable && !root.wifiEnabled && netList.count === 0)
                        || netList.count === 0
                    opacity: visible ? 1 : 0
                    scale: visible ? 1 : 0.98
                    Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 1.15 } }

                    Kirigami.Icon {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        source: root.airplaneEnabled
                            ? "network-flightmode-on"
                            : "network-wireless-disconnected"
                        isMask: true
                        color: Qt.rgba(1, 1, 1, 0.38)
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: {
                            if (root.airplaneEnabled) return "Airplane Mode is on";
                            if (root.wifiAvailable && !root.wifiEnabled) return "Wi-Fi is turned off";
                            return handler.scanning ? "Scanning for networks..." : "No networks found";
                        }
                        textFormat: Text.PlainText
                        font.family: root.regularUiFont
                        font.pixelSize: 13
                        color: Qt.rgba(1, 1, 1, 0.50)
                    }
                }
            }
        }
    }
}
