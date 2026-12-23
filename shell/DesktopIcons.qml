import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "fmt.js" as Fmt

Scope {
    id: di
    property var widgets: null
    readonly property string home: Quickshell.env("HOME")
    readonly property string dir: home + "/Desktop"
    readonly property string st: home + "/.local/state/lazure-settings"
    property bool showOn: true
    property bool stacks: false
    property var files: []
    property string sel: ""
    property string openStack: ""
    property var positions: ({})
    property string dragKey: ""
    property string dropFolder: ""

    readonly property var scr: Quickshell.screens && Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    readonly property real sw: scr ? scr.width : 1920
    readonly property real sh: scr ? scr.height : 1080
    Binding { target: DesktopState; property: "cells";      value: di.cells }
    Binding { target: DesktopState; property: "lay";        value: di.lay }
    Binding { target: DesktopState; property: "cw";         value: di.cw }
    Binding { target: DesktopState; property: "chh";        value: di.chh }
    Binding { target: DesktopState; property: "stackNames"; value: di.stackNames }

    readonly property real cw: 96
    readonly property real chh: 104
    readonly property real gTop: 44
    readonly property real gRight: 14
    readonly property real gBottom: 96
    readonly property int gCols: Math.max(1, Math.floor((sw - gRight - 8) / cw))
    readonly property int gRows: Math.max(1, Math.floor((sh - gTop - gBottom) / chh))
    function cellX(c) { return sw - gRight - (c + 1) * cw }
    function cellY(r) { return gTop + r * chh }

    readonly property var widgetRects: {
        const w = di.widgets
        if (!w || w.hidden || !w.items) return []
        const out = []
        for (const it of w.items) {
            const d = w.sz(it.id)
            if (d) out.push({ x: it.x - 6, y: it.y - 6, w: d[0] + 12, h: d[1] + 12 })
        }
        return out
    }
    function blocked(c, r) {
        const x = cellX(c) + 12, y = cellY(r) + 4, w = cw - 24, h = chh - 12
        for (const b of widgetRects) if (x < b.x + b.w && x + w > b.x && y < b.y + b.h && y + h > b.y) return true
        return false
    }
    function keyOf(cell) { return cell.kind === "stack" ? "stack:" + cell.key : cell.e.name }

    readonly property var lay: {
        const n = cells.length, out = new Array(n), used = {}
        const free = (c, r) => !used[c + ":" + r] && !blocked(c, r)
        const take = (i, c, r) => { used[c + ":" + r] = true; out[i] = { x: cellX(c), y: cellY(r), c: c, r: r } }
        const nearest = (c0, r0) => {
            let best = null, bd = 1e9
            for (let c = 0; c < gCols; c++) for (let r = 0; r < gRows; r++) {
                if (!free(c, r)) continue
                const d = (c - c0) * (c - c0) + (r - r0) * (r - r0)
                if (d < bd) { bd = d; best = [c, r] }
            }
            return best
        }
        const placed = []
        for (let i = 0; i < n; i++) {
            if (cells[i].inStack) continue
            const p = positions[keyOf(cells[i])]
            if (p) placed.push({ i: i, p: p })
        }
        placed.sort((a, b) => (b.p.t || 0) - (a.p.t || 0))
        for (const q of placed) {
            const c = Math.max(0, Math.min(gCols - 1, q.p.c)), r = Math.max(0, Math.min(gRows - 1, q.p.r))
            const b = free(c, r) ? [c, r] : nearest(c, r)
            if (b) take(q.i, b[0], b[1])
        }
        let c = 0, r = 0
        for (let i = 0; i < n; i++) {
            if (out[i]) continue
            while (c < gCols && !free(c, r)) { r++; if (r >= gRows) { r = 0; c++ } }
            if (c >= gCols) { out[i] = { x: cellX(gCols - 1), y: cellY(gRows - 1), c: gCols - 1, r: gRows - 1 }; continue }
            take(i, c, r)
        }
        return out
    }
    function cellAt(px, py) {
        const c = Math.round((sw - gRight - cw / 2 - px) / cw), r = Math.round((py - gTop - chh / 2) / chh)
        return [Math.max(0, Math.min(gCols - 1, c)), Math.max(0, Math.min(gRows - 1, r))]
    }
    function occupantAt(c, r, exceptIdx) {
        for (let i = 0; i < lay.length; i++) if (i !== exceptIdx && lay[i] && lay[i].c === c && lay[i].r === r) return i
        return -1
    }
    function hover(idx, px, py) {
        const t = cellAt(px, py), o = occupantAt(t[0], t[1], idx)
        const oc = o >= 0 ? cells[o] : null
        const me = cells[idx]
        di.dropFolder = oc && oc.kind === "file" && oc.e.dir && me.kind === "file" && oc.e.path !== me.e.path ? oc.e.path : ""
    }
    function drop(idx, px, py) {
        const me = cells[idx]
        di.dropFolder = ""
        const t = cellAt(px, py), o = occupantAt(t[0], t[1], idx)
        const oc = o >= 0 ? cells[o] : null
        if (oc && oc.kind === "file" && oc.e.dir && me.kind === "file" && !me.inStack) {
            Quickshell.execDetached(["mv", "-n", "--", me.e.path, oc.e.path + "/"])
            Qt.callLater(() => { if (!scan.running) scan.running = true })
            return
        }
        if (me.inStack) return
        if (blocked(t[0], t[1])) return
        const p = Object.assign({}, positions)
        p[keyOf(me)] = { c: t[0], r: t[1], t: Date.now() }
        positions = p
        savePositions()
    }
    function savePositions() {
        const live = {}
        for (const e of files) live[e.name] = true
        const p = {}
        for (const k in positions) if (k.indexOf("stack:") === 0 || live[k]) p[k] = positions[k]
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1"; printf %s "$2" > "$1/desktop-positions.json"', "_", di.st, JSON.stringify(p)])
    }
    function toggleStacks() {
        di.stacks = !di.stacks
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1"; printf %s "$2" > "$1/desktop-stacks"', "_", di.st, di.stacks ? "on" : "off"])
    }
    Connections {
        target: Hyprland
        function onRawEvent(ev) { if (ev.name === "activewindowv2" && di.dragKey === "") di.sel = "" }
    }
    function cleanUp() { positions = ({}); savePositions() }
    FileView {
        id: pf; path: di.st + "/desktop-positions.json"; printErrors: false
        onLoaded: { try { const o = JSON.parse(pf.text()); if (o && typeof o === "object") di.positions = o } catch (e) {} }
    }

    FileView {
        id: ef; path: di.st + "/desktop-icons"; watchChanges: true; printErrors: false
        onFileChanged: ef.reload(); onLoaded: di.showOn = ef.text().trim() !== "off"
    }
    FileView {
        id: sf; path: di.st + "/desktop-stacks"; watchChanges: true; printErrors: false
        onFileChanged: sf.reload(); onLoaded: di.stacks = sf.text().trim() === "on"
    }
    IpcHandler {
        target: "desktop"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function refresh(): void { if (!scan.running) scan.running = true }
        function cleanUp(): void { di.cleanUp() }
        function toggleStacks(): void { di.toggleStacks() }
    }

    Process {
        id: scan
        command: ["find", di.dir, "-mindepth", "1", "-maxdepth", "1", "-not", "-name", ".*", "-printf", "%Y\t%s\t%T@\t%f\n"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = []
                for (const l of text.split("\n")) {
                    const a = l.split("\t")
                    if (a.length < 4) continue
                    const n = a.slice(3).join("\t")
                    out.push({ name: n, path: di.dir + "/" + n, dir: a[0] === "d", size: parseInt(a[1]) || 0, mtime: parseFloat(a[2]) || 0 })
                }
                out.sort((x, y) => (y.dir - x.dir) || x.name.localeCompare(y.name, undefined, { numeric: true, sensitivity: "base" }))
                if (JSON.stringify(out) !== JSON.stringify(di.files)) di.files = out
            }
        }
    }
    Timer { interval: 4000; repeat: true; running: di.showOn; triggeredOnStart: true; onTriggered: if (!scan.running) scan.running = true }

    function stackOf(e) {
        if (e.dir) return ""
        const n = e.name, x = Fmt.ext(n)
        if (/^(screenshot|képernyőkép|bildschirmfoto|capture)/i.test(n) && Fmt.isImage(n)) return "screenshots"
        if (Fmt.isImage(n)) return "images"
        if (Fmt.isVideo(n)) return "movies"
        if (["mp3", "flac", "ogg", "opus", "wav", "m4a", "aac"].indexOf(x) >= 0) return "music"
        if (x === "pdf") return "pdfs"
        if (["xlsx", "xls", "ods", "csv"].indexOf(x) >= 0) return "spreadsheets"
        if (["pptx", "ppt", "odp", "key"].indexOf(x) >= 0) return "presentations"
        if (["doc", "docx", "odt", "rtf", "txt", "md", "pages"].indexOf(x) >= 0) return "documents"
        if (["zip", "tar", "gz", "xz", "zst", "7z", "rar", "bz2"].indexOf(x) >= 0) return "archives"
        if (["py", "sh", "js", "ts", "qml", "nix", "c", "h", "cpp", "rs", "go", "java", "json", "yaml", "toml", "html", "css"].indexOf(x) >= 0) return "developer"
        return "other"
    }
    readonly property var stackNames: ({
        screenshots: "Screenshots", images: "Images", movies: "Movies", music: "Music", pdfs: "PDF Documents",
        spreadsheets: "Spreadsheets", presentations: "Presentations", documents: "Documents", archives: "Archives",
        developer: "Developer", other: "Other"
    })
    readonly property var stackOrder: ["documents", "images", "screenshots", "pdfs", "spreadsheets", "presentations", "movies", "music", "developer", "archives", "other"]
    readonly property var cells: {
        if (!stacks) return files.map(e => ({ kind: "file", e: e }))
        const out = [], groups = {}
        for (const e of files) {
            const k = stackOf(e)
            if (k === "") out.push({ kind: "file", e: e })
            else (groups[k] = groups[k] || []).push(e)
        }
        for (const k of stackOrder) {
            const g = groups[k]
            if (!g) continue
            if (g.length === 1) { out.push({ kind: "file", e: g[0] }); continue }
            out.push({ kind: "stack", key: k, items: g })
            if (openStack === k) for (const e of g) out.push({ kind: "file", e: e, inStack: true })
        }
        return out
    }

    function open(e) {
        if (e.dir) Quickshell.execDetached(["lazure-files", e.path])
        else if (Fmt.isImage(e.name) || Fmt.isVideo(e.name)) LocalIpc.run(["photos", "openFile", e.path])
        else if (Fmt.isPdf(e.name)) LocalIpc.run(["preview", "openFile", e.path])
        else Quickshell.execDetached(["xdg-open", e.path])
    }
    function quickLook(e) {
        const l = files.map(f => ({ path: f.path, name: f.name, dir: f.dir, size: f.size, mtime: f.mtime }))
        QuickLook.open(l, Math.max(0, l.findIndex(f => f.path === e.path)), k => di.sel = l[k].path)
    }
    function trash(e) { Quickshell.execDetached(["gio", "trash", e.path]); di.sel = ""; Qt.callLater(() => { if (!scan.running) scan.running = true }) }

    LazyLoader {
        active: di.showOn && di.files.length > 0
        PanelWindow {
            id: win
            screen: di.scr
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-desktop"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            property var regs: []
            function rebuild() {
                const a = []
                if (menu.visible) a.push(catchRg)
                for (let i = 0; i < rep.count; i++) { const it = rep.itemAt(i); if (it) a.push(it.rg) }
                win.regs = a
            }
            mask: Region { regions: win.regs }
            Region { id: catchRg; item: catcher }
            Connections { target: menu; function onVisibleChanged() { win.rebuild() } }

            MouseArea {
                id: catcher
                anchors.fill: parent
                visible: menu.visible
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: { menu.visible = false; di.sel = "" }
            }

            Repeater {
                id: rep
                model: di.cells
                onItemAdded: Qt.callLater(win.rebuild)
                onItemRemoved: Qt.callLater(win.rebuild)
                delegate: Item {
                    id: c
                    required property var modelData
                    required property int index
                    readonly property bool isStack: modelData.kind === "stack"
                    readonly property var e: isStack ? null : modelData.e
                    readonly property bool isSel: !isStack && di.sel === e.path
                    readonly property var lp: di.lay[index] || ({ x: 0, y: 0 })
                    readonly property bool isDropTarget: !isStack && di.dropFolder !== "" && di.dropFolder === e.path
                    property bool dragging: false
                    property Region rg: Region { item: c }
                    x: lp.x
                    y: lp.y
                    z: dragging ? 10 : 0
                    width: di.cw; height: di.chh
                    Behavior on x { enabled: !c.dragging; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on y { enabled: !c.dragging; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    opacity: dragging ? 0.85 : 1
                    scale: dragging ? 1.06 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter; y: 4
                        width: 72; height: 66; radius: 10
                        color: c.isSel || c.isDropTarget ? Qt.rgba(0, 0, 0, 0.28) : "transparent"
                        border.width: c.isDropTarget ? 2 : c.isSel ? 1 : 0
                        border.color: c.isDropTarget ? Theme.accent : Qt.rgba(1, 1, 1, 0.35)
                    }
                    FileGlyph {
                        visible: !c.isStack
                        anchors.horizontalCenter: parent.horizontalCenter; y: 8
                        size: 58; thumb: true
                        entry: c.e ? { n: c.e.name, p: c.e.path, dir: c.e.dir } : null
                    }
                    Item {
                        visible: c.isStack
                        anchors.horizontalCenter: parent.horizontalCenter; y: 8
                        width: 58; height: 58
                        Repeater {
                            model: c.isStack && c.modelData.items ? Math.min(3, c.modelData.items.length) : 0
                            delegate: FileGlyph {
                                required property int index
                                readonly property var it: c.isStack && c.modelData.items ? c.modelData.items[c.modelData.items.length - 1 - index] : null
                                anchors.centerIn: parent
                                size: 52; thumb: true
                                rotation: (index - 1) * 7
                                entry: it ? { n: it.name, p: it.path, dir: false } : null
                            }
                        }
                        Rectangle {
                            anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: -4
                            width: Math.max(20, cnt.implicitWidth + 10); height: 20; radius: 10
                            color: di.openStack === c.modelData.key ? Theme.accent : Qt.rgba(0, 0, 0, 0.55)
                            Text { id: cnt; anchors.centerIn: parent; text: c.isStack ? c.modelData.items.length : ""; color: "white"; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Bold }
                        }
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter; y: 72
                        width: Math.min(lbl.implicitWidth + 10, parent.width - 4); height: lbl.height + 2; radius: 5
                        color: c.isSel ? Theme.accent : "transparent"
                        Text {
                            id: lbl
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, di.cw - 12)
                            text: c.isStack ? Tr.t(di.stackNames[c.modelData.key]) : c.e.name
                            wrapMode: Text.WrapAnywhere; maximumLineCount: 2; elide: Text.ElideMiddle
                            horizontalAlignment: Text.AlignHCenter
                            color: "white"; style: c.isSel ? Text.Normal : Text.Raised; styleColor: Qt.rgba(0, 0, 0, 0.6)
                            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                        }
                    }
                    MouseArea {
                        id: ma
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        property real gx0: 0
                        property real gy0: 0
                        property real x0: 0
                        property real y0: 0
                        property bool moved: false
                        onPressed: m => {
                            const g = mapToItem(null, m.x, m.y)
                            gx0 = g.x; gy0 = g.y; x0 = c.x; y0 = c.y; moved = false
                            if (m.button === Qt.LeftButton && !c.isStack) di.sel = c.e.path
                            menu.visible = false
                        }
                        onPositionChanged: m => {
                            if (!(pressedButtons & Qt.LeftButton)) return
                            const g = mapToItem(null, m.x, m.y)
                            const dx = g.x - gx0, dy = g.y - gy0
                            if (!c.dragging) {
                                if (dx * dx + dy * dy < 25) return
                                c.dragging = true; moved = true; di.dragKey = di.keyOf(c.modelData)
                            }
                            c.x = x0 + dx; c.y = y0 + dy
                            di.hover(c.index, c.x + di.cw / 2, c.y + di.chh / 2)
                        }
                        onReleased: m => {
                            if (!c.dragging) return
                            const cx = c.x + di.cw / 2, cy = c.y + di.chh / 2
                            c.dragging = false; di.dragKey = ""
                            di.drop(c.index, cx, cy)
                            c.x = Qt.binding(() => c.lp.x); c.y = Qt.binding(() => c.lp.y)
                        }
                        onCanceled: { c.dragging = false; di.dragKey = ""; di.dropFolder = ""; c.x = Qt.binding(() => c.lp.x); c.y = Qt.binding(() => c.lp.y) }
                        onClicked: m => {
                            if (moved) return
                            if (c.isStack) { di.openStack = di.openStack === c.modelData.key ? "" : c.modelData.key; return }
                            di.sel = c.e.path
                            if (m.button === Qt.RightButton) {
                                menu.target = c.e
                                menu.x = c.x - menu.width + 20 < 0 ? c.x + di.cw - 20 : c.x - menu.width + 20
                                menu.y = Math.min(win.height - menu.height - 8, c.y + 30)
                                menu.visible = true
                            }
                        }
                        onDoubleClicked: if (!c.isStack && !moved) di.open(c.e)
                    }
                }
            }

            Rectangle {
                id: menu
                visible: false
                z: 20
                property var target: null
                width: 200; height: mcol.height + 12; radius: 12
                color: Theme.dark ? Qt.rgba(0.16, 0.16, 0.17, 0.96) : Qt.rgba(0.98, 0.98, 0.99, 0.97)
                border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.1)
                Column {
                    id: mcol
                    x: 6; y: 6; width: parent.width - 12
                    Repeater {
                        model: [{ id: "open", t: "Open" }, { id: "ql", t: "Quick Look" }, { id: "show", t: "Show in Files" }, { id: "trash", t: "Move to Trash" },
                                { id: "sep" }, { id: "clean", t: "Clean Up" }, { id: "stacks", t: "Use Stacks" }]
                        delegate: Item {
                            required property var modelData
                            width: mcol.width; height: modelData.id === "sep" ? 9 : 28
                            Rectangle { visible: modelData.id === "sep"; anchors.centerIn: parent; width: parent.width - 16; height: 1; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.1) }
                            Rectangle { visible: modelData.id !== "sep"; anchors.fill: parent; radius: 6; color: ima.containsMouse ? Theme.accent : "transparent" }
                            Text {
                                visible: modelData.id !== "sep"
                                x: 10; anchors.verticalCenter: parent.verticalCenter
                                text: (modelData.id === "stacks" && di.stacks ? "✓ " : "") + Tr.t(modelData.t || "")
                                color: ima.containsMouse ? "white" : (modelData.id === "trash" ? Theme.danger : Theme.fg)
                                font.family: Theme.font; font.pixelSize: Theme.tBody
                            }
                            MouseArea {
                                id: ima; anchors.fill: parent; hoverEnabled: true
                                enabled: modelData.id !== "sep"
                                onClicked: {
                                    const e = menu.target; menu.visible = false
                                    if (modelData.id === "clean") { di.cleanUp(); return }
                                    if (modelData.id === "stacks") { di.toggleStacks(); return }
                                    if (!e) return
                                    if (modelData.id === "open") di.open(e)
                                    else if (modelData.id === "ql") di.quickLook(e)
                                    else if (modelData.id === "show") Quickshell.execDetached(["lazure-files", Fmt.dir(e.path)])
                                    else di.trash(e)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
