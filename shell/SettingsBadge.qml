import QtQuick

Item {
    id: b
    property string name
    property color color: Theme.gray
    property color topColor: Qt.lighter(b.color, 1.16)
    property real size: 20
    width: size; height: size

    Rectangle { y: size * 0.04; width: parent.width; height: parent.height; radius: size * 0.27; color: Qt.rgba(0, 0, 0, Theme.dark ? 0.30 : 0.16) }
    Rectangle {
        anchors.fill: parent
        radius: b.size * 0.27
        gradient: Gradient {
            GradientStop { position: 0; color: b.topColor }
            GradientStop { position: 1; color: b.color }
        }
        border.width: 0.5; border.color: Qt.rgba(1, 1, 1, Theme.dark ? 0.16 : 0.10)
    }
    Icon { anchors.centerIn: parent; name: b.name; size: b.size * 0.70; color: "white"; reactive: false }
}
