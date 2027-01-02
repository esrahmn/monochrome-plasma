/*
 *   SPDX-FileCopyrightText: 2014 Aleix Pol Gonzalez <aleixpol@blue-systems.com>
 *   SPDX-License-Identifier: GPL-2.0-or-later
 */

import QtQuick
import QtQuick.Effects

import org.kde.coreaddons as KCoreAddons
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.sessions

import "../lockscreen/third_party/maclock"

Item {
    id: controls
    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Complementary
    anchors.fill: parent

    readonly property Item hostRoot: parent
    readonly property bool showAllOptions:
    sdtype === ShutdownType.ShutdownTypeDefault
    readonly property real u: Math.max(0.75, height / 1080)
    readonly property real clockU: Math.max(0.6, height / 1200)
    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software
    readonly property string uiFont:
    regularFont.status === FontLoader.Ready ? regularFont.name : "Inter"

    property date now: new Date()
    property bool shown: false
    property int activeIndex: 0

    FontLoader {
        id: regularFont
        source: Qt.resolvedUrl(
            "../lockscreen/assets/fonts/OpenRunde-Regular.otf"
        )
    }

    FontLoader {
        id: semiboldFont
        source: Qt.resolvedUrl(
            "../lockscreen/assets/fonts/OpenRunde-Semibold.otf"
        )
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: controls.now = new Date()
    }

    onHostRootChanged: {
        shown = false;
        entranceTimer.restart();
        controls.forceActiveFocus();
    }

    Timer {
        id: entranceTimer
        interval: 50
        onTriggered: {
            controls.shown = true;
            controls.syncDefaultFocus();
            controls.forceActiveFocus();
        }
    }

    Component.onCompleted: {
        entranceTimer.start();
        controls.forceActiveFocus();
    }

    KCoreAddons.KUser {
        id: kuser
    }

    SessionsModel {
        id: otherSessionsModel
        includeUnusedSessions: false
        includeOwnSession: false
    }

    readonly property string displayName:
    kuser.fullName.length > 0 ? kuser.fullName : kuser.loginName

    readonly property var actionList: {
        var list = [];
        var domain = "plasma_shell_org.kde.plasma.desktop";

        if (spdMethods.SuspendState && controls.showAllOptions) {
            list.push({
                id: "suspendButton",
                label: i18ndc(domain, "Suspend to RAM", "Sleep"),
                      icon: "system-suspend",
                      shortcutKey: Qt.Key_S,
                      isDefault: false,
                      trigger: function() { controls.hostRoot.sleepRequested(); }
            });
        }

        if (spdMethods.HibernateState && controls.showAllOptions) {
            list.push({
                id: "hibernateButton",
                label: i18nd(domain, "Hibernate"),
                      icon: "system-suspend-hibernate",
                      shortcutKey: Qt.Key_H,
                      isDefault: false,
                      trigger: function() { controls.hostRoot.hibernateRequested(); }
            });
        }

        if (maysd && (sdtype === ShutdownType.ShutdownTypeReboot
            || controls.showAllOptions)) {
            list.push({
                id: "rebootButton",
                label: softwareUpdatePending
                ? i18nd(domain, "Update")
                : i18nd(domain, "Restart"),
                      icon: softwareUpdatePending
                      ? "system-reboot-update"
                      : "system-reboot",
                      shortcutKey: Qt.Key_R,
                      isDefault: sdtype === ShutdownType.ShutdownTypeReboot,
                      trigger: function() {
                          if (softwareUpdatePending) {
                              controls.hostRoot.rebootUpdateRequested();
                          } else {
                              controls.hostRoot.rebootRequested();
                          }
                      }
            });
            }

            if (maysd && (sdtype === ShutdownType.ShutdownTypeHalt
                || controls.showAllOptions)) {
                list.push({
                    id: "shutdownButton",
                    label: softwareUpdatePending
                    ? i18nd(domain, "Update & Off")
                    : i18nd(domain, "Shut Down"),
                          icon: softwareUpdatePending
                          ? "system-shutdown-update"
                          : "system-shutdown",
                          shortcutKey: Qt.Key_U,
                          isDefault: sdtype === ShutdownType.ShutdownTypeHalt
                          || controls.showAllOptions,
                          trigger: function() {
                              if (softwareUpdatePending) {
                                  controls.hostRoot.haltUpdateRequested();
                              } else {
                                  controls.hostRoot.haltRequested();
                              }
                          }
                });
                }

                if (canLogout && (sdtype === ShutdownType.ShutdownTypeNone
                    || controls.showAllOptions)) {
                    list.push({
                        id: "logoutButton",
                        label: i18nd(domain, "Log Out"),
                              icon: "system-log-out",
                              shortcutKey: Qt.Key_L,
                              isDefault: sdtype === ShutdownType.ShutdownTypeNone,
                              trigger: function() { controls.hostRoot.logoutRequested(); }
                    });
                    }

                    list.push({
                        id: "cancelButton",
                        label: i18nd(domain, "Cancel"),
                              icon: "dialog-cancel",
                              shortcutKey: Qt.Key_C,
                              isDefault: false,
                              trigger: function() { controls.hostRoot.cancelRequested(); }
                    });

                    return list;
    }

    function syncDefaultFocus() {
        for (var i = 0; i < actionList.length; i++) {
            if (actionList[i].isDefault) {
                activeIndex = i;
                return;
            }
        }
        activeIndex = 0;
    }

    function triggerCurrent() {
        if (actionList.length > 0
            && activeIndex >= 0
            && activeIndex < actionList.length) {
            actionList[activeIndex].trigger();
            }
    }

    focus: true
    Keys.onLeftPressed: {
        if (actionList.length > 0) {
            activeIndex = (activeIndex - 1 + actionList.length)
            % actionList.length;
        }
    }
    Keys.onRightPressed: {
        if (actionList.length > 0) {
            activeIndex = (activeIndex + 1) % actionList.length;
        }
    }
    Keys.onTabPressed: {
        if (actionList.length > 0) {
            activeIndex = (activeIndex + 1) % actionList.length;
        }
    }
    Keys.onReturnPressed: triggerCurrent()
    Keys.onEnterPressed: triggerCurrent()
    Keys.onSpacePressed: triggerCurrent()
    Keys.onEscapePressed: controls.hostRoot.cancelRequested()

    Keys.onPressed: function(event) {
        for (var i = 0; i < actionList.length; i++) {
            if (event.key === actionList[i].shortcutKey) {
                activeIndex = i;
                actionList[i].trigger();
                event.accepted = true;
                return;
            }
        }
    }

    // 1. JAM & TANGGAL — Liquid Glass clock synced with lockscreen
    Item {
        id: glassBackdrop
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#16181d" }
                GradientStop { position: 0.45; color: "#0a0b0d" }
                GradientStop { position: 1.0; color: "#121419" }
            }
        }
    }

    ShaderEffectSource {
        id: glassTexture
        sourceItem: glassBackdrop
        hideSource: true
        live: true
        mipmap: true
        visible: false
    }

    Item {
        id: clockBlock
        y: (controls.shown ? 0.075 : 0.035) * controls.height
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(dateTxt.implicitWidth, timeItem.width)
        height: dateTxt.implicitHeight + timeItem.y - dateTxt.height + timeItem.height
        opacity: controls.shown ? 1 : 0

        Behavior on y {
            NumberAnimation { duration: 650; easing.type: Easing.OutQuint }
        }
        Behavior on opacity {
            NumberAnimation { duration: 650 }
        }

        MorphText {
            id: dateTxt
            anchors.horizontalCenter: parent.horizontalCenter
            horizontalAlignment: Text.AlignHCenter
            renderType: Text.NativeRendering
            text: Qt.formatDate(controls.now, "dddd, MMMM d")
            color: "#E8EEF6"
            font.family: controls.uiFont
            font.pixelSize: 25 * controls.clockU
            font.weight: 600
            layer.enabled: !controls.softwareRendering
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#99000000"
                shadowBlur: 0.55
                shadowOpacity: 0.30
                shadowVerticalOffset: 1.5
            }
        }

        Item {
            id: timeItem
            anchors.top: dateTxt.bottom
            anchors.topMargin: -14 * controls.clockU
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property real clockPx: 176 * controls.clockU
            readonly property real mp: Math.max(48 * controls.clockU, clockPx * 0.5)
            width: timeTxt.implicitWidth + 40
            height: timeTxt.implicitHeight

            MorphText {
                id: timeTxt
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                duration: 560
                useBlur: false
                animateWidth: false
                stretch: false
                scaleIn: 1.03
                scaleOut: 0.97
                text: Qt.formatTime(controls.now, "h:mm ap").replace(/\s*(am|pm)$/i, "")
                color: "white"
                font.family: Qt.fontFamilies().indexOf("Nunito") >= 0 ? "Nunito" : controls.uiFont
                font.pixelSize: timeItem.clockPx
                font.weight: 680
                font.letterSpacing: -1.5 * controls.clockU
                renderType: Text.QtRendering
                visible: false
            }

            ShaderEffectSource {
                id: timeMaskRaw
                sourceItem: timeTxt
                hideSource: true
                visible: false
                smooth: true
                sourceRect: Qt.rect(
                    -timeItem.mp,
                    -timeItem.mp,
                    timeTxt.width + 2 * timeItem.mp,
                    timeTxt.height + 2 * timeItem.mp
                )
            }

            MultiEffect {
                id: timeMaskFx
                width: timeMaskRaw.sourceRect.width
                height: timeMaskRaw.sourceRect.height
                source: timeMaskRaw
                blurEnabled: true
                blurMax: 48
                blur: timeTxt.morphBlur
                autoPaddingEnabled: false
                visible: false
            }

            ShaderEffectSource {
                id: timeMask
                sourceItem: timeMaskFx
                visible: false
                smooth: true
            }

            MultiEffect {
                id: timeHeightFx
                width: timeMaskFx.width
                height: timeMaskFx.height
                source: timeMask
                blurEnabled: true
                blurMax: 16
                blur: Math.max(0.12, Math.min(0.6, timeItem.clockPx * 0.04 / 16))
                autoPaddingEnabled: false
                visible: false
            }

            ShaderEffectSource {
                id: timeHeight
                sourceItem: timeHeightFx
                visible: false
                smooth: true
            }

            MultiEffect {
                x: timeTxt.x - timeItem.mp
                y: timeTxt.y - timeItem.mp + 8 * controls.clockU
                width: timeMaskFx.width
                height: timeMaskFx.height
                source: timeMask
                blurEnabled: true
                blurMax: 64
                blur: 1.0
                colorization: 1.0
                colorizationColor: "black"
                brightness: -1.0
                opacity: 0.22
            }

            ShaderEffect {
                id: timeGlass
                visible: !controls.softwareRendering
                x: timeTxt.x - timeItem.mp
                y: timeTxt.y - timeItem.mp
                width: timeMaskFx.width
                height: timeMaskFx.height
                fragmentShader: Qt.resolvedUrl("../lockscreen/third_party/maclock/glasstext.frag.qsb")
                readonly property point fp: timeGlass.mapToItem(controls, 0, 0)
                property variant src: glassTexture
                property variant mask: timeMask
                property variant hmap: timeHeight
                property vector2d itemSize: Qt.vector2d(width, height)
                property vector2d srcSize: Qt.vector2d(controls.width, controls.height)
                property vector2d srcOffset: Qt.vector2d(fp.x, fp.y)
                property real mode: 1.0
                property real intensity: 0.34
                property real refract: 13 * controls.clockU
                property real bevel: 4.5
                property color tint: Qt.color("#C8D4E3")
                property vector2d lightDir: Qt.vector2d(-0.6, -0.8)
            }

            Text {
                visible: controls.softwareRendering
                z: 3
                anchors.fill: timeTxt
                text: timeTxt.text
                font: timeTxt.font
                color: "#FFFFFF"
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                renderType: Text.NativeRendering
                style: Text.Outline
                styleColor: "#55000000"
            }
        }
    }

    // 2. AVATAR + USER + FLOATING GLASS ORBS (Tanpa Card Luar)
    Column {
        id: centerCluster
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - height
        - (controls.shown ? 140 : 95) * controls.u
        spacing: 12 * controls.u
        opacity: controls.shown ? 1 : 0

        Behavior on y {
            NumberAnimation { duration: 600; easing.type: Easing.OutQuint }
        }
        Behavior on opacity {
            NumberAnimation { duration: 500 }
        }

        // AVATAR 88px
        Item {
            id: avatarFrame
            width: 88 * controls.u
            height: width
            anchors.horizontalCenter: parent.horizontalCenter

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "#22FFFFFF"

                Text {
                    anchors.centerIn: parent
                    visible: avatarImage.status !== Image.Ready
                    text: controls.displayName.length > 0
                    ? controls.displayName.charAt(0).toUpperCase()
                    : "?"
                    color: "white"
                    font.family: controls.uiFont
                    font.pixelSize: 34 * controls.u
                    font.weight: Font.DemiBold
                }
            }

            Item {
                id: avatarMask
                anchors.fill: parent
                visible: false
                layer.enabled: true
                layer.smooth: true

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "black"
                }
            }

            Image {
                id: avatarImage
                anchors.fill: parent
                source: kuser.faceIconUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                mipmap: true
                sourceSize: Qt.size(256, 256)

                layer.enabled: true
                layer.smooth: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: avatarMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: 1.2
                border.color: Qt.rgba(1, 1, 1, 0.24)
            }
        }

        // USERNAME
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: controls.displayName
            color: "#FFFFFF"
            font.family: controls.uiFont
            font.pixelSize: 17 * controls.u
            font.weight: Font.DemiBold
            renderType: Text.NativeRendering
        }

        // WARNING / COUNTDOWN BADGE
        Rectangle {
            id: noticeBadge
            anchors.horizontalCenter: parent.horizontalCenter
            visible: noticeText.text.length > 0
            width: noticeText.implicitWidth + 28 * controls.u
            height: 28 * controls.u
            radius: height / 2
            color: "#12FFFFFF"
            border.width: 1
            border.color: "#24FFFFFF"

            Text {
                id: noticeText
                anchors.centerIn: parent
                color: "#E6ECF5"
                font.family: controls.uiFont
                font.pixelSize: 12 * controls.u
                text: {
                    var secs = controls.hostRoot
                    ? Math.ceil(controls.hostRoot.remainingTime) : 0;

                    if (controls.hostRoot && controls.hostRoot.countingDown) {
                        if (sdtype === ShutdownType.ShutdownTypeReboot) {
                            return "Restarting in " + secs + "s";
                        }
                        if (sdtype === ShutdownType.ShutdownTypeNone) {
                            return "Logging out in " + secs + "s";
                        }
                        return "Shutting down in " + secs + "s";
                    }
                    if (otherSessionsModel.count > 0
                        && (sdtype !== ShutdownType.ShutdownTypeNone
                        || controls.showAllOptions)) {
                        return otherSessionsModel.count
                        + " other session(s) active";
                        }
                        if (rebootToFirmwareSetup) {
                            return "Next restart will enter firmware setup";
                        }
                        if (rebootToBootLoaderMenu) {
                            return "Next restart will enter boot loader menu";
                        }
                        if (rebootToBootLoaderEntry !== "") {
                            return "Next restart: " + rebootToBootLoaderEntry;
                        }
                        return "";
                }
            }
        }

        // Spacer
        Item {
            width: 1
            height: 14 * controls.u
        }

        // BARIS TOMBOL LINGKARAN ULTRA-TRANSPARAN (Tanpa Card Luar)
        Row {
            id: buttonRow
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 24 * controls.u

            Repeater {
                model: controls.actionList

                delegate: Item {
                    id: actionItem
                    objectName: modelData.id

                    readonly property bool isSelected:
                    controls.activeIndex === index
                    readonly property bool isHovered:
                    itemMouse.containsMouse
                    readonly property bool isPressed:
                    itemMouse.pressed

                    width: 72 * controls.u
                    height: 86 * controls.u

                    scale: isPressed ? 0.92 : (isSelected ? 1.04 : 1.0)
                    Behavior on scale {
                        NumberAnimation {
                            duration: isPressed ? 110 : 300
                            easing.type: Easing.OutQuint
                        }
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 10 * controls.u

                        // Lingkaran kaca ultra-transparan
                        Rectangle {
                            id: orbCircle
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 56 * controls.u
                            height: width
                            radius: width / 2

                            color: actionItem.isSelected
                            ? "#22FFFFFF"
                            : (actionItem.isHovered
                            ? "#14FFFFFF" : "#0AFFFFFF")
                            border.width: 1
                            border.color: actionItem.isSelected
                            ? "#55E4ECF7"
                            : (actionItem.isHovered
                            ? "#33E4ECF7" : "#1CFFFFFF")

                            Behavior on color {
                                ColorAnimation { duration: 180 }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: 180 }
                            }

                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 22 * controls.u
                                height: 22 * controls.u
                                source: modelData.icon
                                isMask: true
                                color: actionItem.isSelected
                                || actionItem.isHovered
                                ? "#FFFFFF" : "#B8FFFFFF"

                                Behavior on color {
                                    ColorAnimation { duration: 180 }
                                }
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.label
                            color: actionItem.isSelected
                            || actionItem.isHovered
                            ? "#FFFFFF" : "#A8FFFFFF"
                            font.family: controls.uiFont
                            font.pixelSize: 12 * controls.u
                            font.weight: actionItem.isSelected
                            ? Font.DemiBold : Font.Normal
                            renderType: Text.NativeRendering

                            Behavior on color {
                                ColorAnimation { duration: 180 }
                            }
                        }
                    }

                    MouseArea {
                        id: itemMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: controls.activeIndex = index
                        onClicked: modelData.trigger()
                    }
                }
            }
        }
    }
}
