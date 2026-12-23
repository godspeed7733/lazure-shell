import QtQuick

Item {
    id: t
    property bool checked: false
    property color onColor: Theme.accent
    signal toggled

    width: 36; height: 16

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: t.checked ? t.onColor : (Theme.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.13))
        Behavior on color { ColorAnimation { duration: 180 } }
    }
    GlassKnob {
        id: knob
        baseW: 21; height: 12; y: 2
        stretch: 4
        plainIdle: true
        active: ma.pressed
        x: (t.checked ? t.width - baseW - 2 : 2) - extra / 2
        Behavior on x { NumberAnimation { duration: 260; easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.1 } }
    }
    MouseArea {
        id: ma
        anchors.fill: parent; anchors.margins: -6
        onClicked: t.toggled()
    }
}
