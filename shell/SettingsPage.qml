import QtQuick

Flickable {
    id: p
    property real topInset: 52
    default property alias content: col.data

    contentWidth: width
    contentHeight: col.y + col.implicitHeight + 20
    clip: true
    boundsBehavior: Theme.bounce

    Column {
        id: col
        x: 20; y: p.topInset
        width: p.width - 40
        spacing: 10
    }
}
