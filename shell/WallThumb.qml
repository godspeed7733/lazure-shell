import QtQuick
import QtQuick.Effects

Item {
    id: t
    property string source: ""
    property bool selected: false
    property real radius: 12
    signal clicked
    signal rightClicked

    scale: ma.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: 100 } }

    Rectangle { id: msk; anchors.fill: parent; radius: t.radius; visible: false; layer.enabled: true }
    Rectangle { anchors.fill: parent; radius: t.radius; color: Theme.off }
    Image {
        anchors.fill: parent
        source: t.source !== "" ? "file://" + t.source : ""
        sourceSize: Qt.size(Math.max(1, t.width) * 2, Math.max(1, t.height) * 2)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        layer.enabled: true
        layer.effect: MultiEffect { maskEnabled: true; maskSource: msk }
    }
    Rectangle {
        anchors.fill: parent; radius: t.radius
        color: "transparent"
        border.width: t.selected ? 3 : 1
        border.color: t.selected ? Theme.accent : Theme.stroke
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => { if (mouse.button === Qt.RightButton) t.rightClicked(); else t.clicked() }
    }
}
