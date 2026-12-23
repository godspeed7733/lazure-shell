import QtQuick

Item {
    id: gr
    property var st: null
    property var view: null
    property var items: []
    property string emptyText: "Nothing found"
    property int limit: 60
    onItemsChanged: limit = 60

    readonly property real side: 28
    readonly property int cols: width >= 1000 ? 3 : 2
    readonly property real cell: (width - side * 2 - 12 * (cols - 1)) / cols

    Flickable {
        id: fl
        anchors.fill: parent
        contentWidth: width
        contentHeight: grid.height + more.height + 60
        clip: true
        boundsBehavior: Theme.bounce
        flickableDirection: Flickable.VerticalFlick

        Grid {
            id: grid
            x: gr.side; y: 4
            columns: gr.cols; spacing: 12
            Repeater {
                model: gr.items.slice(0, gr.limit)
                delegate: StoreTile {
                    required property var modelData
                    width: gr.cell
                    st: gr.st; view: gr.view; app: modelData
                }
            }
        }
        Rectangle {
            id: more
            visible: gr.items.length > gr.limit
            x: gr.side; y: grid.y + grid.height + 16
            width: 150; height: visible ? 34 : 0; radius: 17
            color: mma.containsMouse ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.16) : Theme.hover
            Text { anchors.centerIn: parent; text: "Show more"; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium }
            MouseArea { id: mma; anchors.fill: parent; hoverEnabled: true; onClicked: gr.limit += 60 }
        }
    }
    Text {
        visible: gr.items.length === 0
        anchors.centerIn: parent
        text: gr.emptyText; color: Theme.fg2
        font.family: Theme.font; font.pixelSize: Theme.tTitle3
    }
}
