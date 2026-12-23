import QtQuick
import Quickshell

Item {
    id: ln
    property string mode: "show"
    property var lensImg: null
    property real maxHeight: 400
    property bool expanded: false
    readonly property var items: mode === "off" ? [] : NotifFeed.unseen
    readonly property int folded: 3
    readonly property int more: expanded ? 0 : Math.max(0, items.length - folded)
    onItemsChanged: if (items.length <= folded) expanded = false

    width: 392
    height: Math.min(maxHeight, list.height + (moreBtn.visible ? 40 : 0))
    visible: items.length > 0

    property bool lensCtx: true
    property var lensSrc: ln.lensImg
    property real lensBaseX: ln.x
    property real lensBaseY: ln.y
    property color glassFill: Theme.glassCC
    property real glassBlur: 6
    property real glassRim: 1.6
    property real glassVeil: 0.5

    property int tick: 0
    Timer { interval: 30000; repeat: true; running: ln.visible; onTriggered: ln.tick++ }

    ListView {
        id: list
        width: parent.width
        height: Math.min(contentHeight, ln.maxHeight - (moreBtn.visible ? 40 : 0))
        spacing: 8
        clip: contentHeight > height + 1
        interactive: contentHeight > height + 1
        boundsBehavior: Flickable.StopAtBounds
        model: ScriptModel { objectProp: "id"; values: ln.expanded ? ln.items : ln.items.slice(0, ln.folded) }
        add: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.dur(260) }
            NumberAnimation { property: "scale"; from: 0.92; to: 1; duration: Theme.dur(420); easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.1 }
        }
        displaced: Transition { NumberAnimation { property: "y"; duration: Theme.dur(380); easing.type: Easing.OutCubic } }

        delegate: Glass {
            id: row
            required property var modelData
            width: list.width; height: 66
            radius: 22
            shadow: 0
            Image {
                x: 13; anchors.verticalCenter: parent.verticalCenter
                width: 38; height: 38
                source: row.modelData.icon; sourceSize: Qt.size(76, 76)
                fillMode: Image.PreserveAspectFit; smooth: true; asynchronous: true
            }
            Text {
                id: when
                anchors.right: parent.right; anchors.rightMargin: 16; y: 12
                text: { ln.tick; return NotifFeed.ago(row.modelData.at) }
                color: Theme.glassFg2
                font.family: Theme.font; font.pixelSize: Theme.tSubhead
            }
            Text {
                x: 63; y: ln.mode === "hidden" ? 14 : 12
                width: when.x - x - 8; elide: Text.ElideRight
                textFormat: Text.PlainText
                text: ln.mode === "hidden" ? (row.modelData.app || Tr.t("Notification")) : (row.modelData.title || row.modelData.app)
                color: Theme.glassFg
                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
            }
            Text {
                x: 63; y: 34
                width: row.width - x - 16; elide: Text.ElideRight; maximumLineCount: 1
                textFormat: Text.PlainText
                text: ln.mode === "hidden" ? Tr.t("Notification") : (row.modelData.body || row.modelData.app)
                color: Theme.glassFg; opacity: 0.88
                font.family: Theme.font; font.pixelSize: Theme.tBody
            }
        }
    }

    Glass {
        id: moreBtn
        visible: ln.more > 0 || ln.expanded
        anchors.horizontalCenter: parent.horizontalCenter
        y: list.height + 10
        width: moreT.implicitWidth + 28; height: 28; radius: 14
        shadow: 0
        hovered: moreMa.containsMouse; pressed: moreMa.pressed
        Text {
            id: moreT
            anchors.centerIn: parent
            text: ln.expanded ? Tr.t("Show Less") : "+" + ln.more + " " + Tr.t("more")
            color: Theme.glassFg
            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
        }
        MouseArea { id: moreMa; anchors.fill: parent; hoverEnabled: true; onClicked: ln.expanded = !ln.expanded }
    }
}
