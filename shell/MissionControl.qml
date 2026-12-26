import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root

    property bool shown: false
    property var dock: null
    property string app: ""
    property int cur: 0
    property int sel: 1
    property var wins: []
    property string winsKey: ""
    property double closedAt: 0

    property string dragAddr: ""
    property string dragTitle: ""
    property point dragPos: Qt.point(0, 0)

    property bool warm: false
    Timer { running: true; interval: 4000; onTriggered: { root.warm = !root.shown; warmOff.start() } }
    Timer { id: warmOff; interval: 400; onTriggered: root.warm = false }

    property real drag: -1
    property bool follow: false
    property real drag0: 0
    property bool opening: false
    property real prog: drag >= 0 ? drag : (shown ? 1 : 0)
    Behavior on prog { enabled: !root.follow; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    Connections {
        target: Trackpad
        function onSwipeBegin(up) {
            const p = root.prog
            if (root.shown) {
                if (up === (root.app === "")) return
                root.opening = false
            } else {
                if (up ? !Trackpad.on("mission") : (!Trackpad.on("expose") || !Hyprland.activeToplevel)) return
                root.opening = true
            }
            root.follow = true
            root.drag0 = root.drag = p
            if (root.opening) { if (up) root.open(); else root.openApp(root.keyOf(Hyprland.activeToplevel)) }
            if (!root.shown) { root.follow = false; root.drag = -1 }
        }
        function onSwipeMove(mm) { if (root.follow) root.drag = Math.max(0, Math.min(1, root.drag0 + (root.opening ? mm : -mm) / 24)) }
        function onSwipeEnd(v) {
            if (!root.follow) return
            const go = Math.abs(v) > 70 ? v > 0 : (root.opening ? root.drag > 0.4 : root.drag < 0.6)
            root.follow = false
            if (go !== root.opening) root.close()
            root.drag = -1
        }
    }

    readonly property var wsIds: {
        let max = 5
        for (const w of Hyprland.workspaces.values) if (w.id > max) max = w.id
        const a = []
        for (let i = 1; i <= max; i++) a.push(i)
        return a
    }

    function addr(t) {
        const a = t.address || ""
        return a.startsWith("0x") ? a : "0x" + a
    }
    function wsOf(t) { return t.workspace ? t.workspace.id : -99 }
    function isMapped(t) {
        const o = t.lastIpcObject
        return !o || o.mapped === undefined || o.mapped
    }
    function sizeOf(t) {
        const o = t.lastIpcObject
        return (o && o.size && o.size.length === 2) ? o.size : [800, 600]
    }
    function posOf(t) {
        const o = t.lastIpcObject
        return (o && o.at && o.at.length === 2) ? o.at : [0, 0]
    }
    function titleOf(t) {
        const o = t.lastIpcObject
        return (o && o.title) ? o.title : (t.title || "")
    }
    function classOf(t) {
        const o = t.lastIpcObject
        return (o && o.class) ? o.class : ""
    }
    function iconOf(t) {
        const c = keyOf(t) || classOf(t)
        if (c === "") return ""
        const e = dock.lookup(c), f = dock.fallbackApps[c]
        return Theme.appIcon(e && e.icon ? e.icon : f ? f.icon : c.toLowerCase())
    }

    function miniWins(wsId) {
        const out = []
        for (const t of Hyprland.toplevels.values)
            if (wsOf(t) === wsId && isMapped(t)) out.push(t)
        return out
    }

    function keyOf(t) { return t.wayland ? dock.winKey(t.wayland) : "" }
    function appWins(k) {
        const out = []
        for (const t of Hyprland.toplevels.values) if (keyOf(t) === k && isMapped(t)) out.push(t)
        return out
    }
    function appName(k) {
        const e = dock.lookup(k)
        return e ? e.name : (dock.fallbackApps[k] ? dock.fallbackApps[k].name : k)
    }

    function rebuild() {
        const list = app !== "" ? appWins(app) : miniWins(sel)
        const key = (app || sel) + ":" + list.map(t => t.address).join(",")
        if (key !== winsKey) { winsKey = key; wins = list }
    }

    function computeLayout(list, W, H, mx, my, mw, mh) {
        const n = list.length
        if (n === 0 || W <= 0 || H <= 0) return []
        const lab = 30, gap = 18
        mw = Math.max(1, mw); mh = Math.max(1, mh)
        const k0 = Math.min(W / mw, (H - lab) / mh, 1)
        const b = []
        for (let i = 0; i < n; i++) {
            const p = posOf(list[i]), s = sizeOf(list[i])
            b.push({ x: (p[0] - mx) * k0, y: (p[1] - my) * k0,
                     w: Math.max(80, s[0] * k0), h: Math.max(60, s[1] * k0) })
        }
        for (let it = 0; it < 80; it++) {
            let moved = false
            for (let i = 0; i < n; i++) {
                for (let j = i + 1; j < n; j++) {
                    const A = b[i], B = b[j]
                    const ox = Math.min(A.x + A.w, B.x + B.w) - Math.max(A.x, B.x) + gap
                    const oy = Math.min(A.y + A.h + lab, B.y + B.h + lab) - Math.max(A.y, B.y) + gap
                    if (ox <= 0 || oy <= 0) continue
                    moved = true
                    if (ox < oy) {
                        const d = ox / 2 * ((A.x + A.w / 2 <= B.x + B.w / 2) ? -1 : 1)
                        A.x += d; B.x -= d
                    } else {
                        const d = oy / 2 * ((A.y + A.h / 2 <= B.y + B.h / 2) ? -1 : 1)
                        A.y += d; B.y -= d
                    }
                }
            }
            if (!moved) break
        }
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity
        for (const r of b) {
            x0 = Math.min(x0, r.x); y0 = Math.min(y0, r.y)
            x1 = Math.max(x1, r.x + r.w); y1 = Math.max(y1, r.y + r.h + lab)
        }
        const k = Math.min(W / Math.max(1, x1 - x0), H / Math.max(1, y1 - y0), 1)
        const ox = (W - (x1 - x0) * k) / 2, oy = (H - (y1 - y0) * k) / 2
        const out = []
        for (const r of b)
            out.push({ x: ox + (r.x - x0) * k, y: oy + (r.y - y0) * k, w: r.w * k, h: r.h * k })
        const rows = rowLayout(list, W, H, k0, true)
        return rows[0].w > out[0].w * 1.1 ? rows : out
    }

    function rowLayout(list, W, H, max, byPos) {
        const n = list.length, lab = 30, gap = 36
        if (n === 0 || W <= 0 || H <= 0) return []
        const s = list.map((t, i) => { const p = posOf(t), z = sizeOf(t); return { i: i, w: z[0], h: z[1], cx: p[0] + z[0] / 2, cy: p[1] + z[1] / 2 } })
        if (byPos) s.sort((a, b) => a.cy - b.cy)
        let best = null
        for (let r = 1; r <= n; r++) {
            const per = Math.ceil(n / r), rows = []
            for (let i = 0; i < n; i += per) rows.push(s.slice(i, i + per))
            const w = Math.max(...rows.map(x => x.reduce((a, b) => a + b.w, 0))), h = rows.reduce((a, x) => a + Math.max(...x.map(b => b.h)), 0)
            const k = Math.min(max, (W - gap * (per - 1)) / w, (H - lab * rows.length - gap * (rows.length - 1)) / h)
            if (!best || k > best.k) best = { k: k, rows: rows, h: h, per: per }
        }
        cols = best.per
        const k = best.k, out = []
        let y = (H - best.h * k - lab * best.rows.length - gap * (best.rows.length - 1)) / 2
        for (const row of best.rows) {
            if (byPos) row.sort((a, b) => a.cx - b.cx)
            const rh = Math.max(...row.map(b => b.h)) * k
            let x = (W - row.reduce((a, b) => a + b.w, 0) * k - gap * (row.length - 1)) / 2
            for (const b of row) { out[b.i] = { x: x, y: y + (rh - b.h * k) / 2, w: b.w * k, h: b.h * k }; x += b.w * k + gap }
            y += rh + lab + gap
        }
        return out
    }
    property int cols: 1

    function openApp(k) {
        if (!k) return
        app = k; cur = 0
        begin()
        cur = Math.max(0, wins.indexOf(Hyprland.activeToplevel))
    }
    function nextApp() {
        const ks = []
        for (const t of Hyprland.toplevels.values) { const k = keyOf(t); if (k && isMapped(t) && ks.indexOf(k) < 0) ks.push(k) }
        if (ks.length < 2) return
        app = ks[(ks.indexOf(app) + 1) % ks.length]; cur = 0
        rebuild()
    }
    function open() { app = ""; begin() }
    property string picked: ""
    property var hidden: []
    function onDesk(t) {
        const o = t.lastIpcObject
        return Hyprland.focusedWorkspace !== null && wsOf(t) === Hyprland.focusedWorkspace.id && !!o && o.at !== undefined && o.size !== undefined
    }
    function alpha(list, v, anim) {
        for (const a of list) {
            const p = "setprop address:" + addr({ address: a }) + " "
            Hyprland.dispatch(p + "no_anim " + (anim ? 0 : 1))
            Hyprland.dispatch(p + "opacity " + v)
            Hyprland.dispatch(p + "opacity_inactive " + v)
        }
    }
    function hideWin(a, anim) {
        if (!shown || hidden.indexOf(a) >= 0) return
        hidden = hidden.concat([a])
        alpha([a], 0, anim)
    }
    property var arrived: []
    function cover(a) { arrived = arrived.concat([a]); coverT.restart() }
    Timer { id: coverT; interval: 60; onTriggered: { for (const a of root.arrived) root.hideWin(a, false); root.arrived = [] } }
    function unhide() {
        if (hidden.length === 0) return
        if (picked !== "") Hyprland.dispatch("alterzorder top,address:" + addr({ address: picked }))
        alpha(hidden, 1, false)
        uncover.restart()
    }
    Timer { id: uncover; interval: 70; onTriggered: { for (const a of root.hidden) Hyprland.dispatch("setprop address:" + root.addr({ address: a }) + " no_anim 0"); root.hidden = [] } }
    onShownChanged: LocalIpc.setOpen("mission", shown)
    onHiddenChanged: if (!shown && prog <= 0.01 && hidden.length === 0 && pending !== "") afterUnmap.restart()
    Component.onCompleted: Quickshell.execDetached(["sh", "-c", 'hyprctl -j clients | jq -r ".[].address" | while read -r a; do [ "$(hyprctl getprop "address:$a" opacity)" = 0 ] && hyprctl --batch "dispatch setprop address:$a opacity 1 ; dispatch setprop address:$a opacity_inactive 1" >/dev/null; done'])

    function begin() {
        picked = ""
        if (uncover.running) { uncover.stop(); hidden = [] }
        pending = ""; afterClose.stop(); afterUnmap.stop()
        Reveal.restore("")
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
        const fw = Hyprland.focusedWorkspace
        sel = (fw && fw.id > 0) ? fw.id : 1
        winsKey = ""
        rebuild()
        shown = true
        if (app !== "") for (const t of Hyprland.toplevels.values) if (onDesk(t) && wins.indexOf(t) < 0) hideWin(t.address, true)
    }
    function close() {
        if (!shown) return
        shown = false
        const back = hidden.filter(a => !wins.some(t => t.address === a && onDesk(t)))
        if (back.length > 0) { alpha(back, 1, true); hidden = hidden.filter(a => back.indexOf(a) < 0) }
        closedAt = Date.now()
        dragAddr = ""
    }
    property string pending: ""
    function go(id) {
        pending = "workspace " + id
        close()
        afterClose.restart()
    }
    function focusWin(t) {
        pending = (wsOf(t) < 0 ? "restore " : "focuswindow address:") + addr(t)
        picked = t.address
        close()
        afterClose.restart()
    }
    Timer {
        id: afterClose
        interval: 900
        onTriggered: root.flushPending()
    }
    Timer { id: afterUnmap; interval: 60; onTriggered: root.flushPending() }
    onProgChanged: if (!shown && prog <= 0.01 && !follow) { if (hidden.length > 0) unhide(); else if (pending !== "") afterUnmap.restart() }
    function flushPending() {
        afterClose.stop(); afterUnmap.stop()
        if (pending.indexOf("restore ") === 0) dock.genie.restore(pending.slice(8))
        else if (pending !== "") Hyprland.dispatch(pending)
        pending = ""
    }
    function closeWin(t) {
        Hyprland.dispatch("closewindow address:" + addr(t))
        afterAction.restart()
    }
    function moveWin(t, id) {
        Hyprland.dispatch("movetoworkspacesilent " + id + ",address:" + addr(t))
        afterAction.restart()
    }
    function select(id) { sel = id; rebuild() }

    onSelChanged: rebuild()

    Timer {
        id: afterAction
        interval: 160
        onTriggered: { Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces(); rebuildSoon.restart() }
    }
    Timer { id: rebuildSoon; interval: 120; onTriggered: root.rebuild() }

    Timer {
        interval: 700
        repeat: true
        running: root.shown
        onTriggered: { Hyprland.refreshToplevels(); root.rebuild() }
    }
    Timer { interval: 150; running: root.shown; repeat: false; onTriggered: root.rebuild() }

    IpcHandler {
        target: "mission"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void {
            if (root.shown) root.close()
            else if (Date.now() - root.closedAt > 250) root.open()
        }
        function open(): void { root.open() }
        function app(): void {
            if (root.shown) root.close()
            else if (Date.now() - root.closedAt > 250 && Hyprland.activeToplevel) root.openApp(root.keyOf(Hyprland.activeToplevel))
        }
        function appOf(key: string): void { root.openApp(key) }
        function close(): void { root.close() }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            readonly property var mon: Hyprland.monitorFor(modelData)
            readonly property bool mine: mon ? mon.focused : false
            property bool live: false

            Connections {
                target: root
                function onShownChanged() { if (root.shown) win.live = win.mine }
            }

            visible: (live && (root.shown || root.prog > 0.01 || root.hidden.length > 0)) || root.warm
            mask: root.warm && !root.shown ? nothing : null
            Region { id: nothing }
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-mission"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (root.shown && win.live) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            function cardAt(p) {
                if (root.app !== "") return 0
                for (let i = 0; i < stripRep.count; i++) {
                    const it = stripRep.itemAt(i)
                    if (!it) continue
                    const q = ov.mapToItem(it, p.x, p.y)
                    if (q.x >= 0 && q.x <= it.width && q.y >= 0 && q.y <= it.height) return it.wsId
                }
                return 0
            }

            Item {
                id: ov
                anchors.fill: parent
                focus: true
                onVisibleChanged: if (visible) forceActiveFocus()

                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_Escape) { root.close(); e.accepted = true }
                    else if (root.app !== "") {
                        const n = root.wins.length
                        if (e.key === Qt.Key_Tab) root.nextApp()
                        else if (n > 0 && e.key === Qt.Key_Right) root.cur = (root.cur + 1) % n
                        else if (n > 0 && e.key === Qt.Key_Left) root.cur = (root.cur + n - 1) % n
                        else if (e.key === Qt.Key_Down) root.cur = Math.max(0, Math.min(n - 1, root.cur + root.cols))
                        else if (e.key === Qt.Key_Up) root.cur = Math.max(0, root.cur - root.cols)
                        else if (n > 0 && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) root.focusWin(root.wins[root.cur])
                        e.accepted = true
                    }
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { root.go(root.sel); e.accepted = true }
                    else if (e.key === Qt.Key_Right) { root.select(Math.min(root.wsIds.length, root.sel + 1)); e.accepted = true }
                    else if (e.key === Qt.Key_Left) { root.select(Math.max(1, root.sel - 1)); e.accepted = true }
                    else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_9) {
                        const n = e.key - Qt.Key_0
                        if (n <= root.wsIds.length) root.select(n)
                        e.accepted = true
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    opacity: root.prog
                    color: Theme.dark ? Qt.rgba(0.04, 0.05, 0.08, 0.34) : Qt.rgba(1, 1, 1, 0.28)
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.close()
                }

                Rectangle {
                    visible: root.app === ""
                    width: parent.width
                    height: 188
                    y: -188 * (1 - root.prog)
                    color: Theme.dark ? Qt.rgba(0.12, 0.12, 0.13, 0.72) : Qt.rgba(0.96, 0.95, 0.94, 0.80)
                }
                Row {
                    visible: root.app !== ""
                    opacity: root.prog
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 64
                    spacing: 10
                    Image { anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; sourceSize: Qt.size(56, 56); source: root.wins.length > 0 ? root.iconOf(root.wins[0]) : ""; visible: source != "" }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: root.app !== "" ? root.appName(root.app) : ""; color: Theme.fg; font.family: Theme.font; font.pixelSize: 20; font.weight: Font.Bold }
                }
                Row {
                    id: strip
                    visible: root.app === ""
                    opacity: root.prog
                    spacing: 26
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 68 - 24 * (1 - root.prog)

                    readonly property real cardH: 98
                    readonly property real aspect: win.width > 0 && win.height > 0 ? win.width / win.height : 16 / 9
                    readonly property real cardW: Math.round(cardH * aspect)

                    Repeater {
                        id: stripRep
                        model: root.wsIds

                        Item {
                            id: card
                            required property int modelData
                            readonly property int wsId: modelData
                            readonly property bool isSel: root.sel === wsId
                            readonly property bool dropHover: root.dragAddr !== "" && win.cardAt(root.dragPos) === wsId
                            readonly property real monX: win.mon && win.mon.lastIpcObject ? (win.mon.lastIpcObject.x || 0) : 0
                            readonly property real monY: win.mon && win.mon.lastIpcObject ? (win.mon.lastIpcObject.y || 0) : 0
                            width: strip.cardW
                            height: strip.cardH + 22

                            Glass {
                                id: g
                                width: parent.width
                                height: strip.cardH
                                radius: 5
                                hovered: cma.containsMouse || card.dropHover
                                scale: card.dropHover ? 1.05 : 1

                                Item {
                                    anchors.fill: parent
                                    anchors.margins: 5
                                    Repeater {
                                        model: root.miniWins(card.wsId)
                                        Rectangle {
                                            required property var modelData
                                            readonly property var p: root.posOf(modelData)
                                            readonly property var s: root.sizeOf(modelData)
                                            readonly property real k: parent.width / Math.max(1, win.width)
                                            x: (p[0] - card.monX) * k
                                            y: (p[1] - card.monY) * k
                                            width: Math.max(4, s[0] * k)
                                            height: Math.max(4, s[1] * k)
                                            radius: 3
                                            color: Qt.rgba(1, 1, 1, 0.22)
                                            border.width: 1
                                            border.color: Qt.rgba(1, 1, 1, 0.35)
                                            opacity: root.dragAddr === modelData.address ? 0.3 : 1
                                        }
                                    }
                                }
                            }
                            Rectangle {
                                anchors.fill: g
                                radius: 5
                                color: "transparent"
                                border.width: 2
                                border.color: Theme.accent
                                opacity: card.isSel || card.dropHover ? 1 : 0
                                scale: g.scale
                                Behavior on opacity { NumberAnimation { duration: 140 } }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                text: "Desktop " + card.wsId
                                color: Theme.fg
                                opacity: card.isSel ? 1 : 0.65
                                font.family: Theme.font
                                font.pixelSize: Theme.tCallout
                                font.weight: Font.Medium
                            }
                            MouseArea {
                                id: cma
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: card.isSel ? root.go(card.wsId) : root.select(card.wsId)
                            }
                        }
                    }
                }

                Item {
                    id: grid
                    anchors {
                        top: parent.top; topMargin: root.app !== "" ? 120 : 68 + strip.height + 40
                        bottom: parent.bottom; bottomMargin: 100
                        left: parent.left; leftMargin: 90
                        right: parent.right; rightMargin: 90
                    }
                    readonly property var layout: root.app !== "" ? root.rowLayout(root.wins, width, height, 0.85, false) : root.computeLayout(root.wins, width, height,
                                      win.mon && win.mon.lastIpcObject ? (win.mon.lastIpcObject.x || 0) : 0,
                                      win.mon && win.mon.lastIpcObject ? (win.mon.lastIpcObject.y || 0) : 0,
                                      win.width, win.height)

                    Text {
                        anchors.centerIn: parent
                        opacity: root.prog
                        visible: root.wins.length === 0
                        text: Tr.t("No Windows")
                        color: Theme.fg2
                        font.family: Theme.font
                        font.pixelSize: 20
                        font.weight: Font.Medium
                    }

                    Repeater {
                        model: root.wins

                        Item {
                            id: th
                            required property var modelData
                            required property int index
                            readonly property var lay: grid.layout[index] || ({ x: 0, y: 0, w: 0, h: 0 })
                            readonly property bool hot: (root.app !== "" ? root.cur === index : tma.containsMouse) && root.dragAddr === ""
                            readonly property bool beingDragged: root.dragAddr === modelData.address

                            readonly property var geo: modelData.lastIpcObject
                            readonly property bool here: win.live && root.onDesk(modelData) && lay.w > 0
                            readonly property bool ready: here && root.shown && shot.hasContent
                            onReadyChanged: if (ready) root.cover(modelData.address)
                            readonly property real p: here ? root.prog : 1
                            function mix(from, to) { return from + (to - from) * p }
                            x: here ? mix(geo.at[0] - win.modelData.x - grid.x, lay.x) : lay.x
                            y: here ? mix(geo.at[1] - win.modelData.y - grid.y, lay.y) : lay.y
                            width: here ? mix(geo.size[0], lay.w) : lay.w
                            height: here ? mix(geo.size[1], lay.h) : lay.h
                            z: root.prog === 1 ? 0 : root.picked === modelData.address ? 1 : geo && geo.focusHistoryID !== undefined ? -geo.focusHistoryID : 0
                            Behavior on x { enabled: root.prog === 1; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            Behavior on y { enabled: root.prog === 1; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            Behavior on width { enabled: root.prog === 1; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            Behavior on height { enabled: root.prog === 1; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                            opacity: beingDragged ? 0.3 : (here ? 1 : root.prog)
                            scale: (here ? 1 : 0.9 + 0.1 * root.prog) * (hot && root.prog === 1 ? 1.025 : 1)
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -2
                                radius: 14
                                color: Qt.rgba(0, 0, 0, 0.28)
                                opacity: (th.hot ? 0.9 : 0.6) * root.prog
                            }

                            ScreencopyView {
                                id: shot
                                anchors.fill: parent
                                captureSource: th.modelData.wayland
                                live: true
                            }

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -3
                                radius: 13
                                color: "transparent"
                                border.width: 3
                                border.color: Theme.accent
                                opacity: th.hot && root.prog === 1 ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 120 } }
                            }

                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: parent.height + 8
                                opacity: root.prog
                                spacing: 7
                                Image {
                                    width: 18; height: 18
                                    source: root.iconOf(th.modelData)
                                    visible: source != ""
                                    sourceSize: Qt.size(36, 36)
                                    smooth: true
                                }
                                Text {
                                    width: Math.min(implicitWidth, Math.max(60, th.width - 30))
                                    text: root.titleOf(th.modelData) || root.classOf(th.modelData)
                                    elide: Text.ElideRight
                                    color: Theme.fg
                                    font.family: Theme.font
                                    font.pixelSize: Theme.tCallout
                                    font.weight: Font.Medium
                                }
                            }

                            MouseArea {
                                id: tma
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                onContainsMouseChanged: if (containsMouse && root.prog === 1) root.cur = th.index
                                property point p0
                                property bool dragging: false
                                property bool moved: false

                                onPressed: (e) => { p0 = Qt.point(e.x, e.y); dragging = false; moved = false }
                                onPositionChanged: (e) => {
                                    if (!pressed) return
                                    if (!dragging && Math.abs(e.x - p0.x) + Math.abs(e.y - p0.y) > 12) {
                                        dragging = true
                                        moved = true
                                        root.dragAddr = th.modelData.address
                                        root.dragTitle = root.titleOf(th.modelData) || root.classOf(th.modelData)
                                    }
                                    if (dragging) root.dragPos = tma.mapToItem(ov, e.x, e.y)
                                }
                                onReleased: (e) => {
                                    if (dragging) {
                                        const target = win.cardAt(root.dragPos)
                                        if (target > 0 && target !== root.sel) root.moveWin(th.modelData, target)
                                        dragging = false
                                        root.dragAddr = ""
                                    }
                                }
                                onClicked: (e) => {
                                    if (e.button === Qt.MiddleButton) root.closeWin(th.modelData)
                                    else if (!moved) root.focusWin(th.modelData)
                                }
                            }

                            Rectangle {
                                x: -9; y: -9
                                width: 26; height: 26
                                radius: 13
                                visible: (th.hot || xma.containsMouse) && root.prog === 1
                                color: xma.containsMouse ? Theme.danger : Qt.rgba(0.15, 0.15, 0.17, 0.85)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.25)
                                Icon { anchors.centerIn: parent; name: "close"; size: 13; reactive: false; color: "white" }
                                MouseArea {
                                    id: xma
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: root.closeWin(th.modelData)
                                }
                            }
                        }
                    }
                }

                Glass {
                    id: ghost
                    visible: root.dragAddr !== ""
                    width: 190; height: 44
                    radius: 14
                    x: root.dragPos.x - width / 2
                    y: root.dragPos.y - height / 2
                    z: 100
                    Text {
                        anchors.fill: parent
                        anchors.margins: 12
                        verticalAlignment: Text.AlignVCenter
                        text: root.dragTitle
                        elide: Text.ElideRight
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.tCallout
                        font.weight: Font.Medium
                    }
                }
            }
        }
    }
}
