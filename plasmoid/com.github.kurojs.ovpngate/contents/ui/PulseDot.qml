import QtQuick

// A soft pulsing indicator light.
Item {
    id: pulse

    property color color: "#FCA5A5"
    property real size: 8

    implicitWidth: size * 1.8
    implicitHeight: size * 1.8

    Rectangle {
        id: halo
        anchors.centerIn: parent
        width: pulse.size * 1.8
        height: width
        radius: width / 2
        color: pulse.color
        opacity: 0.25
    }
    Rectangle {
        id: core
        anchors.centerIn: parent
        width: pulse.size
        height: width
        radius: width / 2
        color: pulse.color
    }

    SequentialAnimation {
        running: pulse.visible
        loops: Animation.Infinite
        ParallelAnimation {
            NumberAnimation { target: halo; property: "scale"; from: 0.6; to: 1.0; duration: 900; easing.type: Easing.OutQuad }
            NumberAnimation { target: halo; property: "opacity"; from: 0.5; to: 0.0; duration: 900 }
            NumberAnimation { target: core; property: "opacity"; from: 0.6; to: 1.0; duration: 900 }
        }
        PauseAnimation { duration: 250 }
    }
}
