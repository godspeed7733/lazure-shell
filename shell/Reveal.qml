pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: rv
    property bool enabled: true
    property bool on: false
    property var saved: []
    property string last: ""
    property real quietUntil: 0
    property bool grab: false
    Timer { id: grabT; interval: 80; onTriggered: rv.grab = false }
    readonly property int strip: 10
    readonly property string file: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lazure-reveal"

    function norm(a) { return "0x" + String(a).replace(/^0x/, "") }
    function toggle() { if (on) restore(last); else if (!scan.running) scan.running = true }

    function restore(focus) {
        if (!on) return
        on = false
        for (const w of saved) {
            Hyprland.dispatch("setprop address:" + w.a + " no_focus 0")
            Hyprland.dispatch("movewindowpixel exact " + w.x + " " + w.y + ",address:" + w.a)
        }
        if (focus) {
            Hyprland.dispatch("focuswindow address:" + focus)
            Hyprland.dispatch("alterzorder top,address:" + focus)
        }
        saved = []
        Quickshell.execDetached(["rm", "-f", file])
    }
    function activate(tl) {
        const h = on ? Hyprland.toplevels.values.find(x => x.wayland === tl) : null
        if (h) restore(norm(h.address)); else tl.activate()
    }

    function hide(mons, clients) {
        const out = []
        for (const m of mons) {
            const turned = (m.transform || 0) % 2 === 1, sc = m.scale || 1
            const W = Math.round((turned ? m.height : m.width) / sc), H = Math.round((turned ? m.width : m.height) / sc)
            const next = (x) => mons.some(o => {
                const t = (o.transform || 0) % 2 === 1, s = o.scale || 1
                return o.id !== m.id && x >= o.x && x < o.x + (t ? o.height : o.width) / s && o.y < m.y + H && o.y + (t ? o.width : o.height) / s > m.y
            })
            const canL = !next(m.x - 1), canR = !next(m.x + W)
            let nl = 0, nr = 0
            const list = clients.filter(c => c.mapped && !c.hidden && c.floating && !c.pinned && !c.fullscreen && c.monitor === m.id && c.workspace.id === m.activeWorkspace.id)
            for (const c of list.sort((a, b) => a.at[0] + a.size[0] / 2 - b.at[0] - b.size[0] / 2)) {
                const d = c.at[0] + c.size[0] / 2 - (m.x + W / 2)
                const left = canL && (!canR || (Math.abs(d) > W * 0.03 ? d < 0 : nl <= nr))
                let x = left ? m.x - c.size[0] + strip : m.x + W - strip, y = c.at[1]
                if (!canL && !canR) { x = c.at[0]; y = m.y + H - strip }
                if (left) nl++; else nr++
                out.push({ a: norm(c.address), x: c.at[0], y: c.at[1], tx: x, ty: y, fh: c.focusHistoryID })
            }
        }
        if (!out.length) return
        last = out.reduce((p, c) => c.fh < p.fh ? c : p).a
        saved = out.map(w => ({ a: w.a, x: w.x, y: w.y }))
        quietUntil = Date.now() + 700
        on = true; grab = true; grabT.restart()
        Quickshell.execDetached(["sh", "-c", 'printf %s "$1" > "$2"', "_", JSON.stringify(saved), file])
        for (const w of out) {
            Hyprland.dispatch("setprop address:" + w.a + " no_focus 1")
            Hyprland.dispatch("movewindowpixel exact " + w.tx + " " + w.ty + ",address:" + w.a)
        }
    }

    Process {
        id: scan
        command: ["sh", "-c", "hyprctl -j monitors; echo; echo ---; hyprctl -j clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.split("\n---\n")
                try { rv.hide(JSON.parse(p[0]), JSON.parse(p[1])) } catch (e) { console.warn("Reveal:", e) }
            }
        }
    }

    Connections {
        target: Hyprland
        enabled: rv.on
        function onRawEvent(ev) {
            if (ev.name === "closewindow") {
                rv.saved = rv.saved.filter(w => w.a !== rv.norm(ev.data.trim()))
                if (!rv.saved.length) { rv.on = false; Quickshell.execDetached(["rm", "-f", rv.file]) }
            } else if (ev.name === "urgent") {
                const a = rv.norm(ev.data.trim())
                if (rv.saved.some(w => w.a === a)) rv.restore(a)
            } else if (/^(openwindow|workspacev2|movewindowv2|monitoraddedv2|monitorremovedv2)$/.test(ev.name) && Date.now() > rv.quietUntil) rv.restore("")
        }
    }

    FileView {
        path: rv.file
        printErrors: false
        onLoaded: {
            if (rv.on) return
            try { rv.saved = JSON.parse(text()); rv.on = true; rv.restore("") } catch (e) {}
        }
    }
    FileView {
        id: sf
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/reveal-desktop"; watchChanges: true; printErrors: false
        onFileChanged: sf.reload(); onLoaded: rv.enabled = sf.text().trim() !== "off"
    }

    IpcHandler {
        target: "reveal"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { rv.toggle() }
    }
}
