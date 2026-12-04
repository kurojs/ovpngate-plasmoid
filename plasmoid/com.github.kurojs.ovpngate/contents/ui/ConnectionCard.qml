import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import "../code/logic.js" as Logic

// The current connection at the top of the popup: where to, state, speed, and a
// button to disconnect or cancel. Animated: a sweep while connecting, traffic bars once up.
Rectangle {
    id: card

    property color tint: "#9C9CD4"
    property string cc: ""
    property bool showFlag: true
    property string iconName: "network-vpn"
    property string title: ""
    property string subtitle: ""
    property string statusText: ""
    property string uptimeText: ""
    property bool connected: false
    property bool busy: false
    property bool canStop: true
    property string stopText: i18n("Disconnect")
    property real rateIn: 0
    property real rateOut: 0
    property real totalIn: 0
    property real totalOut: 0
    property real level: 0

    signal stopClicked()

    implicitHeight: layout.implicitHeight + Kirigami.Units.largeSpacing * 2
    radius: 6
    color: Qt.rgba(tint.r, tint.g, tint.b, 0.10)
    border.width: 1
    border.color: Qt.rgba(tint.r, tint.g, tint.b, 0.35)

    ColumnLayout {
        id: layout
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            Item {
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium

                readonly property bool flagShown: card.showFlag && card.cc !== ""
                Flag {
                    anchors.fill: parent
                    visible: parent.flagShown
                    cc: card.cc
                    size: parent.width
                }
                Kirigami.Icon {
                    anchors.fill: parent
                    visible: !parent.flagShown
                    source: card.iconName
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: 0
                PlasmaComponents.Label {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: card.title
                    font.bold: true
                    elide: Text.ElideRight
                }
                PlasmaComponents.Label {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: card.subtitle
                    font: Kirigami.Theme.smallFont
                    opacity: 0.7
                    elide: Text.ElideRight
                }
            }

            PlasmaComponents.Button {
                visible: card.canStop
                icon.name: card.connected ? "network-disconnect" : "dialog-cancel"
                text: card.stopText
                onClicked: card.stopClicked()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            Rectangle {
                Layout.preferredWidth: Kirigami.Units.smallSpacing * 2
                Layout.preferredHeight: width
                radius: width / 2
                color: card.tint
            }
            PlasmaComponents.Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: card.statusText + (card.uptimeText ? "  ·  " + card.uptimeText : "")
                color: card.tint
                elide: Text.ElideRight
            }

            SweepBar {
                visible: card.busy
                color: card.tint
                columns: 12
            }
            LevelBars {
                visible: !card.busy
                color: card.tint
                columns: 12
                level: card.level
                animated: card.connected
            }
        }

        PlasmaComponents.Label {
            visible: card.connected
            Layout.fillWidth: true
            textFormat: Text.PlainText
            font: Kirigami.Theme.smallFont
            opacity: 0.8
            elide: Text.ElideRight
            text: "↓ " + Logic.formatRate(card.rateIn) + " (" + Logic.formatBytes(card.totalIn) + ")"
                  + "    ↑ " + Logic.formatRate(card.rateOut) + " (" + Logic.formatBytes(card.totalOut) + ")"
        }
    }
}
