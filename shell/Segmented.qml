import QtQuick

Item {
    id: sg
    property var model: []
    property int currentIndex: 0
    signal activated(int index)
    implicitHeight: 32
    implicitWidth: row.implicitWidth + 6
    width: implicitWidth; height: implicitHeight
    Glass { anchors.fill: parent; radius: height / 2 }
    Rectangle {
        id: pill
        readonly property Item cur: rep.count > sg.currentIndex && sg.currentIndex >= 0 ? rep.itemAt(sg.currentIndex) : null
        visible: cur !== null
        x: cur ? row.x + cur.x : 0; y: 3
        width: cur ? cur.width : 0; height: parent.height - 6
        radius: height / 2
        color: Theme.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.95)
        border.width: Theme.dark ? 0 : 1; border.color: Qt.rgba(0, 0, 0, 0.06)
        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
    Row {
        id: row
        x: 3; anchors.verticalCenter: parent.verticalCenter
        Repeater {
            id: rep
            model: sg.model
            delegate: Item {
                required property var modelData
                required property int index
                readonly property bool isIcon: typeof modelData === "object"
                width: isIcon ? 34 : lbl.implicitWidth + 26; height: sg.height - 6
                Text {
                    id: lbl
                    visible: !parent.isIcon
                    anchors.centerIn: parent
                    text: parent.isIcon ? "" : parent.modelData
                    color: Theme.fg
                    font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: index === sg.currentIndex ? Font.DemiBold : Font.Medium
                }
                Icon { visible: parent.isIcon; anchors.centerIn: parent; name: parent.isIcon ? parent.modelData.icon : ""; size: 15; color: Theme.fg; reactive: false }
                MouseArea { anchors.fill: parent; onClicked: { sg.currentIndex = index; sg.activated(index) } }
            }
        }
    }
}
