import QtQuick

Item {
    id: g
    property string title: ""
    default property alias rows: col.data
    readonly property real head: title === "" ? 0 : (y < 1 ? 28 : 46)

    width: parent ? parent.width : 400
    height: head + card.height

    Text {
        visible: g.title !== ""
        x: 10; y: g.head - 26
        text: g.title
        color: Theme.fg
        font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
    }

    Rectangle {
        id: card
        y: g.head
        width: parent.width
        height: col.implicitHeight
        radius: 12
        color: Theme.card
        border.width: Theme.increaseContrast ? 1 : 0
        border.color: Theme.stroke

        Column { id: col; width: parent.width }
    }
}
