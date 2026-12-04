import QtQuick

// Equalizer-style bars driven by traffic. Flat and still when not animated.
Item {
    id: bars

    property color color: "#86EFAC"
    property int columns: 10
    property real barWidth: 3
    property real barSpacing: 2
    property real barHeight: 16
    property real minHeight: 2
    property real level: 0.0       // 0..1 traffic intensity
    property bool animated: false
    property int intervalMs: 60
    property real phase: 0

    implicitWidth: columns * (barWidth + barSpacing) - barSpacing
    implicitHeight: barHeight
    width: implicitWidth
    height: implicitHeight

    Behavior on level {
        NumberAnimation { duration: 700; easing.type: Easing.OutCubic }
    }

    // 0..1 amplitude of bar i: a gentle "breathing" floor plus the traffic level.
    function amp(i) {
        if (!animated) {
            return 0
        }
        const a = 0.5 + 0.5 * Math.sin(phase * 3 + i * 0.9)
        const b = 0.5 + 0.5 * Math.sin(phase * 5.3 + i * 1.7)
        return (0.18 + 0.82 * level) * (0.55 * a + 0.45 * b)
    }

    Timer {
        interval: bars.intervalMs
        repeat: true
        running: bars.visible && bars.animated
        onTriggered: bars.phase += 0.12
    }

    Repeater {
        model: bars.columns
        Rectangle {
            required property int index
            x: index * (bars.barWidth + bars.barSpacing)
            width: bars.barWidth
            height: bars.minHeight + (bars.barHeight - bars.minHeight) * bars.amp(index)
            y: (bars.height - height) / 2
            radius: width / 2
            color: bars.color
            opacity: bars.animated ? 0.35 + 0.65 * bars.amp(index) : 0.4
        }
    }
}
