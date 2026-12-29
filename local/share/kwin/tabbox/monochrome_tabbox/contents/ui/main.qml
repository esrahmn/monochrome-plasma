/*
    Monochrome Plasma — Monochrome Strip Window Switcher
    Clean horizontal live-thumbnail strip matching MonoPlasma dark blur aesthetic
*/

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.core as PlasmaCore
import org.kde.kwin as KWin
import org.kde.kirigami as Kirigami

KWin.TabBoxSwitcher {
    id: tabBox

    Instantiator {
        active: tabBox.visible
        delegate: PlasmaCore.Dialog {
            id: dialog
            location: PlasmaCore.Types.Floating
            visible: true
            flags: Qt.ToolTip | Qt.X11BypassWindowManagerHint
            x: tabBox.screenGeometry.x + Math.round((tabBox.screenGeometry.width - dialog.width) / 2)
            y: tabBox.screenGeometry.y + Math.round((tabBox.screenGeometry.height - dialog.height) / 2)

            mainItem: FocusScope {
                id: dialogMainItem
                focus: true

                readonly property string uiFont: semiboldFont.status === FontLoader.Ready
                    ? semiboldFont.name
                    : (regularFont.status === FontLoader.Ready ? regularFont.name : "Inter")

                readonly property string regularUiFont: regularFont.status === FontLoader.Ready
                    ? regularFont.name
                    : "Inter"

                FontLoader {
                    id: regularFont
                    source: Qt.resolvedUrl("../../../../../plasma/shells/org.kde.plasma.desktop/contents/lockscreen/assets/fonts/OpenRunde-Regular.otf")
                }

                FontLoader {
                    id: semiboldFont
                    source: Qt.resolvedUrl("../../../../../plasma/shells/org.kde.plasma.desktop/contents/lockscreen/assets/fonts/OpenRunde-Semibold.otf")
                }

                readonly property real screenRatio: Math.max(1.2, Math.min(2.2,
                    tabBox.screenGeometry.width / Math.max(1, tabBox.screenGeometry.height)))

                readonly property int cardSpacing: 12
                readonly property int outerPad: 12
                readonly property int thumbWidth: 300
                readonly property int thumbHeight: Math.round(thumbWidth / screenRatio)
                readonly property int cardWidth: thumbWidth + 18
                readonly property int cardHeight: thumbHeight + 46

                readonly property int maxWidth: Math.round(tabBox.screenGeometry.width * 0.90)
                readonly property int itemCount: listView.count
                readonly property int contentWidthNeeded: itemCount > 0
                    ? (itemCount * cardWidth) + ((itemCount - 1) * cardSpacing) + (outerPad * 2)
                    : 260

                width: Math.min(maxWidth, Math.max(cardWidth + outerPad * 2, contentWidthNeeded))
                height: itemCount > 0
                    ? (cardHeight + outerPad * 2)
                    : 140

                clip: true

                ListView {
                    id: listView
                    anchors.fill: parent
                    anchors.margins: dialogMainItem.outerPad
                    visible: listView.count > 0
                    orientation: ListView.Horizontal
                    spacing: dialogMainItem.cardSpacing
                    focus: true
                    clip: true

                    model: tabBox.model
                    currentIndex: tabBox.currentIndex

                    keyNavigationWraps: true
                    highlightMoveDuration: 110
                    highlightRangeMode: ListView.ApplyRange
                    preferredHighlightBegin: Math.max(0, (width - dialogMainItem.cardWidth) / 2)
                    preferredHighlightEnd: Math.min(width, (width + dialogMainItem.cardWidth) / 2)
                    boundsBehavior: Flickable.StopAtBounds

                    onCurrentIndexChanged: {
                        if (tabBox.currentIndex !== listView.currentIndex) {
                            tabBox.currentIndex = listView.currentIndex;
                        }
                    }

                    Connections {
                        target: tabBox
                        function onCurrentIndexChanged() {
                            if (listView.currentIndex !== tabBox.currentIndex) {
                                listView.currentIndex = tabBox.currentIndex;
                            }
                        }
                    }

                    delegate: Item {
                        id: cardDelegate
                        width: dialogMainItem.cardWidth
                        height: dialogMainItem.cardHeight

                        readonly property bool isSelected: ListView.isCurrentItem

                        Accessible.name: model.caption
                        Accessible.role: Accessible.ListItem

                        // Card surface
                        Rectangle {
                            id: cardBg
                            anchors.fill: parent
                            radius: 10
                            color: cardDelegate.isSelected
                                ? Qt.rgba(1, 1, 1, 0.10)
                                : (cardMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.015))
                            border.width: 1
                            border.color: cardDelegate.isSelected
                                ? Qt.rgba(1, 1, 1, 0.28)
                                : (cardMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent")

                            Behavior on color { ColorAnimation { duration: 110 } }
                            Behavior on border.color { ColorAnimation { duration: 110 } }
                        }

                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.MiddleButton) {
                                    if (model.closeable && typeof tabBox.model.close !== "undefined") {
                                        tabBox.model.close(index);
                                    }
                                } else {
                                    tabBox.model.activate(index);
                                }
                            }
                            onWheel: (wheel) => {
                                if (wheel.angleDelta.y < 0 || wheel.angleDelta.x < 0) {
                                    listView.incrementCurrentIndex();
                                } else if (wheel.angleDelta.y > 0 || wheel.angleDelta.x > 0) {
                                    listView.decrementCurrentIndex();
                                }
                            }
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 7
                            opacity: cardDelegate.isSelected ? 1.0 : (cardMouse.containsMouse ? 0.90 : 0.68)

                            Behavior on opacity { NumberAnimation { duration: 110 } }

                            // Live window thumbnail frame
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: dialogMainItem.thumbHeight

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 7
                                    color: Qt.rgba(0, 0, 0, 0.38)
                                    border.width: 1
                                    border.color: cardDelegate.isSelected
                                        ? Qt.rgba(1, 1, 1, 0.14)
                                        : Qt.rgba(1, 1, 1, 0.06)
                                }

                                KWin.WindowThumbnail {
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    wId: windowId
                                }

                                // Minimal close button on hover only
                                Rectangle {
                                    id: closeBtn
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 5
                                    width: 22
                                    height: 22
                                    radius: 11
                                    color: closeMouse.containsMouse
                                        ? Qt.rgba(1, 1, 1, 0.24)
                                        : Qt.rgba(0.08, 0.08, 0.09, 0.82)
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.18)
                                    visible: model.closeable
                                        && typeof tabBox.model.close !== "undefined"
                                        && (cardMouse.containsMouse || closeMouse.containsMouse)

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        width: 12
                                        height: 12
                                        source: "window-close-symbolic"
                                        isMask: true
                                        color: Qt.rgba(1, 1, 1, 0.92)
                                    }

                                    MouseArea {
                                        id: closeMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: tabBox.model.close(index)
                                    }
                                }
                            }

                            // Icon + caption row
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 22
                                spacing: 7

                                Kirigami.Icon {
                                    Layout.preferredWidth: 18
                                    Layout.preferredHeight: 18
                                    Layout.alignment: Qt.AlignVCenter
                                    source: model.icon
                                }

                                Text {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    text: model.caption
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.family: cardDelegate.isSelected ? dialogMainItem.uiFont : dialogMainItem.regularUiFont
                                    font.pixelSize: 13
                                    font.weight: cardDelegate.isSelected ? Font.Medium : Font.Normal
                                    color: cardDelegate.isSelected
                                        ? Qt.rgba(1, 1, 1, 0.95)
                                        : Qt.rgba(1, 1, 1, 0.68)
                                }
                            }
                        }
                    }
                }

                Kirigami.PlaceholderMessage {
                    anchors.centerIn: parent
                    width: parent.width - Kirigami.Units.largeSpacing * 2
                    icon.source: "edit-none"
                    text: typeof i18ndc === "function"
                        ? i18ndc("kwin", "@info:placeholder no entries in the task switcher", "No open windows")
                        : "No open windows"
                    visible: listView.count === 0
                }

                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Left) {
                        listView.decrementCurrentIndex();
                    } else if (event.key === Qt.Key_Right) {
                        listView.incrementCurrentIndex();
                    } else if (event.key === Qt.Key_Home) {
                        listView.currentIndex = 0;
                    } else if (event.key === Qt.Key_End) {
                        listView.currentIndex = Math.max(0, listView.count - 1);
                    } else {
                        return;
                    }
                    event.accepted = true;
                }
            }

            onSceneGraphError: () => {}
        }
    }
}
