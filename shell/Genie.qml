import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: gn
    readonly property bool dbg: false

    property bool running: false
    property string mode: "close"
    property var geo: null
    property string addr: ""
    property string cls: ""
    property string ttl: ""
    property int monId: -1
    property var tl: null
    property var dock: null
    property real tx: -1
    property real ty: -1
    property var mins: ({})
    property int minsRev: 0
    property int seq: 0
    property string flying: ""
    property real slotK: 1
    property var thumbs: ({})
    property int thumbsRev: 0
    function setThumb(a, k, r) {
        if (!thumbs[a]) thumbs[a] = {}
        thumbs[a][k] = r
        thumbsRev++
    }
    function forget(a) {
        delete mins[a]
        delete thumbs[a]
        minsRev++
    }
    readonly property string cacheDir: Quickshell.env("HOME") + "/.cache/lazure-genie"

    function start(m) { startFor(m, "") }
    function startFor(m, a) {
        if (running) return
        if (gn.dbg) console.log("Genie: start requested, mode =", m, a)
        mode = m
        addr = ""; tl = null
        running = true
        if (m === "minimize") Quickshell.execDetached(["mkdir", "-p", cacheDir])
        info.command = a ? ["sh", "-c", 'hyprctl -j clients | jq -c --arg a "$1" \'[.[] | select(.address == $a)][0] // {}\'', "_", a]
                         : ["lazure-cursor-window"]
        info.running = true
    }
    property var queue: []
    function appWindows(same) {
        const cur = Hyprland.activeToplevel
        if (!cur || !cur.wayland) return []
        const id = cur.wayland.appId, ws = cur.workspace
        const addr = t => "0x" + String(t.address).replace(/^0x/, "")
        const own = /quickshell/i.test(id)
        if (same && own) return [addr(cur)]
        const hs = Hyprland.toplevels.values, out = []
        for (let i = 0; i < hs.length; i++) {
            const t = hs[i]
            if (!t.wayland || !t.workspace || t.workspace.id <= 0) continue
            const mine = own ? t === cur : t.wayland.appId === id
            if (same ? mine : (!mine && t.workspace === ws)) out.push(addr(t))
        }
        return out
    }
    function minimizeAll(list) {
        queue = queue.concat(list)
        if (!running) next()
    }
    function next() {
        if (running || !queue.length) return
        const a = queue[0]
        queue = queue.slice(1)
        startFor("minimize", a)
    }

    function tlByAddr(a) {
        const hs = Hyprland.toplevels.values
        const want = String(a).replace(/^0x/, "")
        for (let i = 0; i < hs.length; i++) {
            if (String(hs[i].address).replace(/^0x/, "") === want) return hs[i].wayland
        }
        return null
    }
    function findTl(o) {
        const byAddr = o.address ? tlByAddr(o.address) : null
        if (byAddr) return byAddr
        const all = ToplevelManager.toplevels.values
        const c = (o["class"] || "").toLowerCase()
        const ti = o.title || ""
        let byCls = null
        for (let i = 0; i < all.length; i++) {
            if ((all[i].appId || "").toLowerCase() !== c) continue
            if (all[i].title === ti) return all[i]
            if (!byCls) byCls = all[i]
        }
        return byCls
    }

    IpcHandler {
        target: "genie"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function close(): void { gn.start("close") }
        function minimize(): void { gn.start("minimize") }
        function minimizeList(list: string): void { gn.minimizeAll(list.split(",").filter(a => a !== "")) }
        function restoreLast(): void { gn.restoreLatest() }
        function restoreAll(): void { gn.restoreAll() }
        function hideApp(): void { gn.minimizeAll(gn.appWindows(true)) }
        function hideOthers(): void { gn.minimizeAll(gn.appWindows(false)) }
        function arm(): void { gn.armedUntil = Date.now() + 1500; relockT.restart() }
        function fix(): void { Quickshell.execDetached(["sh", "-c", 'hyprctl -j monitors | jq -r ".[] | select(.focused) | .specialWorkspace.name" | grep -q special:minimized && hyprctl dispatch togglespecialworkspace minimized']) }
        function closeTo(x: int): void { gn.tx = x; gn.start("close") }
    }

    Process {
        id: info
        command: ["lazure-cursor-window"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const o = JSON.parse(text)
                    if (gn.mode === "minimize" && (o.workspace.name || "").indexOf("special") === 0) { gn.running = false; return }
                    gn.addr = o.address
                    gn.cls = (o["class"] || "").toLowerCase()
                    gn.ttl = o.title || ""
                    gn.monId = o.monitor
                    Hyprland.refreshToplevels()
                    gn.tl = gn.findTl(o)
                    if (gn.dbg) console.log("Genie: window", o["class"], "|", o.title, "| toplevel =", gn.tl)
                    if (!gn.tl) { gn.fallback(); return }
                    const p = gn.dock ? gn.dock.iconPoint(gn.tl) : null
                    if (p) { gn.tx = p.x; gn.ty = p.y }
                    if (gn.dbg) console.log("Genie: target", gn.tx, gn.ty)
                    gn.geo = { x: o.at[0], y: o.at[1], w: o.size[0], h: o.size[1] }
                    loader.active = true
                } catch (e) { console.log("Genie: JSON error", e); gn.fallback() }
            }
        }
    }

    function refocus(delay) {
        const sh = 'sleep "$1"; ws="$(hyprctl -j activeworkspace | jq -r .id)"; ' +
                   'w="$(hyprctl -j clients | jq -r --argjson ws "$ws" \'[.[]|select(.mapped and .workspace.id==$ws)]|sort_by(.focusHistoryID)|.[0].address // empty\')"; ' +
                   'if [ -n "$w" ]; then hyprctl dispatch focuswindow address:"$w"; else hyprctl dispatch workspace "$ws"; fi'
        Quickshell.execDetached(["sh", "-c", sh, "_", String(delay)])
    }
    function hide() {
        mins[addr] = { cls: cls, title: ttl, geo: geo, monId: monId, seq: ++seq, t: Date.now() }
        minsRev++
        quietUntil = Date.now() + 1500
        refocus(0.62)
        Quickshell.execDetached(["sh", "-c", 'hyprctl --batch "dispatch setprop address:$1 no_anim 1 ; ' +
                                 'dispatch movetoworkspacesilent special:minimized,address:$1 ; dispatch setprop address:$1 no_focus 1"; ' +
                                 'sleep 0.6; hyprctl dispatch setprop "address:$1" no_anim 0', "_", addr])
    }
    function relock() {
        Quickshell.execDetached(["sh", "-c", 'hyprctl -j clients | jq -r \'.[] | select(.workspace.name == "special:minimized") | .address\' | ' +
                                 'while read -r a; do hyprctl dispatch setprop "address:$a" no_focus 1 >/dev/null; done'])
    }
    Timer { id: relockT; interval: 1700; onTriggered: { gn.relock(); gn.syncMins() } }
    Component.onCompleted: { relock(); syncMins() }

    function syncMins() { if (!syncP.running) syncP.running = true }
    Process {
        id: syncP
        command: ["sh", "-c", 'hyprctl -j clients | jq -c \'[.[] | select(.workspace.name == "special:minimized") | {a: .address, c: (.class | ascii_downcase), t: .title, x: .at[0], y: .at[1], w: .size[0], h: .size[1], m: .monitor}]\'']
        stdout: StdioCollector {
            onStreamFinished: {
                let list = []
                try { list = JSON.parse(text) } catch (e) { return }
                const live = {}
                for (const o of list) {
                    live[o.a] = true
                    if (!gn.mins[o.a]) gn.mins[o.a] = { cls: o.c, title: o.t, geo: { x: o.x, y: o.y, w: o.w, h: o.h }, monId: o.m, seq: ++gn.seq }
                }
                for (const a in gn.mins) if (!live[a] && !(gn.running && gn.addr === a) && Date.now() - (gn.mins[a].t || 0) > 3000) { delete gn.mins[a]; delete gn.thumbs[a] }
                gn.minsRev++
            }
        }
    }
    function closeWin() {
        if (addr !== "") WinCap.closeWin(addr)
        if (addr !== "") Quickshell.execDetached(["sh", "-c", 'hyprctl --batch "dispatch setprop address:$1 no_anim 1 ; dispatch closewindow address:$1"; ' +
                                                  'sleep 0.6; hyprctl dispatch setprop "address:$1" no_anim 0', "_", addr])
        else if (tl) tl.close()
        else Quickshell.execDetached(["hyprctl", "dispatch", "killactive"])
    }
    function act() { if (mode === "minimize") hide(); else closeWin() }

    function fallback() {
        console.log("Genie: FALLBACK (no animation)")
        running = false
        loader.active = false
        flying = ""
        if (mode === "restore") { doRestoreMove(); forget(addr) }
        else if (addr !== "" || mode === "close") act()
        if (queue.length) Qt.callLater(next)
    }
    function finish() {
        tx = -1; ty = -1
        flying = ""
        running = false
        loader.active = false
        if (queue.length) Qt.callLater(next)
    }

    function doRestoreMove() {
        const sh = 'a="$1"; ws="$(hyprctl -j activeworkspace | jq -r .id)"; ' +
                   'sp="$(hyprctl -j monitors | jq -r ".[] | select(.focused) | .specialWorkspace.name")"; ' +
                   '[ "$sp" = "special:minimized" ] && hyprctl dispatch togglespecialworkspace minimized; ' +
                   'hyprctl dispatch setprop "address:$a" no_focus 0 >/dev/null 2>&1; hyprctl dispatch setprop "address:$a" no_focus off >/dev/null 2>&1; ' +
                   'hyprctl --batch "dispatch setprop address:$a no_anim 1 ; dispatch movetoworkspacesilent $ws,address:$a ; dispatch focuswindow address:$a"; ' +
                   'rm -f "$2"; sleep 0.3; hyprctl dispatch setprop "address:$a" no_anim 0'
        Quickshell.execDetached(["sh", "-c", sh, "_", addr, cacheDir + "/" + addr + ".png"])
    }
    function restore(a) {
        if (running) return
        const e = mins[a]
        if (!e) return
        mode = "restore"
        addr = a; cls = e.cls; ttl = e.title; geo = e.geo; monId = e.monId
        tl = findTl({ address: a, "class": e.cls, title: e.title })
        running = true
        loader.active = true
    }
    function restoreLatest() {
        let best = ""
        for (const a in mins) if (best === "" || mins[a].seq > mins[best].seq) best = a
        if (best !== "") restore(best)
    }
    property var restoreQ: []
    function restoreAll() {
        const l = []
        for (const a in mins) l.push(a)
        l.sort((x, y) => mins[x].seq - mins[y].seq)
        restoreQ = l
        restoreNext()
    }
    function restoreNext() {
        if (restoreQ.length === 0) return
        if (running) { restoreT.restart(); return }
        const a = restoreQ[0]
        restoreQ = restoreQ.slice(1)
        restore(a)
        restoreT.restart()
    }
    Timer { id: restoreT; interval: 120; onTriggered: gn.restoreNext() }
    function tryRestore(wins) {
        let best = ""
        for (const a in mins) {
            let ok = false
            const qs = mins[a].cls.indexOf("quickshell") >= 0
            for (let i = 0; i < wins.length; i++)
                if ((wins[i].appId || "").toLowerCase() === mins[a].cls && (!qs || (wins[i].title || "") === mins[a].title)) ok = true
            if (ok && (best === "" || mins[a].seq > mins[best].seq)) best = a
        }
        if (best === "") return false
        restore(best)
        return true
    }

    property bool specialUp: false
    property string lastAct: ""
    property double lastActAt: 0
    property double quietUntil: 0
    property double armedUntil: 0
    property double lastEmptyAt: 0
    property bool fallbackAct: false
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (Object.keys(gn.mins).length > 0 && (event.name === "activespecial" || event.name === "activewindowv2" || event.name === "movewindowv2" || event.name === "workspacev2"))
                if (gn.dbg) console.log("Genie: event", event.name, event.data, "specialUp=" + gn.specialUp)
            if (event.name === "activewindowv2") {
                const d = event.data.trim()
                const now = Date.now()
                if (d === "") { gn.lastEmptyAt = now; return }
                const a = "0x" + d
                gn.lastAct = a; gn.lastActAt = now
                gn.fallbackAct = now < gn.quietUntil || (now - gn.lastEmptyAt) < 1500 || now > gn.armedUntil
                if (gn.specialUp && gn.mins[a] && !gn.fallbackAct) { gn.specialUp = false; gn.restore(a) }
            } else if (event.name === "closewindow") {
                const a = "0x" + event.data.trim()
                if (gn.mins[a]) gn.forget(a)
            } else if (event.name === "minimized") {
                const p = event.data.trim().split(",")
                const a = "0x" + p[0].replace(/^0x/, "")
                if (p[1] === "1" && !gn.mins[a]) gn.minimizeAll([a])
            } else if (event.name === "activespecial") {
                if (event.data.split(",")[0] !== "special:minimized") return
                if (Object.keys(gn.mins).length === 0) return
                Quickshell.execDetached(["hyprctl", "dispatch", "togglespecialworkspace", "minimized"])
                if (gn.fallbackAct) { gn.specialUp = false; gn.refocus(0.15); return }
                if (Date.now() - gn.lastActAt < 400 && gn.mins[gn.lastAct]) gn.restore(gn.lastAct)
                else { gn.specialUp = true; specialClr.restart() }
            }
        }
    }
    Timer { id: specialClr; interval: 700; onTriggered: gn.specialUp = false }

    Image { id: wall; source: Theme.wallpaperPath !== "" ? "file://" + Theme.wallpaperPath : ""; sourceSize: Qt.size(240, 135); fillMode: Image.PreserveAspectCrop; asynchronous: true; autoTransform: true }

    LazyLoader {
        id: loader
        active: false
        PanelWindow {
            id: ov
            readonly property var mon: {
                for (const m of Hyprland.monitors.values) if (m.id === gn.monId) return m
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
            WlrLayershell.namespace: "genie"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            color: "transparent"
            mask: Region {}

            property bool shot: false
            readonly property bool restoring: gn.mode === "restore"

            Item {
                id: stage
                anchors.fill: parent

                Item {
                    id: win
                    x: gn.geo.x - ov.mx
                    y: gn.geo.y - ov.my
                    width: gn.geo.w
                    height: gn.geo.h
                    Image {
                        x: -win.x; y: -win.y; width: stage.width; height: stage.height
                        source: ov.restoring ? "" : wall.source
                        sourceSize: wall.sourceSize; fillMode: wall.fillMode; autoTransform: true
                        asynchronous: true; smooth: true
                    }
                    ScreencopyView {
                        id: sc
                        anchors.fill: parent
                        layer.enabled: true
                        captureSource: ov.restoring ? null : gn.tl
                        live: true
                        onHasContentChanged: { if (gn.dbg) console.log("Genie: hasContent =", hasContent); if (hasContent && !ov.restoring) grabT.restart() }
                    }
                }

                ShaderEffectSource {
                    id: snap
                    sourceItem: win
                    hideSource: true
                    live: true
                    mipmap: true
                    visible: false
                }

                Image {
                    id: saved
                    readonly property var mem: ov.restoring && gn.thumbs[gn.addr] ? gn.thumbs[gn.addr].full : null
                    visible: false
                    asynchronous: true
                    cache: !!mem
                    mipmap: true
                    source: !ov.restoring ? "" : mem ? mem.url : "file://" + gn.cacheDir + "/" + gn.addr + ".png"
                    onStatusChanged: {
                        if (!ov.restoring) return
                        if (status === Image.Ready) { fx.t = 1; ov.shot = true; ov.depart(); runT.start() }
                        else if (status === Image.Error) { console.log("Genie: no saved image, plain restore"); gn.fallback() }
                    }
                }

                ShaderEffect {
                    id: fx
                    opacity: ov.shot ? 1 : 0.002
                    x: win.x; y: win.y; width: win.width; height: win.height
                    property variant src: ov.restoring ? saved : snap
                    property real t: 0
                    property size itemSize: Qt.size(width, height)
                    property rect dst: Qt.rect(0, 0, 1, 1)
                    property real dockTop: 100000
                    property size texSize: ov.restoring ? Qt.size(saved.implicitWidth, saved.implicitHeight)
                                                        : Qt.size(width * ov.dpr, height * ov.dpr)
                    property real radius: Math.min(37, width / 2, height / 2)
                    property real mode: ov.restoring ? 2 : gn.mode === "minimize" ? 1 : 0
                    onTChanged: ov.aim()
                    mesh: GridMesh { resolution: Qt.size(2, 160) }
                    vertexShader: Qt.resolvedUrl("genie.vert.qsb")
                    fragmentShader: Qt.resolvedUrl("genie.frag.qsb")
                }

                NumberAnimation {
                    id: animOut
                    target: fx; property: "t"; from: 0; to: 1
                    duration: Theme.dur(500); easing.type: Easing.Linear
                    onFinished: if (gn.mode === "minimize") ov.land(); else gn.finish()
                }
                NumberAnimation {
                    id: animIn
                    target: fx; property: "t"; from: 1; to: 0
                    duration: Theme.dur(500); easing.type: Easing.Linear
                    onFinished: { gn.doRestoreMove(); gn.forget(gn.addr); gn.flying = ""; holdT.start() }
                }
            }

            readonly property real dpr: screen ? screen.devicePixelRatio : 1

            function depart() { gn.slotK = ov.restoring ? 1 : 0; gn.flying = gn.addr; aim() }
            function aim() {
                let cx = gn.tx >= 0 ? gn.tx : stage.width / 2, cy = gn.ty >= 0 ? gn.ty : stage.height - 30
                let box = gn.dock && gn.dock.iconSize > 0 ? gn.dock.iconSize : 48, k = 1, top = 100000
                if (gn.flying !== "") {
                    const p = Math.max(0, Math.min(1, (fx.t - 0.08) / 0.82))
                    gn.slotK = k = 0.5 * p + 0.5 * p * p * (3 - 2 * p)
                    const r = gn.dock ? gn.dock.minRect(gn.flying, ov.screen) : null
                    if (r) { cx = r.cx; cy = r.cy; box = r.box; top = r.top }
                }
                const a = win.width / Math.max(1, win.height)
                const w = Math.min(box, box * a), h = Math.min(box, box / a)
                fx.dst = Qt.rect(cx - w * k / 2 - fx.x, cy - h / 2 - fx.y, w * k, h)
                fx.dockTop = top - fx.y
            }
            function land() {
                gn.flying = ""
                const a = gn.addr, t = gn.thumbs[a]
                if (t && t.small) t.small.saveToFile(gn.cacheDir + "/" + a + ".png")
                win.grabToImage(r => gn.setThumb(a, "full", r), Qt.size(Math.round(win.width * ov.dpr), Math.round(win.height * ov.dpr)))
                landT.start()
            }
            Timer { id: landT; interval: 90; onTriggered: gn.finish() }

            Timer { id: holdT; interval: 220; onTriggered: gn.finish() }

            Timer {
                id: grabT
                interval: 50
                onTriggered: {
                    sc.live = false
                    snap.scheduleUpdate()
                    snap.live = false
                    ov.aim()
                    ov.shot = true
                    if (gn.mode === "minimize") {
                        const a = gn.addr, k = 320 / Math.max(win.width, win.height)
                        win.grabToImage(r => gn.setThumb(a, "small", r), Qt.size(Math.max(1, Math.round(win.width * k)), Math.max(1, Math.round(win.height * k))))
                    }
                    goT.start()
                }
            }
            Timer {
                id: goT
                interval: 34
                onTriggered: {
                    if (gn.mode === "minimize") ov.depart()
                    gn.act()
                    runT.start()
                }
            }
            Timer { id: runT; interval: 34; onTriggered: { if (ov.restoring) animIn.start(); else animOut.start() } }

            Timer {
                interval: 600; running: !ov.shot && !ov.restoring; repeat: false
                onTriggered: if (!ov.shot) gn.fallback()
            }
        }
    }
}
