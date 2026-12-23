import QtQuick

Item {
    id: s
    property real hue: 0
    property real sat: 0.9
    property real val: 1.0
    readonly property color color: Qt.hsva(s.hue, s.sat, s.val, 1)
    signal moved(real h)

    width: 220; height: 30

    Rectangle {
        width: parent.width; height: 10; radius: 5
        anchors.verticalCenter: parent.verticalCenter
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.000; color: Qt.hsva(0.000, s.sat, s.val, 1) }
            GradientStop { position: 0.167; color: Qt.hsva(0.167, s.sat, s.val, 1) }
            GradientStop { position: 0.333; color: Qt.hsva(0.333, s.sat, s.val, 1) }
            GradientStop { position: 0.500; color: Qt.hsva(0.500, s.sat, s.val, 1) }
            GradientStop { position: 0.667; color: Qt.hsva(0.667, s.sat, s.val, 1) }
            GradientStop { position: 0.833; color: Qt.hsva(0.833, s.sat, s.val, 1) }
            GradientStop { position: 1.000; color: Qt.hsva(1.000, s.sat, s.val, 1) }
        }
        border.width: 1
        border.color: Qt.rgba(0, 0, 0, 0.18)
    }
    Rectangle {
        id: knob
        width: 22; height: 22; radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: s.hue * (s.width - width)
        color: s.color
        border.width: 3
        border.color: "white"
        scale: ma.pressed ? 1.12 : 1
        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
        Behavior on x { enabled: !ma.pressed; NumberAnimation { duration: 100 } }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        function setFrom(mx) {
            s.moved(Math.max(0, Math.min(1, (mx - knob.width / 2) / (s.width - knob.width))))
        }
        onPressed: mouse => setFrom(mouse.x)
        onPositionChanged: mouse => { if (pressed) setFrom(mouse.x) }
    }
}
