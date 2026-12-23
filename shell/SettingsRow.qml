import QtQuick

Item {
    id: r
    property string title
    property string subtitle: ""
    property string icon: ""
    property color iconColor: Theme.accent
    property bool last: false
    property bool clickable: false
    property bool nav: false
    default property alias slotContent: slot.data
    signal clicked

    width: parent ? parent.width : 400
    height: Math.max(37, txt.implicitHeight + 18)

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: r.clickable || r.nav
        hoverEnabled: true
        onClicked: r.clicked()
    }
    Rectangle {
        anchors.fill: parent; anchors.margins: 3
        radius: 9
        color: Theme.hover
        opacity: ma.enabled && ma.containsMouse ? (ma.pressed ? 1 : 0.6) : 0
        Behavior on opacity { NumberAnimation { duration: 100 } }
    }

    SettingsBadge {
        id: badge
        visible: r.icon !== ""
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        name: r.icon; color: r.iconColor
    }

    Column {
        id: txt
        anchors.left: r.icon !== "" ? badge.right : parent.left
        anchors.leftMargin: r.icon !== "" ? 8 : 10
        anchors.right: slot.left; anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        Text {
            width: parent.width; wrapMode: Text.Wrap
            text: r.title; color: Theme.fg
            font.family: Theme.font; font.pixelSize: Theme.tBody
        }
        Text {
            width: parent.width; wrapMode: Text.Wrap
            visible: r.subtitle !== ""
            text: r.subtitle; color: Theme.fg2
            font.family: Theme.font; font.pixelSize: Theme.tSubhead
        }
    }

    Row {
        id: slot
        anchors.right: r.nav ? chev.left : parent.right; anchors.rightMargin: r.nav ? 8 : 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }
    Icon {
        id: chev
        visible: r.nav
        anchors.right: parent.right; anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        name: "chevron"; size: 10; color: Theme.fg2; reactive: false
    }

    Rectangle {
        visible: !r.last
        x: 10; y: parent.height - 1
        width: parent.width - 20; height: 1
        color: Theme.sep
    }
}
