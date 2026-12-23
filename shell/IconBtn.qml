import QtQuick

Item {
    id: b
    property string icon
    property real iconSize: 16
    property bool on: false
    property bool active: true
    property color fg: Theme.fg
    property string tip: ""
    signal clicked()
    width: 32; height: 32
    opacity: active ? 1 : 0.35
    Rectangle {
        anchors.fill: parent; anchors.margins: 1; radius: height / 2
        color: b.on ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                    : (ma.containsMouse && b.active ? (ma.pressed ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.18) : Theme.hover) : "transparent")
        Behavior on color { ColorAnimation { duration: 100 } }
    }
    Icon { anchors.centerIn: parent; name: b.icon; size: b.iconSize; color: b.on ? Theme.accent : b.fg; reactive: false }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: if (b.active) b.clicked() }
}
