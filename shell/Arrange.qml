import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: ar

    property bool running: false
    property string addr: ""
    property var tl: null
    property real r0x: 0
    property real r0y: 0
    property real r0w: 0
    property real r0h: 0
    property real r1x: 0
    property real r1y: 0
    property real r1w: 0
    property real r1h: 0
    property real radius: 24
    property int monId: -1

    property real p: 0
    property real v: 0
    property bool placed: false
    property bool fading: false

    readonly property real cx: r0x + (r1x - r0x) * p
    readonly property real cy: r0y + (r1y - r0y) * p
    readonly property real cw: Math.max(40, r0w + (r1w - r0w) * p)
    readonly property real ch: Math.max(40, r0h + (r1h - r0h) * p)

    function tlByAddr(a) {
        const want = String(a).replace(/^0x/, "")
        const hs = Hyprland.toplevels.values
        for (let i = 0; i < hs.length; i++) {
            if (String(hs[i].address).replace(/^0x/, "") === want) return { tl: hs[i].wayland, mon: hs[i].monitor ? hs[i].monitor.id : -1 }
        }
        return null
    }

    function dispatchFinal(hide) {
        const a = "address:" + addr
        const cmds = ["dispatch setprop " + a + " no_anim 1"]
        if (hide) cmds.push("dispatch setprop " + a + " opacity 0")
        cmds.push("dispatch resizewindowpixel exact " + Math.round(r1w) + " " + Math.round(r1h) + "," + a)
        cmds.push("dispatch movewindowpixel exact " + Math.round(r1x) + " " + Math.round(r1y) + "," + a)
        Quickshell.execDetached(["hyprctl", "--batch", cmds.join(" ; ")])
    }

    function morph(a, x0, y0, w0, h0, x1, y1, w1, h1, rad) {
        const same = String(a).replace(/^0x/, "") === addr.replace(/^0x/, "")
        if (running && placed && same && !fading) {
            r0x = cx; r0y = cy; r0w = cw; r0h = ch
            r1x = x1; r1y = y1; r1w = w1; r1h = h1
            p = 0; v = 0
            dispatchFinal(true)
            spring.running = true
            return
        }
        if (running) finish(true)
        const t = tlByAddr(a)
        addr = String(a).replace(/^(0x)?/, "0x")
        r0x = x0; r0y = y0; r0w = w0; r0h = h0
        r1x = x1; r1y = y1; r1w = w1; r1h = h1
        radius = rad
        if (!t || !t.tl) { dispatchFinal(false); settle.restart(); return }
        tl = t.tl; monId = t.mon
        p = 0; v = 0; placed = false; fading = false
        running = true
        loader.active = true
        guard.restart()
    }

    function go() {
        if (!running || placed) return
        placed = true
        guard.stop()
        dispatchFinal(true)
        spring.running = true
    }

    function finish(now) {
        spring.running = false
        if (!running) return
        const a = "address:" + addr
        Quickshell.execDetached(["sh", "-c",
            'hyprctl --batch "dispatch resizewindowpixel exact $2 $3,$1 ; dispatch movewindowpixel exact $4 $5,$1" >/dev/null; ' +
            'hyprctl --batch "dispatch setprop $1 no_anim 0 ; dispatch setprop $1 opacity 1" >/dev/null',
            "_", a, String(Math.round(r1w)), String(Math.round(r1h)), String(Math.round(r1x)), String(Math.round(r1y))])
        if (now) { cleanup(); return }
        fading = true
        fadeT.restart()
    }
    function cleanup() {
        running = false; fading = false; placed = false
        loader.active = false
        tl = null
    }

    Timer { id: guard; interval: 350; onTriggered: if (ar.running && !ar.placed) { ar.dispatchFinal(false); ar.cleanup(); settle.restart() } }
    Timer { id: fadeT; interval: 180; onTriggered: ar.cleanup() }
    Timer {
        id: settle; interval: 80
        onTriggered: Quickshell.execDetached(["hyprctl", "--batch",
            "dispatch setprop address:" + ar.addr + " no_anim 0"])
    }

    FrameAnimation {
        id: spring
        running: false
        readonly property real response: 0.42
        readonly property real damping: 0.78
        onTriggered: {
            const dt = Math.min(frameTime, 1 / 30)
            const k = Math.pow(2 * Math.PI / response, 2)
            const c = 4 * Math.PI * damping / response
            const n = Math.max(1, Math.ceil(dt / 0.004))
            const h = dt / n
            let p = ar.p, v = ar.v
            for (let i = 0; i < n; i++) {
                const acc = -k * (p - 1) - c * v
                v += acc * h
                p += v * h
            }
            ar.v = v; ar.p = p
            if (Math.abs(p - 1) < 0.0015 && Math.abs(v) < 0.02) { ar.p = 1; ar.v = 0; ar.finish(false) }
        }
    }

    IpcHandler {
        target: "arrange"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function morph(a: string, x0: string, y0: string, w0: string, h0: string,
                       x: string, y: string, w: string, h: string, rad: string): void {
            ar.morph(a, +x0, +y0, +w0, +h0, +x, +y, +w, +h, +rad || 0)
        }
    }

    LazyLoader {
        id: loader
        active: false
        PanelWindow {
            id: ov
            readonly property var mon: {
                for (const m of Hyprland.monitors.values) if (m.id === ar.monId) return m
                return Hyprland.focusedMonitor
            }
            screen: {
                const n = mon ? mon.name : ""
                for (const s of Quickshell.screens) if (s.name === n) return s
                return Quickshell.screens[0]
            }
            readonly property real mx: mon ? mon.x : 0
            readonly property real my: mon ? mon.y : 0
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "arrange"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            color: "transparent"
            mask: Region {}

            Item {
                id: shot
                x: ar.cx - ov.mx
                y: ar.cy - ov.my
                width: ar.cw
                height: ar.ch
                opacity: ar.fading ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

                ScreencopyView {
                    id: sc
                    anchors.fill: parent
                    captureSource: ar.tl
                    live: false
                    visible: false
                    onHasContentChanged: if (hasContent) Qt.callLater(ar.go)
                }
                Rectangle {
                    id: maskR
                    anchors.fill: parent
                    radius: ar.radius
                    visible: false
                    layer.enabled: true
                }
                MultiEffect {
                    anchors.fill: parent
                    source: sc
                    visible: sc.hasContent
                    maskEnabled: true
                    maskSource: maskR
                    shadowEnabled: true
                    shadowColor: Qt.rgba(0, 0, 0, 0.45)
                    shadowBlur: 1.0
                    shadowVerticalOffset: 10
                    shadowScale: 1.0
                    autoPaddingEnabled: true
                }
            }
        }
    }
}
