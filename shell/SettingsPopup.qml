import QtQuick

Item {
    id: p
    property var options: []
    property var current
    signal picked(var k)
    readonly property var cur: options.find(o => o.k === current) || null
    property bool open: false

    implicitWidth: row.implicitWidth; implicitHeight: 22
    width: implicitWidth; height: implicitHeight

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: 7
        Rectangle {
            visible: !!p.cur && p.cur.color !== undefined
            anchors.verticalCenter: parent.verticalCenter
            width: 14; height: 14; radius: 7
            color: visible ? p.cur.color : "transparent"
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: p.cur ? p.cur.t : ""
            color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 20; height: 20; radius: 10
            color: ma.containsMouse || p.open ? Theme.track : Theme.off
            Icon { anchors.centerIn: parent; name: "set/updown"; size: 9; color: Theme.fg; reactive: false }
        }
    }
    MouseArea { id: ma; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: p.show() }

    function show() {
        let r = p
        while (r.parent) r = r.parent
        lay.parent = r
        const w = menu.width, h = menu.height, at = p.mapToItem(r, p.width, p.height / 2)
        const i = Math.max(0, options.findIndex(o => o.k === current))
        menu.x = Math.max(8, Math.min(r.width - w - 8, at.x - w + 6))
        menu.y = Math.max(8, Math.min(r.height - h - 8, at.y - 5 - i * 24 - 12))
        open = true
    }
    onVisibleChanged: if (!visible) open = false

    Item {
        id: lay
        anchors.fill: parent
        z: 1000
        visible: menu.opacity > 0.01
        enabled: p.open
        MouseArea { anchors.fill: parent; hoverEnabled: true; onPressed: p.open = false; onWheel: p.open = false }
        Rectangle {
            id: menu
            readonly property bool colored: p.options.some(o => o.color !== undefined)
            width: Math.max(120, list.widest + (colored ? 62 : 42)); height: list.height + 10
            radius: 12
            color: Theme.dark ? "#2f3033" : "#fbfbfc"
            border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.12)
            opacity: p.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: p.open ? 60 : 140 } }
            Rectangle { z: -1; anchors.fill: parent; anchors.margins: -1; anchors.topMargin: 3; anchors.bottomMargin: -5; radius: 14; color: Qt.rgba(0, 0, 0, 0.14) }
            Column {
                id: list
                x: 5; y: 5; width: parent.width - 10
                readonly property real widest: {
                    let w = 0
                    for (let i = 0; i < rep.count; i++) { const it = rep.itemAt(i); if (it) w = Math.max(w, it.textW) }
                    return w
                }
                Repeater {
                    id: rep
                    model: p.options
                    delegate: Rectangle {
                        id: opt
                        required property var modelData
                        readonly property real textW: ot.implicitWidth
                        width: list.width; height: 24; radius: 7
                        color: om.containsMouse ? Theme.accent : "transparent"
                        Icon { x: 6; anchors.verticalCenter: parent.verticalCenter; visible: opt.modelData.k === p.current; name: "check"; size: 10; color: ot.color; reactive: false }
                        Rectangle {
                            visible: opt.modelData.color !== undefined
                            x: 23; anchors.verticalCenter: parent.verticalCenter
                            width: 12; height: 12; radius: 6
                            color: visible ? opt.modelData.color : "transparent"
                        }
                        Text {
                            id: ot
                            x: menu.colored ? 42 : 23; anchors.verticalCenter: parent.verticalCenter
                            text: opt.modelData.t
                            color: om.containsMouse ? "white" : Theme.fg
                            font.family: Theme.font; font.pixelSize: Theme.tBody
                        }
                        MouseArea { id: om; anchors.fill: parent; hoverEnabled: true; onClicked: { p.open = false; p.picked(opt.modelData.k) } }
                    }
                }
            }
        }
    }
}
