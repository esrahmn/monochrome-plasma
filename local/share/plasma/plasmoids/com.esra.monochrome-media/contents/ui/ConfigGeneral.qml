import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: configPage

    property alias cfg_pillMinWidth: pillMinWidthSpin.value
    property alias cfg_pillMaxWidth: pillMaxWidthSpin.value
    property alias cfg_pillBackground: pillBackgroundCheck.checked
    property alias cfg_pillShowArtist: pillShowArtistCheck.checked
    property alias cfg_pillShowArt: pillShowArtCheck.checked
    property alias cfg_pillShowEq: pillShowEqCheck.checked
    property alias cfg_pillHoverControls: pillHoverControlsCheck.checked
    property alias cfg_pillShowProgress: pillShowProgressCheck.checked
    property string cfg_wheelAction: "none"

    property alias cfg_popupWidth: popupWidthSpin.value
    property alias cfg_coverSize: coverSizeSpin.value
    property alias cfg_coverRadius: coverRadiusSpin.value
    property alias cfg_monochromeArt: monochromeArtCheck.checked
    property alias cfg_ambientGlow: ambientGlowCheck.checked
    property alias cfg_ambientGlowOpacity: ambientGlowOpacitySpin.value
    property alias cfg_showAlbumName: showAlbumNameCheck.checked
    property alias cfg_showExtraControls: showExtraControlsCheck.checked

    readonly property bool isDefault: cfg_pillMinWidth === 120
        && cfg_pillMaxWidth === 440
        && cfg_pillBackground === false
        && cfg_pillShowArtist === false
        && cfg_pillShowArt === true
        && cfg_pillShowEq === true
        && cfg_pillHoverControls === true
        && cfg_pillShowProgress === true
        && cfg_wheelAction === "none"
        && cfg_popupWidth === 430
        && cfg_coverSize === 284
        && cfg_coverRadius === 16
        && cfg_monochromeArt === false
        && cfg_ambientGlow === true
        && cfg_ambientGlowOpacity === 20
        && cfg_showAlbumName === true
        && cfg_showExtraControls === true

    function restoreDefaults() {
        cfg_pillMinWidth = 120;
        cfg_pillMaxWidth = 440;
        cfg_pillBackground = false;
        cfg_pillShowArtist = false;
        cfg_pillShowArt = true;
        cfg_pillShowEq = true;
        cfg_pillHoverControls = true;
        cfg_pillShowProgress = true;
        cfg_wheelAction = "none";
        cfg_popupWidth = 430;
        cfg_coverSize = 284;
        cfg_coverRadius = 16;
        cfg_monochromeArt = false;
        cfg_ambientGlow = true;
        cfg_ambientGlowOpacity = 20;
        cfg_showAlbumName = true;
        cfg_showExtraControls = true;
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
        // Top Bar Pill
        // =====================================================================
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Top Bar Pill"
        }

        QQC2.SpinBox {
            id: pillMinWidthSpin
            Kirigami.FormData.label: "Minimum width:"
            from: 80
            to: 360
            stepSize: 10
            editable: true
            textFromValue: (v) => v + " px"
            valueFromText: (t) => parseInt(t) || 120
        }

        QQC2.SpinBox {
            id: pillMaxWidthSpin
            Kirigami.FormData.label: "Maximum width:"
            from: 240
            to: 640
            stepSize: 10
            editable: true
            textFromValue: (v) => v + " px"
            valueFromText: (t) => parseInt(t) || 440
        }

        QQC2.ComboBox {
            id: wheelActionCombo
            Kirigami.FormData.label: "Scroll wheel on pill:"
            model: [
                { value: "none", text: "Do nothing" },
                { value: "track", text: "Next / Previous track" },
                { value: "volume", text: "Adjust player volume" }
            ]
            textRole: "text"
            currentIndex: {
                for (let i = 0; i < model.length; ++i) {
                    if (model[i].value === configPage.cfg_wheelAction) return i;
                }
                return 0;
            }
            onActivated: configPage.cfg_wheelAction = model[currentIndex].value
        }

        QQC2.CheckBox {
            id: pillShowArtistCheck
            Kirigami.FormData.label: "Display:"
            text: "Show artist next to track title"
        }

        QQC2.CheckBox {
            id: pillBackgroundCheck
            text: "Show capsule background on top bar"
        }

        QQC2.CheckBox {
            id: pillShowArtCheck
            text: "Show mini album cover"
        }

        QQC2.CheckBox {
            id: pillShowEqCheck
            text: "Show animated equalizer bars"
        }

        QQC2.CheckBox {
            id: pillHoverControlsCheck
            text: "Reveal playback controls on hover"
        }

        QQC2.CheckBox {
            id: pillShowProgressCheck
            text: "Show hairline progress bar"
        }

        // =====================================================================
        // Popup Player
        // =====================================================================
        Kirigami.Separator {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: "Popup Player"
        }

        QQC2.SpinBox {
            id: popupWidthSpin
            Kirigami.FormData.label: "Popup width:"
            from: 340
            to: 560
            stepSize: 10
            editable: true
            textFromValue: (v) => v + " px"
            valueFromText: (t) => parseInt(t) || 430
        }

        QQC2.SpinBox {
            id: coverSizeSpin
            Kirigami.FormData.label: "Album cover size:"
            from: 160
            to: 380
            stepSize: 8
            editable: true
            textFromValue: (v) => v + " px"
            valueFromText: (t) => parseInt(t) || 284
        }

        QQC2.SpinBox {
            id: coverRadiusSpin
            Kirigami.FormData.label: "Cover corner radius:"
            from: 0
            to: 32
            stepSize: 2
            editable: true
            textFromValue: (v) => v + " px"
            valueFromText: (t) => parseInt(t) || 16
        }

        QQC2.CheckBox {
            id: monochromeArtCheck
            Kirigami.FormData.label: "Appearance:"
            text: "Monochrome (grayscale) album art"
        }

        QQC2.CheckBox {
            id: ambientGlowCheck
            text: "Subtle ambient glow behind album art"
        }

        QQC2.SpinBox {
            id: ambientGlowOpacitySpin
            Kirigami.FormData.label: "Glow intensity:"
            enabled: ambientGlowCheck.checked
            from: 0
            to: 60
            stepSize: 5
            editable: true
            textFromValue: (v) => v + " %"
            valueFromText: (t) => parseInt(t) || 20
        }

        QQC2.CheckBox {
            id: showAlbumNameCheck
            Kirigami.FormData.label: "Metadata & controls:"
            text: "Show album name beside artist"
        }

        QQC2.CheckBox {
            id: showExtraControlsCheck
            text: "Show Shuffle & Repeat buttons"
        }
    }
}
