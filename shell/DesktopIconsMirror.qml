import QtQuick

Item {
    id: m

    Repeater {
        model: DesktopState.cells
        delegate: Item {
            id: c
            required property var modelData
            required property int index
            readonly property bool isStack: modelData.kind === "stack"
            readonly property var e: isStack ? null : modelData.e
            readonly property var lp: DesktopState.lay[index] || ({ x: 0, y: 0 })
            x: lp.x
            y: lp.y
            width: DesktopState.cw
            height: DesktopState.chh

            FileGlyph {
                visible: !c.isStack
                anchors.horizontalCenter: parent.horizontalCenter; y: 8
                size: 58; thumb: true
                entry: c.e ? { n: c.e.name, p: c.e.path, dir: c.e.dir } : null
            }
            Item {
                visible: c.isStack
                anchors.horizontalCenter: parent.horizontalCenter; y: 8
                width: 58; height: 58
                Repeater {
                    model: c.isStack && c.modelData.items ? Math.min(3, c.modelData.items.length) : 0
                    delegate: FileGlyph {
                        required property int index
                        readonly property var it: c.isStack && c.modelData.items
                                                ? c.modelData.items[c.modelData.items.length - 1 - index] : null
                        anchors.centerIn: parent
                        size: 52; thumb: true
                        rotation: (index - 1) * 7
                        entry: it ? { n: it.name, p: it.path, dir: false } : null
                    }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 73
                width: Math.min(implicitWidth, DesktopState.cw - 12)
                text: c.isStack ? Tr.t(DesktopState.stackNames[c.modelData.key] || "") : (c.e ? c.e.name : "")
                wrapMode: Text.WrapAnywhere; maximumLineCount: 2; elide: Text.ElideMiddle
                horizontalAlignment: Text.AlignHCenter
                color: "white"; style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.6)
                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
            }
        }
    }
}
