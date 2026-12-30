import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: configPage

    property alias cfg_popupWidth: popupWidthSpin.value
    property alias cfg_showSpeed: showSpeedCheck.checked
    property alias cfg_showQuickPills: showQuickPillsCheck.checked
    property alias cfg_showSearch: showSearchCheck.checked
    property alias cfg_autoScanOnOpen: autoScanCheck.checked

    readonly property bool isDefault: cfg_popupWidth === 350
        && cfg_showSpeed === true
        && cfg_showQuickPills === true
        && cfg_showSearch === false
        && cfg_autoScanOnOpen === true

    function restoreDefaults() {
        cfg_popupWidth = 350;
        cfg_showSpeed = true;
        cfg_showQuickPills = true;
        cfg_showSearch = false;
        cfg_autoScanOnOpen = true;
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
        QQC2.SpinBox {
            id: popupWidthSpin
            Kirigami.FormData.label: "Popup width:"
            from: 310
            to: 460
            stepSize: 10
            editable: true
            textFromValue: (v) => v + " px"
            valueFromText: (t) => parseInt(t) || 350
        }

        QQC2.CheckBox {
            id: showSpeedCheck
            Kirigami.FormData.label: "Display:"
            text: "Show live download / upload speed"
        }

        QQC2.CheckBox {
            id: showQuickPillsCheck
            text: "Show Hotspot & Airplane Mode toggles"
        }

        QQC2.CheckBox {
            id: showSearchCheck
            text: "Show network search filter"
        }

        QQC2.CheckBox {
            id: autoScanCheck
            Kirigami.FormData.label: "Behavior:"
            text: "Automatically scan Wi-Fi when opening popup"
        }
    }
}
