/*
    Monochrome Plasma — Pill Runner
    Ultra-clean floating pill launcher backed by KDE Milou / KRunner engine
*/

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.milou as Milou
import org.kde.layershell 1.0 as LayerShell

Window {
    id: root

    visible: false
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.Tool

    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop
        | LayerShell.Window.AnchorBottom
        | LayerShell.Window.AnchorLeft
        | LayerShell.Window.AnchorRight
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityExclusive
    LayerShell.Window.wantsToBeOnActiveScreen: true
    LayerShell.Window.scope: "monochrome-runner"

    property bool hasResults: resultsList.count > 0 && searchInput.text.trim().length > 0
    property bool runAutomatically: false
    property bool pendingFirstResults: false

    readonly property string uiFont: semiboldFont.status === FontLoader.Ready
        ? semiboldFont.name
        : (regularFont.status === FontLoader.Ready ? regularFont.name : "Inter")

    readonly property string regularUiFont: regularFont.status === FontLoader.Ready
        ? regularFont.name
        : "Inter"

    FontLoader {
        id: regularFont
        source: Qt.resolvedUrl("../../plasma/shells/org.kde.plasma.desktop/contents/lockscreen/assets/fonts/OpenRunde-Regular.otf")
    }

    FontLoader {
        id: semiboldFont
        source: Qt.resolvedUrl("../../plasma/shells/org.kde.plasma.desktop/contents/lockscreen/assets/fonts/OpenRunde-Semibold.otf")
    }

    function openRunner() {
        searchInput.text = "";
        resultsModel.queryString = "";
        resultsList.currentIndex = 0;
        runAutomatically = false;
        pendingFirstResults = false;
        root.visible = true;
        root.requestActivate();
        focusTimer.restart();
        blurSyncTimer.restart();
    }

    function closeRunner() {
        runAutomatically = false;
        pendingFirstResults = false;
        root.visible = false;
        searchInput.text = "";
        resultsModel.queryString = "";
    }

    function toggleRunner() {
        if (root.visible) {
            closeRunner();
        } else {
            openRunner();
        }
    }

    function syncBlur() {
        if (!root.visible || typeof runnerBridge === "undefined") {
            return;
        }
        runnerBridge.setBlurRect(
            Math.round(pillCard.x),
            Math.round(pillCard.y),
            Math.round(pillCard.width),
            Math.round(pillCard.height),
            Math.round(pillCard.radius)
        );
    }

    function runCurrent() {
        if (resultsList.count === 0 || pendingFirstResults) {
            if (searchInput.text.trim().length > 0) {
                runAutomatically = true;
            }
            return;
        }
        const idx = Math.max(0, Math.min(resultsList.currentIndex, resultsList.count - 1));
        const ok = resultsModel.run(resultsModel.index(idx, 0));
        runAutomatically = false;
        if (ok) {
            closeRunner();
        }
    }

    Timer {
        id: focusTimer
        interval: 16
        onTriggered: {
            root.requestActivate();
            searchInput.forceActiveFocus();
        }
    }

    Timer {
        id: blurSyncTimer
        interval: 16
        onTriggered: root.syncBlur()
    }

    onVisibleChanged: {
        if (visible) {
            blurSyncTimer.restart();
        }
    }

    // Click anywhere outside the pill to dismiss
    MouseArea {
        anchors.fill: parent
        onPressed: root.closeRunner()
    }

    Milou.ResultsModel {
        id: resultsModel
        limit: 7

        onQueryStringChangeRequested: (queryString, pos) => {
            searchInput.text = queryString;
            searchInput.cursorPosition = pos;
        }

        onQueryStringChanged: {
            resultsList.currentIndex = 0;
            root.runAutomatically = false;
            root.pendingFirstResults = resultsModel.queryString.trim().length > 0;
        }

        onModelReset: {
            resultsList.currentIndex = 0;
        }

        function maybeAutoRun() {
            if (root.runAutomatically && resultsList.count > 0) {
                root.runAutomatically = false;
                Qt.callLater(() => {
                    if (resultsModel.run(resultsModel.index(0, 0))) {
                        root.closeRunner();
                    }
                });
            }
        }

        onQueryingChanged: {
            if (!querying) {
                root.pendingFirstResults = false;
                maybeAutoRun();
            }
        }

        onRowsInserted: {
            root.pendingFirstResults = false;
            if (resultsList.currentIndex < 0) {
                resultsList.currentIndex = 0;
            }
            maybeAutoRun();
        }

        onDataChanged: {
            root.pendingFirstResults = false;
            maybeAutoRun();
        }
    }

    // Main floating Pill -> Card container
    Rectangle {
        id: pillCard

        readonly property int rowHeight: 48
        readonly property int listPad: 12
        readonly property int headerHeight: 50
        readonly property int visibleRows: Math.min(resultsList.count, 7)
        readonly property int targetWidth: root.hasResults ? 480 : 380
        readonly property int targetHeight: root.hasResults
            ? (headerHeight + 1 + listPad + (visibleRows * rowHeight))
            : headerHeight

        x: Math.round((root.width - width) / 2)
        y: Math.round(root.height * 0.20)
        width: targetWidth
        height: targetHeight
        radius: root.hasResults ? 16 : 25

        color: Qt.rgba(0.08, 0.08, 0.09, 0.80)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.11)
        clip: true

        onXChanged: root.syncBlur()
        onYChanged: root.syncBlur()
        onWidthChanged: root.syncBlur()
        onHeightChanged: root.syncBlur()
        onRadiusChanged: root.syncBlur()

        Behavior on width {
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }
        Behavior on height {
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }
        Behavior on radius {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }

        // Prevent clicks inside card from hitting backdrop dismiss
        MouseArea {
            anchors.fill: parent
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Search Input Bar
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: pillCard.headerHeight

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 14
                    spacing: 11

                    Kirigami.Icon {
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                        Layout.alignment: Qt.AlignVCenter
                        source: "search"
                        isMask: true
                        color: searchInput.text.length > 0
                            ? Qt.rgba(1, 1, 1, 0.85)
                            : Qt.rgba(1, 1, 1, 0.50)

                        Behavior on color { ColorAnimation { duration: 120 } }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            text: "Search..."
                            font.family: root.regularUiFont
                            font.pixelSize: 15
                            color: Qt.rgba(1, 1, 1, 0.34)
                            visible: searchInput.text.length === 0
                        }

                        TextInput {
                            id: searchInput
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            focus: true
                            color: Qt.rgba(1, 1, 1, 0.95)
                            selectionColor: Qt.rgba(1, 1, 1, 0.24)
                            selectedTextColor: "#ffffff"
                            font.family: root.regularUiFont
                            font.pixelSize: 15
                            clip: true

                            onTextChanged: {
                                resultsModel.queryString = text;
                            }

                            Keys.onEscapePressed: root.closeRunner()
                            Keys.onReturnPressed: root.runCurrent()
                            Keys.onEnterPressed: root.runCurrent()
                            Keys.onDownPressed: {
                                if (resultsList.count > 0) {
                                    resultsList.currentIndex = (resultsList.currentIndex + 1) % resultsList.count;
                                }
                            }
                            Keys.onUpPressed: {
                                if (resultsList.count > 0) {
                                    resultsList.currentIndex = (resultsList.currentIndex - 1 + resultsList.count) % resultsList.count;
                                }
                            }
                            Keys.onTabPressed: {
                                if (resultsList.count > 0) {
                                    resultsList.currentIndex = (resultsList.currentIndex + 1) % resultsList.count;
                                }
                            }
                            Keys.onBacktabPressed: {
                                if (resultsList.count > 0) {
                                    resultsList.currentIndex = (resultsList.currentIndex - 1 + resultsList.count) % resultsList.count;
                                }
                            }
                        }
                    }

                    // Minimal clear button when query is non-empty
                    Item {
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        Layout.alignment: Qt.AlignVCenter
                        visible: searchInput.text.length > 0

                        Rectangle {
                            anchors.fill: parent
                            radius: 12
                            color: clearMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"
                        }

                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 13
                            height: 13
                            source: "edit-clear-symbolic"
                            isMask: true
                            color: Qt.rgba(1, 1, 1, clearMouse.containsMouse ? 0.90 : 0.45)
                        }

                        MouseArea {
                            id: clearMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                searchInput.text = "";
                                searchInput.forceActiveFocus();
                            }
                        }
                    }
                }
            }

            // Hairline divider
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                visible: root.hasResults
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            // Results list
            ListView {
                id: resultsList
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 6
                visible: root.hasResults
                clip: true
                model: resultsModel
                currentIndex: 0
                boundsBehavior: Flickable.StopAtBounds
                spacing: 0

                delegate: Item {
                    id: rowItem
                    width: resultsList.width
                    height: pillCard.rowHeight

                    readonly property bool isCurrent: ListView.isCurrentItem
                    readonly property string subText: model.subtext ? String(model.subtext) : ""
                    readonly property string catText: model.category ? String(model.category) : ""

                    Rectangle {
                        anchors.fill: parent
                        anchors.topMargin: 1
                        anchors.bottomMargin: 1
                        radius: 10
                        color: rowItem.isCurrent
                            ? Qt.rgba(1, 1, 1, 0.11)
                            : (rowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent")

                        Behavior on color { ColorAnimation { duration: 80 } }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: resultsList.currentIndex = index
                        onClicked: {
                            resultsList.currentIndex = index;
                            root.runCurrent();
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 12
                        spacing: 11

                        Rectangle {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 30
                            Layout.alignment: Qt.AlignVCenter
                            radius: 8
                            color: rowItem.isCurrent ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.04)

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 20
                                height: 20
                                source: model.decoration
                                animated: false
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: model.display || ""
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: rowItem.isCurrent ? root.uiFont : root.regularUiFont
                                font.pixelSize: 13
                                font.weight: rowItem.isCurrent ? Font.Medium : Font.Normal
                                color: rowItem.isCurrent
                                    ? Qt.rgba(1, 1, 1, 0.96)
                                    : Qt.rgba(1, 1, 1, 0.80)
                            }

                            Text {
                                Layout.fillWidth: true
                                visible: rowItem.subText.length > 0
                                text: rowItem.subText
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: root.regularUiFont
                                font.pixelSize: 11
                                color: Qt.rgba(1, 1, 1, 0.44)
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            text: rowItem.isCurrent ? "↵" : rowItem.catText
                            textFormat: Text.PlainText
                            font.family: root.regularUiFont
                            font.pixelSize: rowItem.isCurrent ? 13 : 11
                            color: rowItem.isCurrent
                                ? Qt.rgba(1, 1, 1, 0.65)
                                : Qt.rgba(1, 1, 1, 0.30)
                        }
                    }
                }
            }
        }
    }
}
