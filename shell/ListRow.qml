import QtQuick

Item {
    id: r
    property string icon
    property string title
    property string subtitle
    property bool active: false
    property bool busy: false
    property bool isError: false
    property string trailing: ""
    property string trailing2: ""
    signal clicked
    signal rightClicked

    width: parent ? parent.width : 300
    height: 54

    Rectangle {
        anchors.fill: parent; anchors.margins: 1
        radius: 16
        color: ma.containsMouse ? Theme.hover : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }
    }

    Rectangle {
        id: dot
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        width: 34; height: 34; radius: 17
        color: r.active ? Theme.accent : Theme.off
        Behavior on color { ColorAnimation { duration: 150 } }
        Icon {
            anchors.centerIn: parent
            name: r.icon; size: 16
            color: r.active ? "white" : Theme.fg
        }
    }

    Row {
        id: tr
        anchors.right: parent.right; anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10
        Icon {
            visible: r.busy
            name: "spinner"; size: 14; color: Theme.fg2
            RotationAnimator on rotation {
                running: r.busy
                from: 0; to: 360; duration: Theme.dur(900)
                loops: Animation.Infinite
            }
        }
        Icon { visible: r.trailing !== "" && !r.busy; name: r.trailing; size: 12; color: Theme.fg2 }
        Icon { visible: r.trailing2 !== "" && !r.busy; name: r.trailing2; size: 16; color: Theme.fg2 }
    }

    Column {
        anchors.left: dot.right; anchors.leftMargin: 12
        anchors.right: tr.left; anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        Text {
            width: parent.width; elide: Text.ElideRight
            text: r.title; color: Theme.fg
            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
        }
        Text {
            width: parent.width; elide: Text.ElideRight
            visible: r.subtitle !== ""
            text: r.subtitle
            color: r.isError ? Theme.danger : Theme.fg2
            font.family: Theme.font; font.pixelSize: Theme.tSubhead
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) r.rightClicked()
            else r.clicked()
        }
    }
}
