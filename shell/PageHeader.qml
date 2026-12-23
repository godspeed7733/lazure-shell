import QtQuick

Item {
    id: h
    property string title
    property bool checked: false
    signal back
    signal toggled

    width: parent ? parent.width : 300
    height: 52

    Item {
        id: backBtn
        x: 0; width: 32; height: 32
        anchors.verticalCenter: parent.verticalCenter
        Rectangle {
            anchors.fill: parent; radius: 16
            color: Theme.hover
            opacity: backMa.containsMouse ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
        Icon { anchors.centerIn: parent; name: "back"; size: 13; color: Theme.fg }
        MouseArea {
            id: backMa
            anchors.fill: parent
            hoverEnabled: true
            onClicked: h.back()
        }
    }
    Text {
        anchors.left: backBtn.right; anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: h.title; color: Theme.fg
        font.family: Theme.font; font.pixelSize: 16; font.weight: Font.Bold
    }
    Toggle {
        anchors.right: parent.right; anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        checked: h.checked
        onToggled: h.toggled()
    }
}
