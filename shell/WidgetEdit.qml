import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: ov
    required property var wg
    readonly property bool nc: wg.editNc

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "quickshell-widgetedit"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    Backdrop { id: bd; screenW: ov.wg.sw; screenH: ov.wg.sh }

    Item {
        id: root
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: ov.wg.editing = false

        property bool ready: false
        property int tries: 0
        Timer {
            interval: 16; repeat: true; running: !root.ready
            onTriggered: if ((wall.status === Image.Ready && (bd.status === Image.Ready || !Theme.refraction)) || ++root.tries > 30) root.ready = true
        }
        opacity: ready && ov.wg.editing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.dur(180); easing.type: Easing.OutCubic } }
        onOpacityChanged: if (opacity === 1 && ov.wg.editing && !ov.nc) ov.wg.editCover = true

        Rectangle { anchors.fill: parent; color: "#1c1c1e"; visible: wall.status !== Image.Ready }
        Image {
            id: wall
            anchors.fill: parent
            source: Theme.wallpaperPath !== "" ? "file://" + Theme.wallpaperPath : ""
            sourceSize: Qt.size(ov.wg.sw * ov.devicePixelRatio, ov.wg.sh * ov.devicePixelRatio)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            autoTransform: true
        }

        property var snap: null
        function showSnap(id, x, y, w, h) { const p = ov.wg.snapPos(id, x, y, [w, h]); snap = { x: p.x, y: p.y, w: w, h: h } }
        Rectangle {
            id: snapBox
            property var s: root.snap
            property var last: ({ x: 0, y: 0, w: 0, h: 0 })
            onSChanged: if (s) last = s
            x: last.x; y: last.y; width: last.w; height: last.h
            Behavior on x { enabled: snapBox.opacity > 0.05; NumberAnimation { duration: Theme.dur(130); easing.type: Easing.OutCubic } }
            Behavior on y { enabled: snapBox.opacity > 0.05; NumberAnimation { duration: Theme.dur(130); easing.type: Easing.OutCubic } }
            radius: Theme.widgetRadius
            color: Qt.rgba(1, 1, 1, 0.10)
            border.width: 1.5; border.color: Qt.rgba(1, 1, 1, 0.45)
            opacity: s ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.dur(150) } }
        }
        Repeater {
            model: ScriptModel { values: ov.nc ? [] : ov.wg.ids }
            delegate: WidgetGhost {
                id: dg
                required property string modelData
                readonly property var it: ov.wg.pos(modelData)
                readonly property var dv: ov.wg.sz(modelData)
                wg: ov.wg; kind: modelData; backdrop: bd
                tx: it ? it.x : 0; ty: it ? it.y : 0
                tw: dv[0]; th: dv[1]
                variants: ov.wg.sizesOf(modelData).map((f, i) => ({ s: i, w: f[0], h: f[1], fw: f[0], fh: f[1] }))
                cur: ov.wg.sizeIdx(modelData)
                dim: ov.wg.galDrag !== null && ov.wg.galDrag.id === modelData
                onGrabbed: ov.wg.editCover = true
                onMoved: (x, y) => root.showSnap(modelData, x, y, width, height)
                onDropped: (x, y) => { root.snap = null; ov.wg.moveTo(modelData, x, y) }
                onCanceled: root.snap = null
                onSized: s => { ov.wg.resize(modelData, s); ov.wg.save() }
                onRemoved: ov.wg.remove(modelData)
            }
        }

        Repeater {
            model: ScriptModel { values: ov.nc && !ov.wg.hidden ? ov.wg.ids : [] }
            delegate: WidgetCard {
                required property string modelData
                readonly property var it: ov.wg.pos(modelData)
                readonly property var dv: ov.wg.sz(modelData)
                w: ov.wg; kind: modelData
                x: it ? it.x : 0; y: it ? it.y : 0
                width: dv[0]; height: dv[1]
                faceW: dv[0]; faceH: dv[1]
                lensSource: bd; lensX: x; lensY: y
                enabled: false
                visible: x + width <= ov.wg.ncX - 14
            }
        }

        Rectangle {
            id: col
            visible: ov.nc
            readonly property bool hot: ov.wg.ncDrag !== null && ov.wg.ncDrag.idx >= 0
            readonly property real room: ov.wg.sh - y - 24
            x: ov.wg.ncX - 14; y: 38
            width: ov.wg.ncW + 28
            height: Math.min(room, Math.max(220, ov.wg.ncPlaces.h + (ov.wg.ncY - y) + 16))
            Behavior on height { NumberAnimation { duration: Theme.dur(260); easing.type: Easing.OutCubic } }
            radius: Theme.widgetRadius + 14
            color: Qt.rgba(1, 1, 1, hot ? 0.14 : 0.08)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, hot ? 0.45 : 0.18)
            Behavior on color { ColorAnimation { duration: 160 } }
            Text {
                x: 20; y: 16
                text: Tr.t("Notification Center"); color: "white"
                font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
            }
            Text {
                anchors.centerIn: parent
                visible: ov.wg.ncView.length === 0
                text: Tr.t("Drag widgets here"); color: Qt.rgba(1, 1, 1, 0.7)
                font.family: Theme.font; font.pixelSize: Theme.tBody
            }
            WheelHandler {
                onWheel: e => {
                    const max = Math.max(0, ov.wg.ncPlaces.h + (ov.wg.ncY - col.y) + 16 - col.room)
                    ov.wg.ncScroll = Math.max(0, Math.min(max, ov.wg.ncScroll - e.angleDelta.y / 2))
                }
            }
        }
        Repeater {
            model: ScriptModel { values: ov.nc ? ov.wg.ncIds : [] }
            delegate: WidgetGhost {
                id: ng
                required property string modelData
                readonly property int si: { for (const i of ov.wg.ncItems) if (i.id === modelData) return i.s; return 0 }
                readonly property var cell: ov.wg.ncCell(modelData, si)
                readonly property var pl: ov.wg.ncPlaces.p[modelData] || null
                wg: ov.wg; kind: modelData; backdrop: bd
                tx: ov.wg.ncX + (pl ? pl.x : 0); ty: ov.wg.ncY + (pl ? pl.y : 0) - ov.wg.ncScroll
                tw: cell.w; th: cell.h
                variants: ov.wg.ncVariants(modelData)
                cur: si
                dim: ov.wg.galDrag !== null && ov.wg.galDrag.id === modelData
                onMoved: (x, y) => ov.wg.ncDragTo(modelData, si, x + width / 2 - ov.wg.ncX, y + height / 2 - ov.wg.ncY + ov.wg.ncScroll)
                onDropped: (x, y) => {
                    const g = ov.wg, id = modelData, s = si
                    if (g.ncDrag !== null && g.ncDrag.idx < 0) {
                        g.ncDrag = null
                        g.placeAt(id, s, x, y)
                        g.ncRemove(id)
                    } else g.ncDrop()
                }
                onCanceled: ov.wg.ncDrag = null
                onSized: s => ov.wg.ncResize(modelData, s)
                onRemoved: ov.wg.ncRemove(modelData)
            }
        }

        Connections {
            target: ov.wg
            function onGalRectChanged() {
                const r = ov.wg.galRect, d = ov.wg.galDrag
                if (r && !d.inside && !(ov.wg.ncDrag !== null && ov.wg.ncDrag.idx >= 0)) root.showSnap(d.id, r.x, r.y, r.w, r.h)
                else root.snap = null
            }
        }
        WidgetCarry { wg: ov.wg; backdrop: bd; z: 20 }
    }
}
