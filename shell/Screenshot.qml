import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: s

    property bool bar: false
    property string mode: "region"
    property int delay: 0
    property string pendingMode: ""
    property int pendingDelay: 0

    property string lastPath: ""
    property string lastImage: ""
    property bool thumb: false
    readonly property bool thumbAlive: thumb || thumbFade.running
    readonly property bool barAlive: bar || barFade.running

    readonly property string script: [
        'dir="$HOME/Pictures/Screenshots"; mkdir -p "$dir"',
        'f="$dir/Screenshot $(date \'+%Y-%m-%d at %H.%M.%S\').png"',
        'case "$1" in',
        '  full)',
        '    out=$(hyprctl monitors -j | jq -r \'.[]|select(.focused).name\')',
        '    sleep "$2"; grim -o "$out" "$f" || exit 1 ;;',
        '  *)',
        '    sleep "$2"; grim -g "$3" "$f" || exit 1 ;;',
        'esac',
        'wl-copy < "$f" 2>/dev/null',
        'echo "$f"'
    ].join("\n")

    Process {
        id: cap
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim()
                if (p !== "") { Theme.sound("screenshot"); s.showThumb(p, p) }
            }
        }
    }

    function run(m, d, g) {
        if (cap.running) return
        cap.command = ["bash", "-c", s.script, "shot", m, String(d || 0), g || ""]
        cap.running = true
    }

    Timer {
        id: go
        interval: 320
        onTriggered: {
            if (s.pendingMode === "full") s.run("full", s.pendingDelay)
            else if (s.pendingMode === "geom") s.run("geom", s.pendingDelay, s.pendingGeom)
            else s.startSelect(s.pendingMode)
        }
    }
    property string pendingGeom: ""
    function capture(m, d) {
        pendingMode = m; pendingDelay = d || 0
        bar = false
        go.restart()
    }

    property bool selecting: false
    property string selMode: "region"
    property var selScreen: null
    property var wins: []

    function pickScreen() {
        const fm = Hyprland.focusedMonitor
        const list = Quickshell.screens
        for (let i = 0; i < list.length; i++)
            if (fm && list[i].name === fm.name) return list[i]
        return list.length > 0 ? list[0] : null
    }
    function startSelect(m) {
        selMode = m
        selScreen = pickScreen()
        if (m === "window") { winFetch.running = true }
        else { wins = []; selecting = true }
    }
    function cancelSelect() { selecting = false }
    function finishSelect(x, y, w, h) {
        selecting = false
        pendingGeom = Math.round(x) + "," + Math.round(y) + " " + Math.max(1, Math.round(w)) + "x" + Math.max(1, Math.round(h))
        pendingMode = "geom"
        go.restart()
    }
    Process {
        id: winFetch
        command: ["bash", "-c", "ws=$(hyprctl monitors -j | jq -c '[.[].activeWorkspace.id]'); hyprctl clients -j | jq -c --argjson ws \"$ws\" '[.[]|select(.mapped and (.hidden|not) and (.workspace.id as $i|$ws|index($i)))|{x:.at[0],y:.at[1],w:.size[0],h:.size[1],f:.floating}]'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { s.wins = JSON.parse(text) } catch (e) { s.wins = [] }
                s.selecting = true
            }
        }
    }

    LazyLoader {
        active: s.selecting

        PanelWindow {
            id: sw
            screen: s.selScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-select"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            Item {
                id: sel
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: s.cancelSelect()

                readonly property real ox: sw.screen ? sw.screen.x : 0
                readonly property real oy: sw.screen ? sw.screen.y : 0
                property real x0: 0
                property real y0: 0
                property real x1: 0
                property real y1: 0
                property bool dragging: false
                property var hover: null

                readonly property bool has: s.selMode === "window" ? hover !== null : dragging
                readonly property real bx: s.selMode === "window" ? (hover ? hover.x - ox : 0) : Math.min(x0, x1)
                readonly property real by: s.selMode === "window" ? (hover ? hover.y - oy : 0) : Math.min(y0, y1)
                readonly property real bw: s.selMode === "window" ? (hover ? hover.w : 0) : Math.abs(x1 - x0)
                readonly property real bh: s.selMode === "window" ? (hover ? hover.h : 0) : Math.abs(y1 - y0)

                function hitAt(px, py) {
                    const gx = px + ox, gy = py + oy
                    let best = null
                    for (let i = 0; i < s.wins.length; i++) {
                        const w = s.wins[i]
                        if (gx < w.x || gy < w.y || gx > w.x + w.w || gy > w.y + w.h) continue
                        if (!best || (w.f && !best.f) || (w.f === best.f && w.w * w.h < best.w * best.h)) best = w
                    }
                    return best
                }

                Rectangle { visible: !sel.has; anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.3) }
                Rectangle { visible: sel.has; x: 0; y: 0; width: parent.width; height: sel.by; color: Qt.rgba(0, 0, 0, 0.3) }
                Rectangle { visible: sel.has; x: 0; y: sel.by + sel.bh; width: parent.width; height: parent.height - sel.by - sel.bh; color: Qt.rgba(0, 0, 0, 0.3) }
                Rectangle { visible: sel.has; x: 0; y: sel.by; width: sel.bx; height: sel.bh; color: Qt.rgba(0, 0, 0, 0.3) }
                Rectangle { visible: sel.has; x: sel.bx + sel.bw; y: sel.by; width: parent.width - sel.bx - sel.bw; height: sel.bh; color: Qt.rgba(0, 0, 0, 0.3) }
                Rectangle {
                    visible: sel.has
                    x: sel.bx; y: sel.by; width: sel.bw; height: sel.bh
                    color: s.selMode === "window" ? Qt.rgba(0.04, 0.52, 1, 0.18) : "transparent"
                    border.width: 2
                    border.color: s.selMode === "window" ? Theme.accent : "white"
                    radius: s.selMode === "window" ? 8 : 0
                }
                Rectangle {
                    visible: s.selMode === "region" && sel.dragging && sel.bw > 2
                    x: Math.min(sel.width - width - 4, sel.bx + sel.bw + 8)
                    y: Math.min(sel.height - height - 4, sel.by + sel.bh + 8)
                    width: dim.implicitWidth + 16; height: 24; radius: 12
                    color: Qt.rgba(0, 0, 0, 0.7)
                    Text { id: dim; anchors.centerIn: parent; text: Math.round(sel.bw) + " × " + Math.round(sel.bh); color: "white"; font.family: Theme.font; font.pixelSize: Theme.tCallout }
                }
                Rectangle {
                    visible: !sel.dragging
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 60; width: hint.implicitWidth + 28; height: 34; radius: 17
                    color: Qt.rgba(0, 0, 0, 0.65)
                    Text {
                        id: hint; anchors.centerIn: parent; color: "white"
                        font.family: Theme.font; font.pixelSize: Theme.tBody
                        text: s.selMode === "window" ? "Click a window to capture  ·  Esc to cancel" : "Drag to select an area  ·  Esc to cancel"
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: s.selMode === "window" ? Qt.PointingHandCursor : Qt.CrossCursor
                    onPressed: m => {
                        if (m.button === Qt.RightButton) { s.cancelSelect(); return }
                        if (s.selMode === "region") {
                            sel.x0 = m.x; sel.y0 = m.y; sel.x1 = m.x; sel.y1 = m.y; sel.dragging = true
                        }
                    }
                    onPositionChanged: m => {
                        if (s.selMode === "window") sel.hover = sel.hitAt(m.x, m.y)
                        else if (sel.dragging) { sel.x1 = Math.max(0, Math.min(sel.width, m.x)); sel.y1 = Math.max(0, Math.min(sel.height, m.y)) }
                    }
                    onReleased: m => {
                        if (m.button !== Qt.LeftButton) return
                        if (s.selMode === "window") {
                            const h = sel.hitAt(m.x, m.y)
                            if (h) s.finishSelect(h.x, h.y, h.w, h.h); else s.cancelSelect()
                        } else {
                            if (sel.bw > 3 && sel.bh > 3) s.finishSelect(sel.bx + sel.ox, sel.by + sel.oy, sel.bw, sel.bh)
                            else s.cancelSelect()
                        }
                    }
                }
            }
        }
    }

    function showThumb(path, image) {
        lastPath = path; lastImage = image
        thumb = false
        thumb = true
        thumbT.restart()
    }
    Timer { id: thumbT; interval: 6000; onTriggered: s.thumb = false }
    Timer { id: thumbFade; interval: 320 }
    Timer { id: barFade; interval: 260 }
    onBarChanged: if (!bar) barFade.restart()
    onThumbChanged: if (!thumb) thumbFade.restart()

    IpcHandler {
        target: "screenshot"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function full(): void { s.capture("full", 0) }
        function region(): void { s.capture("region", 0) }
        function window(): void { s.capture("window", 0) }
        function toolbar(): void { s.bar = !s.bar }
        function recorded(path: string, image: string): void { s.showThumb(path, image) }
    }

    LazyLoader {
        active: s.barAlive

        PanelWindow {
            id: bw
            anchors { bottom: true }
            margins { bottom: 120 }
            implicitWidth: 560
            implicitHeight: 64
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-center"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            Glass {
                id: barGlass
                anchors.fill: parent
                property bool shown: false
                Timer { interval: 16; running: true; onTriggered: barGlass.shown = true }
                readonly property bool on: shown && s.bar
                anchors.topMargin: on ? 0 : 18
                anchors.bottomMargin: on ? 0 : -18
                radius: 32
                opacity: on ? 1 : 0
                scale: on ? 1 : 0.92
                transformOrigin: Item.Bottom
                Behavior on anchors.topMargin { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on anchors.bottomMargin { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 260; easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.2 } }

                FocusScope {
                    anchors.fill: parent
                    focus: true
                    Keys.onEscapePressed: s.bar = false
                    Keys.onReturnPressed: s.capture(s.mode, s.delay)

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 14
                        spacing: 4

                        Repeater {
                            model: [
                                { k: "full",   t: "Entire Screen" },
                                { k: "window", t: "Window" },
                                { k: "region", t: "Selection" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                width: tl.implicitWidth + 24; height: 36; radius: 18
                                color: s.mode === modelData.k ? Theme.off
                                     : (ma.containsMouse ? Theme.hover : "transparent")
                                Text {
                                    id: tl
                                    anchors.centerIn: parent
                                    text: modelData.t
                                    color: Theme.fg
                                    font.family: Theme.font; font.pixelSize: Theme.tBody
                                    font.weight: s.mode === modelData.k ? Font.DemiBold : Font.Normal
                                }
                                MouseArea {
                                    id: ma
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: s.mode = modelData.k
                                }
                            }
                        }

                        Rectangle { width: 1; height: 24; anchors.verticalCenter: parent.verticalCenter; color: Theme.stroke }

                        Repeater {
                            model: [
                                { d: 0,  t: "Off" },
                                { d: 5,  t: "5s" },
                                { d: 10, t: "10s" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                width: dl.implicitWidth + 18; height: 36; radius: 18
                                color: s.delay === modelData.d ? Theme.off
                                     : (dma.containsMouse ? Theme.hover : "transparent")
                                Text {
                                    id: dl
                                    anchors.centerIn: parent
                                    text: modelData.t
                                    color: s.delay === modelData.d ? Theme.fg : Theme.fg2
                                    font.family: Theme.font; font.pixelSize: Theme.tBody
                                }
                                MouseArea {
                                    id: dma
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: s.delay = modelData.d
                                }
                            }
                        }
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        spacing: 6

                        Rectangle {
                            width: 36; height: 36; radius: 18
                            color: xma.containsMouse ? Theme.hover : "transparent"
                            Icon { anchors.centerIn: parent; name: "close"; size: 16; reactive: false; color: Theme.fg2 }
                            MouseArea { id: xma; anchors.fill: parent; hoverEnabled: true; onClicked: s.bar = false }
                        }
                        Rectangle {
                            width: cl.implicitWidth + 28; height: 36; radius: 18
                            color: Theme.accent
                            opacity: cma.pressed ? 0.8 : 1
                            Text {
                                id: cl
                                anchors.centerIn: parent
                                text: "Capture"; color: "white"
                                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                            }
                            MouseArea { id: cma; anchors.fill: parent; onClicked: s.capture(s.mode, s.delay) }
                        }
                    }
                }
            }
        }
    }

    LazyLoader {
        active: s.thumbAlive

        PanelWindow {
            id: tw
            anchors { bottom: true; right: true }
            margins { bottom: 24; right: 24 }
            implicitWidth: 220
            implicitHeight: 160
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-banner"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Item {
                id: card
                width: 200; height: 140
                anchors.bottom: parent.bottom
                property real dragX: 0
                property bool shown: false
                Timer { interval: 16; running: true; onTriggered: card.shown = true }
                readonly property bool on: shown && s.thumb
                x: (on ? parent.width - width : parent.width + 10) + dragX
                opacity: on ? Math.max(0, 1 - dragX / 220) : 0
                scale: on ? 1 : 0.9
                transformOrigin: Item.Right
                Behavior on x {
                    enabled: !tma.pressed
                    NumberAnimation { duration: card.on ? 380 : 240; easing.type: card.on ? Easing.OutBack : Easing.InCubic; easing.overshoot: 0.9 }
                }
                Behavior on dragX { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 200 } }
                Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: Theme.glass
                    border.width: 1
                    border.color: Theme.strokeHi
                    clip: true
                    Image {
                        anchors.fill: parent
                        anchors.margins: 6
                        source: "file://" + s.lastImage
                        fillMode: Image.PreserveAspectFit
                        sourceSize: Qt.size(400, 280)
                        asynchronous: true
                        cache: false
                    }
                    Rectangle {
                        visible: s.lastImage !== s.lastPath
                        anchors.centerIn: parent
                        width: 40; height: 40; radius: 20; color: Qt.rgba(0, 0, 0, 0.5)
                        Icon { anchors.centerIn: parent; name: "playFill"; size: 17; color: "white"; reactive: false }
                    }
                }

                MouseArea {
                    id: tma
                    anchors.fill: parent
                    hoverEnabled: true
                    property real sx: 0
                    property bool moved: false
                    onEntered: thumbT.stop()
                    onExited: thumbT.restart()
                    onPressed: mouse => { sx = mapToItem(null, mouse.x, 0).x; moved = false; thumbT.stop() }
                    onPositionChanged: mouse => {
                        if (!pressed) return
                        const d = mapToItem(null, mouse.x, 0).x - sx
                        if (Math.abs(d) > 6) moved = true
                        card.dragX = Math.max(-12, d)
                    }
                    onReleased: {
                        if (card.dragX > 70) s.thumb = false
                        else card.dragX = 0
                    }
                    onClicked: {
                        if (moved) return
                        LocalIpc.run(["markup", "open", s.lastPath])
                        s.thumb = false
                    }
                }
                Rectangle {
                    opacity: tma.containsMouse ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                    width: 22; height: 22; radius: 11
                    x: -6; y: -6
                    color: Theme.dark ? "#3a3a3c" : "#e5e5ea"
                    Icon { anchors.centerIn: parent; name: "close"; size: 13; reactive: false; color: Theme.fg }
                    MouseArea { anchors.fill: parent; onClicked: s.thumb = false }
                }
            }
        }
    }
}
