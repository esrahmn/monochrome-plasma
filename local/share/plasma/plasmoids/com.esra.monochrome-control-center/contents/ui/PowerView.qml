import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

Item {
    id: powerView

    required property var batteryControl
    required property var profilesControl
    required property var inhibition
    required property string uiFont
    required property string regularUiFont
    required property int moduleRadius
    required property real moduleOpacity
    required property real activeFillOpacity

    signal backToHome()
    signal closePopup()

    implicitHeight: powerCol.implicitHeight

    function batteryIconName(pct, charging) {
        const clamped = Math.max(0, Math.min(100, Math.round(Number(pct) || 0)));
        const step = Math.floor(clamped / 10) * 10;
        const padded = step === 100 ? "100" : (step === 0 ? "000" : ("0" + step));
        return charging
            ? ("battery-" + padded + "-charging-symbolic")
            : ("battery-" + padded + "-symbolic");
    }

    function formatDurationMsec(ms) {
        const totalMin = Math.floor(Math.max(0, Number(ms) || 0) / 60000);
        if (totalMin <= 0) return "";
        const h = Math.floor(totalMin / 60);
        const m = totalMin % 60;
        if (h > 0 && m > 0) return h + "h " + m + "m";
        if (h > 0) return h + "h";
        return m + "m";
    }

    readonly property bool isCharging: Boolean(batteryControl && batteryControl.state === 1)
    readonly property bool isDischarging: Boolean(batteryControl && batteryControl.state === 2)
    readonly property bool isFullyCharged: Boolean(batteryControl && batteryControl.state === 3)

    readonly property string batteryStatusText: {
        if (!batteryControl || !batteryControl.hasBatteries) return "AC Power";
        const rem = formatDurationMsec(
            (batteryControl.smoothedRemainingMsec > 0)
                ? batteryControl.smoothedRemainingMsec
                : batteryControl.remainingMsec
        );
        if (isFullyCharged) return "Fully Charged";
        if (isCharging) return rem ? ("Charging · " + rem + " to full") : "Charging";
        if (isDischarging) return rem ? ("On Battery · " + rem + " left") : "On Battery";
        if (batteryControl.pluggedIn) return "Plugged In";
        return "Not Charging";
    }

    readonly property string activeInhibitorSummary: {
        if (!inhibition) return "";
        if (inhibition.isManuallyInhibited) return "Sleep and lock blocked";
        if (inhibition.isManuallyInhibitedError) return "Could not block sleep";
        const reqs = inhibition.requestedInhibitions;
        if (inhibition.hasInhibition && reqs && reqs.length > 0) {
            const active = [];
            for (let i = 0; i < reqs.length; i++) {
                const req = reqs[i];
                if (req && req.active !== false && req.allowed !== false) {
                    active.push(req);
                }
            }
            if (active.length > 0) {
                const first = active[0];
                const app = String(first.prettyName || first.appName || "An app");
                return active.length > 1
                    ? ("Blocked by " + app + " +" + (active.length - 1))
                    : ("Blocked by " + app);
            }
        }
        return "Normal power management";
    }


    component CircleActionBtn: Item {
        id: cBtn
        property string iconName: ""
        property string tip: ""
        property int boxSize: 28
        signal clicked()

        Layout.preferredWidth: boxSize
        Layout.preferredHeight: boxSize

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: cHover.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
            border.width: 1
            border.color: cHover.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10)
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
            color: cHover.hovered ? "#ffffff" : Qt.rgba(1, 1, 1, 0.80)
        }

        HoverHandler { id: cHover }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: cBtn.clicked()
        }

    }

    ColumnLayout {
        id: powerCol
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 10

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            CircleActionBtn {
                iconName: "go-previous"
                tip: "Back"
                onClicked: powerView.backToHome()
            }

            Text {
                Layout.fillWidth: true
                text: "Power & Battery"
                textFormat: Text.PlainText
                font.family: powerView.uiFont
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: "#ffffff"
            }

            CircleActionBtn {
                iconName: "configure"
                tip: "Power Settings"
                onClicked: {
                    powerView.closePopup();
                    KCM.KCMLauncher.openSystemSettings("kcm_powerdevilprofilesconfig");
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        // Primary Battery Card
        Rectangle {
            visible: Boolean(powerView.batteryControl && powerView.batteryControl.hasBatteries)
            Layout.fillWidth: true
            implicitHeight: batCardCol.implicitHeight + 24
            radius: powerView.moduleRadius
            color: Qt.rgba(1, 1, 1, powerView.moduleOpacity)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, Math.min(0.22, powerView.moduleOpacity + 0.04))

            ColumnLayout {
                id: batCardCol
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        radius: 18
                        color: powerView.isCharging
                            ? Qt.rgba(1, 1, 1, Math.min(0.36, powerView.activeFillOpacity + 0.02))
                            : Qt.rgba(1, 1, 1, 0.07)
                        border.width: 1
                        border.color: powerView.isCharging
                            ? Qt.rgba(1, 1, 1, Math.min(0.46, powerView.activeFillOpacity + 0.14))
                            : Qt.rgba(1, 1, 1, 0.10)

                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 20
                            height: 20
                            roundToIconSize: false
                            smooth: true
                            source: powerView.batteryIconName(
                                powerView.batteryControl ? powerView.batteryControl.percent : 0,
                                powerView.isCharging
                            )
                            isMask: true
                            color: "#ffffff"
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            text: "Battery"
                            textFormat: Text.PlainText
                            font.family: powerView.uiFont
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Qt.rgba(1, 1, 1, 0.94)
                        }

                        Text {
                            Layout.fillWidth: true
                            text: powerView.batteryStatusText
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: powerView.regularUiFont
                            font.pixelSize: 11
                            color: Qt.rgba(1, 1, 1, 0.62)
                        }
                    }

                    Text {
                        text: (powerView.batteryControl ? powerView.batteryControl.percent : 0) + "%"
                        textFormat: Text.PlainText
                        font.family: powerView.uiFont
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        color: "#ffffff"
                    }
                }

                // Thick monochrome battery level bar (dark translucent glass fill)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 10
                    radius: 5
                    clip: true
                    color: Qt.rgba(1, 1, 1, 0.06)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.11)

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        radius: 5
                        width: Math.max(
                            parent.height,
                            parent.width * Math.max(0, Math.min(1, (powerView.batteryControl ? powerView.batteryControl.percent : 0) / 100.0))
                        )
                        color: Qt.rgba(1, 1, 1, Math.min(0.36, powerView.activeFillOpacity + 0.04))
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, Math.min(0.46, powerView.activeFillOpacity + 0.12))
                    }
                }

                // Battery health / charge limit details (only shown when reported)
                Repeater {
                    model: powerView.batteryControl

                    delegate: RowLayout {
                        required property var model
                        visible: Boolean(model.IsPowerSupply) && (
                            (model.Capacity !== undefined && model.Capacity > 0)
                            || (powerView.batteryControl && powerView.batteryControl.chargeStopThreshold > 0 && powerView.batteryControl.chargeStopThreshold < 100)
                        )
                        Layout.fillWidth: true
                        spacing: 12

                        Text {
                            visible: model.Capacity !== undefined && model.Capacity > 0
                            text: "Health " + Math.round(Number(model.Capacity)) + "%"
                            textFormat: Text.PlainText
                            font.family: powerView.regularUiFont
                            font.pixelSize: 11
                            color: Qt.rgba(1, 1, 1, 0.56)
                        }

                        Text {
                            visible: powerView.batteryControl
                                && powerView.batteryControl.chargeStopThreshold > 0
                                && powerView.batteryControl.chargeStopThreshold < 100
                            text: "Charge limit " + powerView.batteryControl.chargeStopThreshold + "%"
                            textFormat: Text.PlainText
                            font.family: powerView.regularUiFont
                            font.pixelSize: 11
                            color: Qt.rgba(1, 1, 1, 0.56)
                        }

                        Item { Layout.fillWidth: true }
                    }
                }
            }
        }

        // Peripheral Batteries (Bluetooth mouse, headphones, etc.)
        Repeater {
            model: powerView.batteryControl

            delegate: Rectangle {
                required property var model
                visible: !Boolean(model.IsPowerSupply)
                Layout.fillWidth: true
                implicitHeight: 44
                radius: Math.max(10, powerView.moduleRadius - 4)
                color: Qt.rgba(1, 1, 1, powerView.moduleOpacity)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, Math.min(0.20, powerView.moduleOpacity + 0.04))

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Kirigami.Icon {
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        roundToIconSize: false
                        smooth: true
                        source: powerView.batteryIconName(model.Percent, model.ChargeState === 1)
                        isMask: true
                        color: Qt.rgba(1, 1, 1, 0.84)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: String(model.PrettyName || model.Type || "Device")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: powerView.uiFont
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Qt.rgba(1, 1, 1, 0.90)
                    }

                    Text {
                        text: Math.round(Number(model.Percent) || 0) + "%"
                        textFormat: Text.PlainText
                        font.family: powerView.regularUiFont
                        font.pixelSize: 12
                        font.features: ({ "tnum": 1 })
                        color: Qt.rgba(1, 1, 1, 0.72)
                    }
                }
            }
        }

        // Power Profile Selector Card
        Rectangle {
            visible: Boolean(powerView.profilesControl && powerView.profilesControl.isPowerProfileDaemonInstalled)
            Layout.fillWidth: true
            implicitHeight: profCol.implicitHeight + 22
            radius: powerView.moduleRadius
            color: Qt.rgba(1, 1, 1, powerView.moduleOpacity)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, Math.min(0.22, powerView.moduleOpacity + 0.04))

            ColumnLayout {
                id: profCol
                anchors.fill: parent
                anchors.margins: 11
                spacing: 8

                Text {
                    text: "Power Mode"
                    textFormat: Text.PlainText
                    font.family: powerView.uiFont
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Qt.rgba(1, 1, 1, 0.86)
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: (powerView.profilesControl && powerView.profilesControl.profiles && powerView.profilesControl.profiles.length > 0)
                            ? powerView.profilesControl.profiles
                            : ["power-saver", "balanced", "performance"]

                        delegate: Item {
                            id: profBtn
                            required property string modelData
                            readonly property bool selected: Boolean(
                                powerView.profilesControl
                                && powerView.profilesControl.activeProfile === modelData
                            )
                            readonly property string labelText: {
                                if (modelData === "power-saver") return "Saver";
                                if (modelData === "performance") return "Performance";
                                return "Balanced";
                            }

                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            implicitHeight: 36

                            Rectangle {
                                anchors.fill: parent
                                radius: 10
                                color: profBtn.selected
                                    ? Qt.rgba(1, 1, 1, Math.min(0.36, powerView.activeFillOpacity + 0.02))
                                    : (profHover.hovered ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.04))
                                border.width: 1
                                border.color: profBtn.selected
                                    ? Qt.rgba(1, 1, 1, Math.min(0.46, powerView.activeFillOpacity + 0.14))
                                    : (profHover.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
                                Behavior on color { ColorAnimation { duration: 100 } }
                                Behavior on border.color { ColorAnimation { duration: 100 } }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: profBtn.labelText
                                textFormat: Text.PlainText
                                font.family: powerView.uiFont
                                font.pixelSize: 12
                                font.weight: profBtn.selected ? Font.DemiBold : Font.Medium
                                color: profBtn.selected ? "#ffffff" : Qt.rgba(1, 1, 1, 0.72)
                            }

                            HoverHandler { id: profHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (powerView.profilesControl) {
                                        powerView.profilesControl.setProfile(profBtn.modelData);
                                    }
                                }
                            }
                        }
                    }
                }

                Text {
                    visible: Boolean(powerView.profilesControl && (
                        (powerView.profilesControl.degradationReason && powerView.profilesControl.degradationReason.length > 0)
                        || (powerView.profilesControl.inhibitionReason && powerView.profilesControl.inhibitionReason.length > 0)
                    ))
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: {
                        if (!powerView.profilesControl) return "";
                        if (powerView.profilesControl.inhibitionReason) return "Inhibited: " + powerView.profilesControl.inhibitionReason;
                        if (powerView.profilesControl.degradationReason) return "Degraded: " + powerView.profilesControl.degradationReason;
                        return "";
                    }
                    textFormat: Text.PlainText
                    font.family: powerView.regularUiFont
                    font.pixelSize: 11
                    color: Qt.rgba(1, 1, 1, 0.58)
                }
            }
        }

        // Keep Awake (Native KDE Sleep & Screen Lock Inhibition)
        Rectangle {
            visible: Boolean(powerView.inhibition)
            Layout.fillWidth: true
            implicitHeight: 54
            radius: powerView.moduleRadius
            color: (powerView.inhibition && powerView.inhibition.isManuallyInhibited)
                ? Qt.rgba(1, 1, 1, Math.max(0.12, powerView.activeFillOpacity - 0.02))
                : Qt.rgba(1, 1, 1, powerView.moduleOpacity)
            border.width: 1
            border.color: (powerView.inhibition && powerView.inhibition.isManuallyInhibited)
                ? Qt.rgba(1, 1, 1, Math.min(0.46, powerView.activeFillOpacity + 0.11))
                : Qt.rgba(1, 1, 1, Math.min(0.22, powerView.moduleOpacity + 0.04))
            Behavior on color { ColorAnimation { duration: 120 } }
            Behavior on border.color { ColorAnimation { duration: 120 } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 16
                    color: (powerView.inhibition && powerView.inhibition.isManuallyInhibited)
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : Qt.rgba(1, 1, 1, 0.07)
                    border.width: 1
                    border.color: (powerView.inhibition && powerView.inhibition.isManuallyInhibited)
                        ? Qt.rgba(1, 1, 1, 0.34)
                        : Qt.rgba(1, 1, 1, 0.10)

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: 17
                        height: 17
                        roundToIconSize: false
                        smooth: true
                        source: "system-suspend-symbolic"
                        isMask: true
                        color: (powerView.inhibition && powerView.inhibition.isManuallyInhibited)
                            ? "#ffffff"
                            : Qt.rgba(1, 1, 1, 0.80)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: "Keep Awake"
                        textFormat: Text.PlainText
                        font.family: powerView.uiFont
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Qt.rgba(1, 1, 1, 0.92)
                    }

                    Text {
                        Layout.fillWidth: true
                        text: powerView.activeInhibitorSummary
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        font.family: powerView.regularUiFont
                        font.pixelSize: 11
                        color: Qt.rgba(1, 1, 1, 0.60)
                    }
                }

                // Native Monochrome Switch
                Item {
                    id: awakeSwitch
                    readonly property bool checked: Boolean(powerView.inhibition && powerView.inhibition.isManuallyInhibited)
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 20

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: awakeSwitch.checked ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.07)
                        border.width: 1
                        border.color: awakeSwitch.checked ? Qt.rgba(1, 1, 1, 0.36) : Qt.rgba(1, 1, 1, 0.14)
                        Behavior on color { ColorAnimation { duration: 130 } }

                        Rectangle {
                            width: 14
                            height: 14
                            radius: 7
                            anchors.verticalCenter: parent.verticalCenter
                            x: awakeSwitch.checked ? parent.width - width - 3 : 3
                            color: awakeSwitch.checked ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(1, 1, 1, 0.62)
                            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!powerView.inhibition) return;
                            if (powerView.inhibition.isManuallyInhibited) {
                                powerView.inhibition.uninhibit();
                            } else {
                                powerView.inhibition.inhibit("Monochrome Control Center");
                            }
                        }
                    }
                }
            }
        }
    }
}
