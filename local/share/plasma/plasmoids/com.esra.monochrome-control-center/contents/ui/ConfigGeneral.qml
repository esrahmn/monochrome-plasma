import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: configPage

    property alias cfg_iconSize: iconSizeSpin.value
    property string cfg_wheelAction: "volume"
    property alias cfg_wheelVolumeStep: stepSpin.value
    property string cfg_middleClickAction: "mute"

    property alias cfg_popupWidth: widthSpin.value
    property alias cfg_sliderHeight: sliderHeightSpin.value
    property alias cfg_moduleRadius: moduleRadiusSpin.value
    property alias cfg_moduleOpacity: moduleOpacitySpin.value
    property alias cfg_activeFillOpacity: activeFillSpin.value

    property alias cfg_showBluetooth: showBtCheck.checked
    property alias cfg_showNightLight: showNightCheck.checked
    property alias cfg_showPower: showPowerCheck.checked
    property alias cfg_showBatteryPercent: showBatCheck.checked
    property alias cfg_showFocus: showFocusCheck.checked
    property alias cfg_showDisplaySlider: showDispCheck.checked
    property alias cfg_showSoundSlider: showSoundCheck.checked
    property alias cfg_showNotifications: showNotifCheck.checked
    property alias cfg_showClipboard: showClipCheck.checked
    property alias cfg_showClipboardImages: showClipImgCheck.checked
    property alias cfg_showApps: showAppsCheck.checked
    property alias cfg_showRecord: showRecordCheck.checked
    property string cfg_recordMode: "region"
    property alias cfg_showToasts: showToastsCheck.checked
    property alias cfg_toastTimeoutSec: toastTimeoutSpin.value

    readonly property bool isDefault: cfg_iconSize === 25
        && cfg_wheelAction === "volume"
        && cfg_wheelVolumeStep === 5
        && cfg_middleClickAction === "mute"
        && cfg_popupWidth === 396
        && cfg_sliderHeight === 32
        && cfg_moduleRadius === 17
        && cfg_moduleOpacity === 5
        && cfg_activeFillOpacity === 19
        && cfg_showBluetooth === true
        && cfg_showNightLight === true
        && cfg_showPower === true
        && cfg_showBatteryPercent === true
        && cfg_showFocus === true
        && cfg_showDisplaySlider === true
        && cfg_showSoundSlider === true
        && cfg_showNotifications === true
        && cfg_showClipboard === true
        && cfg_showClipboardImages === true
        && cfg_showApps === true
        && cfg_showRecord === true
        && cfg_recordMode === "region"
        && cfg_showToasts === true
        && cfg_toastTimeoutSec === 5

    function restoreDefaults() {
        cfg_iconSize = 25;
        cfg_wheelAction = "volume";
        cfg_wheelVolumeStep = 5;
        cfg_middleClickAction = "mute";
        cfg_popupWidth = 396;
        cfg_sliderHeight = 32;
        cfg_moduleRadius = 17;
        cfg_moduleOpacity = 5;
        cfg_activeFillOpacity = 19;
        cfg_showBluetooth = true;
        cfg_showNightLight = true;
        cfg_showPower = true;
        cfg_showBatteryPercent = true;
        cfg_showFocus = true;
        cfg_showDisplaySlider = true;
        cfg_showSoundSlider = true;
        cfg_showNotifications = true;
        cfg_showClipboard = true;
        cfg_showClipboardImages = true;
        cfg_showApps = true;
        cfg_showRecord = true;
        cfg_recordMode = "region";
        cfg_showToasts = true;
        cfg_toastTimeoutSec = 5;
    }

    actions: [
        Kirigami.Action {
            text: "Restore Defaults"
            icon.name: "edit-undo"
            enabled: !configPage.isDefault
            onTriggered: configPage.restoreDefaults()
        }
    ]

    Kirigami.FormLayout {
        // =====================================================================
        // Top Bar Icon
        // =====================================================================
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Top Bar Icon"
        }

        QQC2.SpinBox {
            id: iconSizeSpin
            Kirigami.FormData.label: "Icon size:"
            from: 18
            to: 28
            stepSize: 1
            editable: true
            textFromValue: (v) => v + " px"
            valueFromText: (t) => parseInt(t) || 25
        }

        QQC2.ComboBox {
            id: wheelActionCombo
            Kirigami.FormData.label: "Scroll wheel:"
            model: [
                { value: "volume", text: "Adjust master volume" },
                { value: "brightness", text: "Adjust display brightness" },
                { value: "none", text: "Do nothing" }
            ]
            textRole: "text"
            currentIndex: {
                for (let i = 0; i < model.length; ++i) {
                    if (model[i].value === configPage.cfg_wheelAction) return i;
                }
                return 0;
            }
            onActivated: (idx) => {
                configPage.cfg_wheelAction = model[idx].value;
            }
        }

        QQC2.SpinBox {
            id: stepSpin
            Kirigami.FormData.label: "Scroll step:"
            enabled: configPage.cfg_wheelAction !== "none"
            from: 1
            to: 15
            stepSize: 1
            editable: true
            textFromValue: (v) => v + "%"
            valueFromText: (t) => parseInt(t) || 5
        }

        QQC2.ComboBox {
            id: middleClickCombo
            Kirigami.FormData.label: "Middle click:"
            model: [
                { value: "mute", text: "Mute / unmute audio" },
                { value: "dnd", text: "Toggle Do Not Disturb" },
                { value: "none", text: "Do nothing" }
            ]
            textRole: "text"
            currentIndex: {
                for (let i = 0; i < model.length; ++i) {
                    if (model[i].value === configPage.cfg_middleClickAction) return i;
                }
                return 0;
            }
            onActivated: (idx) => {
                configPage.cfg_middleClickAction = model[idx].value;
            }
        }

        // =====================================================================
        // Popup Appearance
        // =====================================================================
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Popup & Surface"
        }

        QQC2.SpinBox {
            id: widthSpin
            Kirigami.FormData.label: "Popup width:"
            from: 340
            to: 480
            stepSize: 10
            editable: true
            textFromValue: (v) => v + " px"
            valueFromText: (t) => parseInt(t) || 396
        }

        QQC2.SpinBox {
            id: sliderHeightSpin
            Kirigami.FormData.label: "Slider thickness:"
            from: 24
            to: 38
            stepSize: 2
            editable: true
            textFromValue: (v) => v + " px"
            valueFromText: (t) => parseInt(t) || 32
        }

        QQC2.SpinBox {
            id: moduleRadiusSpin
            Kirigami.FormData.label: "Module corner radius:"
            from: 10
            to: 22
            stepSize: 1
            editable: true
            textFromValue: (v) => v + " px"
            valueFromText: (t) => parseInt(t) || 17
        }

        QQC2.SpinBox {
            id: moduleOpacitySpin
            Kirigami.FormData.label: "Module card tint:"
            from: 0
            to: 15
            stepSize: 1
            editable: true
            textFromValue: (v) => v + "%"
            valueFromText: (t) => parseInt(t) || 5
        }

        QQC2.SpinBox {
            id: activeFillSpin
            Kirigami.FormData.label: "Active & slider fill:"
            from: 10
            to: 35
            stepSize: 1
            editable: true
            textFromValue: (v) => v + "%"
            valueFromText: (t) => parseInt(t) || 19
        }

        // =====================================================================
        // Modules
        // =====================================================================
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Visible Modules"
        }

        QQC2.CheckBox {
            id: showBtCheck
            Kirigami.FormData.label: "Quick controls:"
            text: "Bluetooth"
        }

        QQC2.CheckBox {
            id: showNightCheck
            text: "Night Light"
        }

        QQC2.CheckBox {
            id: showPowerCheck
            text: "Power Profile"
        }

        QQC2.CheckBox {
            id: showBatCheck
            enabled: showPowerCheck.checked
            text: "Show battery percentage in Power row"
        }

        QQC2.CheckBox {
            id: showFocusCheck
            text: "Focus (Do Not Disturb)"
        }

        QQC2.CheckBox {
            id: showDispCheck
            Kirigami.FormData.label: "Sliders:"
            text: "Display brightness slider"
        }

        QQC2.CheckBox {
            id: showSoundCheck
            text: "Sound volume slider"
        }

        QQC2.CheckBox {
            id: showNotifCheck
            Kirigami.FormData.label: "Shortcuts:"
            text: "Notifications"
        }

        QQC2.CheckBox {
            id: showClipCheck
            text: "Clipboard"
        }

        QQC2.CheckBox {
            id: showClipImgCheck
            enabled: showClipCheck.checked
            text: "Show image thumbnails in Clipboard"
        }

        QQC2.CheckBox {
            id: showAppsCheck
            text: "Background Apps"
        }

        QQC2.CheckBox {
            id: showRecordCheck
            text: "Screen Record"
        }

        QQC2.ComboBox {
            id: recordModeCombo
            Kirigami.FormData.label: "Record mode:"
            enabled: showRecordCheck.checked
            model: [
                { value: "region", text: "Rectangular Region" },
                { value: "screen", text: "Full Screen" },
                { value: "window", text: "Single Window" }
            ]
            textRole: "text"
            currentIndex: {
                for (let i = 0; i < model.length; ++i) {
                    if (model[i].value === configPage.cfg_recordMode) return i;
                }
                return 0;
            }
            onActivated: (idx) => {
                configPage.cfg_recordMode = model[idx].value;
            }
        }

        // =====================================================================
        // Notification Popups (Toasts)
        // =====================================================================
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Notification Popups"
        }

        QQC2.CheckBox {
            id: showToastsCheck
            Kirigami.FormData.label: "Toasts:"
            text: "Show monochrome notification popups"
        }

        QQC2.SpinBox {
            id: toastTimeoutSpin
            Kirigami.FormData.label: "Auto-hide after:"
            enabled: showToastsCheck.checked
            from: 2
            to: 15
            stepSize: 1
            editable: true
            textFromValue: (v) => v + " s"
            valueFromText: (t) => parseInt(t) || 5
        }
    }
}
