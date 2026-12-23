import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root

    property bool shown: false
    property int sel: 1
    property var wins: []
    property string winsKey: ""
    property double closedAt: 0

    property string dragAddr: ""
    property string dragTitle: ""
    property point dragPos: Qt.point(0, 0)

    property real prog: shown ? 1 : 0
    Behavior on prog { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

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
        const c = classOf(t)
        if (c === "") return ""
        const e = DesktopEntries.heuristicLookup(c)
        return Quickshell.iconPath(e && e.icon ? e.icon : c.toLowerCase(), true) || ""
    }

    function miniWins(wsId) {
        const out = []
        for (const t of Hyprland.toplevels.values)
            if (wsOf(t) === wsId && isMapped(t)) out.push(t)
        return out
    }

    function rebuild() {
        const list = miniWins(sel)
        const key = sel + ":" + list.map(t => t.address).join(",")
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
        return out
    }

    function open() {
        pending = ""; afterClose.stop(); afterUnmap.stop()
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
        const fw = Hyprland.focusedWorkspace
        sel = (fw && fw.id > 0) ? fw.id : 1
        winsKey = ""
        rebuild()
        shown = true
    }
    function close() {
        if (!shown) return
        shown = false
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
        pending = "focuswindow address:" + addr(t)
        close()
        afterClose.restart()
    }
    Timer {
        id: afterClose
        interval: 900
        onTriggered: root.flushPending()
    }
    Timer { id: afterUnmap; interval: 60; onTriggered: root.flushPending() }
    onProgChanged: if (!shown && prog <= 0.01 && pending !== "") afterUnmap.restart()
    function flushPending() {
        afterClose.stop(); afterUnmap.stop()
        if (pending !== "") Hyprland.dispatch(pending)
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

            visible: live && (root.shown || root.prog > 0.01)
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-mission"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (root.shown && win.live) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            function cardAt(p) {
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
                opacity: root.prog
                focus: true
                onVisibleChanged: if (visible) forceActiveFocus()

                Keys.onPressed: (e) => {
                    if (e.key === Qt.Key_Escape) { root.close(); e.accepted = true }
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
                    color: Theme.dark ? Qt.rgba(0.04, 0.05, 0.08, 0.52) : Qt.rgba(1, 1, 1, 0.42)
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.close()
                }

                Rectangle {
                    width: parent.width
                    height: 188
                    y: -188 * (1 - root.prog)
                    color: Theme.dark ? Qt.rgba(0.12, 0.12, 0.13, 0.72) : Qt.rgba(0.96, 0.95, 0.94, 0.80)
                }
                Row {
                    id: strip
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
                        top: strip.bottom; topMargin: 40
                        bottom: parent.bottom; bottomMargin: 100
                        left: parent.left; leftMargin: 90
                        right: parent.right; rightMargin: 90
                    }
                    readonly property var layout: root.computeLayout(root.wins, width, height,
                                      win.mon && win.mon.lastIpcObject ? (win.mon.lastIpcObject.x || 0) : 0,
                                      win.mon && win.mon.lastIpcObject ? (win.mon.lastIpcObject.y || 0) : 0,
                                      win.width, win.height)

                    Text {
                        anchors.centerIn: parent
                        visible: root.wins.length === 0
                        text: "No Windows"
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
                            readonly property bool hot: tma.containsMouse && root.dragAddr === ""
                            readonly property bool beingDragged: root.dragAddr === modelData.address

                            x: lay.x; y: lay.y; width: lay.w; height: lay.h
                            Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                            opacity: beingDragged ? 0.3 : 1
                            scale: (0.9 + 0.1 * root.prog) * (hot ? 1.025 : 1)
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -2
                                radius: 14
                                color: Qt.rgba(0, 0, 0, 0.28)
                                opacity: th.hot ? 0.9 : 0.6
                            }

                            ScreencopyView {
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
                                opacity: th.hot ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 120 } }
                            }

                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: parent.height + 8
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
                                visible: th.hot || xma.containsMouse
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
