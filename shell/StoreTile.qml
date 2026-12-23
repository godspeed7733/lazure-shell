import QtQuick

Item {
    id: t
    property var st: null
    property var view: null
    property var app: null
    implicitHeight: 84

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Theme.dark ? Qt.rgba(1, 1, 1, ma.containsMouse ? 0.10 : 0.06) : Qt.rgba(1, 1, 1, ma.containsMouse ? 0.85 : 0.6)
        border.width: 1
        border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.05)
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        onClicked: if (t.view && t.app) t.view.openApp(t.app.id)
    }

    StoreIcon {
        id: icon
        app: t.app
        size: 52
        x: 14; anchors.verticalCenter: parent.verticalCenter
    }
    Column {
        anchors.verticalCenter: parent.verticalCenter
        x: icon.x + icon.width + 12
        width: Math.max(10, t.width - x - getBtn.width - 26)
        spacing: 2
        Text {
            width: parent.width
            text: t.app ? t.app.n : ""
            color: Theme.fg; elide: Text.ElideRight
            font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold
        }
        Text {
            width: parent.width
            text: t.app ? t.app.s : ""
            color: Theme.fg2; elide: Text.ElideRight
            maximumLineCount: 2; wrapMode: Text.WordWrap
            font.family: Theme.font; font.pixelSize: Theme.tCallout
        }
    }
    StoreGet {
        id: getBtn
        st: t.st
        appId: t.app ? t.app.id : ""
        anchors.right: parent.right; anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
    }
}
