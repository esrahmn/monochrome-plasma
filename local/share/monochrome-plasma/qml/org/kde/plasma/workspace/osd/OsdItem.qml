/*
    Monochrome Plasma — Glass Card OSD Item
    Compact squircle monochrome glass card matching LockScreen & Logout design language
*/

import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

Item {
    id: root

    // Standard Plasma OSD API properties
    property int timeout: 1800
    property var osdValue
    property int osdMaxValue: 100
    property string osdAdditionalText: ""
    property string icon: ""
    property bool showingProgress: false

    readonly property bool isMuted: {
        const iconLower = (root.icon || "").toLowerCase();
        return iconLower.includes("muted") || iconLower.includes("-off") || iconLower.includes("disabled");
    }

    readonly property real numericValue: {
        const n = Number(root.osdValue);
        return isNaN(n) ? 0 : Math.max(0, n);
    }

    readonly property real maxVal: Math.max(1, root.osdMaxValue || 100)
    readonly property real fillRatio: Math.min(1.0, Math.max(0.0, numericValue / maxVal))
    readonly property bool isBoosted: root.showingProgress && numericValue > 100

    readonly property string displayText: {
        if (root.showingProgress) {
            return root.osdAdditionalText || "";
        }
        return root.osdValue !== undefined && root.osdValue !== null ? String(root.osdValue) : "";
    }

    readonly property string uiFont: semiboldFont.status === FontLoader.Ready
        ? semiboldFont.name
        : (regularFont.status === FontLoader.Ready ? regularFont.name : "Inter")

    readonly property string regularUiFont: regularFont.status === FontLoader.Ready
        ? regularFont.name
        : "Inter"

    FontLoader {
        id: regularFont
        source: Qt.resolvedUrl("../../../../../../../plasma/shells/org.kde.plasma.desktop/contents/lockscreen/assets/fonts/OpenRunde-Regular.otf")
    }

    FontLoader {
        id: semiboldFont
        source: Qt.resolvedUrl("../../../../../../../plasma/shells/org.kde.plasma.desktop/contents/lockscreen/assets/fonts/OpenRunde-Semibold.otf")
    }

    function mutedText() {
        return typeof i18n === "function" ? i18n("Muted") : "Muted";
    }

    // Compact squircle proportions for progress & short text; widens slightly for longer messages
    implicitWidth: {
        if (root.showingProgress) {
            return 152;
        }
        return Math.min(260, Math.max(146, Math.ceil(textMetrics.advanceWidth) + 40));
    }

    implicitHeight: {
        if (root.showingProgress) {
            return root.displayText !== "" ? 166 : 150;
        }
        return root.displayText !== "" ? 142 : 126;
    }

    TextMetrics {
        id: textMetrics
        font.family: root.uiFont
        font.pixelSize: 13
        font.weight: Font.Medium
        text: root.displayText
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 16
        anchors.bottomMargin: 14
        spacing: 12

        // Centered monochrome icon
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            Layout.alignment: Qt.AlignHCenter

            Kirigami.Icon {
                id: iconItem
                anchors.centerIn: parent
                width: 48
                height: 48
                source: root.icon + (Application.layoutDirection === Qt.RightToLeft ? "-rtl" : "")
                isMask: true
                color: root.isMuted || (root.showingProgress && root.numericValue <= 0)
                    ? Qt.rgba(1, 1, 1, 0.42)
                    : Qt.rgba(1, 1, 1, 0.96)
                visible: valid

                Behavior on color {
                    ColorAnimation { duration: 140 }
                }
            }
        }

        // Optional subtitle (e.g., monitor name for brightness) or main text-only label
        Text {
            id: labelText
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignHCenter
            visible: root.displayText !== ""
            text: root.displayText
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            maximumLineCount: root.showingProgress ? 1 : 2
            wrapMode: root.showingProgress ? Text.NoWrap : Text.WordWrap
            font.family: root.showingProgress ? root.regularUiFont : root.uiFont
            font.pixelSize: root.showingProgress ? 11 : 13
            font.weight: root.showingProgress ? Font.Normal : Font.Medium
            color: root.showingProgress
                ? Qt.rgba(1, 1, 1, 0.58)
                : Qt.rgba(1, 1, 1, 0.92)
        }

        // Progress bar + tabular value readout (no % sign)
        ColumnLayout {
            Layout.fillWidth: true
            visible: root.showingProgress
            spacing: 8

            // Frosted monochrome pill bar
            Item {
                id: barTrack
                Layout.fillWidth: true
                Layout.preferredHeight: 6

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.14)
                }

                Rectangle {
                    id: barFill
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    radius: height / 2
                    width: root.fillRatio > 0 ? Math.max(height, Math.round(parent.width * root.fillRatio)) : 0
                    color: root.isMuted || root.numericValue <= 0
                        ? Qt.rgba(1, 1, 1, 0.30)
                        : Qt.rgba(1, 1, 1, 0.96)

                    Behavior on width {
                        NumberAnimation {
                            duration: 85
                            easing.type: Easing.OutCubic
                        }
                    }

                    Behavior on color {
                        ColorAnimation { duration: 140 }
                    }
                }

                // Subtle monochrome 100% tick when over-amplification (>100%) is active
                Rectangle {
                    visible: root.maxVal > 100
                    x: Math.round(parent.width * (100.0 / root.maxVal)) - 1
                    anchors.verticalCenter: parent.verticalCenter
                    width: 2
                    height: 10
                    radius: 1
                    color: Qt.rgba(0, 0, 0, 0.55)
                }
            }

            Text {
                id: valueLabel
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.isMuted ? root.mutedText() : String(Math.round(root.numericValue))
                textFormat: Text.PlainText
                font.family: root.uiFont
                font.pixelSize: 13
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                color: root.isMuted || root.numericValue <= 0
                    ? Qt.rgba(1, 1, 1, 0.45)
                    : (root.isBoosted ? Qt.rgba(1, 1, 1, 1.0) : Qt.rgba(1, 1, 1, 0.88))

                Behavior on color {
                    ColorAnimation { duration: 140 }
                }
            }
        }
    }
}
