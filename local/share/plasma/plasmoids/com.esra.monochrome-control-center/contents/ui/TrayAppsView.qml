import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Item {
    id: trayView

    required property var backend
    required property string uiFont
    required property string regularUiFont
    required property int moduleRadius
    required property real moduleOpacity
    required property real activeFillOpacity
    property bool showingMenu: false
    property bool menuTransitionFrom: false
    property bool menuTransitionActive: false

    onShowingMenuChanged: {
        trayView.menuTransitionFrom = !trayView.showingMenu;
        trayView.menuTransitionActive = true;
        trayMenuTransitionTimer.restart();
    }

    Timer {
        id: trayMenuTransitionTimer
        interval: 200
        onTriggered: trayView.menuTransitionActive = false
    }

    signal backToHome()
    signal openMenuRequested()
    signal backToAppsList()
    signal closePopup()

    implicitHeight: showingMenu ? menuPage.implicitHeight : appsPage.implicitHeight


    component CircleActionBtn: Item {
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
                ? Qt.rgba(1, 1, 1, Math.min(0.36, trayView.activeFillOpacity + 0.02))
                : (cHover.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
            border.width: 1
            border.color: cBtn.active
                ? Qt.rgba(1, 1, 1, Math.min(0.46, trayView.activeFillOpacity + 0.14))
                : (cHover.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10))
            Behavior on color { ColorAnimation { duration: 100 } }
        }

        Kirigami.Icon {
            anchors.centerIn: parent
            width: Math.min(14, cBtn.boxSize - 12)
            height: width
            roundToIconSize: false
            smooth: true
            source: cBtn.iconName
            isMask: true
            color: cBtn.active || cHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.80)
        }

        HoverHandler { id: cHover }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: cBtn.clicked()
        }

    }

    // =========================================================================
    // SUB-VIEW A: Background Apps List
    // =========================================================================
    ColumnLayout {
        id: appsPage
        visible: !trayView.showingMenu || (trayView.menuTransitionActive && !trayView.menuTransitionFrom)
        enabled: !trayView.showingMenu
        opacity: trayView.showingMenu ? 0 : 1
        transform: Translate {
            x: !trayView.showingMenu ? 0
                : ((trayView.menuTransitionActive && !trayView.menuTransitionFrom) ? -12 : -14)
            Behavior on x {
                enabled: !trayView.showingMenu || (trayView.menuTransitionActive && !trayView.menuTransitionFrom)
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }
        }
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            CircleActionBtn {
                iconName: "go-previous"
                tip: "Back"
                onClicked: trayView.backToHome()
            }

            Text {
                Layout.fillWidth: true
                text: "Apps"
                textFormat: Text.PlainText
                font.family: trayView.uiFont
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: "#ffffff"
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        Item {
            id: appsListContainer
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: Math.min(340, Math.max(110, appsListView.contentHeight + 4))

            ListView {
                id: appsListView
                anchors.fill: parent
                clip: true
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds
                model: trayView.backend.model

                QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                    policy: QQC2.ScrollBar.AsNeeded
                }

                delegate: Item {
                    id: appRow
                    required property var model

                    readonly property string itemKey: trayView.backend.stableId(
                        model.itemId, model.Id, model.Title, model.DataEngineSource
                    )
                    readonly property string appTitle: {
                        const t = String(model.Title || model.ToolTipTitle || model.itemId || model.Id || "").trim();
                        return t.length > 0 ? t : "Background App";
                    }
                    readonly property bool isRec: trayView.backend.isRecordingItem(
                        model.itemId, model.Id, model.Title, model.IconName
                    )
                    readonly property bool pinned: trayView.backend.isPinned(itemKey)
                    readonly property var appIcon: (model.decoration !== undefined && model.decoration !== null && model.decoration !== "")
                        ? model.decoration
                        : (model.IconName || "application-x-executable")

                    visible: !isRec
                    width: appsListView.width
                    height: isRec ? 0 : 48

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.max(10, trayView.moduleRadius - 4)
                        color: rowHover.hovered
                            ? Qt.rgba(1, 1, 1, trayView.moduleOpacity + 0.05)
                            : Qt.rgba(1, 1, 1, trayView.moduleOpacity)
                        border.width: 1
                        border.color: rowHover.hovered
                            ? Qt.rgba(1, 1, 1, 0.16)
                            : Qt.rgba(1, 1, 1, Math.min(0.20, trayView.moduleOpacity + 0.04))
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 10

                        // App icon well
                        Rectangle {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            radius: 16
                            color: Qt.rgba(1, 1, 1, 0.07)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.10)

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 18
                                height: 18
                                roundToIconSize: false
                                smooth: true
                                source: appRow.appIcon
                            }
                        }

                        // App title
                        Text {
                            Layout.fillWidth: true
                            text: appRow.appTitle
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: trayView.uiFont
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: Qt.rgba(1, 1, 1, 0.92)
                        }

                        // Pin / Hide on Top Bar toggle
                        CircleActionBtn {
                            id: pinBtn
                            z: 2
                            boxSize: 28
                            active: appRow.pinned
                            iconName: appRow.pinned ? "window-pin" : "pin"
                            tip: appRow.pinned ? "Hide from top bar" : "Show on top bar"
                            onClicked: trayView.backend.togglePin(appRow.itemKey)
                        }

                        // Open DBusMenu button
                        CircleActionBtn {
                            id: menuBtn
                            z: 2
                            boxSize: 28
                            iconName: "go-next"
                            tip: "Menu"
                            onClicked: {
                                trayView.backend.openAppMenu(
                                    appRow.itemKey,
                                    appRow.appTitle,
                                    appRow.appIcon,
                                    model.DataEngineSource
                                );
                                trayView.openMenuRequested();
                            }
                        }
                    }

                    HoverHandler { id: rowHover }

                    MouseArea {
                        anchors.fill: parent
                        anchors.rightMargin: 72
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (mouse) => {
                            if (mouse.button === Qt.RightButton || model.ItemIsMenu === true) {
                                trayView.backend.openAppMenu(
                                    appRow.itemKey,
                                    appRow.appTitle,
                                    appRow.appIcon,
                                    model.DataEngineSource
                                );
                                trayView.openMenuRequested();
                            } else if (mouse.button === Qt.MiddleButton) {
                                trayView.backend.secondaryActivateItem(model.DataEngineSource);
                                trayView.closePopup();
                            } else {
                                trayView.backend.activateItem(model.DataEngineSource);
                                trayView.closePopup();
                            }
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: appsListView.contentHeight <= 2
                text: "No background apps"
                textFormat: Text.PlainText
                font.family: trayView.regularUiFont
                font.pixelSize: 12
                color: Qt.rgba(1, 1, 1, 0.50)
            }
        }
    }

    // =========================================================================
    // SUB-VIEW B: App DBusMenu Drill-Down
    // =========================================================================
    ColumnLayout {
        id: menuPage
        visible: trayView.showingMenu || (trayView.menuTransitionActive && trayView.menuTransitionFrom)
        enabled: trayView.showingMenu
        opacity: trayView.showingMenu ? 1 : 0
        transform: Translate {
            x: trayView.showingMenu ? 0
                : ((trayView.menuTransitionActive && trayView.menuTransitionFrom) ? 12 : 14)
            Behavior on x {
                enabled: trayView.showingMenu || (trayView.menuTransitionActive && trayView.menuTransitionFrom)
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }
        }
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            CircleActionBtn {
                iconName: "go-previous"
                tip: "Back"
                onClicked: {
                    if (!trayView.backend.popSubmenu()) {
                        trayView.backToAppsList();
                    }
                }
            }

            Kirigami.Icon {
                visible: trayView.backend.menuPathStack.length === 0 && Boolean(trayView.backend.menuAppIcon)
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
                roundToIconSize: false
                smooth: true
                source: trayView.backend.menuAppIcon || ""
            }

            Text {
                Layout.fillWidth: true
                text: trayView.backend.activeMenuHeading
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: trayView.uiFont
                font.pixelSize: 14
                font.weight: Font.DemiBold
                color: "#ffffff"
            }

            CircleActionBtn {
                visible: trayView.backend.menuPathStack.length === 0 && trayView.backend.menuAppKey.length > 0
                readonly property bool isCurPinned: trayView.backend.isPinned(trayView.backend.menuAppKey)
                active: isCurPinned
                iconName: isCurPinned ? "window-pin" : "pin"
                tip: isCurPinned ? "Hide from top bar" : "Show on top bar"
                onClicked: trayView.backend.togglePin(trayView.backend.menuAppKey)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: {
                if (trayView.backend.menuLoading || trayView.backend.menuError.length > 0) {
                    return 120;
                }
                return Math.min(360, Math.max(100, menuListView.contentHeight + 4));
            }

            Text {
                anchors.centerIn: parent
                visible: trayView.backend.menuLoading
                text: "Loading menu..."
                textFormat: Text.PlainText
                font.family: trayView.regularUiFont
                font.pixelSize: 12
                color: Qt.rgba(1, 1, 1, 0.56)
            }

            ColumnLayout {
                anchors.centerIn: parent
                visible: !trayView.backend.menuLoading && trayView.backend.menuError.length > 0
                spacing: 10

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: trayView.backend.menuError
                    textFormat: Text.PlainText
                    font.family: trayView.regularUiFont
                    font.pixelSize: 12
                    color: Qt.rgba(1, 1, 1, 0.58)
                }

                Item {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: openFallbackTxt.implicitWidth + 24
                    implicitHeight: 30

                    Rectangle {
                        anchors.fill: parent
                        radius: 9
                        color: fbHover.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.09)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.18)
                    }

                    Text {
                        id: openFallbackTxt
                        anchors.centerIn: parent
                        text: "Open App"
                        textFormat: Text.PlainText
                        font.family: trayView.uiFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: "#ffffff"
                    }

                    HoverHandler { id: fbHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            trayView.backend.activateItem(
                                trayView.backend.menuService + trayView.backend.menuSniPath
                            );
                            trayView.closePopup();
                        }
                    }
                }
            }

            ListView {
                id: menuListView
                anchors.fill: parent
                visible: !trayView.backend.menuLoading && trayView.backend.menuError.length === 0
                clip: true
                spacing: 3
                boundsBehavior: Flickable.StopAtBounds
                model: trayView.backend.activeMenuItems

                QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                    policy: QQC2.ScrollBar.AsNeeded
                }

                delegate: Item {
                    id: mItem
                    required property var modelData

                    readonly property bool isSep: Boolean(modelData && modelData.isSeparator)
                    readonly property bool hasSub: Boolean(modelData && modelData.children && modelData.children.length > 0)
                    readonly property bool isEnabled: Boolean(modelData && modelData.enabled)

                    width: menuListView.width
                    height: isSep ? 9 : 36

                    // Separator hairline
                    Rectangle {
                        visible: mItem.isSep
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.09)
                    }

                    // Menu action row
                    Item {
                        visible: !mItem.isSep
                        anchors.fill: parent
                        opacity: mItem.isEnabled ? 1.0 : 0.38

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: (mItem.isEnabled && itemHover.hovered)
                                ? Qt.rgba(1, 1, 1, 0.12)
                                : "transparent"
                            Behavior on color { ColorAnimation { duration: 90 } }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 11
                            anchors.rightMargin: 10
                            spacing: 8

                            Kirigami.Icon {
                                visible: Boolean(modelData.toggleType && modelData.toggleState === 1)
                                Layout.preferredWidth: 14
                                Layout.preferredHeight: 14
                                source: "dialog-ok-apply"
                                isMask: true
                                color: "#ffffff"
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData ? String(modelData.label || "") : ""
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: trayView.regularUiFont
                                font.pixelSize: 13
                                color: mItem.isEnabled ? Qt.rgba(1, 1, 1, 0.90) : Qt.rgba(1, 1, 1, 0.50)
                            }

                            Kirigami.Icon {
                                visible: mItem.hasSub
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                                source: "go-next"
                                isMask: true
                                color: Qt.rgba(1, 1, 1, 0.58)
                            }
                        }

                        HoverHandler { id: itemHover }
                        MouseArea {
                            anchors.fill: parent
                            enabled: mItem.isEnabled
                            cursorShape: mItem.isEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (mItem.hasSub) {
                                    trayView.backend.pushSubmenu(modelData);
                                } else {
                                    trayView.backend.triggerMenuItem(modelData.id);
                                    trayView.closePopup();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
