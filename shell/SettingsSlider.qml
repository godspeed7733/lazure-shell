import QtQuick

Item {
    id: s
    property real from: 0
    property real to: 1
    property real value: 0
    property real step: 0
    readonly property bool pressed: ma.pressed
    signal moved(real v)

    width: 220; height: 24

    readonly property real frac: to > from ? Math.max(0, Math.min(1, (value - from) / (to - from))) : 0

    Rectangle {
        id: track
        width: parent.width; height: 5; radius: 2.5
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.track
    }
    Rectangle {
        height: 5; radius: 2.5
        anchors.verticalCenter: parent.verticalCenter
        width: knob.x + knob.width / 2
        color: Theme.accent
    }
    GlassKnob {
        id: knob
        baseW: 24; height: 16; stretch: 6
        plainIdle: true
        active: ma.pressed
        anchors.verticalCenter: parent.verticalCenter
        x: s.frac * (s.width - baseW) - extra / 2
        Behavior on x { enabled: !ma.pressed; NumberAnimation { duration: 100 } }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        function setFrom(mx) {
            const f = Math.max(0, Math.min(1, (mx - knob.baseW / 2) / (s.width - knob.baseW)))
            let v = s.from + f * (s.to - s.from)
            if (s.step > 0) v = Math.round(v / s.step) * s.step
            s.moved(Math.max(s.from, Math.min(s.to, v)))
        }
        onPressed: mouse => setFrom(mouse.x)
        onPositionChanged: mouse => { if (pressed) setFrom(mouse.x) }
    }
}
