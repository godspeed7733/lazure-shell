import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: tm
    property string addr: ""
    property real bx: 0
    property real by: 0
    property bool open: false
    property bool inside: false

    function hide() { leaveT.stop(); open = false }
    function run(cmd) {
        hide()
        if (cmd === "full") Quickshell.execDetached(["sh", "-c", 'hyprctl --batch "dispatch focuswindow address:$1 ; dispatch fullscreen 0"', "_", addr])
        else Quickshell.execDetached(["lazure-arrange", cmd, addr])
    }
    onInsideChanged: if (inside) leaveT.stop(); else if (open) leaveT.restart()
    Timer { id: leaveT; interval: 1100; onTriggered: tm.open = false }
    onOpenChanged: if (open) { fadeT.stop(); loader.active = true } else fadeT.restart()
    Timer { id: fadeT; interval: 200; onTriggered: { loader.active = false; tm.inside = false } }

    Connections {
        target: Hyprland
        enabled: tm.open
        function onRawEvent(ev) { if (/^(closewindow|movewindow|openwindow|workspace|fullscreen|activespecial)$/.test(ev.name)) tm.hide() }
    }
    IpcHandler {
        target: "tilemenu"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function show(a: string, x: string, y: string): void {
            leaveT.stop()
            tm.addr = a; tm.bx = +x; tm.by = +y
            tm.open = true
        }
        function left(): void { if (tm.open && !tm.inside) leaveT.restart() }
        function hide(): void { tm.hide() }
    }

    LazyLoader {
        id: loader
        active: false
        PanelWindow {
            id: win
            readonly property int pad: 26
            readonly property var scr: {
                const ss = Quickshell.screens
                for (const s of ss) if (tm.bx >= s.x && tm.bx < s.x + s.width && tm.by >= s.y && tm.by < s.y + s.height) return s
                return ss[0]
            }
            readonly property real cx: tm.bx - scr.x
            readonly property real sx: Math.max(6, Math.min(scr.width - sheet.width - 6, cx - 27))
            screen: scr
            anchors { top: true; left: true }
            margins { left: Math.max(0, sx - pad); top: Math.max(0, tm.by - scr.y + 20 - pad) }
            implicitWidth: sheet.x + sheet.width + pad
            implicitHeight: sheet.y + sheet.height + pad
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-menu"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region { item: sheet }

            readonly property bool dk: Theme.dark
            readonly property color ink: dk ? Qt.rgba(1, 1, 1, 0.88) : Qt.rgba(0, 0, 0, 0.80)
            readonly property color dim: dk ? Qt.rgba(1, 1, 1, 0.32) : Qt.rgba(0, 0, 0, 0.32)

            Item {
                anchors.fill: parent
                opacity: tm.open ? 1 : 0
                Behavior on opacity { enabled: !tm.open; NumberAnimation { duration: 170; easing.type: Easing.OutQuad } }

                Repeater {
                    model: 18
                    Rectangle {
                        required property int index
                        readonly property int d: index + 1
                        x: sheet.x - d; y: sheet.y - d
                        width: sheet.width + 2 * d; height: sheet.height + 2 * d
                        radius: 12 + d
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.rgba(0, 0, 0, (win.dk ? 0.10 : 0.075) * Math.pow(1 - d / 19, 2))
                    }
                }

                Shape {
                    x: sheet.x; y: sheet.y; width: sheet.width; height: sheet.height
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        id: sp
                        readonly property real w: sheet.width
                        readonly property real h: sheet.height
                        readonly property real r: 12
                        readonly property real a: Math.max(r + 14, Math.min(w - r - 14, win.cx - win.sx))
                        fillColor: win.dk ? Qt.rgba(0.17, 0.17, 0.18, 0.74) : Qt.rgba(0.965, 0.965, 0.97, 0.86)
                        strokeColor: win.dk ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.12)
                        strokeWidth: 1
                        startX: r; startY: 0
                        PathLine { x: sp.a - 14; y: 0 }
                        PathCubic { x: sp.a; y: -10; control1X: sp.a - 7; control1Y: 0; control2X: sp.a - 5; control2Y: -10 }
                        PathCubic { x: sp.a + 14; y: 0; control1X: sp.a + 5; control1Y: -10; control2X: sp.a + 7; control2Y: 0 }
                        PathLine { x: sp.w - sp.r; y: 0 }
                        PathArc { x: sp.w; y: sp.r; radiusX: sp.r; radiusY: sp.r }
                        PathLine { x: sp.w; y: sp.h - sp.r }
                        PathArc { x: sp.w - sp.r; y: sp.h; radiusX: sp.r; radiusY: sp.r }
                        PathLine { x: sp.r; y: sp.h }
                        PathArc { x: 0; y: sp.h - sp.r; radiusX: sp.r; radiusY: sp.r }
                        PathLine { x: 0; y: sp.r }
                        PathArc { x: sp.r; y: 0; radiusX: sp.r; radiusY: sp.r }
                    }
                }

                Item {
                    id: sheet
                    x: win.sx - Math.max(0, win.sx - win.pad); y: win.pad
                    width: 247; height: 192
                    HoverHandler { onHoveredChanged: tm.inside = hovered }

                    component Head: Text {
                        x: 16
                        color: win.dim
                        font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold
                    }
                    component Line: Rectangle { x: 16; width: sheet.width - 32; height: 1; color: win.dk ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.10) }
                    component Tile: Item {
                        id: t
                        property string cmd
                        property var parts: []
                        property bool others: false
                        width: 47; height: 35
                        readonly property color c: ma.containsMouse ? "white" : win.ink
                        Rectangle { anchors.fill: parent; radius: 7; color: Theme.accent; visible: ma.containsMouse }
                        Rectangle {
                            id: frame
                            anchors.centerIn: parent
                            width: 25; height: 20; radius: 4
                            color: "transparent"
                            border.width: 1.7; border.color: t.others ? Qt.alpha(t.c, t.c.a * 0.55) : t.c
                            Repeater {
                                model: t.parts
                                Rectangle {
                                    required property var modelData
                                    required property int index
                                    readonly property real g: 0.65
                                    x: 3.3 + modelData[0] * 18.4 + (modelData[0] > 0 ? g : 0)
                                    y: 3.3 + modelData[1] * 13.4 + (modelData[1] > 0 ? g : 0)
                                    width: modelData[2] * 18.4 - (modelData[2] < 1 ? g : 0)
                                    height: modelData[3] * 13.4 - (modelData[3] < 1 ? g : 0)
                                    radius: 1.2; antialiasing: true
                                    color: t.others && index > 0 ? Qt.alpha(t.c, t.c.a * 0.4) : t.c
                                }
                            }
                        }
                        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: tm.run(t.cmd) }
                    }

                    Head { y: 12; text: Tr.t("Move & Resize") }
                    Row {
                        x: 16; y: 33.5; spacing: 8.3
                        Tile { cmd: "left"; parts: [[0, 0, 0.5, 1]] }
                        Tile { cmd: "right"; parts: [[0.5, 0, 0.5, 1]] }
                        Tile { cmd: "top"; parts: [[0, 0, 1, 0.5]] }
                        Tile { cmd: "bottom"; parts: [[0, 0.5, 1, 0.5]] }
                    }
                    Line { y: 79 }
                    Head { y: 91; text: Tr.t("Fill & Arrange") }
                    Row {
                        x: 16; y: 112.5; spacing: 8.3
                        Tile { cmd: "fill"; parts: [[0, 0, 1, 1]] }
                        Tile { cmd: "pair"; others: true; parts: [[0, 0, 0.5, 1], [0.5, 0, 0.5, 1]] }
                        Tile { cmd: "trio"; others: true; parts: [[0, 0, 0.5, 1], [0.5, 0, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5]] }
                        Tile { cmd: "quad"; parts: [[0, 0, 0.5, 0.5], [0.5, 0, 0.5, 0.5], [0, 0.5, 0.5, 0.5], [0.5, 0.5, 0.5, 0.5]] }
                    }
                    Line { y: 158 }
                    Rectangle {
                        x: 5; y: 163; width: parent.width - 10; height: 24; radius: 7
                        color: fma.containsMouse ? Theme.accent : "transparent"
                        readonly property color c: fma.containsMouse ? "white" : win.ink
                        id: full
                        Shape {
                            x: 11; y: 7; width: 12; height: 10
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: full.c; strokeWidth: 1.1; fillColor: "transparent"
                                PathRectangle { width: 12; height: 10; radius: 2 }
                            }
                            ShapePath {
                                strokeColor: "transparent"; fillColor: full.c
                                PathMove { x: 2.6; y: 2.6 } PathLine { x: 5.8; y: 2.6 } PathLine { x: 2.6; y: 5.8 }
                                PathMove { x: 9.4; y: 7.4 } PathLine { x: 6.2; y: 7.4 } PathLine { x: 9.4; y: 4.2 }
                            }
                        }
                        Text {
                            x: 33; anchors.verticalCenter: parent.verticalCenter
                            text: Tr.t("Full Screen"); color: full.c
                            font.family: Theme.font; font.pixelSize: 13
                        }
                        MouseArea { id: fma; anchors.fill: parent; hoverEnabled: true; onClicked: tm.run("full") }
                    }
                }
            }
        }
    }
}
