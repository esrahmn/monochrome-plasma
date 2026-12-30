import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: configPage

    property alias cfg_use24hFormat: use24hCheck.checked
    property alias cfg_showSecondsBar: showSecBarCheck.checked
    property alias cfg_showDateBar: showDateBarCheck.checked
    property alias cfg_barFontSize: barFontSpin.value

    property alias cfg_popupWidth: widthSpin.value
    property alias cfg_showSecondsPopup: showSecPopupCheck.checked
    property alias cfg_showTimeZone: showTzCheck.checked
    property alias cfg_showWeekNumbers: showWeekCheck.checked
    property int cfg_firstDayOfWeek: -1
    property alias cfg_activeFillOpacity: activeFillSpin.value

    readonly property bool isDefault: cfg_use24hFormat === true
        && cfg_showSecondsBar === false
        && cfg_showDateBar === false
        && cfg_barFontSize === 13
        && cfg_popupWidth === 380
        && cfg_showSecondsPopup === true
        && cfg_showTimeZone === true
        && cfg_showWeekNumbers === false
        && cfg_firstDayOfWeek === -1
        && cfg_activeFillOpacity === 19

    function restoreDefaults() {
        cfg_use24hFormat = true;
        cfg_showSecondsBar = false;
        cfg_showDateBar = false;
        cfg_barFontSize = 13;
        cfg_popupWidth = 380;
        cfg_showSecondsPopup = true;
        cfg_showTimeZone = true;
        cfg_showWeekNumbers = false;
        cfg_firstDayOfWeek = -1;
        cfg_activeFillOpacity = 19;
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
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Top Bar Clock"
        }

        QQC2.CheckBox {
            id: use24hCheck
            Kirigami.FormData.label: "Format:"
            text: "Use 24-hour clock"
        }

        QQC2.CheckBox {
            id: showSecBarCheck
            text: "Show seconds on top bar"
        }

        QQC2.CheckBox {
            id: showDateBarCheck
            text: "Show short date on top bar"
        }

        QQC2.SpinBox {
            id: barFontSpin
            Kirigami.FormData.label: "Clock font size:"
            from: 10
            to: 18
            stepSize: 1
            editable: true
            textFromValue: (v) => v + " px"
            valueFromText: (t) => parseInt(t) || 13
        }

        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Calendar Popup"
        }

        QQC2.SpinBox {
            id: widthSpin
            Kirigami.FormData.label: "Popup width:"
            from: 330
            to: 460
            stepSize: 10
            editable: true
            textFromValue: (v) => v + " px"
            valueFromText: (t) => parseInt(t) || 380
        }

        QQC2.CheckBox {
            id: showSecPopupCheck
            Kirigami.FormData.label: "Display:"
            text: "Show live seconds in popup"
        }

        QQC2.CheckBox {
            id: showTzCheck
            text: "Show timezone code"
        }

        QQC2.CheckBox {
            id: showWeekCheck
            text: "Show week numbers"
        }

        QQC2.ComboBox {
            id: firstDayCombo
            Kirigami.FormData.label: "First day of week:"
            model: [
                { value: -1, text: "System default" },
                { value: 1, text: "Monday" },
                { value: 0, text: "Sunday" }
            ]
            textRole: "text"
            currentIndex: {
                for (let i = 0; i < model.length; ++i) {
                    if (model[i].value === configPage.cfg_firstDayOfWeek) return i;
                }
                return 0;
            }
            onActivated: (idx) => {
                configPage.cfg_firstDayOfWeek = model[idx].value;
            }
        }

        QQC2.SpinBox {
            id: activeFillSpin
            Kirigami.FormData.label: "Today highlight:"
            from: 10
            to: 35
            stepSize: 1
            editable: true
            textFromValue: (v) => v + "%"
            valueFromText: (t) => parseInt(t) || 19
        }
    }
}
