import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: page

    property alias cfg_backendPath: backendPath.text
    property alias cfg_activePollSeconds: activePoll.value
    property alias cfg_idlePollSeconds: idlePoll.value
    property alias cfg_notifyOnChange: notify.checked

    property string cfg_backendPathDefault
    property int cfg_activePollSecondsDefault
    property int cfg_idlePollSecondsDefault
    property bool cfg_notifyOnChangeDefault

    Kirigami.FormLayout {
        QQC2.CheckBox {
            id: notify
            Kirigami.FormData.label: i18n("Notifications:")
            text: i18n("When the connection comes up, goes down or fails")
        }

        Item { Kirigami.FormData.isSection: true }

        QQC2.SpinBox {
            id: activePoll
            Kirigami.FormData.label: i18n("Check every (connected):")
            from: 1
            to: 30
            textFromValue: (value) => i18np("%1 second", "%1 seconds", value)
        }
        QQC2.SpinBox {
            id: idlePoll
            Kirigami.FormData.label: i18n("Check every (disconnected):")
            from: 2
            to: 120
            textFromValue: (value) => i18np("%1 second", "%1 seconds", value)
        }

        Item { Kirigami.FormData.isSection: true }

        QQC2.TextField {
            id: backendPath
            Kirigami.FormData.label: i18n("Backend:")
            Layout.preferredWidth: Kirigami.Units.gridUnit * 20
            placeholderText: "~/.local/bin/ovpngate-ctl"
        }
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font: Kirigami.Theme.smallFont
            opacity: 0.7
            text: i18n("Leave empty to use ovpngate-ctl from ~/.local/bin or your PATH. OpenVPN is started with pkexec, so a system authorization dialog appears when you connect.")
        }
    }
}
