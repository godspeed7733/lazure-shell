import QtQuick

Glass {
    id: p
    property string icon
    property string title
    property string subtitle
    property bool active: false
    property bool expandable: false
    property color tint: Theme.accent
    signal clicked
    signal rightClicked

    radius: height / 2
    pressed: ma.pressed
    hovered: ma.containsMouse

    Rectangle {
        id: dot
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 36; height: 36; radius: 18
        color: p.active ? "white" : Theme.glassOff
        Behavior on color { ColorAnimation { duration: Theme.dur(220); easing.type: Easing.OutCubic } }
        scale: ma.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Theme.ease(Easing.OutBack) } }
        Icon {
            anchors.centerIn: parent
            name: p.icon; size: 17
            color: p.active ? p.tint : Theme.glassFg
            Behavior on color { ColorAnimation { duration: Theme.dur(220); easing.type: Easing.OutCubic } }
        }
    }
    Column {
        anchors.left: dot.right; anchors.leftMargin: 10
        anchors.right: parent.right; anchors.rightMargin: p.expandable ? 26 : 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        Text {
            width: parent.width; elide: Text.ElideRight
            text: p.title; color: Theme.glassFg
            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
        }
        Text {
            width: parent.width; elide: Text.ElideRight
            visible: p.subtitle !== ""
            text: p.subtitle; color: Theme.glassFg2
            font.family: Theme.font; font.pixelSize: Theme.tSubhead
        }
    }
    Icon {
        visible: p.expandable
        opacity: p.hoverAmt
        anchors.right: parent.right; anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        name: "chevron"; size: 11; color: Theme.glassFg2
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) p.rightClicked()
            else if (p.expandable && mouse.x > dot.x + dot.width + 6) p.rightClicked()
            else p.clicked()
        }
    }
}
