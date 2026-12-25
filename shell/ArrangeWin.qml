import QtQuick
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
    property real sw: 1
    property real sh: 1
    property real radius: 24
    property int monId: -1

    property real p: 0
    property real v: 0
    property bool placed: false
    property bool fading: false
    property bool fresh: false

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
        if (hide) cmds.push("dispatch setprop " + a + " opacity 0", "dispatch setprop " + a + " opacity_inactive 0")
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
        sw = w0; sh = h0
        radius = rad
        if (!t || !t.tl) { dispatchFinal(false); settle.restart(); return }
        tl = t.tl; monId = t.mon
        p = 0; v = 0; placed = false; fading = false; fresh = false; shotK = 1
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
        Quickshell.execDetached(["hyprctl", "--batch", "dispatch resizewindowpixel exact " + Math.round(r1w) + " " + Math.round(r1h) + "," + a +
                                 " ; dispatch movewindowpixel exact " + Math.round(r1x) + " " + Math.round(r1y) + "," + a])
        if (now) { cleanup(); return }
        fading = true
        handoff.running = true
    }
    function cleanup() {
        handoff.running = false
        if (placed) Quickshell.execDetached(["hyprctl", "--batch", ["opacity 1", "opacity_inactive 1", "no_anim 0"].map(v => "dispatch setprop address:" + addr + " " + v).join(" ; ")])
        running = false; fading = false; placed = false
        loader.active = false
        tl = null
    }

    property real shotK: 1
    FrameAnimation {
        id: handoff
        running: false
        property real t: 0
        onRunningChanged: if (running) t = 0
        onTriggered: {
            t = Math.min(1, t + Math.min(frameTime, 1 / 30) / 0.24)
            const u = t * t * (3 - 2 * t), w = (1 - Math.pow(0.05, u)) / 0.95
            Hyprland.dispatch("setprop address:" + ar.addr + " opacity " + w.toFixed(3))
            Hyprland.dispatch("setprop address:" + ar.addr + " opacity_inactive " + w.toFixed(3))
            ar.shotK = (1 - Math.pow(0.05, 1 - u)) / 0.95
            if (t >= 1) ar.cleanup()
        }
    }

    Timer { id: guard; interval: 350; onTriggered: if (ar.running && !ar.placed) { ar.dispatchFinal(false); ar.cleanup(); settle.restart() } }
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
                opacity: ar.shotK

                ScreencopyView {
                    id: sc
                    width: ar.sw; height: ar.sh
                    captureSource: ar.tl
                    live: false
                    visible: false
                    layer.enabled: true
                    onHasContentChanged: if (hasContent) lead.running = true
                }
                ScreencopyView {
                    id: nw
                    readonly property real s: sc.sourceSize.width > 0 ? sc.sourceSize.width / ar.sw : 1
                    width: sourceSize.width / s; height: sourceSize.height / s
                    captureSource: ar.placed ? ar.tl : null
                    live: true
                    visible: false
                    layer.enabled: true
                    readonly property bool ready: ar.placed && hasContent && (ar.p > 0.9 || Math.abs(width - ar.r1w) < 32 && Math.abs(height - ar.r1h) < 32)
                    onReadyChanged: if (ready) ar.fresh = true
                }
                FrameAnimation {
                    id: lead
                    running: false
                    onTriggered: if (currentFrame >= 2) { running = false; ar.go() }
                }
                ShaderEffect {
                    visible: sc.hasContent
                    x: -pad; y: -pad
                    width: parent.width + 2 * pad; height: parent.height + 2 * pad
                    property variant oldTex: sc
                    property variant newTex: nw
                    property real pad: 40
                    property size rectSize: Qt.size(parent.width, parent.height)
                    property size oldSize: Qt.size(sc.width, sc.height)
                    property size newSize: Qt.size(nw.width, nw.height)
                    property real mixK: ar.fresh ? 1 : 0
                    Behavior on mixK { enabled: ar.fresh; NumberAnimation { duration: 160; easing.type: Easing.InOutQuad } }
                    property real radius: Math.min(ar.radius * 1.5287, width / 2 - pad, height / 2 - pad)
                    property real shadow: ar.tl && ar.tl.activated ? 0.35 : 0.17
                    fragmentShader: Qt.resolvedUrl("arrange.frag.qsb")
                }
            }
        }
    }
}
