import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.iconthemes as KIconThemes

KCM.SimpleKCM {
    id: page

    property string cfg_iconMode
    property alias cfg_iconName: iconField.text
    property alias cfg_iconSize: iconSize.value
    property string cfg_countryDisplay
    property alias cfg_showStateText: showState.checked
    property alias cfg_showTunnelIpInPanel: showIp.checked
    property alias cfg_showTrafficInPanel: showTraffic.checked
    property alias cfg_showUploadInPanel: showUpload.checked
    property alias cfg_showFlagsInPopup: popupFlags.checked

    property string cfg_iconModeDefault
    property string cfg_iconNameDefault
    property int cfg_iconSizeDefault
    property string cfg_countryDisplayDefault
    property bool cfg_showStateTextDefault
    property bool cfg_showTunnelIpInPanelDefault
    property bool cfg_showTrafficInPanelDefault
    property bool cfg_showUploadInPanelDefault
    property bool cfg_showFlagsInPopupDefault

    readonly property var iconModeModel: [
        { value: "auto", text: i18n("Only when no flag is shown") },
        { value: "always", text: i18n("Always") },
        { value: "never", text: i18n("Never") }
    ]
    readonly property var countryModel: [
        { value: "flag", text: i18n("Flag") },
        { value: "flagCode", text: i18n("Flag and code (JP)") },
        { value: "code", text: i18n("Code (JP)") },
        { value: "name", text: i18n("Name (Japan)") },
        { value: "none", text: i18n("Nothing") }
    ]

    property QtObject iconDialog: KIconThemes.IconDialog {
        title: i18n("Choose an icon")
        onIconNameChanged: if (iconName) iconField.text = iconName
    }

    Kirigami.FormLayout {
        // ---- icon
        QQC2.ComboBox {
            id: iconModeBox
            Kirigami.FormData.label: i18n("Icon:")
            textRole: "text"
            valueRole: "value"
            model: page.iconModeModel
            currentIndex: Math.max(0, page.iconModeModel.findIndex(m => m.value === page.cfg_iconMode))
            onActivated: page.cfg_iconMode = currentValue
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Icon to use:")
            enabled: page.cfg_iconMode !== "never"

            QQC2.TextField {
                id: iconField
                Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                placeholderText: "network-vpn-symbolic"
            }
            QQC2.Button {
                icon.name: "document-open"
                text: i18n("Choose…")
                onClicked: page.iconDialog.open()
            }
            QQC2.ToolButton {
                icon.name: "edit-reset"
                display: QQC2.AbstractButton.IconOnly
                text: i18n("Reset to default")
                enabled: iconField.text !== ""
                onClicked: iconField.text = ""
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered
            }
        }
        QQC2.Label {
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            wrapMode: Text.WordWrap
            font: Kirigami.Theme.smallFont
            opacity: 0.7
            text: i18n("An icon name from your icon theme, or the full path of an SVG or PNG file. To change its color in Appearance, use a single-color icon (names ending in -symbolic work best).")
        }

        QQC2.SpinBox {
            id: iconSize
            Kirigami.FormData.label: i18n("Icon and flag size:")
            from: 8
            to: 64
            textFromValue: (value) => i18n("%1 px", value)
        }

        Item { Kirigami.FormData.isSection: true }

        // ---- country
        QQC2.ComboBox {
            id: countryBox
            Kirigami.FormData.label: i18n("Country:")
            textRole: "text"
            valueRole: "value"
            model: page.countryModel
            currentIndex: Math.max(0, page.countryModel.findIndex(m => m.value === page.cfg_countryDisplay))
            onActivated: page.cfg_countryDisplay = currentValue
        }

        QQC2.CheckBox {
            id: popupFlags
            text: i18n("Show flags in the server list")
        }

        Item { Kirigami.FormData.isSection: true }

        // ---- texts
        QQC2.CheckBox {
            id: showState
            Kirigami.FormData.label: i18n("Text:")
            text: i18n("Show the state (VPN off, Connecting, …)")
        }
        QQC2.CheckBox {
            id: showIp
            text: i18n("Show the tunnel IP address while connected")
        }
        QQC2.CheckBox {
            id: showTraffic
            text: i18n("Show the download speed while connected")
        }
        QQC2.CheckBox {
            id: showUpload
            enabled: showTraffic.checked
            text: i18n("Also show the upload speed")
        }
    }
}
