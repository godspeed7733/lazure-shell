import QtQuick

Item {
    id: f
    property string text
    signal clicked

    width: parent ? parent.width : 300
    height: 40

    Rectangle {
        anchors.fill: parent; anchors.margins: 1
        radius: 14
        color: ma.containsMouse ? Theme.hover : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }
    }
    Text {
        x: 12
        anchors.verticalCenter: parent.verticalCenter
        text: f.text; color: Theme.fg
        font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        onClicked: f.clicked()
    }
}
