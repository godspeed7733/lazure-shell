import QtQuick

Item {
    id: t
    property bool checked: false
    property color onColor: Theme.green
    signal toggled

    width: 58; height: 32

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: t.checked ? t.onColor : Theme.off
        Behavior on color { ColorAnimation { duration: 180 } }
    }
    GlassKnob {
        id: knob
        baseW: 38; height: 28; y: 2
        stretch: 8
        active: ma.pressed
        x: (t.checked ? t.width - baseW - 2 : 2) - extra / 2
        Behavior on x { NumberAnimation { duration: 260; easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.1 } }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        onClicked: t.toggled()
    }
}
