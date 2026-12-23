import QtQuick

Item {
    id: h
    property string icon
    property color iconColor: Theme.gray
    property string title
    property string text
    property bool last: true
    default property alias slotContent: slot.data
    width: parent ? parent.width : 400
    height: Math.max(56, c.implicitHeight + 24)
    SettingsBadge { id: b; x: 12; anchors.verticalCenter: parent.verticalCenter; size: 36; name: h.icon; color: h.iconColor }
    Column {
        id: c
        anchors.left: b.right; anchors.leftMargin: 12
        anchors.right: slot.left; anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Text { text: h.title; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold }
        Text { width: parent.width; wrapMode: Text.WordWrap; text: h.text; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead }
    }
    Row { id: slot; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 8 }
    Rectangle { visible: !h.last; x: 10; y: parent.height - 1; width: parent.width - 20; height: 1; color: Theme.sep }
}
