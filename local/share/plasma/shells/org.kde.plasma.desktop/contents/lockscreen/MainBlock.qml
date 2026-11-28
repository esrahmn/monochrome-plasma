import QtQuick
import QtQuick.Controls
import QtQuick.Effects

import "third_party/maclock"

Item {
    id: mainBlockRoot

    readonly property alias mainPasswordBox: passwordInput
    property bool lockScreenUiVisible: false
    property alias showPassword: passwordInput.showPassword
    property string notificationMessage: ""
    property bool busy: false

    signal passwordResult(string password)

    function triggerShake() {
        busy = false
        passwordShake.restart()
    }

    function startLogin() {
        if (busy) {
            return
        }
        if (passwordInput.text.length === 0) {
            passwordInput.forceActiveFocus()
            return
        }
        busy = true
        lockScreenUi.poke()
        passwordResult(passwordInput.text)
    }

    readonly property string userNameText:
    typeof kscreenlocker_userName !== "undefined" ? kscreenlocker_userName : ""

    readonly property url userAvatarUrl:
    typeof kscreenlocker_userImage !== "undefined" && kscreenlocker_userImage !== ""
    ? "file://" + kscreenlocker_userImage.split("/").map(encodeURIComponent).join("/")
    : ""

    Column {
        id: loginProfile

        width: Math.min(320 * lockScreenUi.u, parent.width - 40 * lockScreenUi.u)
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - height - (lockScreenUi.shown ? 78 : 30) * lockScreenUi.u

        spacing: 10 * lockScreenUi.u
        opacity: lockScreenUi.shown ? 1 : 0

        Behavior on y {
            NumberAnimation {
                duration: lockScreenUi.shown ? 650 : 380
                easing.type: Easing.OutQuint
            }
        }

        Behavior on opacity {
            NumberAnimation { duration: 650 }
        }

        // AVATAR
        Item {
            id: avatarFrame

            width: 70 * lockScreenUi.u
            height: width
            anchors.horizontalCenter: parent.horizontalCenter

            scale: lockScreenUi.engaged ? 1.0 : 0.94

            Behavior on scale {
                NumberAnimation {
                    duration: 650
                    easing.type: Easing.OutQuint
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "#28FFFFFF"

                Text {
                    anchors.centerIn: parent
                    visible: avatarImage.status !== Image.Ready
                    text: mainBlockRoot.userNameText.length > 0
                    ? mainBlockRoot.userNameText.charAt(0).toUpperCase()
                    : "?"
                    color: "white"
                    font.family: lockScreenUi.uiFont
                    font.pixelSize: 30 * lockScreenUi.u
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
                source: mainBlockRoot.userAvatarUrl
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
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.22)
            }
        }

        // USER NAME
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: mainBlockRoot.userNameText
            color: "#FFFFFF"
            font.family: lockScreenUi.uiFont
            font.pixelSize: 15 * lockScreenUi.u
            font.weight: Font.DemiBold
        }

        // LIQUID GLASS PASSWORD PILL
        Item {
            id: passwordBox

            anchors.horizontalCenter: parent.horizontalCenter
            width: (passwordInput.text.length > 0 || lockScreenUi.engaged ? 236 : 210) * lockScreenUi.u
            height: 36 * lockScreenUi.u

            Behavior on width {
                NumberAnimation {
                    duration: 450
                    easing.type: Easing.OutQuint
                }
            }

            property bool enterHeld: false
            property bool pressed: passwordTap.pressed || enterHeld

            transform: [
                Translate {
                    id: passwordShakeOffset
                    x: 0
                },
                Scale {
                    origin.x: passwordBox.width / 2
                    origin.y: passwordBox.height / 2
                    xScale: passwordBox.pressed ? 1.045 : 1.0
                    yScale: passwordBox.pressed ? 0.86 : 1.0

                    Behavior on xScale {
                        NumberAnimation {
                            duration: passwordBox.pressed ? 140 : 420
                            easing.type: Easing.OutQuint
                        }
                    }

                    Behavior on yScale {
                        NumberAnimation {
                            duration: passwordBox.pressed ? 140 : 420
                            easing.type: Easing.OutQuint
                        }
                    }
                }
            ]

            GlassPill {
                anchors.fill: parent
                src: lockScreenUi.glassTexture
                frame: lockScreenUi
                cornerR: height / 2
                glassEnabled: !lockScreenUi.softwareRendering
                thickness: 14
                strength: 0.82
                tint: 0.08
                rim: 0.22
                shadowAmt: 0.20
            }

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: "transparent"
                border.width: 0.9
                border.color: "#88DDE6F2"
                opacity: passwordHover.hovered || passwordBox.pressed ? 0.30 : 0.06

                Behavior on opacity {
                    NumberAnimation {
                        duration: 320
                        easing.type: Easing.OutQuint
                    }
                }
            }

            HoverHandler {
                id: passwordHover
                onHoveredChanged: {
                    if (hovered) {
                        lockScreenUi.poke()
                    }
                }
            }

            TextInput {
                id: passwordInput

                property bool showPassword: false
                function clear() {
                    text = ""
                }

                TapHandler {
                    id: passwordTap
                    acceptedButtons: Qt.LeftButton
                    onPressedChanged: {
                        if (pressed) {
                            lockScreenUi.poke()
                        }
                    }
                }

                anchors.left: parent.left
                anchors.leftMargin: 12 * lockScreenUi.u
                anchors.right: parent.right
                anchors.rightMargin: 42 * lockScreenUi.u
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height

                text: PasswordSync.password
                color: "transparent"
                selectionColor: "transparent"
                selectedTextColor: "transparent"
                cursorVisible: false
                cursorDelegate: Item { visible: false; width: 0; height: 0 }
                echoMode: TextInput.NoEcho

                font.family: lockScreenUi.uiFont
                font.pixelSize: 13 * lockScreenUi.u
                verticalAlignment: TextInput.AlignVCenter
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText
                focus: true
                activeFocusOnPress: true

                onTextChanged: {
                    root.notification = ""
                    lockScreenUi.poke()
                    passwordBox.syncDots()
                }

                onAccepted: mainBlockRoot.startLogin()

                Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        passwordBox.enterHeld = true
                    }
                    if (event.key === Qt.Key_Escape) {
                        text = ""
                        event.accepted = true
                    }
                }

                Keys.onReleased: function(event) {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        passwordBox.enterHeld = false
                    }
                }

                onActiveFocusChanged: {
                    if (!activeFocus) {
                        passwordBox.enterHeld = false
                    }
                }

                Connections {
                    target: root
                    function onClearPassword() {
                        mainBlockRoot.busy = false
                        passwordInput.forceActiveFocus()
                        passwordInput.text = ""
                        passwordInput.text = Qt.binding(() => PasswordSync.password)
                    }
                    function onNotificationRepeated() {
                        mainBlockRoot.triggerShake()
                    }
                }
            }

            Binding {
                target: PasswordSync
                property: "password"
                value: passwordInput.text
            }

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 12 * lockScreenUi.u
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Enter Password")
                color: Qt.rgba(1, 1, 1, 0.62)
                font.family: lockScreenUi.uiFont
                font.pixelSize: 14 * lockScreenUi.u
                opacity: passwordInput.text.length === 0 ? 1 : 0

                Behavior on opacity {
                    NumberAnimation { duration: 140 }
                }
            }

            ListModel {
                id: dotModel
            }

            property int dotSequence: 0

            function syncDots() {
                var want = passwordInput.text.length
                var alive = 0

                for (var i = 0; i < dotModel.count; i++) {
                    if (!dotModel.get(i).dying) {
                        alive++
                    }
                }

                while (alive < want) {
                    dotModel.append({ uid: dotSequence++, dying: false })
                    alive++
                }

                for (var j = dotModel.count - 1; j >= 0 && alive > want; j--) {
                    if (!dotModel.get(j).dying) {
                        dotModel.setProperty(j, "dying", true)
                        alive--
                    }
                }
            }

            Item {
                anchors.left: parent.left
                anchors.leftMargin: 16 * lockScreenUi.u
                anchors.right: loginButton.left
                anchors.rightMargin: 8 * lockScreenUi.u
                anchors.verticalCenter: parent.verticalCenter
                height: 12 * lockScreenUi.u
                clip: true

                Row {
                    id: dotRow
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.min(0, parent.width - width)

                    Behavior on x {
                        NumberAnimation {
                            duration: 220
                            easing.type: Easing.OutCubic
                        }
                    }

                    Repeater {
                        model: dotModel

                        delegate: Item {
                            id: dotCell

                            required property int uid
                            required property bool dying

                            property real grow: 0
                            readonly property real step: 12 * lockScreenUi.u

                            width: step * grow
                            height: 12 * lockScreenUi.u

                            Component.onCompleted: grow = 1

                            onDyingChanged: {
                                if (dying) {
                                    grow = 0
                                    removeDot.start()
                                }
                            }

                            Behavior on grow {
                                NumberAnimation {
                                    duration: dotCell.dying ? 200 : 240
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: 7 * lockScreenUi.u
                                height: width
                                radius: width / 2
                                color: "white"
                                opacity: dotCell.grow
                                scale: 0.35 + 0.65 * dotCell.grow
                            }

                            Timer {
                                id: removeDot
                                interval: 240
                                onTriggered: {
                                    for (var i = dotModel.count - 1; i >= 0; i--) {
                                        if (dotModel.get(i).uid === dotCell.uid) {
                                            dotModel.remove(i)
                                            break
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Item {
                id: loginButton

                anchors.right: parent.right
                anchors.rightMargin: 6 * lockScreenUi.u
                anchors.verticalCenter: parent.verticalCenter
                width: 24 * lockScreenUi.u
                height: width

                readonly property bool active: passwordInput.text.length > 0 || mainBlockRoot.busy

                opacity: active ? 1 : 0
                scale: active ? 1 : 0.4

                Behavior on opacity {
                    NumberAnimation { duration: 200 }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: 340
                        easing.type: Easing.OutQuint
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "#48FFFFFF"
                    visible: !mainBlockRoot.busy
                }

                Text {
                    anchors.centerIn: parent
                    visible: !mainBlockRoot.busy
                    text: "→"
                    color: "white"
                    font.pixelSize: 17 * lockScreenUi.u
                }

                Canvas {
                    anchors.fill: parent
                    visible: mainBlockRoot.busy

                    onPaint: {
                        var c = getContext("2d")
                        c.reset()
                        var w = width
                        c.strokeStyle = "white"
                        c.lineWidth = Math.max(1.6, w * 0.09)
                        c.lineCap = "round"
                        c.beginPath()
                        c.arc(w / 2, w / 2, w * 0.36, 0, Math.PI * 1.4)
                        c.stroke()
                    }

                    onWidthChanged: requestPaint()

                    RotationAnimator on rotation {
                        from: 0
                        to: 360
                        duration: 800
                        loops: Animation.Infinite
                        running: mainBlockRoot.busy
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    enabled: loginButton.active && !mainBlockRoot.busy
                    onClicked: mainBlockRoot.startLogin()
                }
            }
        }

        // HINT / ERROR MESSAGE
        MorphText {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            horizontalAlignment: Text.AlignHCenter

            text: mainBlockRoot.notificationMessage.length > 0
            ? mainBlockRoot.notificationMessage
            : qsTr("Enter your password to unlock")

            color: mainBlockRoot.notificationMessage.length > 0
            ? "#FFFFB5B0"
            : "#AFFFFFFF"

            font.family: lockScreenUi.uiFont
            font.pixelSize: 12 * lockScreenUi.u
            duration: 420

            opacity: lockScreenUi.engaged || mainBlockRoot.notificationMessage.length > 0 ? 1 : 0

            Behavior on opacity {
                NumberAnimation { duration: 300 }
            }
        }
    }

    SequentialAnimation {
        id: passwordShake

        NumberAnimation { target: passwordShakeOffset; property: "x"; to: -16 * lockScreenUi.u; duration: 55 }
        NumberAnimation { target: passwordShakeOffset; property: "x"; to: 14 * lockScreenUi.u; duration: 80 }
        NumberAnimation { target: passwordShakeOffset; property: "x"; to: -10 * lockScreenUi.u; duration: 75 }
        NumberAnimation { target: passwordShakeOffset; property: "x"; to: 7 * lockScreenUi.u; duration: 70 }
        NumberAnimation { target: passwordShakeOffset; property: "x"; to: 0; duration: 90 }
    }
}
