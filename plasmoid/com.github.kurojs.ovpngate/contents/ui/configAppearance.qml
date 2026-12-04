import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.kquickcontrols as KQuickControls
import "../code/style.js" as Style

KCM.SimpleKCM {
    id: page

    property alias cfg_showBackground: showBackground.checked
    property alias cfg_backgroundOpacity: bgOpacity.value
    property alias cfg_cornerRadius: radius.value
    property alias cfg_backgroundMargin: bgMargin.value
    property alias cfg_animateInPanel: animate.checked
    property string cfg_fontFamily
    property alias cfg_fontSize: fontSize.value
    property alias cfg_secondaryFontSize: subFontSize.value
    property alias cfg_fontBold: fontBold.checked
    property string cfg_style

    property bool cfg_showBackgroundDefault
    property int cfg_backgroundOpacityDefault
    property int cfg_cornerRadiusDefault
    property int cfg_backgroundMarginDefault
    property bool cfg_animateInPanelDefault
    property string cfg_fontFamilyDefault
    property int cfg_fontSizeDefault
    property int cfg_secondaryFontSizeDefault
    property bool cfg_fontBoldDefault
    property string cfg_styleDefault

    // The state being edited. "Connecting" also covers authorizing and disconnecting.
    property string editState: "connected"

    readonly property var styleObj: Style.parse(cfg_style)

    readonly property var stateModel: [
        { value: "disconnected", text: i18n("Disconnected") },
        { value: "connecting", text: i18n("Connecting") },
        { value: "connected", text: i18n("Connected") },
        { value: "error", text: i18n("Error") }
    ]
    readonly property var animationModel: [
        { value: "none", text: i18n("None") },
        { value: "sweep", text: i18n("Sweep") },
        { value: "bars", text: i18n("Bars (follow traffic)") },
        { value: "pulse", text: i18n("Pulsing dot") }
    ]

    function val(name) {
        return Style.field(styleObj, editState, name)
    }
    function setVal(name, value) {
        cfg_style = Style.withField(cfg_style, editState, name, value)
    }
    function defaultColor(name) {
        const pal = Style.PALETTE[editState]
        switch (name) {
        case "bg":
        case "anim": return pal
        case "text": return editState === "disconnected" ? Kirigami.Theme.disabledTextColor : pal
        case "sub": return Kirigami.Theme.disabledTextColor
        default: return Kirigami.Theme.textColor   // icon
        }
    }
    readonly property string defaultLabel: {
        switch (editState) {
        case "connecting": return i18n("Connecting")
        case "error": return i18n("VPN error")
        case "disconnected": return i18n("VPN off")
        default: return i18n("(none)")
        }
    }
    readonly property var fontFamilies: [i18n("System default")].concat(
        typeof Qt.fontFamilies === "function" ? Qt.fontFamilies() : [])

    Kirigami.FormLayout {
        // ---- background
        QQC2.CheckBox {
            id: showBackground
            Kirigami.FormData.label: i18n("Panel background:")
            text: i18n("Show a colored background (uncheck for a minimal look)")
        }
        RowLayout {
            Kirigami.FormData.label: i18n("Background strength:")
            enabled: showBackground.checked
            QQC2.Slider {
                id: bgOpacity
                from: 0
                to: 100
                stepSize: 1
                Layout.preferredWidth: Kirigami.Units.gridUnit * 10
            }
            QQC2.Label { text: bgOpacity.value + " %" }
        }
        QQC2.SpinBox {
            id: bgMargin
            Kirigami.FormData.label: i18n("Gap above and below:")
            enabled: showBackground.checked
            from: 0
            to: 16
            textFromValue: (value) => value === 0 ? i18n("None (full height)") : i18n("%1 px", value)
        }
        QQC2.SpinBox {
            id: radius
            Kirigami.FormData.label: i18n("Corner radius:")
            enabled: showBackground.checked
            from: 0
            to: 24
        }

        Item { Kirigami.FormData.isSection: true }

        // ---- fonts
        QQC2.ComboBox {
            id: fontBox
            Kirigami.FormData.label: i18n("Font:")
            Layout.preferredWidth: Kirigami.Units.gridUnit * 14
            model: page.fontFamilies
            currentIndex: Math.max(0, page.fontFamilies.indexOf(page.cfg_fontFamily))
            onActivated: index => page.cfg_fontFamily = index === 0 ? "" : page.fontFamilies[index]
        }
        QQC2.SpinBox {
            id: fontSize
            Kirigami.FormData.label: i18n("Text size:")
            from: 0
            to: 48
            textFromValue: (value) => value === 0 ? i18n("System default") : i18n("%1 pt", value)
        }
        QQC2.SpinBox {
            id: subFontSize
            Kirigami.FormData.label: i18n("Secondary text size:")
            from: 0
            to: 48
            textFromValue: (value) => value === 0 ? i18n("Same as text") : i18n("%1 pt", value)
        }
        QQC2.CheckBox {
            id: fontBold
            text: i18n("Bold")
        }
        QQC2.Label {
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            wrapMode: Text.WordWrap
            font: Kirigami.Theme.smallFont
            opacity: 0.7
            text: i18n("Fonts apply to the text in the panel. The popup follows your system font. Secondary text is the tunnel IP and the speeds.")
        }

        Item { Kirigami.FormData.isSection: true }

        // ---- animations
        QQC2.CheckBox {
            id: animate
            Kirigami.FormData.label: i18n("Animations:")
            text: i18n("Enable panel animations")
        }

        Item { Kirigami.FormData.isSection: true; Kirigami.FormData.label: i18n("Per state") }

        QQC2.ComboBox {
            id: stateBox
            Kirigami.FormData.label: i18n("State:")
            textRole: "text"
            valueRole: "value"
            model: page.stateModel
            currentIndex: Math.max(0, page.stateModel.findIndex(m => m.value === page.editState))
            onActivated: page.editState = currentValue
        }
        QQC2.Label {
            visible: page.editState === "connecting"
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 24
            wrapMode: Text.WordWrap
            font: Kirigami.Theme.smallFont
            opacity: 0.7
            text: i18n("Also used while waiting for authorization and while disconnecting.")
        }

        QQC2.TextField {
            Kirigami.FormData.label: i18n("Text:")
            Layout.preferredWidth: Kirigami.Units.gridUnit * 14
            placeholderText: page.defaultLabel
            text: page.val("label")
            onTextEdited: page.setVal("label", text)
        }

        RowLayout {
            Kirigami.FormData.label: i18n("Animation:")
            QQC2.ComboBox {
                id: animBox
                textRole: "text"
                valueRole: "value"
                model: page.animationModel
                currentIndex: Math.max(0, page.animationModel.findIndex(
                    m => m.value === Style.animation(page.styleObj, page.editState)))
                onActivated: page.setVal("animation", currentValue)
            }
            QQC2.ToolButton {
                icon.name: "edit-reset"
                display: QQC2.AbstractButton.IconOnly
                text: i18n("Reset to default")
                enabled: page.val("animation") !== ""
                onClicked: page.setVal("animation", "")
                QQC2.ToolTip.text: text
                QQC2.ToolTip.visible: hovered
            }
        }

        Repeater {
            model: [
                { key: "bg", label: i18n("Background:") },
                { key: "text", label: i18n("Text color:") },
                { key: "sub", label: i18n("Secondary text color:") },
                { key: "icon", label: i18n("Icon color:") },
                { key: "anim", label: i18n("Animation color:") }
            ]

            RowLayout {
                id: colorRow
                required property var modelData
                readonly property string current: page.val(modelData.key)

                Kirigami.FormData.label: modelData.label

                KQuickControls.ColorButton {
                    id: swatch
                    dialogTitle: colorRow.modelData.label
                    showAlphaChannel: false
                    onAccepted: picked => page.setVal(colorRow.modelData.key, picked.toString())
                }
                // The dialog assigns the color itself, which would break a plain
                // binding, so keep the swatch in sync with a Binding.
                Binding {
                    target: swatch
                    property: "color"
                    value: colorRow.current !== "" ? colorRow.current : page.defaultColor(colorRow.modelData.key)
                    restoreMode: Binding.RestoreNone
                }

                QQC2.ToolButton {
                    icon.name: "edit-reset"
                    display: QQC2.AbstractButton.IconOnly
                    text: i18n("Reset to default")
                    enabled: colorRow.current !== ""
                    onClicked: page.setVal(colorRow.modelData.key, "")
                    QQC2.ToolTip.text: text
                    QQC2.ToolTip.visible: hovered
                }
            }
        }
    }
}
