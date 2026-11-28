pragma ComponentBehavior: Bound

import QtQml
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects

import org.kde.plasma.private.accessibility
import org.kde.plasma.workspace.keyboardlayout as Keyboards
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator
import org.kde.kirigami as Kirigami
import org.kde.kscreenlocker as ScreenLocker
import org.kde.ki18n
import org.kde.plasma.private.sessions
import org.kde.breeze.components

import "third_party/maclock"

Item {
    id: lockScreenUi

    readonly property bool softwareRendering: GraphicsInfo.api === GraphicsInfo.Software
    property bool expectingPrompt: false
    property bool showPrompt: false
    property string pendingPassword

    readonly property real u: Math.max(0.6, height / 1200)
    readonly property string uiFont: regularFont.status === FontLoader.Ready ? regularFont.name : "Inter"
    readonly property alias glassTexture: glassTexture
    readonly property bool engaged: lockScreenRoot.uiVisible

    property date now: new Date()
    property bool shown: false

    FontLoader {
        id: regularFont
        source: Qt.resolvedUrl("assets/fonts/OpenRunde-Regular.otf")
    }

    FontLoader {
        id: semiboldFont
        source: Qt.resolvedUrl("assets/fonts/OpenRunde-Semibold.otf")
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: lockScreenUi.now = new Date()
    }

    Timer {
        id: entranceTimer
        interval: 180
        onTriggered: lockScreenUi.shown = true
    }

    function poke() {
        lockScreenRoot.uiVisible = true
        fadeoutTimer.restart()
    }

    function handleMessage(msg) {
        if (!msg) {
            return
        }
        if (!root.notification) {
            root.notification += msg
        } else if (root.notification.includes(msg)) {
            root.notificationRepeated()
        } else {
            root.notification += "\n" + msg
        }
        lockScreenRoot.uiVisible = true
    }

    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Complementary

    Connections {
        target: authenticator

        function onFailed(kind) {
            if (kind != 0) {
                return
            }
            const msg = i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Incorrect password")
            lockScreenUi.handleMessage(msg)
            root.clearPassword()
            authenticator.startAuthenticating()
            notificationRemoveTimer.restart()
            if (mainBlock.triggerShake) {
                mainBlock.triggerShake()
            }
        }

        function onSucceeded() {
            authenticator.stopAuthenticating()
            if (!lockScreenUi.expectingPrompt || authenticator.hadPrompt) {
                Qt.quit()
            } else {
                mainStack.replace(null, Qt.resolvedUrl("NoPasswordUnlock.qml"),
                                  { userListModel: users },
                                  StackView.Immediate
                )
                mainStack.forceActiveFocus()
            }
        }

        function onInfoMessageChanged() {
            lockScreenUi.handleMessage(authenticator.infoMessage)
        }

        function onErrorMessageChanged() {
            lockScreenUi.handleMessage(authenticator.errorMessage)
        }

        function onPromptChanged() {
            lockScreenUi.handleMessage(authenticator.prompt)
        }

        function onPromptForSecretChanged() {
            mainBlock.showPassword = false
            mainBlock.mainPasswordBox.forceActiveFocus()
            if (lockScreenUi.showPrompt) {
                lockScreenUi.handleMessage(authenticator.promptForSecret)
            }
        }
    }

    SessionManagement {
        id: sessionManagement
    }

    AccessibilityStatus {
        id: accessibilityStatus
    }

    KeyboardIndicator.KeyState {
        id: capsLockState
        key: Qt.Key_CapsLock
    }

    Connections {
        target: sessionManagement
        function onAboutToSuspend() {
            root.clearPassword()
        }
    }

    MouseArea {
        id: lockScreenRoot

        property bool uiVisible: false
        property bool seenPositionChange: false
        property bool blockUI: containsMouse && (mainStack.depth > 1 || mainBlock.mainPasswordBox.text.length > 0 || Keyboards.KWinVirtualKeyboard.visible)

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: uiVisible ? Qt.ArrowCursor : Qt.BlankCursor
        drag.filterChildren: true

        onPressed: {
            uiVisible = true
            mainBlock.mainPasswordBox.forceActiveFocus()
        }

        onPositionChanged: {
            uiVisible = seenPositionChange
            seenPositionChange = true
        }

        onUiVisibleChanged: {
            if (uiVisible) {
                Window.window.requestActivate()
                mainBlock.mainPasswordBox.forceActiveFocus()
            }
            if (blockUI) {
                fadeoutTimer.running = false
            } else if (uiVisible) {
                fadeoutTimer.restart()
            }
            authenticator.startAuthenticating()
        }

        Timer {
            interval: 1000
            running: !authenticator.unlocked && parent.uiVisible
            repeat: true
            onTriggered: authenticator.startAuthenticating()
        }

        onBlockUIChanged: {
            if (blockUI) {
                fadeoutTimer.running = false
                uiVisible = true
            } else {
                fadeoutTimer.restart()
            }
        }

        ScreenLocker.ActiveScreenMonitor {
            id: activeScreenMonitor
            lockscreenState: ScreenLocker.LockscreenState
            window: lockScreenRoot.Window.window
            onActiveChanged: {
                if (!active) {
                    lockScreenRoot.uiVisible = false
                }
            }
        }

        Keys.onEscapePressed: {
            if (uiVisible) {
                uiVisible = false
                if (Keyboards.KWinVirtualKeyboard.visible) {
                    Keyboards.KWinVirtualKeyboard.active = false
                }
                root.clearPassword()
            }
        }

        Keys.onPressed: event => {
            uiVisible = true
            mainBlock.mainPasswordBox.forceActiveFocus()
            event.accepted = false
        }

        Timer {
            id: fadeoutTimer
            interval: 9000
            onTriggered: {
                if (!lockScreenRoot.blockUI && mainBlock.mainPasswordBox.text.length === 0) {
                    mainBlock.mainPasswordBox.showPassword = false
                    lockScreenRoot.uiVisible = false
                }
            }
        }

        Timer {
            id: notificationRemoveTimer
            interval: 3500
            onTriggered: root.notification = ""
        }

        Component.onCompleted: {
            entranceTimer.start()
            mainBlock.mainPasswordBox.forceActiveFocus()
        }

        // MACSDDM BACKDROP (Dynamic Wallpaper Blur + Vignette)
        Item {
            id: glassBackdrop
            anchors.fill: parent

            MultiEffect {
                anchors.fill: parent
                source: wallpaper
                blurEnabled: true
                blurMax: 48
                blur: lockScreenRoot.uiVisible ? 0.55 : 0.0

                Behavior on blur {
                    NumberAnimation {
                        duration: 650
                        easing.type: Easing.OutQuint
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                color: "#0D000000"
            }

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#24000000" }
                    GradientStop { position: 0.48; color: "#00000000" }
                    GradientStop { position: 1.0; color: "#28000000" }
                }
            }
        }

        ShaderEffectSource {
            id: glassTexture
            sourceItem: glassBackdrop
            live: true
            mipmap: true
            visible: false
        }

        // MACSDDM LIQUID GLASS CLOCK
        Item {
            id: clock

            y: (lockScreenUi.shown ? 0.075 : 0.035) * lockScreenRoot.height
            anchors.horizontalCenter: parent.horizontalCenter

            width: Math.max(dateTxt.implicitWidth, timeItem.width)
            height: dateTxt.implicitHeight + timeItem.y - dateTxt.height + timeItem.height

            opacity: lockScreenUi.shown ? 1 : 0

            Behavior on y {
                NumberAnimation {
                    duration: 650
                    easing.type: Easing.OutQuint
                }
            }

            Behavior on opacity {
                NumberAnimation { duration: 650 }
            }

            MorphText {
                id: dateTxt

                anchors.horizontalCenter: parent.horizontalCenter
                horizontalAlignment: Text.AlignHCenter
                renderType: Text.NativeRendering

                text: Qt.formatDate(lockScreenUi.now, "dddd, MMMM d")
                color: "#E8EEF6"

                font.family: lockScreenUi.uiFont
                font.pixelSize: 25 * lockScreenUi.u
                font.weight: 600

                layer.enabled: true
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
                anchors.topMargin: -14 * lockScreenUi.u
                anchors.horizontalCenter: parent.horizontalCenter

                readonly property real clockPx: 176 * lockScreenUi.u
                readonly property real mp: Math.max(48 * lockScreenUi.u, clockPx * 0.5)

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

                    text: Qt.formatTime(lockScreenUi.now, "h:mm ap").replace(/\s*(am|pm)$/i, "")
                    color: "white"

                    font.family: Qt.fontFamilies().indexOf("Nunito") >= 0 ? "Nunito" : lockScreenUi.uiFont
                    font.pixelSize: timeItem.clockPx
                    font.weight: 680
                    font.letterSpacing: -1.5 * lockScreenUi.u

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
                    y: timeTxt.y - timeItem.mp + 8 * lockScreenUi.u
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

                    visible: !lockScreenUi.softwareRendering
                    x: timeTxt.x - timeItem.mp
                    y: timeTxt.y - timeItem.mp
                    width: timeMaskFx.width
                    height: timeMaskFx.height

                    fragmentShader: Qt.resolvedUrl("third_party/maclock/glasstext.frag.qsb")

                    readonly property point fp: {
                        lockScreenUi.height
                        clock.x
                        clock.y
                        timeItem.x
                        timeTxt.x
                        timeTxt.width
                        return timeGlass.mapToItem(lockScreenUi, 0, 0)
                    }

                    property variant src: glassTexture
                    property variant mask: timeMask
                    property variant hmap: timeHeight
                    property vector2d itemSize: Qt.vector2d(width, height)
                    property vector2d srcSize: Qt.vector2d(lockScreenUi.width, lockScreenUi.height)
                    property vector2d srcOffset: Qt.vector2d(fp.x, fp.y)
                    property real mode: 1.0
                    property real intensity: 0.34
                    property real refract: 13 * lockScreenUi.u
                    property real bevel: 4.5
                    property color tint: Qt.color("#C8D4E3")
                    property vector2d lightDir: Qt.vector2d(-0.6, -0.8)
                }

                Text {
                    visible: lockScreenUi.softwareRendering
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

        ListModel {
            id: users
            Component.onCompleted: {
                users.append({
                    name: kscreenlocker_userName,
                    realName: kscreenlocker_userName,
                    icon: kscreenlocker_userImage !== ""
                    ? "file://" + kscreenlocker_userImage.split("/").map(encodeURIComponent).join("/")
                    : "",
                })
            }
        }

        Connections {
            target: authenticator
            function onPamTimeoutChanged(): void {
                if (!authenticator.pamTimeout && lockScreenUi.pendingPassword.length > 0) {
                    authenticator.respond(lockScreenUi.pendingPassword)
                    lockScreenUi.pendingPassword = ""
                    mainBlock.enabled = true
                }
            }
        }

        StackView {
            id: mainStack
            anchors.fill: parent
            focus: true
            visible: opacity > 0

            initialItem: MainBlock {
                id: mainBlock
                lockScreenUiVisible: lockScreenRoot.uiVisible

                StackView.onStatusChanged: {
                    if (StackView.status === StackView.Activating) {
                        mainPasswordBox.clear()
                        mainPasswordBox.focus = true
                        root.notification = ""
                    }
                }

                notificationMessage: {
                    const parts = []
                    if (capsLockState.locked) {
                        parts.push(i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Caps Lock is on"))
                    }
                    if (accessibilityStatus.slowKeysEnabled) {
                        parts.push(i18ndc("plasma_shell_org.kde.plasma.desktop", "@info:status", "Slow Keys are enabled"))
                    }
                    if (root.notification) {
                        parts.push(root.notification)
                    }
                    return parts.join(" • ")
                }

                onPasswordResult: password => {
                    if (authenticator.pamTimeout) {
                        lockScreenUi.pendingPassword = password
                        mainBlock.enabled = false
                    } else {
                        authenticator.respond(password)
                    }
                }
            }
        }

        Loader {
            z: 2
            active: root.viewVisible
            source: "LockOsd.qml"
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: Kirigami.Units.gridUnit
            }
        }
    }
}
