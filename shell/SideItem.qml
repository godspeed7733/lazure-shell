import QtQuick

Item {
    id: si
    property string icon
    property string label
    property bool active: false
    property string count: ""
    property color iconColor: Theme.accent
    signal clicked()
    width: parent ? parent.width : 180
    height: 30
    Rectangle {
        anchors.fill: parent; radius: 8
        color: si.active ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)) : (sma.containsMouse ? Theme.hover : "transparent")
    }
    Icon { x: 9; anchors.verticalCenter: parent.verticalCenter; name: si.icon; size: 15; color: si.iconColor; reactive: false }
    Text {
        x: 34; anchors.verticalCenter: parent.verticalCenter
        width: parent.width - 34 - (cnt.visible ? cnt.implicitWidth + 16 : 8)
        text: si.label; elide: Text.ElideRight
        color: Theme.fg
        font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: si.active ? Font.DemiBold : Font.Normal
    }
    Text {
        id: cnt
        visible: si.count !== ""
        anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
        text: si.count; color: Theme.fg2
        font.family: Theme.font; font.pixelSize: Theme.tCallout
    }
    MouseArea { id: sma; anchors.fill: parent; hoverEnabled: true; onClicked: si.clicked() }
}
