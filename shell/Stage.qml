pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: sm

    property bool on: false
    property var clients: ({})
    property var groups: []
    property int nextId: 1
    property real quietUntil: 0
    property string lastAct: ""
    property real lastActAt: 0
    property bool ready: false

    readonly property string stateFile: Quickshell.env("HOME") + "/.local/state/lazure-settings/stage-manager"
    readonly property int curWs: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
    readonly property var stripGroups: groups.filter(g => g.ws === curWs).slice(0, 6)
    readonly property var knownAddrs: Object.keys(clients)

    signal willHide(var addrs)

    readonly property int stripW: 196
    property string gapsOut: ""
    function reserve(v) {
        const ws = Hyprland.workspaces.values.filter(w => w.id > 0).map(w => w.id)
        if (!ws.length) return
        Quickshell.execDetached(["sh", "-c",
            'V="$1"; shift; g=$(hyprctl getoption general:gaps_out -j | jq -r ".custom // (.int|tostring)"); ' +
            'set -- $g "$@"; t=${1:-10}; r=${2:-$t}; b=${3:-$t}; l=${4:-$r}; shift 4 2>/dev/null; ' +
            '[ "$V" = 1 ] && l=$((l + ' + stripW + ')); cmds=""; ' +
            'for w in ' + ws.join(" ") + '; do cmds="$cmds keyword workspace $w,gapsout:$t $r $b $l ;"; done; ' +
            'hyprctl --batch "$cmds" >/dev/null',
            "_", v ? "1" : "0"])
    }
    function nudge(addrs) {
        const m = Hyprland.focusedMonitor
        const minX = (m ? m.x : 0) + stripW + 8
        const cmds = []
        for (const a of addrs) {
            const c = clients[a]
            if (c && c.floating && c.x < minX) cmds.push("dispatch movewindowpixel exact " + minX + " " + c.y + ",address:" + a)
        }
        if (cmds.length) Quickshell.execDetached(["hyprctl", "--batch", cmds.join(" ; ")])
    }

    function key(c) { return /quickshell/i.test(c.cls) ? "qs:" + c.title : c.cls }
    function norm(a) { return "0x" + String(a).replace(/^0x/, "") }
    function groupOf(a) { for (const g of groups) if (g.addrs.indexOf(a) >= 0) return g; return null }
    function visibleOn(ws) {
        const out = []
        for (const a in clients) { const c = clients[a]; if (c.ws === ws && c.wsName.indexOf("special") !== 0) out.push(a) }
        out.sort((x, y) => clients[x].fh - clients[y].fh)
        return out
    }

    function setOn(v) {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; echo "$2" > "$1"', "_", stateFile, v ? "on" : "off"])
        if (v === on) return
        on = v
        if (v) { ready = false; refresh.restart() }
        else disableAll()
    }

    function hide(addrs, after) {
        if (!addrs.length) { if (after) after(); return }
        willHide(addrs)
        quietUntil = Date.now() + 700
        hideT.addrs = addrs; hideT.after = after || null
        hideT.restart()
    }
    Timer {
        id: hideT
        property var addrs: []
        property var after: null
        interval: 90
        onTriggered: {
            Quickshell.execDetached(["hyprctl", "--batch", addrs.map(a => "dispatch movetoworkspacesilent special:stage,address:" + a).join(" ; ")])
            const f = after; after = null
            if (f) f()
            refresh.restart()
        }
    }
    function show(addrs, ws, focus) {
        if (!addrs.length) return
        quietUntil = Date.now() + 700
        const cmds = addrs.slice().reverse().map(a => "dispatch movetoworkspacesilent " + ws + ",address:" + a)
        if (focus) cmds.push("dispatch focuswindow address:" + addrs[0])
        Quickshell.execDetached(["hyprctl", "--batch", cmds.join(" ; ")])
        nudge(addrs)
        refresh.restart()
    }

    function activate(id) {
        const g = groups.find(x => x.id === id)
        if (!g) return
        const ws = curWs
        const cur = visibleOn(ws)
        let gs = groups.filter(x => x.id !== id)
        if (cur.length) {
            const c0 = clients[cur[0]]
            gs = [{ id: nextId++, ws: ws, key: c0 ? key(c0) : "", addrs: cur, t: Date.now() }].concat(gs)
        }
        groups = gs
        hide(cur, () => show(g.addrs, ws, true))
    }

    function enableAll() {
        const byWs = {}
        for (const a in clients) {
            const c = clients[a]
            if (c.wsName.indexOf("special") === 0 || c.ws < 1) continue
            ;(byWs[c.ws] = byWs[c.ws] || []).push(a)
        }
        let gs = groups.slice(), toHide = []
        for (const ws in byWs) {
            const list = byWs[ws].sort((x, y) => clients[x].fh - clients[y].fh)
            const keep = key(clients[list[0]])
            const byKey = {}
            for (const a of list) { const k = key(clients[a]); if (k !== keep) (byKey[k] = byKey[k] || []).push(a) }
            for (const k in byKey) {
                gs.push({ id: nextId++, ws: +ws, key: k, addrs: byKey[k], t: Date.now() - gs.length })
                toHide = toHide.concat(byKey[k])
            }
        }
        groups = gs
        reserve(true)
        nudge(Object.keys(clients).filter(a => toHide.indexOf(a) < 0 && clients[a].wsName.indexOf("special") !== 0))
        hide(toHide)
    }
    function disableAll() {
        const gs = groups
        groups = []
        reserve(false)
        quietUntil = Date.now() + 700
        const cmds = []
        for (const g of gs) for (const a of g.addrs) cmds.push("dispatch movetoworkspacesilent " + g.ws + ",address:" + a)
        Quickshell.execDetached(["sh", "-c",
            (cmds.length ? 'hyprctl --batch "$1"; ' : '') +
            'for a in $(hyprctl -j clients | jq -r \'.[] | select(.workspace.name == "special:stage") | .address\'); do ' +
            'hyprctl dispatch movetoworkspacesilent "$2,address:$a"; done', "_", cmds.join(" ; "), String(curWs)])
        refresh.restart()
    }

    function onOpened(a) {
        const c = clients[a]
        if (!c || c.wsName.indexOf("special") === 0) return
        if (c.floating && (c.w < 520 || c.h < 360)) return
        nudge([a])
        const k = key(c)
        const same = groups.find(g => g.ws === c.ws && g.key === k)
        if (same) { activate(same.id); return }
        const others = visibleOn(c.ws).filter(x => x !== a && key(clients[x]) !== k)
        if (!others.length) return
        const c0 = clients[others[0]]
        groups = [{ id: nextId++, ws: c.ws, key: key(c0), addrs: others, t: Date.now() }].concat(groups)
        hide(others)
    }
    function onClosed(a) {
        let changed = false
        const gs = []
        for (const g of groups) {
            const i = g.addrs.indexOf(a)
            if (i < 0) { gs.push(g); continue }
            changed = true
            const rest = g.addrs.filter(x => x !== a)
            if (rest.length) gs.push(Object.assign({}, g, { addrs: rest }))
        }
        if (changed) groups = gs
    }

    property var pendingOpen: []
    Timer {
        id: openT
        interval: 220
        onTriggered: { const l = sm.pendingOpen; sm.pendingOpen = []; for (const a of l) sm.onOpened(a) }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const n = event.name
            if (n === "openwindow" || n === "closewindow" || n === "movewindowv2" || n === "workspacev2" || n === "changefloatingmode") refresh.restart()
            if (!sm.on) return
            if (n === "openwindow") {
                sm.pendingOpen = sm.pendingOpen.concat([sm.norm(event.data.split(",")[0])])
                refresh.restart(); openT.restart()
            } else if (n === "closewindow") {
                sm.onClosed(sm.norm(event.data.trim()))
            } else if (n === "activewindowv2") {
                const d = event.data.trim()
                if (d === "") return
                const a = sm.norm(d)
                sm.lastAct = a; sm.lastActAt = Date.now()
                if (Date.now() < sm.quietUntil) return
                const g = sm.groupOf(a)
                if (g) sm.activate(g.id)
            } else if (n === "activespecial") {
                if (event.data.split(",")[0] !== "special:stage") return
                Quickshell.execDetached(["hyprctl", "dispatch", "togglespecialworkspace", "stage"])
                const g = sm.groupOf(sm.lastAct)
                if (g && Date.now() - sm.lastActAt < 600) sm.activate(g.id)
            }
        }
    }

    Timer { id: refresh; interval: 120; onTriggered: if (!cl.running) cl.running = true }
    Process {
        id: cl
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                let arr = []
                try { arr = JSON.parse(text) } catch (e) { return }
                const m = {}
                const stage = []
                for (const c of arr) {
                    if (!c.mapped) continue
                    const a = sm.norm(c.address)
                    const wsName = c.workspace ? String(c.workspace.name) : ""
                    if (wsName === "special:minimized") continue
                    m[a] = { cls: String(c["class"] || ""), title: String(c.title || ""), ws: c.workspace ? c.workspace.id : 0,
                             wsName: wsName, w: c.size ? c.size[0] : 800, h: c.size ? c.size[1] : 500,
                             floating: !!c.floating, x: c.at ? c.at[0] : 0, y: c.at ? c.at[1] : 0, fh: c.focusHistoryID !== undefined ? c.focusHistoryID : 99 }
                    if (wsName === "special:stage") stage.push(a)
                }
                sm.clients = m
                if (sm.on) {
                    const orphans = stage.filter(a => !sm.groupOf(a))
                    if (orphans.length) {
                        const byKey = {}
                        for (const a of orphans) { const k = sm.key(m[a]); (byKey[k] = byKey[k] || []).push(a) }
                        let gs = sm.groups.slice()
                        for (const k in byKey) gs.push({ id: sm.nextId++, ws: sm.curWs, key: k, addrs: byKey[k], t: 0 })
                        sm.groups = gs
                    }
                    const gs2 = sm.groups.map(g => Object.assign({}, g, { addrs: g.addrs.filter(a => m[a]) })).filter(g => g.addrs.length)
                    if (gs2.length !== sm.groups.length || gs2.some((g, i) => g.addrs.length !== sm.groups[i].addrs.length)) sm.groups = gs2
                    if (sm.ready === false && sm.pendingEnable) { sm.pendingEnable = false; enableT.restart() }
                } else if (stage.length) {
                    sm.disableAll()
                }
            }
        }
    }
    property bool pendingEnable: false
    Timer { id: enableT; interval: 350; onTriggered: { sm.ready = true; sm.enableAll() } }
    onOnChanged: if (on) pendingEnable = true

    FileView {
        path: sm.stateFile
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const v = text().trim() === "on"
            if (v !== sm.on) { sm.on = v; if (!v) sm.disableAll() }
            refresh.restart()
        }
        onLoadFailed: refresh.restart()
    }

    IpcHandler {
        target: "stage"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { sm.setOn(!sm.on) }
        function on(): void { sm.setOn(true) }
        function off(): void { sm.setOn(false) }
        function next(): void { if (sm.stripGroups.length) sm.activate(sm.stripGroups[0].id) }
    }
}
