import QtQuick

Item {
    id: b
    property string text: ""
    property string icon: ""
    property real iconSize: 15
    property color fg: Theme.fg
    property color tintColor: Theme.accent
    property bool tintOn: false
    property real fontSize: 13
    signal clicked()
    implicitHeight: 32
    implicitWidth: (b.icon !== "" ? b.iconSize : 0) + (b.text !== "" ? lbl.implicitWidth : 0)
                   + (b.icon !== "" && b.text !== "" ? 6 : 0) + 24
    Glass {
        anchors.fill: parent; radius: height / 2
        hovered: m.containsMouse; pressed: m.pressed
    }
    Rectangle {
        anchors.fill: parent; radius: height / 2
        color: b.tintColor
        opacity: b.tintOn ? 0.9 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
    }
    Row {
        anchors.centerIn: parent
        spacing: 6
        Icon { visible: b.icon !== ""; anchors.verticalCenter: parent.verticalCenter; name: b.icon; size: b.iconSize; color: b.tintOn ? "white" : b.fg }
        Text {
            id: lbl
            visible: b.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: b.text
            color: b.tintOn ? "white" : b.fg
            font.family: Theme.font; font.pixelSize: b.fontSize; font.weight: Font.Medium
        }
    }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; onClicked: b.clicked() }
}
