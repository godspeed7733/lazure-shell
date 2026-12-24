import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris

Scope {
    id: w

    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/lazure-settings"
    readonly property string statePath: stateDir + "/widgets.json"
    readonly property var scr: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    readonly property real sw: scr ? scr.width : 1920
    readonly property real sh: scr ? scr.height : 1080
    readonly property real topLimit: 36

    property string clockStyle: "digital"
    property string clockCity: ""
    property string clockZone: ""
    property string worldTime: ""
    property string worldRel: ""
    property bool worldSame: true
    property string worldShort: ""
    readonly property var clockDims: ({ digital: [240, 112], bold: [112, 112], ticks: [160, 160], analog: [130, 130], city: [160, 160],
                                        dials: [340, 130], quad: [130, 130], world: [240, 112],
                                        batons: [160, 160], square: [160, 160] })
    readonly property bool liveSeconds: ["ticks", "analog", "city", "dials", "batons", "square"].indexOf(clockStyle) >= 0

    property var zoneDefs: []
    property var zoneOffs: []
    readonly property var zones: {
        const defaults = [["London", "Europe/London", "LON"], ["New York", "America/New_York", "NYC"], ["Tokyo", "Asia/Tokyo", "TYO"], ["Sydney", "Australia/Sydney", "SYD"]]
        const out = []
        const src = zoneDefs.length > 0 ? zoneDefs : defaults
        for (let i = 0; i < src.length && i < 4; i++)
            out.push({ city: src[i][0], abbr: src[i][2] || src[i][0].slice(0, 3).toUpperCase(), off: zoneOffs[i] !== undefined ? zoneOffs[i] : 0 })
        return out
    }
    FileView {
        id: zonesFile
        path: w.stateDir + "/clock-zones"
        watchChanges: true
        printErrors: false
        onFileChanged: zonesFile.reload()
        onLoaded: {
            w.zoneDefs = zonesFile.text().split("\n").map(l => l.trim()).filter(l => l !== "").map(l => l.split("|")).filter(p => p.length >= 2).slice(0, 4)
            zoneProc.running = false
            zoneT.restart()
        }
    }
    Process {
        id: zoneProc
        property var list: w.zoneDefs.length > 0 ? w.zoneDefs.map(p => p[1]) : ["Europe/London", "America/New_York", "Asia/Tokyo", "Australia/Sydney"]
        command: ["sh", "-c", "for d in \"$TZDIR\" /etc/zoneinfo /run/current-system/sw/share/zoneinfo /usr/share/zoneinfo; do [ -n \"$d\" ] && [ -d \"$d\" ] && { export TZDIR=\"$d\"; break; }; done; for z in \"$@\"; do TZ=\"$z\" date +%z; done", "_"].concat(list)
        stdout: StdioCollector {
            onStreamFinished: {
                const o = []
                for (const l of text.trim().split("\n")) {
                    const z = l.trim()
                    if (z.length < 5) { o.push(0); continue }
                    o.push((z[0] === "-" ? -1 : 1) * (parseInt(z.slice(1, 3)) * 60 + parseInt(z.slice(3, 5))))
                }
                w.zoneOffs = o
            }
        }
    }
    Timer {
        id: zoneT
        interval: 1200000; repeat: true; triggeredOnStart: true
        running: (["dials", "quad", "city"].indexOf(w.clockStyle) >= 0 && w.wants("clock")) || w.wants("world")
        onTriggered: if (!zoneProc.running) zoneProc.running = true
    }

    FileView {
        id: styleFile
        path: w.stateDir + "/clock-style"
        watchChanges: true
        printErrors: false
        onFileChanged: styleFile.reload()
        onLoaded: { const v = styleFile.text().trim(); w.clockStyle = w.clockDims[v] !== undefined ? v : "digital" }
    }
    FileView {
        id: tzFile
        path: w.stateDir + "/clock-tz"
        watchChanges: true
        printErrors: false
        onFileChanged: tzFile.reload()
        onLoaded: {
            const p = tzFile.text().trim().split("|")
            w.clockCity = p[0] || ""
            w.clockZone = p[1] || ""
            worldProc.running = false
            if (["world", "ticks", "square"].indexOf(w.clockStyle) >= 0) worldTimer.restart()
        }
    }
    Process {
        id: worldProc
        command: ["sh", "-c", "for d in \"$TZDIR\" /etc/zoneinfo /run/current-system/sw/share/zoneinfo /usr/share/zoneinfo; do [ -n \"$d\" ] && [ -d \"$d\" ] && { export TZDIR=\"$d\"; break; }; done; TZ=\"$1\" date +'%H:%M %z'; date +%z", "_", w.clockZone]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n")
                if (l.length < 2) return
                const a = l[0].split(" ")
                const off = z => { const sg = z[0] === "-" ? -1 : 1; return sg * (parseInt(z.slice(1, 3)) * 60 + parseInt(z.slice(3, 5))) }
                const d = (off(a[1]) - off(l[1].trim())) / 60
                w.worldTime = a[0]
                w.worldSame = d === 0
                w.worldShort = d === 0 ? "" : (d > 0 ? "+" : "") + (Number.isInteger(d) ? d : d.toFixed(1)) + "HRS"
                w.worldRel = d === 0 ? "Same time" : "Today, " + (d > 0 ? "+" : "") + (Number.isInteger(d) ? d : d.toFixed(1)) + "HR"
            }
        }
    }
    Timer {
        id: worldTimer
        interval: 30000; repeat: true; triggeredOnStart: true
        running: ["world", "ticks", "square"].indexOf(w.clockStyle) >= 0 && w.clockZone !== "" && w.wants("clock")
        onTriggered: if (!worldProc.running) worldProc.running = true
    }

    readonly property var defs: ({
        clock:     { sizes: [[160, 160]], name: "Clock", icon: "clock", color: Theme.orange, desc: "Time and date · stretch for the date" },
        weather:   { sizes: [[160, 160], [336, 160], [336, 336]], name: "Weather", icon: "sunHigh", color: Theme.blue, desc: "Now, the next hours and the week" },
        calendar:  { sizes: [[160, 160], [336, 160]], name: "Calendar", icon: "tiling", color: Theme.red, desc: "Month · stretch for today’s events" },
        reminders: { sizes: [[160, 160], [336, 160]], name: "Reminders", icon: "check", color: Theme.blue, desc: "What is due today" },
        system:    { sizes: [[160, 160], [336, 160]], name: "Activity", icon: "bolt", color: Theme.green, desc: "CPU history, memory and battery" },
        notes:     { sizes: [[244, 168], [336, 168]], name: "Notes", icon: "info", color: Theme.yellow, desc: "A quick note" },
        player:    { sizes: [[340, 192]], name: "Playing", icon: "music", color: Theme.pink, desc: "Now playing with live lyrics" },
        timer:     { sizes: [[160, 160], [336, 160]], name: "Timer", icon: "hourglass", color: Theme.orange, desc: "Countdown · stretch for the rolling digits" },
        photos:    { sizes: [[160, 160], [336, 160], [336, 336]], name: "Photos", icon: "image", color: Theme.pink, desc: "A picture from your library" },
        battery:   { sizes: [[160, 160], [336, 160]], name: "Batteries", icon: "battery", color: Theme.green, desc: "This computer and your Bluetooth devices" },
        world:     { sizes: [[160, 160], [336, 160]], name: "World Clock", icon: "web", color: Theme.orange, desc: "The time in four cities" },
        upnext:    { sizes: [[160, 160], [336, 160]], name: "Up Next", icon: "list", color: Theme.red, desc: "Your next events" },
        screentime: { sizes: [[160, 160], [336, 160]], name: "Screen Time", icon: "hourglass", color: Theme.purple, desc: "How long you used your apps today" },
        sun:       { sizes: [[160, 160], [336, 160]], name: "Sunrise & Sunset", icon: "sunHigh", color: Theme.yellow, desc: "Where the sun is right now" },
        moon:      { sizes: [[160, 160], [336, 160]], name: "Moon", icon: "moon", color: Theme.gray, desc: "The phase of the moon" },
        network:   { sizes: [[160, 160], [336, 160]], name: "Network", icon: "wifi", color: Theme.blue, desc: "Download and upload speed" },
        storage:   { sizes: [[160, 160], [336, 160]], name: "Storage", icon: "drive", color: Theme.gray, desc: "How much space is left" },
        year:      { sizes: [[160, 160], [336, 160]], name: "Year Progress", icon: "grid", color: Theme.accent, desc: "Every day of the year as a dot" }
    })
    function sizesOf(id) {
        if (id === "clock") return clockStyle === "ticks" ? [clockDims.ticks, [336, 160]] : [clockDims[clockStyle]]
        return defs[id].sizes
    }
    function sz(id) {
        const S = sizesOf(id)
        const it = pos(id)
        const i = Math.max(0, Math.min(it && it.s ? it.s : 0, S.length - 1))
        return S[i]
    }
    function sizeIdx(id) {
        const it = pos(id)
        return Math.max(0, Math.min(it && it.s ? it.s : 0, sizesOf(id).length - 1))
    }
    function resize(id, i) {
        const S = sizesOf(id)
        i = Math.max(0, Math.min(i, S.length - 1))
        const d = S[i]
        items = items.map(it => it.id !== id ? it : Object.assign({}, it, {
            s: i,
            x: Math.max(0, Math.min(sw - d[0], it.x)),
            y: Math.max(topLimit, Math.min(sh - d[1], it.y))
        }))
    }

    property var items: []
    property var ids: []
    property bool editing: false
    property bool hidden: false
    readonly property bool editAlive: editing || editFade.running
    Timer { id: editFade; interval: 300; onTriggered: { w.editNc = false; w.bornAt = null } }
    property bool editCover: false
    onEditingChanged: {
        if (editing) return
        editCover = false
        editFade.restart()
        if (editNc) LocalIpc.run(["notifcenter", "open"])
    }
    function editNotif() { ncScroll = 0; editNc = true; editing = true }
    function wants(id) {
        return (has(id) && !hidden) || (ncHas(id) && (ncOpen || (editing && editNc))) || (galDrag !== null && galDrag.id === id)
    }
    property alias clock: clk
    function saveNote() { noteSave.restart() }
    readonly property int timerState: has("timer") || ncHas("timer") ? TimerState.state0 : 0
    property bool menuOpen: false
    property real menuX: 0
    property real menuY: 0
    property string menuTarget: ""
    property bool h24: true

    function pos(id) { for (const i of items) if (i.id === id) return i; return null }
    function has(id) { return pos(id) !== null }
    readonly property var addable: Object.keys(defs).filter(k => !has(k))

    function load(txt) {
        try {
            const o = JSON.parse(txt)
            if (Array.isArray(o.items)) {
                items = o.items.filter(i => i && defs[i.id] !== undefined)
                ids = items.map(i => i.id)
            }
            if (Array.isArray(o.nc)) ncItems = o.nc.filter(i => i && defs[i.id] !== undefined).map(i => ({ id: i.id, s: i.s || 0 }))
        } catch (e) {}
    }
    function save() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s" "$2" > "$1"',
                                 "_", statePath, JSON.stringify({ items: items, nc: ncItems })])
    }
    function freeSpot(d) {
        const boxes = items.map(i => { const s = sz(i.id); return [i.x, i.y, s[0], s[1]] })
        for (let x = sw - d[0] - 30; x >= 10; x -= 16)
            for (let y = topLimit + 14; y + d[1] <= sh - 120; y += 8)
                if (!boxes.some(b => x < b[0] + b[2] + 16 && b[0] < x + d[0] + 16 && y < b[1] + b[3] + 16 && b[1] < y + d[1] + 16)) return [x, y]
        return [sw - d[0] - 30, topLimit + 14]
    }
    function add(id, s) {
        if (defs[id] === undefined || has(id)) return
        const S = sizesOf(id), k = Math.max(0, Math.min(s || 0, S.length - 1))
        const p = freeSpot(S[k])
        items = items.concat([{ id: id, x: Math.round(p[0]), y: Math.round(p[1]), s: k }])
        ids = items.map(i => i.id)
        hidden = false
        save()
    }
    property var galDrag: null
    function placeAt(id, s, x, y) {
        if (defs[id] === undefined) return
        if (!has(id)) add(id, s)
        else if (sizeIdx(id) !== s) resize(id, s)
        if (x >= 0) {
            const d = sz(id)
            const p = snapPos(id, x, y, d)
            items = items.map(i => i.id !== id ? i : Object.assign({}, i, { x: p.x, y: p.y }))
        }
        save()
    }
    function remove(id) {
        items = items.filter(i => i.id !== id)
        ids = items.map(i => i.id)
        save()
    }
    readonly property real gap: 16
    function snapPos(id, x, y, d) {
        const near = 14, reach = 60
        let bx = null, by = null, dx = near, dy = near
        for (const o of items) {
            if (o.id === id) continue
            const s = sz(o.id)
            const gapX = Math.max(o.x - (x + d[0]), x - (o.x + s[0])), gapY = Math.max(o.y - (y + d[1]), y - (o.y + s[1]))
            if (gapX > reach || gapY > reach) continue
            for (const c of [o.x, o.x + s[0] - d[0], o.x + s[0] + gap, o.x - gap - d[0]]) if (Math.abs(c - x) < dx) { dx = Math.abs(c - x); bx = c }
            for (const c of [o.y, o.y + s[1] - d[1], o.y + s[1] + gap, o.y - gap - d[1]]) if (Math.abs(c - y) < dy) { dy = Math.abs(c - y); by = c }
        }
        if (bx === null) bx = Math.round(x / 10) * 10
        if (by === null) by = Math.round(y / 10) * 10
        return { x: Math.max(0, Math.min(sw - d[0], bx)), y: Math.max(topLimit, Math.min(sh - d[1], by)) }
    }
    function moveTo(id, x, y) {
        const p = snapPos(id, x, y, sz(id))
        items = items.map(i => i.id === id ? Object.assign({}, i, { x: p.x, y: p.y }) : i)
        save()
    }

    readonly property real ncW: 336
    property var ncItems: [{ id: "calendar", s: 0 }, { id: "weather", s: 0 }]
    property bool ncOpen: false
    property bool editNc: false
    property var ncDrag: null
    function ncHas(id) { for (const i of ncItems) if (i.id === id) return true; return false }
    readonly property var ncIds: ncItems.map(i => i.id)
    function ncCell(id, s) {
        const S = sizesOf(id), f = S[Math.max(0, Math.min(s, S.length - 1))]
        return f[0] <= 170 ? { s: s, w: 160, h: 160, fw: f[0], fh: f[1] }
                           : { s: s, w: ncW, h: Math.round(f[1] * ncW / f[0]), fw: f[0], fh: f[1] }
    }
    function ncVariants(id) {
        const S = sizesOf(id)
        const out = S.map((f, i) => i).filter(i => S[i][0] <= 170 || S[i][0] >= 330 || S.length === 1)
        return out.map(i => ncCell(id, i))
    }
    function ncLayout(list) {
        const p = {}
        let y = 0, half = -1
        for (const it of list) {
            const c = ncCell(it.id, it.s)
            if (c.w < ncW) {
                if (half >= 0) { p[it.id] = { x: ncW - c.w, y: half, w: c.w, h: c.h }; half = -1; continue }
                p[it.id] = { x: 0, y: y, w: c.w, h: c.h }; half = y
            } else p[it.id] = { x: 0, y: y, w: c.w, h: c.h }
            y += c.h + gap
        }
        return { p: p, h: Math.max(0, y - gap) }
    }
    readonly property var ncView: {
        if (ncDrag === null) return ncItems
        const l = ncItems.filter(i => i.id !== ncDrag.id)
        if (ncDrag.idx >= 0) l.splice(ncDrag.idx, 0, { id: ncDrag.id, s: ncDrag.s })
        return l
    }
    readonly property var ncPlaces: ncLayout(ncView)
    function ncDragTo(id, s, cx, cy) {
        let idx = -1
        if (cx > -40) {
            const l = ncItems.filter(i => i.id !== id), L = ncLayout(l).p
            idx = 0
            for (const i of l) {
                const q = L[i.id]
                if (cy > q.y + q.h || (cy >= q.y && (q.w < ncW ? cx > q.x + q.w / 2 : cy > q.y + q.h / 2))) idx++
            }
        }
        if (ncDrag === null || ncDrag.id !== id || ncDrag.idx !== idx || ncDrag.s !== s) ncDrag = { id: id, s: s, idx: idx }
    }
    function ncDrop() { const v = ncView; ncDrag = null; ncItems = v; save() }
    function ncResize(id, s) { ncItems = ncItems.map(i => i.id === id ? { id: id, s: s } : i); save() }
    function ncRemove(id) { ncItems = ncItems.filter(i => i.id !== id); save() }

    function gHas(id) { return editNc ? ncHas(id) : has(id) }
    function gIdx(id) {
        if (!editNc) return sizeIdx(id)
        for (const i of ncItems) if (i.id === id) return i.s
        return -1
    }
    function gPick(id, s) {
        if (!editNc) { if (has(id)) { resize(id, s); save() } else placeAt(id, s, -1, -1) }
        else if (ncHas(id)) ncResize(id, s)
        else { ncItems = ncItems.concat([{ id: id, s: s }]); save() }
    }
    function gRemove(id) { if (editNc) ncRemove(id); else remove(id) }
    function gSizes(id) { return editNc ? ncVariants(id) : sizesOf(id).map((f, i) => ({ s: i, w: f[0], h: f[1], fw: f[0], fh: f[1] })) }

    property real galGrow: 0
    NumberAnimation { id: galGrowA; target: w; property: "galGrow"; from: 0; to: 1; duration: Theme.dur(260); easing.type: Easing.OutCubic }
    onGalDragChanged: if (galDrag === null) { galGrowA.stop(); galGrow = 0 } else if (galGrow === 0 && !galGrowA.running) galGrowA.start()
    readonly property var galRect: {
        const d = galDrag
        if (d === null) return null
        const f = sizesOf(d.id)[d.s]
        return { x: d.gx - f[0] / 2 + d.ox * (1 - galGrow), y: d.gy - f[1] / 2 + d.oy * (1 - galGrow), w: f[0], h: f[1], k: 0.66 + 0.38 * galGrow }
    }
    readonly property real ncX: sw - 12 - ncW
    readonly property real ncY: 88
    property real ncScroll: 0
    property var bornAt: null
    function galMove(d) {
        galDrag = d
        if (editNc && !d.inside) ncDragTo(d.id, d.s, d.gx - ncX, d.gy - ncY + ncScroll)
        else if (ncDrag !== null) ncDrag = null
    }
    function galDrop() {
        const d = galDrag, r = galRect
        galDrag = null
        if (d === null) return
        if (d.inside) { ncDrag = null; return }
        bornAt = { id: d.id, x: r.x, y: r.y }
        if (editNc && ncDrag !== null && ncDrag.idx >= 0) { ncDrop(); return }
        ncDrag = null
        if (editNc) bornAt = null
        placeAt(d.id, d.s, r.x, r.y)
    }
    function galCancel() { galDrag = null; ncDrag = null }

    function widgetAt(x, y) {
        for (const i of items) {
            const d = sz(i.id)
            if (x >= i.x && x <= i.x + d[0] && y >= i.y && y <= i.y + d[1]) return i.id
        }
        return ""
    }
    function openMenu(x, y) {
        if (editing) return
        menuTarget = hidden ? "" : widgetAt(x, y)
        menuX = x; menuY = y
        menuOpen = true
    }
    readonly property var menuRows: {
        const r = []
        if (menuTarget !== "") {
            const S = sizesOf(menuTarget)
            for (let i = 0; i < S.length; i++)
                if (i !== sizeIdx(menuTarget))
                    r.push({ t: "Size: " + (i === 0 ? "Small" : i === 1 ? "Wide" : "Large"), act: "size:" + i })
            if (menuTarget === "photos") {
                r.push({ t: PhotoLib.pinned !== "" ? "Shuffle Photos" : "Keep This Photo", act: "phpin" })
                if (PhotoLib.pinned === "") r.push({ t: "Next Photo", act: "phnext" })
                r.push({ t: "All Photos", act: "phalb:", check: PhotoLib.album === "" })
                for (const a of PhotoLib.albums.slice(0, 8))
                    r.push({ t: a.n, act: "phalb:" + a.n, check: PhotoLib.album === a.n })
            }
            r.push({ t: "Remove “" + defs[menuTarget].name + "”", act: "remove" })
        }
        r.push({ t: "Edit Widgets…", act: "edit" })
        if (items.length > 0) r.push({ t: hidden ? "Show Widgets" : "Hide Widgets", act: "toggle" })
        r.push({ t: "Clean Up", act: "clean" })
        r.push({ t: "Use Stacks", act: "stacks" })
        r.push({ t: "Change Wallpaper…", act: "wall" })
        r.push({ t: "System Settings…", act: "settings" })
        return r
    }
    function menuAct(act) {
        menuOpen = false
        if (act === "remove") remove(menuTarget)
        else if (act.indexOf("size:") === 0) { resize(menuTarget, parseInt(act.slice(5))); save() }
        else if (act === "edit") { hidden = false; editNc = false; editing = true }
        else if (act === "toggle") hidden = !hidden
        else if (act === "clean") LocalIpc.run(["desktop", "cleanUp"])
        else if (act === "stacks") LocalIpc.run(["desktop", "toggleStacks"])
        else if (act === "wall") Quickshell.execDetached(["lazure-settings", "wallpaper"])
        else if (act === "settings") Quickshell.execDetached(["lazure-settings"])
        else if (act === "phpin") PhotoLib.togglePin()
        else if (act === "phnext") PhotoLib.next()
        else if (act.indexOf("phalb:") === 0) PhotoLib.setAlbum(act.slice(6))
    }

    FileView {
        id: layoutFile
        path: w.statePath
        printErrors: false
        onLoaded: w.load(layoutFile.text())
    }
    FileView {
        id: c24
        path: w.stateDir + "/clock24"
        watchChanges: true
        printErrors: false
        onFileChanged: c24.reload()
        onLoaded: w.h24 = c24.text().trim() !== "off"
    }

    IpcHandler {
        target: "widgets"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function edit(): void { if (!w.editing) { w.hidden = false; w.editNc = false } w.editing = !w.editing }
        function editnc(): void { w.editNotif() }
        function menu(x: int, y: int): void { w.openMenu(x, y) }
        function add(id: string): void { w.add(id) }
        function toggle(): void { w.hidden = !w.hidden }
        function reset(): void { w.items = []; w.ids = []; w.save() }
        function size(id: string, i: int): void { if (w.has(id)) { w.resize(id, i); w.save() } }
    }

    SystemClock { id: clk; precision: w.liveSeconds && w.wants("clock") ? SystemClock.Seconds : SystemClock.Minutes }

    property real cpu: 0
    property var cpuHist: []
    property real mem: 0
    property int bat: -1
    property bool batPlugged: false
    property var lastCpu: null
    Process {
        id: sysProc
        command: ["sh", "-c", "head -n1 /proc/stat; grep -E '^(MemTotal|MemAvailable)' /proc/meminfo; cat /sys/class/power_supply/BAT*/capacity 2>/dev/null | head -n1 | sed 's/^/bat /'; cat /sys/class/power_supply/BAT*/status 2>/dev/null | head -n1 | sed 's/^/st /'"]
        stdout: StdioCollector {
            onStreamFinished: {
                let tot = 0, avail = 0
                for (const l of text.split("\n")) {
                    if (l.startsWith("cpu ")) {
                        const p = l.trim().split(/\s+/).slice(1).map(Number)
                        const total = p.slice(0, 8).reduce((a, b) => a + b, 0)
                        const idle = (p[3] || 0) + (p[4] || 0)
                        if (w.lastCpu) {
                            const dt = total - w.lastCpu.total, di = idle - w.lastCpu.idle
                            if (dt > 0) {
                                w.cpu = Math.max(0, Math.min(1, 1 - di / dt))
                                w.cpuHist = w.cpuHist.concat([w.cpu]).slice(-30)
                            }
                        }
                        w.lastCpu = { total: total, idle: idle }
                    } else if (l.startsWith("MemTotal")) tot = parseInt(l.split(/\s+/)[1])
                    else if (l.startsWith("MemAvailable")) avail = parseInt(l.split(/\s+/)[1])
                    else if (l.startsWith("bat ")) w.bat = parseInt(l.slice(4))
                    else if (l.startsWith("st ")) w.batPlugged = l.slice(3).trim() !== "Discharging"
                }
                if (tot > 0) w.mem = 1 - avail / tot
            }
        }
    }
    Timer {
        interval: w.wants("system") ? 3000 : 30000; repeat: true; triggeredOnStart: true
        running: w.wants("system") || w.wants("battery")
        onTriggered: if (!sysProc.running) sysProc.running = true
    }

    property var wxPlace: ({ name: "London", lat: 51.5074, lon: -0.1278 })
    property var wxData: null
    function wxCode(c) {
        if (c === 0) return "☀️"
        if (c === 1 || c === 2) return "⛅"
        if (c === 3) return "☁️"
        if (c === 45 || c === 48) return "🌫️"
        if (c >= 51 && c <= 57) return "🌦️"
        if (c >= 61 && c <= 67) return "🌧️"
        if (c >= 71 && c <= 77 || c === 85 || c === 86) return "🌨️"
        if (c >= 80 && c <= 82) return "🌦️"
        if (c >= 95) return "⛈️"
        return "☁️"
    }
    function wxLabel(c) {
        if (c === 0) return "Clear"
        if (c === 1) return "Mostly Clear"
        if (c === 2) return "Partly Cloudy"
        if (c === 3) return "Cloudy"
        if (c === 45 || c === 48) return "Fog"
        if (c >= 51 && c <= 57) return "Drizzle"
        if (c >= 61 && c <= 67) return "Rain"
        if (c >= 71 && c <= 77) return "Snow"
        if (c >= 80 && c <= 82) return "Showers"
        if (c === 85 || c === 86) return "Snow Showers"
        if (c >= 95) return "Thunderstorm"
        return "Cloudy"
    }
    function wxGrad(c, day) {
        if (c >= 95) return ["#2b2b45", "#4a4a6a"]
        if (c >= 71 && c <= 77) return day ? ["#5d7490", "#9fb2c6"] : ["#2a3550", "#4a5a78"]
        if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82)) return day ? ["#3d4b60", "#66788f"] : ["#1e2838", "#38475c"]
        if (c === 3 || c === 45 || c === 48) return day ? ["#4a5568", "#7a889b"] : ["#1d2432", "#363f50"]
        return day ? ["#1f63c4", "#5aa5f0"] : ["#0d1633", "#2b3f78"]
    }
    readonly property real wxWeekLo: {
        if (!wxData) return 0
        return Math.min.apply(null, wxData.daily.temperature_2m_min)
    }
    readonly property real wxWeekHi: {
        if (!wxData) return 1
        return Math.max.apply(null, wxData.daily.temperature_2m_max)
    }
    function wxDayName(iso) {
        const p = iso.split("-")
        return Tr.loc.dayName(new Date(+p[0], +p[1] - 1, +p[2]).getDay(), Locale.ShortFormat)
    }
    function wxPrecipText() {
        const d = wxData
        if (!d || !d.daily.precipitation_sum) return ""
        const s = d.daily.precipitation_sum
        if (s[0] > 0.05) return Tr.t("Expected today")
        for (let i = 1; i < s.length; i++)
            if (s[i] > 0.05) return Tr.t("None for %1 days").arg(i)
        return Tr.t("None for %1 days").arg(s.length)
    }
    function wxWindText() {
        const d = wxData
        if (!d || d.current.wind_speed_10m === undefined) return ""
        const dirs = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        const k = Math.round(((d.current.wind_direction_10m || 0) % 360) / 45) % 8
        return Math.round(d.current.wind_speed_10m) + " km/h " + dirs[k]
    }
    function wxFetch() {
        if (!(wants("weather") || ncHas("weather")) || wxProc.running) return
        const p = wxPlace
        wxProc.command = ["curl", "-s", "--max-time", "12",
            "https://api.open-meteo.com/v1/forecast?latitude=" + p.lat + "&longitude=" + p.lon
            + "&current=temperature_2m,weather_code,is_day,wind_speed_10m,wind_direction_10m"
            + "&hourly=temperature_2m,weather_code"
            + "&daily=temperature_2m_max,temperature_2m_min,weather_code,precipitation_sum"
            + "&timezone=auto&forecast_days=7"]
        wxProc.running = true
    }
    FileView {
        id: wxFile
        path: Quickshell.env("HOME") + "/.local/share/lazure-weather/places.json"
        watchChanges: true
        printErrors: false
        onFileChanged: wxFile.reload()
        onLoaded: {
            try {
                const o = JSON.parse(wxFile.text())
                if (Array.isArray(o.places) && o.places.length > 0 && o.places[0].lat !== undefined) {
                    w.wxPlace = o.places[0]
                    w.wxData = null
                }
            } catch (e) {}
            w.wxFetch()
        }
    }
    Process {
        id: wxProc
        stdout: StdioCollector {
            onStreamFinished: {
                try { const o = JSON.parse(text); if (o.current && o.hourly && o.daily) w.wxData = o } catch (e) {}
            }
        }
    }
    Timer {
        interval: 900000; repeat: true; triggeredOnStart: true
        running: w.wants("weather") || w.ncHas("weather")
        onTriggered: w.wxFetch()
    }

    property var remItems: []
    property var calEvents: []
    property var calCals: []
    FileView {
        id: remFile
        path: Quickshell.env("HOME") + "/.local/share/lazure-reminders/data.json"
        watchChanges: true
        printErrors: false
        onFileChanged: remFile.reload()
        onLoaded: { try { const o = JSON.parse(remFile.text()); if (Array.isArray(o.items)) w.remItems = o.items } catch (e) {} }
    }
    FileView {
        id: evFile
        path: Quickshell.env("HOME") + "/.local/share/lazure-calendar/data.json"
        watchChanges: true
        printErrors: false
        onFileChanged: evFile.reload()
        onLoaded: {
            try {
                const o = JSON.parse(evFile.text())
                if (Array.isArray(o.events)) w.calEvents = o.events
                if (Array.isArray(o.calendars)) w.calCals = o.calendars
            } catch (e) {}
        }
    }
    function eventsOn(day) {
        const a = new Date(day.getFullYear(), day.getMonth(), day.getDate()).getTime()
        const b = a + 86400000
        const out = []
        for (const ev of calEvents) {
            let cal = null
            for (const c of calCals) if (c.id === ev.cal) cal = c
            if (cal && cal.on === false) continue
            const st = new Date(ev.start)
            const dur = Math.max(0, ev.end - ev.start)
            let hit = false
            let s = ev.start
            if (!ev.repeat || ev.repeat === "none") hit = ev.start < b && ev.end > a
            else if (ev.start < b) {
                if (ev.repeat === "daily") hit = true
                else if (ev.repeat === "weekly") hit = st.getDay() === day.getDay()
                else if (ev.repeat === "monthly") hit = st.getDate() === day.getDate()
                else hit = st.getDate() === day.getDate() && st.getMonth() === day.getMonth()
                if (hit) s = new Date(day.getFullYear(), day.getMonth(), day.getDate(), st.getHours(), st.getMinutes()).getTime()
            }
            if (hit) out.push({ title: ev.title, color: cal ? cal.color : Theme.blue, allDay: !!ev.allDay, s: s, e: s + dur })
        }
        out.sort((x, y) => (x.allDay ? 0 : 1) - (y.allDay ? 0 : 1) || x.s - y.s)
        return out
    }
    function remDueToday() {
        const end = new Date(clk.date.getFullYear(), clk.date.getMonth(), clk.date.getDate()).getTime() + 86400000
        return remItems.filter(it => !it.done && it.due > 0 && it.due < end).sort((x, y) => x.due - y.due)
    }
    function remOpen() { return remItems.filter(it => !it.done).length }

    property string noteText: ""
    FileView {
        id: noteFile
        path: w.stateDir + "/widget-note.txt"
        printErrors: false
        onLoaded: w.noteText = noteFile.text()
    }
    Timer {
        id: noteSave; interval: 800
        onTriggered: Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s" "$2" > "$1"',
                                              "_", noteFile.path, w.noteText])
    }

    function pickPlayer() {
        const l = Mpris.players.values
        let best = null
        for (const p of l) {
            const spot = (p.identity || "").toLowerCase().includes("spotify")
            if (p.isPlaying && spot) return p
            if (p.isPlaying && !best) best = p
        }
        if (best) return best
        for (const p of l) if ((p.identity || "").toLowerCase().includes("spotify")) return p
        return l.length > 0 ? l[0] : null
    }
    readonly property var player: pickPlayer()
    readonly property bool playerOn: wants("player")

    property var lyricLines: []
    property int lyricIdx: -1
    property string lyricState: "idle"
    property var lyricCache: ({})
    property string lyricKey: ""
    readonly property string trackKey: player ? (player.trackArtist + "|" + player.trackTitle + "|" + Math.round(player.length)) : ""
    onTrackKeyChanged: ensureLyrics()
    onPlayerOnChanged: ensureLyrics()

    function parseLrc(txt) {
        const out = []
        for (const line of txt.split("\n")) {
            const re = /\[(\d+):(\d+(?:\.\d+)?)\]/g
            const stamps = []
            let m, last = 0
            while ((m = re.exec(line)) !== null) { stamps.push(parseInt(m[1]) * 60 + parseFloat(m[2])); last = re.lastIndex }
            if (stamps.length === 0) continue
            const t = line.slice(last).trim()
            if (t === "") continue
            for (const s of stamps) out.push({ t: s, text: t })
        }
        out.sort((a, b) => a.t - b.t)
        return out
    }
    function setLyrics(key, lines, state) {
        if (key !== lyricKey) return
        lyricCache[key] = { lines: lines, state: state }
        lyricLines = lines
        lyricState = state
        updateIdx()
    }
    function ensureLyrics() {
        if (!playerOn || !player || trackKey === "" || player.trackTitle === "") { lyricLines = []; lyricState = "idle"; lyricIdx = -1; lyricKey = ""; return }
        if (trackKey === lyricKey && lyricState !== "idle") return
        lyricKey = trackKey
        lyricIdx = -1
        const c = lyricCache[trackKey]
        if (c) { lyricLines = c.lines; lyricState = c.state; updateIdx(); return }
        lyricLines = []
        lyricState = "loading"
        getProc.running = false
        searchProc.running = false
        const artist = (player.trackArtist || "").split(",")[0].trim()
        const cmd = ["curl", "-sfG", "--max-time", "8", "-A", "lazure-quickshell-widgets", "https://lrclib.net/api/get",
                     "--data-urlencode", "artist_name=" + artist, "--data-urlencode", "track_name=" + player.trackTitle]
        if (player.trackAlbum) { cmd.push("--data-urlencode"); cmd.push("album_name=" + player.trackAlbum) }
        if (player.length > 0) { cmd.push("--data-urlencode"); cmd.push("duration=" + Math.round(player.length)) }
        getProc.key = trackKey
        getProc.command = cmd
        getProc.running = true
    }
    function handleResult(key, o) {
        if (o && typeof o.syncedLyrics === "string" && o.syncedLyrics !== "") {
            const l = parseLrc(o.syncedLyrics)
            if (l.length > 0) { setLyrics(key, l, "ok"); return true }
        }
        return false
    }
    Process {
        id: getProc
        property string key: ""
        stdout: StdioCollector {
            onStreamFinished: {
                let o = null
                try { o = JSON.parse(text) } catch (e) {}
                if (w.handleResult(getProc.key, o)) return
                if (getProc.key !== w.lyricKey) return
                const p = w.player
                if (!p) { w.setLyrics(getProc.key, [], "none"); return }
                searchProc.key = getProc.key
                searchProc.command = ["curl", "-sfG", "--max-time", "8", "-A", "lazure-quickshell-widgets", "https://lrclib.net/api/search",
                                      "--data-urlencode", "q=" + (p.trackArtist || "").split(",")[0].trim() + " " + p.trackTitle]
                searchProc.running = true
            }
        }
    }
    Process {
        id: searchProc
        property string key: ""
        stdout: StdioCollector {
            onStreamFinished: {
                let arr = []
                try { arr = JSON.parse(text) } catch (e) {}
                const len = w.player ? w.player.length : 0
                let plain = false
                if (Array.isArray(arr)) {
                    for (const o of arr) {
                        if (len > 0 && typeof o.duration === "number" && Math.abs(o.duration - len) > 4) continue
                        if (w.handleResult(searchProc.key, o)) return
                        if (typeof o.plainLyrics === "string" && o.plainLyrics !== "") plain = true
                    }
                }
                w.setLyrics(searchProc.key, [], plain ? "plain" : "none")
            }
        }
    }

    function updateIdx() {
        const L = lyricLines
        if (L.length === 0 || !player) { if (lyricIdx !== -1) lyricIdx = -1; return }
        const t = player.position + 0.25
        let lo = 0, hi = L.length - 1, r = -1
        while (lo <= hi) {
            const mid = (lo + hi) >> 1
            if (L[mid].t <= t) { r = mid; lo = mid + 1 } else hi = mid - 1
        }
        if (r !== lyricIdx) lyricIdx = r
    }
    Timer {
        interval: 250; repeat: true
        running: w.playerOn && w.player !== null && w.player.isPlaying
        onTriggered: { w.player.positionChanged(); w.updateIdx() }
    }

    Variants {
        model: w.hidden ? [] : w.ids

        PanelWindow {
            id: win
            required property string modelData
            readonly property var it: w.pos(modelData)
            readonly property var szv: w.sz(modelData)
            readonly property var wref: w

            anchors { top: true; left: true }
            margins { left: win.it ? win.it.x : 0; top: win.it ? win.it.y : 0 }
            implicitWidth: win.szv[0]
            implicitHeight: win.szv[1]
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-widgets"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: win.modelData === "notes" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            Backdrop { id: backdrop; screenW: w.sw; screenH: w.sh }

            WidgetCard {
                anchors.fill: parent
                w: win.wref; kind: win.modelData
                faceW: win.szv[0]; faceH: win.szv[1]
                visible: !w.editCover
                opacity: (w.ncOpen || w.editNc) && lensX + win.szv[0] > w.ncX - 14 ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Theme.dur(180); easing.type: Easing.OutCubic } }
                lensSource: backdrop
                lensX: win.it ? win.it.x : 0
                lensY: win.it ? win.it.y : 0
            }
        }
    }

    LazyLoader {
        active: w.editAlive
        WidgetEdit { wg: w }
    }

    LazyLoader {
        active: w.menuOpen

        PanelWindow {
            id: mw
            anchors { top: true; left: true }
            margins {
                left: Math.max(8, Math.min(w.sw - mw.implicitWidth - 8, w.menuX))
                top: Math.max(w.topLimit, Math.min(w.sh - mw.implicitHeight - 8, w.menuY))
            }
            implicitWidth: 230
            implicitHeight: mcol.implicitHeight + 16
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-menu"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            HyprlandFocusGrab {
                id: grab
                windows: [mw]
                active: false
                onCleared: w.menuOpen = false
            }
            Timer { running: true; interval: 100; onTriggered: grab.active = true }

            Glass {
                id: card
                anchors.fill: parent
                radius: 16
                scale: 0.94; opacity: 0
                transformOrigin: Item.TopLeft
                Component.onCompleted: { scale = 1; opacity = 1 }
                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 120 } }

                FocusScope {
                    anchors.fill: parent
                    focus: true
                    Keys.onEscapePressed: w.menuOpen = false
                }
                Column {
                    id: mcol
                    x: 8; y: 8
                    width: parent.width - 16
                    spacing: 2
                    Repeater {
                        model: w.menuRows
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            width: parent.width; height: 32; radius: 9
                            color: rma.containsMouse ? Theme.accent : "transparent"
                            Text {
                                x: 12; anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 34; elide: Text.ElideMiddle
                                text: Tr.t(row.modelData.t)
                                color: rma.containsMouse ? "white" : (row.modelData.act === "remove" ? Theme.danger : Theme.glassFg)
                                font.family: Theme.font; font.pixelSize: Theme.tBody
                            }
                            Icon {
                                visible: row.modelData.check === true
                                anchors.right: parent.right; anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                name: "check"; size: 12
                                color: rma.containsMouse ? "white" : Theme.glassFg
                                reactive: false
                            }
                            MouseArea {
                                id: rma
                                anchors.fill: parent; hoverEnabled: true
                                onClicked: w.menuAct(row.modelData.act)
                            }
                        }
                    }
                }
            }
        }
    }

    LazyLoader {
        active: w.editAlive
        WidgetGallery { wg: w }
    }
}
