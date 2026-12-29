import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as Dialogs
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: configPage

    property alias cfg_icon: iconField.text
    property string cfg_viewMode: "grid"

    Dialogs.FileDialog {
        id: iconFileDialog
        title: "Choose Launcher Icon"
        nameFilters: ["Images (*.png *.svg *.svgz *.jpg *.jpeg *.webp)", "All files (*)"]
        onAccepted: {
            const path = selectedFile.toString().replace(/^file:\/\//, "");
            if (path.length > 0) {
                iconField.text = path;
            }
        }
    }

    Kirigami.FormLayout {
        RowLayout {
            Kirigami.FormData.label: "Launcher Icon:"
            spacing: 10

            Kirigami.Icon {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                source: iconField.text || "start-here-kde-symbolic"
                smooth: true
                roundToIconSize: false
            }

            QQC2.TextField {
                id: iconField
                Layout.preferredWidth: 260
                placeholderText: "Icon name or image path..."
            }

            QQC2.Button {
                text: "Browse..."
                icon.name: "document-open"
                onClicked: iconFileDialog.open()
            }

            QQC2.Button {
                text: "Default"
                icon.name: "edit-undo"
                onClicked: {
                    const localIcon = StandardPaths.locate(StandardPaths.GenericDataLocation, "monochrome-plasma/launcher-icon.png");
                    iconField.text = localIcon ? localIcon.toString().replace(/^file:\/\//, "") : "";
                }
            }
        }

        QQC2.ComboBox {
            Kirigami.FormData.label: "Default App View:"
            model: [
                { value: "grid", text: "Grid (Large Icons)" },
                { value: "list", text: "List (Detailed)" }
            ]
            textRole: "text"
            currentIndex: configPage.cfg_viewMode === "list" ? 1 : 0
            onActivated: configPage.cfg_viewMode = model[currentIndex].value
        }
    }
}
