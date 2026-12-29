/*
    Monochrome Plasma — Progress Media Pill Plasmoid
    Compact top-bar pill with hairline progress, grayscale art, hover controls,
    and pure MonoPlasma dark-blur mini-player popup.
*/

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.mpris as Mpris

PlasmoidItem {
    id: root

    Mpris.Mpris2Model {
        id: mprisModel
    }

    readonly property var player: mprisModel.currentPlayer
    readonly property bool currentPlayerActive: player !== null && player !== undefined && (
        player.playbackStatus === Mpris.PlaybackStatus.Playing
        || player.playbackStatus === Mpris.PlaybackStatus.Paused
        || ((player.track || "").length > 0)
    )
    // Keep the pill visible while the popup is open (e.g. inspecting an idle player tab)
    readonly property bool hasPlayer: currentPlayerActive || root.expanded
    readonly property bool isPlaying: player !== null && player !== undefined
        && player.playbackStatus === Mpris.PlaybackStatus.Playing

    function fallbackToAutoIfIdle() {
        if (!root.expanded && !root.currentPlayerActive && mprisModel.currentIndex !== 0) {
            mprisModel.currentIndex = 0;
        }
    }

    onCurrentPlayerActiveChanged: fallbackToAutoIfIdle()

    readonly property string trackTitle: {
        if (!player) return "";
        if (player.track && player.track.length > 0) return player.track;
        return player.identity || "Media";
    }
    readonly property string artistName: player ? (player.artist || player.identity || "") : ""
    readonly property string albumName: player ? (player.album || "") : ""
    readonly property string artUrl: player ? (player.artUrl || "") : ""
    readonly property real trackLengthUs: player && player.length > 0 ? player.length : 0
    readonly property real trackPosUs: player && player.position > 0 ? Math.min(player.position, trackLengthUs || player.position) : 0
    readonly property real progressRatio: trackLengthUs > 0 ? Math.max(0.0, Math.min(1.0, trackPosUs / trackLengthUs)) : 0.0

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

    function formatTime(us) {
        const totalSec = Math.max(0, Math.floor((us || 0) / 1000000));
        const h = Math.floor(totalSec / 3600);
        const m = Math.floor((totalSec % 3600) / 60);
        const s = totalSec % 60;
        const ss = s < 10 ? "0" + s : String(s);
        if (h > 0) {
            const mm = m < 10 ? "0" + m : String(m);
            return h + ":" + mm + ":" + ss;
        }
        return m + ":" + ss;
    }

    Plasmoid.status: root.hasPlayer ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.HiddenStatus
    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground
    preferredRepresentation: compactRepresentation

    // Periodic position sync only while actively playing
    Timer {
        interval: 1000
        repeat: true
        running: root.hasPlayer && root.isPlaying
        triggeredOnStart: true
        onTriggered: {
            if (root.player) {
                root.player.updatePosition();
            }
        }
    }

    onExpandedChanged: {
        if (expanded && root.player) {
            root.player.updatePosition();
        } else if (!expanded) {
            root.fallbackToAutoIfIdle();
        }
    }

    // =========================================================================
    // Compact Representation — B. Progress Pill on Top Bar
    // =========================================================================
    compactRepresentation: Item {
        id: compactRoot

        readonly property int pillHeight: Math.min(Math.max(22, height - 4), 26)
        readonly property int targetWidth: root.hasPlayer
            ? Math.min(265, Math.max(116, Math.ceil(pillRow.implicitWidth) + 20))
            : 0

        Layout.minimumWidth: targetWidth
        Layout.preferredWidth: targetWidth
        Layout.maximumWidth: targetWidth
        Layout.fillHeight: true
        visible: root.hasPlayer

        Rectangle {
            id: pillBody
            anchors.centerIn: parent
            width: compactRoot.targetWidth
            height: compactRoot.pillHeight
            radius: height / 2
            clip: true
            color: pillHover.hovered || root.expanded
                ? Qt.rgba(1, 1, 1, 0.13)
                : Qt.rgba(1, 1, 1, 0.08)
            border.width: 1
            border.color: pillHover.hovered || root.expanded
                ? Qt.rgba(1, 1, 1, 0.16)
                : Qt.rgba(1, 1, 1, 0.10)

            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }

            HoverHandler {
                id: pillHover
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onClicked: (mouse) => {
                    if (mouse.button === Qt.MiddleButton) {
                        if (root.player) root.player.PlayPause();
                    } else {
                        root.expanded = !root.expanded;
                    }
                }
            }

            RowLayout {
                id: pillRow
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 6
                anchors.rightMargin: 10
                spacing: 7
                opacity: root.isPlaying || pillHover.hovered ? 1.0 : 0.65

                Behavior on opacity { NumberAnimation { duration: 140 } }

                // Grayscale rounded album cover (or minimal note icon fallback)
                Item {
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    Layout.alignment: Qt.AlignVCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        color: Qt.rgba(1, 1, 1, 0.10)
                        border.width: 0.5
                        border.color: Qt.rgba(1, 1, 1, 0.18)
                    }

                    Image {
                        id: miniArt
                        anchors.fill: parent
                        anchors.margins: 0.5
                        source: root.artUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: false
                        sourceSize: Qt.size(32, 32)
                    }

                    Rectangle {
                        id: miniArtMask
                        anchors.fill: parent
                        radius: 4
                        visible: false
                        layer.enabled: true
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: miniArt
                        visible: miniArt.status === Image.Ready
                        saturation: -1.0
                        maskEnabled: true
                        maskSource: miniArtMask
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 11
                        height: 11
                        visible: miniArt.status !== Image.Ready
                        source: "audio-x-generic"
                        isMask: true
                        color: Qt.rgba(1, 1, 1, 0.80)
                    }
                }

                // Track title
                Text {
                    Layout.fillWidth: true
                    Layout.maximumWidth: 165
                    Layout.alignment: Qt.AlignVCenter
                    text: root.trackTitle
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: root.uiFont
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Qt.rgba(1, 1, 1, 0.94)
                }

                // Micro equalizer (normal state)
                Row {
                    id: eqBars
                    Layout.alignment: Qt.AlignVCenter
                    visible: !pillHover.hovered
                    spacing: 2
                    height: 10
                    opacity: root.isPlaying ? 0.85 : 0.32

                    Repeater {
                        model: [
                            { dur: 720, minH: 3, maxH: 10 },
                            { dur: 580, minH: 3, maxH: 9 },
                            { dur: 840, minH: 3, maxH: 10 }
                        ]
                        delegate: Rectangle {
                            width: 2
                            height: root.isPlaying ? modelData.maxH : 3
                            radius: 1
                            anchors.bottom: parent.bottom
                            color: Qt.rgba(1, 1, 1, 0.90)

                            SequentialAnimation on height {
                                running: root.isPlaying && !pillHover.hovered && root.hasPlayer
                                loops: Animation.Infinite
                                NumberAnimation {
                                    from: modelData.minH
                                    to: modelData.maxH
                                    duration: modelData.dur / 2
                                    easing.type: Easing.InOutSine
                                }
                                NumberAnimation {
                                    from: modelData.maxH
                                    to: modelData.minH
                                    duration: modelData.dur / 2
                                    easing.type: Easing.InOutSine
                                }
                            }
                        }
                    }
                }

                // Compact hover controls (< || >)
                Row {
                    Layout.alignment: Qt.AlignVCenter
                    visible: pillHover.hovered
                    spacing: 4

                    Item {
                        width: 16; height: 16
                        visible: root.player && root.player.canGoPrevious
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 12; height: 12
                            source: "media-skip-backward"
                            isMask: true
                            color: Qt.rgba(1, 1, 1, prevMiniMouse.containsMouse ? 1.0 : 0.72)
                        }
                        MouseArea {
                            id: prevMiniMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: if (root.player) root.player.Previous()
                        }
                    }

                    Item {
                        width: 16; height: 16
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 12; height: 12
                            source: root.isPlaying ? "media-playback-pause" : "media-playback-start"
                            isMask: true
                            color: Qt.rgba(1, 1, 1, playMiniMouse.containsMouse ? 1.0 : 0.92)
                        }
                        MouseArea {
                            id: playMiniMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: if (root.player) root.player.PlayPause()
                        }
                    }

                    Item {
                        width: 16; height: 16
                        visible: root.player && root.player.canGoNext
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 12; height: 12
                            source: "media-skip-forward"
                            isMask: true
                            color: Qt.rgba(1, 1, 1, nextMiniMouse.containsMouse ? 1.0 : 0.72)
                        }
                        MouseArea {
                            id: nextMiniMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: if (root.player) root.player.Next()
                        }
                    }
                }
            }

            // Hairline progress bar nestled along the bottom edge of the pill
            Item {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                height: 2
                visible: root.trackLengthUs > 0

                Rectangle {
                    anchors.fill: parent
                    radius: 1
                    color: Qt.rgba(1, 1, 1, 0.12)
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    radius: 1
                    width: Math.round(parent.width * root.progressRatio)
                    color: Qt.rgba(1, 1, 1, 0.85)

                    Behavior on width {
                        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                    }
                }
            }
        }
    }

    // =========================================================================
    // Full Representation — Pure MonoPlasma Monochrome Mini-Player Popup
    // =========================================================================
    fullRepresentation: Item {
        id: fullRoot

        Layout.minimumWidth: 310
        Layout.preferredWidth: 320
        Layout.maximumWidth: 340
        Layout.minimumHeight: popupCol.implicitHeight + 28
        Layout.preferredHeight: popupCol.implicitHeight + 28

        ColumnLayout {
            id: popupCol
            anchors.fill: parent
            anchors.margins: 14
            spacing: 14

            // Multi-player switcher tabs (shown only when >1 player exists; row 0 is Auto multiplexer)
            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                visible: playerTabs.count > 2
                contentWidth: playerRow.implicitWidth
                contentHeight: height
                clip: true

                Row {
                    id: playerRow
                    spacing: 6

                    Repeater {
                        id: playerTabs
                        model: mprisModel

                        delegate: Rectangle {
                            readonly property bool activeTab: mprisModel.currentIndex === index
                            height: 24
                            width: tabLabel.implicitWidth + 16
                            radius: 12
                            color: activeTab
                                ? Qt.rgba(1, 1, 1, 0.15)
                                : (tabMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.03))
                            border.width: 1
                            border.color: activeTab ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.06)

                            Text {
                                id: tabLabel
                                anchors.centerIn: parent
                                text: index === 0 ? "Auto" : (model.identity || "Player")
                                textFormat: Text.PlainText
                                font.family: activeTab ? root.uiFont : root.regularUiFont
                                font.pixelSize: 11
                                font.weight: activeTab ? Font.Medium : Font.Normal
                                color: activeTab ? Qt.rgba(1, 1, 1, 0.95) : Qt.rgba(1, 1, 1, 0.58)
                            }

                            MouseArea {
                                id: tabMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: mprisModel.currentIndex = index
                            }
                        }
                    }
                }
            }

            // Cover Art (grayscale monochrome) + Track Info
            RowLayout {
                Layout.fillWidth: true
                spacing: 14

                Item {
                    Layout.preferredWidth: 64
                    Layout.preferredHeight: 64
                    Layout.alignment: Qt.AlignVCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.07)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.12)
                    }

                    Image {
                        id: bigArt
                        anchors.fill: parent
                        source: root.artUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: false
                        sourceSize: Qt.size(128, 128)
                    }

                    Rectangle {
                        id: bigArtMask
                        anchors.fill: parent
                        radius: 10
                        visible: false
                        layer.enabled: true
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: bigArt
                        visible: bigArt.status === Image.Ready
                        saturation: -1.0
                        maskEnabled: true
                        maskSource: bigArtMask
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 28
                        height: 28
                        visible: bigArt.status !== Image.Ready
                        source: "audio-x-generic"
                        isMask: true
                        color: Qt.rgba(1, 1, 1, 0.55)
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: root.player && root.player.canRaise ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (root.player && root.player.canRaise) {
                                root.player.Raise();
                                root.expanded = false;
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 3

                    Text {
                        Layout.fillWidth: true
                        text: root.currentPlayerActive ? root.trackTitle : "Nothing Playing"
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: root.uiFont
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Qt.rgba(1, 1, 1, 0.95)
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: root.artistName
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: root.regularUiFont
                        font.pixelSize: 12
                        color: Qt.rgba(1, 1, 1, 0.60)
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: root.albumName.length > 0 ? root.albumName : (root.player ? (root.player.identity || "") : "")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: root.regularUiFont
                        font.pixelSize: 11
                        color: Qt.rgba(1, 1, 1, 0.34)
                    }
                }
            }

            // Interactive Scrubber Bar + Timestamps
            ColumnLayout {
                Layout.fillWidth: true
                visible: root.trackLengthUs > 0
                spacing: 6

                Item {
                    id: scrubArea
                    Layout.fillWidth: true
                    Layout.preferredHeight: 16

                    property bool dragging: false
                    property real dragRatio: 0.0
                    readonly property real shownRatio: dragging ? dragRatio : root.progressRatio

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: scrubMouse.containsMouse || scrubArea.dragging ? 5 : 4
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, 0.14)

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            radius: height / 2
                            width: Math.round(parent.width * scrubArea.shownRatio)
                            color: Qt.rgba(1, 1, 1, 0.92)
                        }
                    }

                    Rectangle {
                        visible: root.player && root.player.canSeek && (scrubMouse.containsMouse || scrubArea.dragging)
                        width: 10
                        height: 10
                        radius: 5
                        color: "#ffffff"
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * scrubArea.shownRatio) - width / 2))
                    }

                    MouseArea {
                        id: scrubMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: root.player && root.player.canSeek && root.trackLengthUs > 0
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                        function ratioForX(mx) {
                            return Math.max(0.0, Math.min(1.0, mx / Math.max(1, width)));
                        }

                        onPressed: (mouse) => {
                            scrubArea.dragging = true;
                            scrubArea.dragRatio = ratioForX(mouse.x);
                        }
                        onPositionChanged: (mouse) => {
                            if (scrubArea.dragging) {
                                scrubArea.dragRatio = ratioForX(mouse.x);
                            }
                        }
                        onReleased: (mouse) => {
                            if (scrubArea.dragging && root.player && root.trackLengthUs > 0) {
                                const targetUs = Math.round(ratioForX(mouse.x) * root.trackLengthUs);
                                root.player.position = targetUs;
                            }
                            scrubArea.dragging = false;
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: root.formatTime(scrubArea.dragging ? scrubArea.dragRatio * root.trackLengthUs : root.trackPosUs)
                        textFormat: Text.PlainText
                        font.family: root.regularUiFont
                        font.pixelSize: 11
                        font.features: ({ "tnum": 1 })
                        color: Qt.rgba(1, 1, 1, 0.48)
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: root.formatTime(root.trackLengthUs)
                        textFormat: Text.PlainText
                        font.family: root.regularUiFont
                        font.pixelSize: 11
                        font.features: ({ "tnum": 1 })
                        color: Qt.rgba(1, 1, 1, 0.48)
                    }
                }
            }

            // Monochrome Transport Controls
            RowLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignHCenter
                spacing: 14

                Item { Layout.fillWidth: true }

                // Shuffle
                Item {
                    width: 28; height: 28
                    readonly property bool supported: root.player && root.player.shuffle !== Mpris.ShuffleStatus.Unknown
                    readonly property bool active: root.player && root.player.shuffle === Mpris.ShuffleStatus.On
                    visible: supported

                    Rectangle {
                        anchors.fill: parent
                        radius: 14
                        color: shuffleMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 15; height: 15
                        source: "media-playlist-shuffle"
                        isMask: true
                        color: Qt.rgba(1, 1, 1, parent.active ? 0.96 : 0.40)
                    }

                    MouseArea {
                        id: shuffleMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            if (root.player) {
                                root.player.shuffle = parent.active ? Mpris.ShuffleStatus.Off : Mpris.ShuffleStatus.On;
                            }
                        }
                    }
                }

                // Previous
                Item {
                    width: 32; height: 32
                    opacity: root.player && root.player.canGoPrevious ? 1.0 : 0.30

                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        color: prevMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 18; height: 18
                        source: "media-skip-backward"
                        isMask: true
                        color: Qt.rgba(1, 1, 1, 0.90)
                    }

                    MouseArea {
                        id: prevMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: root.player && root.player.canGoPrevious
                        onClicked: root.player.Previous()
                    }
                }

                // Primary circular Play / Pause button
                Rectangle {
                    width: 38
                    height: 38
                    radius: 19
                    color: playMouse.containsMouse ? "#ffffff" : Qt.rgba(0.95, 0.95, 0.96, 0.94)
                    opacity: root.player && root.player.canControl ? 1.0 : 0.35

                    Behavior on color { ColorAnimation { duration: 100 } }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 18; height: 18
                        source: root.isPlaying ? "media-playback-pause" : "media-playback-start"
                        isMask: true
                        color: "#0b0b0d"
                    }

                    MouseArea {
                        id: playMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: root.player && root.player.canControl
                        onClicked: root.player.PlayPause()
                    }
                }

                // Next
                Item {
                    width: 32; height: 32
                    opacity: root.player && root.player.canGoNext ? 1.0 : 0.30

                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        color: nextMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 18; height: 18
                        source: "media-skip-forward"
                        isMask: true
                        color: Qt.rgba(1, 1, 1, 0.90)
                    }

                    MouseArea {
                        id: nextMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: root.player && root.player.canGoNext
                        onClicked: root.player.Next()
                    }
                }

                // Loop
                Item {
                    width: 28; height: 28
                    readonly property bool supported: root.player && root.player.loopStatus !== Mpris.LoopStatus.Unknown
                    readonly property bool active: root.player && root.player.loopStatus !== Mpris.LoopStatus.None
                    visible: supported

                    Rectangle {
                        anchors.fill: parent
                        radius: 14
                        color: loopMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 15; height: 15
                        source: root.player && root.player.loopStatus === Mpris.LoopStatus.Track
                            ? "media-playlist-repeat-song"
                            : "media-playlist-repeat"
                        isMask: true
                        color: Qt.rgba(1, 1, 1, parent.active ? 0.96 : 0.40)
                    }

                    MouseArea {
                        id: loopMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            if (!root.player) return;
                            if (root.player.loopStatus === Mpris.LoopStatus.None) {
                                root.player.loopStatus = Mpris.LoopStatus.Playlist;
                            } else if (root.player.loopStatus === Mpris.LoopStatus.Playlist) {
                                root.player.loopStatus = Mpris.LoopStatus.Track;
                            } else {
                                root.player.loopStatus = Mpris.LoopStatus.None;
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }
            }
        }
    }
}
