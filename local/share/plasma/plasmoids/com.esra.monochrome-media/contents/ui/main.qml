/*
    Monochrome Plasma — Progress Media Pill Plasmoid
    Compact top-bar pill with hairline progress, natural album art, hover controls,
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

    toolTipMainText: ""
    toolTipSubText: ""

    Mpris.Mpris2Model {
        id: mprisModel
        onCurrentPlayerChanged: autoSelectTimer.restart()
    }

    // Watch all MPRIS rows so a dead/stopped browser tab can never hijack Auto (index 0)
    Instantiator {
        id: playerWatcher
        model: mprisModel
        delegate: QtObject {
            readonly property int pStatus: model.playbackStatus !== undefined ? model.playbackStatus : 0
            readonly property string pTrack: model.track || ""
            onPStatusChanged: autoSelectTimer.restart()
            onPTrackChanged: autoSelectTimer.restart()
        }
        onObjectAdded: autoSelectTimer.restart()
        onObjectRemoved: autoSelectTimer.restart()
    }

    Timer {
        id: autoSelectTimer
        interval: 60
        repeat: false
        onTriggered: root.ensureActivePlayer()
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

    function ensureActivePlayer() {
        if (root.expanded) return;

        // If current selection is already actively playing, keep it
        if (root.isPlaying) return;

        let playingIdx = -1;
        let pausedIdx = -1;
        for (let i = 1; i < playerWatcher.count; ++i) {
            const obj = playerWatcher.objectAt(i);
            if (!obj) continue;
            if (obj.pStatus === Mpris.PlaybackStatus.Playing && playingIdx === -1) {
                playingIdx = i;
            } else if ((obj.pStatus === Mpris.PlaybackStatus.Paused || obj.pTrack.length > 0) && pausedIdx === -1) {
                pausedIdx = i;
            }
        }

        if (playingIdx !== -1) {
            if (mprisModel.currentIndex !== playingIdx) {
                mprisModel.currentIndex = playingIdx;
            }
            return;
        }
        if (!root.currentPlayerActive) {
            const target = pausedIdx !== -1 ? pausedIdx : 0;
            if (mprisModel.currentIndex !== target) {
                mprisModel.currentIndex = target;
            }
        }
    }

    onCurrentPlayerActiveChanged: autoSelectTimer.restart()
    Component.onCompleted: autoSelectTimer.restart()

    readonly property string trackTitle: {
        if (!player) return "";
        if (player.track && player.track.length > 0) return player.track;
        return player.identity || "Media";
    }
    readonly property string artistName: player ? (player.artist || player.identity || "") : ""
    readonly property string albumName: player ? (player.album || "") : ""
    readonly property string artUrl: player ? (player.artUrl || "") : ""
    readonly property string trackKey: root.currentPlayerActive
        ? (root.trackTitle + "|" + root.artUrl + "|" + (root.player ? (root.player.identity || "") : ""))
        : ""
    property int trackRevealToken: 0
    onTrackKeyChanged: root.trackRevealToken++
    readonly property real trackLengthUs: player && player.length > 0 ? player.length : 0
    readonly property real trackPosUs: player && player.position > 0 ? Math.min(player.position, trackLengthUs || player.position) : 0
    readonly property real progressRatio: trackLengthUs > 0 ? Math.max(0.0, Math.min(1.0, trackPosUs / trackLengthUs)) : 0.0

    readonly property string uiFont: "Inter"
    readonly property string regularUiFont: "Inter"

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

    Plasmoid.status: root.hasPlayer ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.PassiveStatus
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
        if (root.expanded && root.player) {
            root.player.updatePosition();
        } else if (!root.expanded) {
            autoSelectTimer.restart();
        }
    }

    // Configuration bindings (from contents/config/main.xml)
    readonly property int cfgPillMinWidth: Plasmoid.configuration.pillMinWidth !== undefined ? Plasmoid.configuration.pillMinWidth : 120
    readonly property int cfgPillMaxWidth: Math.max(cfgPillMinWidth, Plasmoid.configuration.pillMaxWidth !== undefined ? Plasmoid.configuration.pillMaxWidth : 440)
    readonly property bool cfgPillBackground: Plasmoid.configuration.pillBackground === true
    readonly property bool cfgPillShowArtist: Plasmoid.configuration.pillShowArtist === true
    readonly property bool cfgPillShowArt: Plasmoid.configuration.pillShowArt !== false
    readonly property bool cfgPillShowEq: Plasmoid.configuration.pillShowEq !== false
    readonly property bool cfgPillHoverControls: Plasmoid.configuration.pillHoverControls !== false
    readonly property bool cfgPillShowProgress: Plasmoid.configuration.pillShowProgress !== false
    readonly property string cfgWheelAction: Plasmoid.configuration.wheelAction || "none"

    readonly property int cfgPopupWidth: Plasmoid.configuration.popupWidth !== undefined ? Plasmoid.configuration.popupWidth : 430
    readonly property int cfgCoverSize: Math.min(cfgPopupWidth - 48, Plasmoid.configuration.coverSize !== undefined ? Plasmoid.configuration.coverSize : 284)
    readonly property int cfgCoverRadius: Plasmoid.configuration.coverRadius !== undefined ? Plasmoid.configuration.coverRadius : 16
    readonly property bool cfgMonochromeArt: Plasmoid.configuration.monochromeArt === true
    readonly property bool cfgAmbientGlow: Plasmoid.configuration.ambientGlow !== false
    readonly property real cfgAmbientGlowOpacity: (Plasmoid.configuration.ambientGlowOpacity !== undefined ? Plasmoid.configuration.ambientGlowOpacity : 20) / 100.0
    readonly property bool cfgShowAlbumName: Plasmoid.configuration.showAlbumName !== false
    readonly property bool cfgShowExtraControls: Plasmoid.configuration.showExtraControls !== false

    readonly property string pillDisplayText: {
        if (cfgPillShowArtist && artistName.length > 0 && artistName !== trackTitle) {
            return trackTitle + " — " + artistName;
        }
        return trackTitle;
    }

    // =========================================================================
    // Compact Representation — B. Progress Pill on Top Bar
    // =========================================================================
    compactRepresentation: Item {
        id: compactRoot

        readonly property int pillHeight: Math.min(Math.max(22, height - 4), 26)
        readonly property int targetWidth: root.hasPlayer
            ? Math.min(root.cfgPillMaxWidth, Math.max(root.cfgPillMinWidth, Math.ceil(pillRow.implicitWidth) + 18))
            : 0
        property real trackReveal: 1
        property bool trackRevealAnimating: false

        Connections {
            target: root
            function onTrackRevealTokenChanged() {
                compactRoot.trackRevealAnimating = false;
                compactRoot.trackReveal = 0;
                Qt.callLater(function() {
                    compactRoot.trackRevealAnimating = true;
                    compactRoot.trackReveal = 1;
                });
            }
        }

        Layout.minimumWidth: targetWidth
        Layout.preferredWidth: targetWidth
        Layout.maximumWidth: targetWidth
        Layout.fillHeight: true

        Rectangle {
            id: pillBody
            visible: root.hasPlayer
            anchors.centerIn: parent
            width: compactRoot.targetWidth
            height: compactRoot.pillHeight
            radius: root.cfgPillBackground ? height / 2 : 7
            clip: true
            color: {
                if (root.cfgPillBackground) {
                    return pillHover.hovered || root.expanded
                        ? Qt.rgba(1, 1, 1, 0.13)
                        : Qt.rgba(1, 1, 1, 0.08);
                }
                return pillHover.hovered || root.expanded
                    ? Qt.rgba(1, 1, 1, 0.08)
                    : "transparent";
            }
            border.width: root.cfgPillBackground ? 1 : 0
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
                onWheel: (wheel) => {
                    if (!root.player || root.cfgWheelAction === "none") return;
                    if (root.cfgWheelAction === "track") {
                        if (wheel.angleDelta.y > 0 && root.player.canGoPrevious) {
                            root.player.Previous();
                        } else if (wheel.angleDelta.y < 0 && root.player.canGoNext) {
                            root.player.Next();
                        }
                    } else if (root.cfgWheelAction === "volume") {
                        const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                        root.player.volume = Math.max(0.0, Math.min(1.0, (root.player.volume || 0) + step));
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

                // Rounded album cover (or minimal note icon fallback)
                Item {
                    visible: root.cfgPillShowArt
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                    Layout.alignment: Qt.AlignVCenter
                    opacity: compactRoot.trackReveal
                    scale: 0.9 + 0.1 * compactRoot.trackReveal
                    transformOrigin: Item.Center
                    transform: Translate {
                        y: (1 - compactRoot.trackReveal) * 3
                        Behavior on y {
                            enabled: compactRoot.trackRevealAnimating
                            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                        }
                    }
                    Behavior on opacity {
                        enabled: compactRoot.trackRevealAnimating
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        enabled: compactRoot.trackRevealAnimating
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        visible: miniArt.status !== Image.Ready
                        color: Qt.rgba(1, 1, 1, 0.10)
                    }

                    Image {
                        id: miniArt
                        anchors.fill: parent
                        source: root.artUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: false
                        sourceSize: Qt.size(36, 36)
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
                        maskEnabled: true
                        maskSource: miniArtMask
                        saturation: root.cfgMonochromeArt ? -1.0 : 0.0
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 11
                        height: 11
                        visible: miniArt.status !== Image.Ready
                        source: "music-note-symbolic"
                        isMask: true
                        color: Qt.rgba(1, 1, 1, 0.80)
                    }
                }

                // Track title (+ optional artist)
                Text {
                    Layout.fillWidth: true
                    Layout.maximumWidth: Math.max(120, root.cfgPillMaxWidth - 96)
                    Layout.alignment: Qt.AlignVCenter
                    opacity: compactRoot.trackReveal
                    transform: Translate {
                        y: (1 - compactRoot.trackReveal) * 3
                        Behavior on y {
                            enabled: compactRoot.trackRevealAnimating
                            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                        }
                    }
                    Behavior on opacity {
                        enabled: compactRoot.trackRevealAnimating
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                    text: root.pillDisplayText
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
                    visible: root.cfgPillShowEq && !(root.cfgPillHoverControls && pillHover.hovered)
                    spacing: 2
                    Layout.preferredHeight: 10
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
                                running: root.cfgPillShowEq && root.isPlaying && !(root.cfgPillHoverControls && pillHover.hovered) && root.hasPlayer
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
                    visible: root.cfgPillHoverControls && pillHover.hovered
                    opacity: visible ? 1 : 0
                    scale: visible ? 1 : 0.9
                    transformOrigin: Item.Right
                    transform: Translate {
                        x: visible ? 0 : 4
                        Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    }
                    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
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
                visible: root.cfgPillShowProgress && root.trackLengthUs > 0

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
    // Full Representation — A. Enlarged Album Hero (Vinyl Sleeve) on Native Glass
    // =========================================================================
    fullRepresentation: Item {
        id: fullRoot

        property real heroReveal: 1
        property bool heroRevealAnimating: false

        Connections {
            target: root
            function onTrackRevealTokenChanged() {
                fullRoot.heroRevealAnimating = false;
                fullRoot.heroReveal = 0;
                Qt.callLater(function() {
                    fullRoot.heroRevealAnimating = true;
                    fullRoot.heroReveal = 1;
                });
            }
        }

        Layout.minimumWidth: root.cfgPopupWidth
        Layout.preferredWidth: root.cfgPopupWidth
        Layout.maximumWidth: root.cfgPopupWidth + 24
        Layout.minimumHeight: popupCol.implicitHeight + 44
        Layout.preferredHeight: popupCol.implicitHeight + 44

        // Subtle natural ambient glow from album art (no box/opaque overlay — pure native Plasma glass)
        MultiEffect {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 12
            width: root.cfgCoverSize + 26
            height: root.cfgCoverSize + 26
            source: bigArt
            visible: root.cfgAmbientGlow && root.cfgAmbientGlowOpacity > 0 && bigArt.status === Image.Ready
            opacity: root.cfgAmbientGlowOpacity * (0.4 + 0.6 * fullRoot.heroReveal)
            Behavior on opacity {
                enabled: fullRoot.heroRevealAnimating
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
            saturation: root.cfgMonochromeArt ? -1.0 : 0.0
            blurEnabled: true
            blur: 1.0
            blurMax: 64
            autoPaddingEnabled: true
        }

        ColumnLayout {
            id: popupCol
            anchors.fill: parent
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            anchors.topMargin: 22
            anchors.bottomMargin: 22
            spacing: 18

            // Multi-player switcher tabs (shown only when >1 player exists; row 0 is Auto multiplexer)
            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                visible: playerTabs.count > 2
                contentWidth: playerRow.implicitWidth
                contentHeight: height
                clip: true

                Row {
                    id: playerRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6

                    Repeater {
                        id: playerTabs
                        model: mprisModel

                        delegate: Rectangle {
                            readonly property bool activeTab: mprisModel.currentIndex === index
                            height: 26
                            width: tabLabel.implicitWidth + 18
                            radius: 13
                            color: activeTab
                                ? Qt.rgba(1, 1, 1, 0.16)
                                : (tabMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                            scale: tabMouse.pressed ? 0.95 : 1.0

                            Behavior on color { ColorAnimation { duration: 110 } }
                            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                            Text {
                                id: tabLabel
                                anchors.centerIn: parent
                                text: index === 0 ? "Auto" : (model.identity || "Player")
                                textFormat: Text.PlainText
                                font.family: activeTab ? root.uiFont : root.regularUiFont
                                font.pixelSize: 12
                                font.weight: activeTab ? Font.Medium : Font.Normal
                                color: activeTab ? Qt.rgba(1, 1, 1, 0.96) : Qt.rgba(1, 1, 1, 0.56)
                                Behavior on color { ColorAnimation { duration: 110 } }
                            }

                            MouseArea {
                                id: tabMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mprisModel.currentIndex = index
                            }
                        }
                    }
                }
            }

            // Big Centered Album Cover Art
            Item {
                Layout.preferredWidth: root.cfgCoverSize
                Layout.preferredHeight: root.cfgCoverSize
                Layout.alignment: Qt.AlignHCenter
                opacity: 0.25 + 0.75 * fullRoot.heroReveal
                scale: 1.015 - 0.015 * fullRoot.heroReveal
                transformOrigin: Item.Center
                Behavior on opacity {
                    enabled: fullRoot.heroRevealAnimating
                    NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    enabled: fullRoot.heroRevealAnimating
                    NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: root.cfgCoverRadius
                    visible: bigArt.status !== Image.Ready
                    color: Qt.rgba(1, 1, 1, 0.07)
                }

                Image {
                    id: bigArt
                    anchors.fill: parent
                    source: root.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    visible: false
                    sourceSize: Qt.size(Math.max(512, root.cfgCoverSize * 2), Math.max(512, root.cfgCoverSize * 2))
                }

                Rectangle {
                    id: bigArtMask
                    anchors.fill: parent
                    radius: root.cfgCoverRadius
                    visible: false
                    layer.enabled: true
                }

                MultiEffect {
                    anchors.fill: parent
                    source: bigArt
                    visible: bigArt.status === Image.Ready
                    maskEnabled: true
                    maskSource: bigArtMask
                    saturation: root.cfgMonochromeArt ? -1.0 : 0.0
                    shadowEnabled: true
                    shadowColor: Qt.rgba(0, 0, 0, 0.45)
                    shadowBlur: 0.7
                    shadowVerticalOffset: 8
                }

                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 64
                    height: 64
                    visible: bigArt.status !== Image.Ready
                    source: "music-note-symbolic"
                    isMask: true
                    color: Qt.rgba(1, 1, 1, 0.45)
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

            // Centered Track Metadata (Title wraps cleanly up to 2 lines)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                opacity: fullRoot.heroReveal
                transform: Translate {
                    y: (1 - fullRoot.heroReveal) * 6
                    Behavior on y {
                        enabled: fullRoot.heroRevealAnimating
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                }
                Behavior on opacity {
                    enabled: fullRoot.heroRevealAnimating
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.currentPlayerActive ? root.trackTitle : "Nothing Playing"
                    textFormat: Text.PlainText
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.family: root.uiFont
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    color: Qt.rgba(1, 1, 1, 0.97)
                }

                Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    horizontalAlignment: Text.AlignHCenter
                    text: {
                        if (root.artistName.length > 0 && root.cfgShowAlbumName && root.albumName.length > 0) {
                            return root.artistName + "  ·  " + root.albumName;
                        }
                        if (root.artistName.length > 0) return root.artistName;
                        if (root.cfgShowAlbumName && root.albumName.length > 0) return root.albumName;
                        return root.player ? (root.player.identity || "") : "";
                    }
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: root.regularUiFont
                    font.pixelSize: 13
                    color: Qt.rgba(1, 1, 1, 0.68)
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
                    Layout.preferredHeight: 18

                    property bool dragging: false
                    property real dragRatio: 0.0
                    readonly property real shownRatio: dragging ? dragRatio : root.progressRatio

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: scrubMouse.containsMouse || scrubArea.dragging ? 6 : 4
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, 0.16)

                        Behavior on height { NumberAnimation { duration: 100 } }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            radius: height / 2
                            width: Math.round(parent.width * scrubArea.shownRatio)
                            color: Qt.rgba(1, 1, 1, 0.42)
                            Behavior on width {
                                enabled: !scrubArea.dragging
                                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                            }
                        }
                    }

                    Rectangle {
                        readonly property bool shown: root.player && root.player.canSeek && (scrubMouse.containsMouse || scrubArea.dragging)
                        visible: opacity > 0.01
                        opacity: shown ? 1 : 0
                        width: 12
                        height: 12
                        radius: 6
                        color: Qt.rgba(1, 1, 1, 0.88)
                        border.width: 1
                        border.color: Qt.rgba(0, 0, 0, 0.45)
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * scrubArea.shownRatio) - width / 2))
                        transformOrigin: Item.Center
                        scale: 0.6 + 0.4 * opacity
                        Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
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
                        font.pixelSize: 12
                        font.features: ({ "tnum": 1 })
                        color: Qt.rgba(1, 1, 1, 0.56)
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: root.formatTime(root.trackLengthUs)
                        textFormat: Text.PlainText
                        font.family: root.regularUiFont
                        font.pixelSize: 12
                        font.features: ({ "tnum": 1 })
                        color: Qt.rgba(1, 1, 1, 0.56)
                    }
                }
            }

            // Generous Monochrome Transport Controls (pixel-centered vertically & horizontally)
            RowLayout {
                Layout.fillWidth: true
                spacing: 16

                Item { Layout.fillWidth: true }

                // Shuffle
                Item {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    Layout.alignment: Qt.AlignVCenter
                    readonly property bool supported: root.player && root.player.shuffle !== Mpris.ShuffleStatus.Unknown
                    readonly property bool active: root.player && root.player.shuffle === Mpris.ShuffleStatus.On
                    visible: root.cfgShowExtraControls && supported

                    Rectangle {
                        anchors.fill: parent
                        radius: 17
                        color: shuffleMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                        scale: shuffleMouse.pressed ? 0.9 : 1.0
                        Behavior on color { ColorAnimation { duration: 110 } }
                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 17; height: 17
                        source: "media-playlist-shuffle"
                        isMask: true
                        color: Qt.rgba(1, 1, 1, parent.active ? 0.98 : 0.56)
                        scale: parent.active ? 1.1 : 1.0
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
                    }

                    MouseArea {
                        id: shuffleMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.player) {
                                root.player.shuffle = parent.active ? Mpris.ShuffleStatus.Off : Mpris.ShuffleStatus.On;
                            }
                        }
                    }
                }

                // Previous
                Item {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    Layout.alignment: Qt.AlignVCenter
                    opacity: root.player && root.player.canGoPrevious ? 1.0 : 0.30

                    Rectangle {
                        anchors.fill: parent
                        radius: 19
                        color: prevMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                        scale: prevMouse.pressed ? 0.9 : 1.0
                        Behavior on color { ColorAnimation { duration: 110 } }
                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 20; height: 20
                        source: "media-skip-backward"
                        isMask: true
                        color: Qt.rgba(1, 1, 1, 0.94)
                    }

                    MouseArea {
                        id: prevMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: root.player && root.player.canGoPrevious
                        onClicked: root.player.Previous()
                    }
                }

                // Primary circular Play / Pause button (dark translucent glass)
                Rectangle {
                    Layout.preferredWidth: 50
                    Layout.preferredHeight: 50
                    Layout.alignment: Qt.AlignVCenter
                    radius: 25
                    color: playMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.25) : Qt.rgba(1, 1, 1, 0.18)
                    border.width: 1
                    border.color: playMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.38) : Qt.rgba(1, 1, 1, 0.30)
                    opacity: root.player && root.player.canControl ? 1.0 : 0.35
                    scale: playMouse.pressed ? 0.94 : (playMouse.containsMouse ? 1.04 : 1.0)

                    Behavior on color { ColorAnimation { duration: 100 } }
                    Behavior on border.color { ColorAnimation { duration: 100 } }
                    Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 20; height: 20
                        roundToIconSize: false
                        source: root.isPlaying ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                        isMask: true
                        color: "#ffffff"
                        scale: playMouse.pressed ? 0.86 : 1.0
                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    MouseArea {
                        id: playMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: root.player && root.player.canControl
                        onClicked: root.player.PlayPause()
                    }
                }

                // Next
                Item {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    Layout.alignment: Qt.AlignVCenter
                    opacity: root.player && root.player.canGoNext ? 1.0 : 0.30

                    Rectangle {
                        anchors.fill: parent
                        radius: 19
                        color: nextMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                        scale: nextMouse.pressed ? 0.9 : 1.0
                        Behavior on color { ColorAnimation { duration: 110 } }
                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 20; height: 20
                        source: "media-skip-forward"
                        isMask: true
                        color: Qt.rgba(1, 1, 1, 0.94)
                    }

                    MouseArea {
                        id: nextMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        enabled: root.player && root.player.canGoNext
                        onClicked: root.player.Next()
                    }
                }

                // Loop
                Item {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    Layout.alignment: Qt.AlignVCenter
                    readonly property bool supported: root.player && root.player.loopStatus !== Mpris.LoopStatus.Unknown
                    readonly property bool active: root.player && root.player.loopStatus !== Mpris.LoopStatus.None
                    visible: root.cfgShowExtraControls && supported

                    Rectangle {
                        anchors.fill: parent
                        radius: 17
                        color: loopMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                        scale: loopMouse.pressed ? 0.9 : 1.0
                        Behavior on color { ColorAnimation { duration: 110 } }
                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 17; height: 17
                        source: root.player && root.player.loopStatus === Mpris.LoopStatus.Track
                            ? "media-playlist-repeat-song"
                            : "media-playlist-repeat"
                        isMask: true
                        color: Qt.rgba(1, 1, 1, parent.active ? 0.98 : 0.56)
                        scale: parent.active ? 1.1 : 1.0
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
                    }

                    MouseArea {
                        id: loopMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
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
