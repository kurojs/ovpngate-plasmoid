import QtQuick

// Country flag from the bundled SVG set (contents/flags, circle-flags, MIT).
// Unknown codes show the neutral "xx" flag.
Item {
    id: flag

    property string cc: ""
    property real size: 16

    implicitWidth: size
    implicitHeight: size

    readonly property string code: /^[A-Za-z]{2}$/.test(cc) ? cc.toLowerCase() : "xx"
    property bool fallback: false
    onCodeChanged: fallback = false

    Image {
        anchors.fill: parent
        sourceSize.width: Math.ceil(flag.size * 2)
        sourceSize.height: Math.ceil(flag.size * 2)
        fillMode: Image.PreserveAspectFit
        smooth: true
        asynchronous: true
        source: Qt.resolvedUrl("../flags/" + (flag.fallback ? "xx" : flag.code) + ".svg")
        onStatusChanged: if (status === Image.Error) flag.fallback = true
    }
}
