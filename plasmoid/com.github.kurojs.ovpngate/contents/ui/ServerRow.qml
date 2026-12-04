import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami
import "../code/logic.js" as Logic

// One relay in the popup: flag, country, host, ping / speed / users, star and connect.
PlasmaComponents.ItemDelegate {
    id: row

    required property var server
    property bool isActive: false       // this relay is the current connection
    property bool canConnect: true
    property bool showFlag: true
    property color goodColor: "#86EFAC"
    property color warnColor: "#FCD34D"

    signal connectClicked()
    signal disconnectClicked()
    signal favClicked()

    readonly property bool offline: server.offline === true
    readonly property string stats: offline
        ? i18n("offline")
        : "<font color='" + Logic.pingColor(server.ping, goodColor, warnColor) + "'>" + server.ping + "ms</font>  "
          + "<font color='" + goodColor + "'>" + server.speed + " Mbps</font>  "
          + "<font color='" + warnColor + "'>" + i18np("%1 user", "%1 users", server.sessions) + "</font>"

    hoverEnabled: true
    highlighted: isActive

    PlasmaComponents.ToolTip.visible: hovered && tipText !== ""
    PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
    readonly property string tipText: [server.alias, server.ip, server.operator, server.message]
        .filter(t => t).join("\n")
    PlasmaComponents.ToolTip.text: tipText

    contentItem: RowLayout {
        spacing: Kirigami.Units.smallSpacing
        opacity: row.offline ? 0.5 : 1

        Flag {
            visible: row.showFlag
            cc: row.server.cc
            size: Kirigami.Units.iconSizes.smallMedium
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            Layout.fillWidth: true
            // Only the width left beside the buttons, so long lines elide.
            Layout.preferredWidth: 1
            spacing: 0

            PlasmaComponents.Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: row.server.country + "  ·  " + (row.server.alias || row.server.host)
                font.bold: row.isActive
                elide: Text.ElideRight
            }
            PlasmaComponents.Label {
                textFormat: Text.RichText
                Layout.fillWidth: true
                text: row.stats
                font: Kirigami.Theme.smallFont
                elide: Text.ElideRight
            }
        }

        PlasmaComponents.ToolButton {
            icon.name: row.server.fav ? "starred-symbolic" : "non-starred-symbolic"
            display: PlasmaComponents.AbstractButton.IconOnly
            text: row.server.fav ? i18n("Remove from favorites") : i18n("Add to favorites")
            onClicked: row.favClicked()
            PlasmaComponents.ToolTip.text: text
            PlasmaComponents.ToolTip.visible: hovered
        }

        PlasmaComponents.ToolButton {
            visible: !row.offline
            enabled: row.isActive || row.canConnect
            icon.name: row.isActive ? "network-disconnect" : "network-connect"
            display: PlasmaComponents.AbstractButton.IconOnly
            text: row.isActive ? i18n("Disconnect") : i18n("Connect")
            onClicked: row.isActive ? row.disconnectClicked() : row.connectClicked()
            PlasmaComponents.ToolTip.text: text
            PlasmaComponents.ToolTip.visible: hovered
        }
    }
}
