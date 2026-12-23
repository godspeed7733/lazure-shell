import QtQuick

Item {
    id: t
    property string icon
    property string label
    property bool active: false
    property color tint: Theme.accent
    signal clicked

    readonly property real d: Math.min(width, height)

    Glass {
        id: outer
        width: t.d; height: t.d
        anchors.centerIn: parent
        radius: t.d / 2
        pressed: ma.pressed
        hovered: ma.containsMouse

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            antialiasing: true
            opacity: t.active ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.dur(160); easing.type: Easing.OutCubic } }
            color: "white"
        }
        Icon {
            anchors.centerIn: parent
            size: Math.round(t.d * 0.36)
            name: t.icon
            reactive: true
            color: t.active ? t.tint : Theme.glassFg
            Behavior on color { ColorAnimation { duration: Theme.dur(160) } }
        }
    }

    MouseArea {
        id: ma
        anchors.centerIn: parent
        width: t.d; height: t.d
        hoverEnabled: true
        onClicked: t.clicked()
    }
}
