import QtQuick
import Quickshell
import Quickshell.Io
import "fmt.js" as Fmt

Scope {
    id: tmApp
    property bool shown: false
    readonly property string home: Quickshell.env("HOME")
    property var snaps: []
    property string snap: ""
    property string rel: ""
    property var entries: []
    property string sel: ""
    property bool loading: false
    property string listedDir: ""

    readonly property string base: snap === "" ? home : Backups.root + "/" + snap
    readonly property string cwd: base + (rel === "" ? "" : "/" + rel)

    IpcHandler {
        target: "backups"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { tmApp.shown = Backups.featureOn && !tmApp.shown }
        function open(): void { tmApp.shown = Backups.featureOn }
        function close(): void { tmApp.shown = false }
    }
    onShownChanged: if (shown) { Backups.refresh(); loadSnaps() }
    onCwdChanged: if (shown) loadDir()

    function loadSnaps() {
        if (Backups.root === "") { snaps = []; snap = ""; loadDir(); return }
        sp.command = ["sh", "-c", 'ls -1 "$1" 2>/dev/null | grep -E "^[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}$" | sort -r', "_", Backups.root]
        if (!sp.running) sp.running = true
    }
    property bool dirAgain: false
    function loadDir() {
        loading = true; sel = ""
        if (dirp.running) { dirAgain = true; return }
        startDir()
    }
    function startDir() {
        dirAgain = false
        listedDir = cwd
        dirp.command = ["find", cwd + "/", "-mindepth", "1", "-maxdepth", "1", "-not", "-name", ".*", "-printf", "%Y\t%s\t%T@\t%f\n"]
        dirp.running = true
    }
    Connections { target: Backups; function onRootChanged() { if (tmApp.shown) tmApp.loadSnaps() } }
    function enter(e) { if (e.dir) rel = rel === "" ? e.n : rel + "/" + e.n }
    function up() { if (rel !== "") { const i = rel.lastIndexOf("/"); rel = i < 0 ? "" : rel.slice(0, i) } }
    function selected() { for (const e of entries) if (e.p === sel) return e; return null }
    function restoreSel() { const e = selected(); if (e && snap !== "") Backups.restore(e.p) }
    function quickLook() {
        const l = entries.map(f => ({ path: f.p, name: f.n, dir: f.dir, size: f.size, mtime: f.mtime }))
        const i = l.findIndex(f => f.path === sel)
        if (l.length > 0) QuickLook.open(l, Math.max(0, i), k => tmApp.sel = l[k].path)
    }
    function dayLabel(n) {
        const t = Backups.snapTime(n)
        if (!t) return ""
        const d = new Date(t), now = new Date(), y = new Date(); y.setDate(now.getDate() - 1)
        if (d.toDateString() === now.toDateString()) return Tr.t("Today")
        if (d.toDateString() === y.toDateString()) return Tr.t("Yesterday")
        return d.toLocaleDateString(Tr.loc, d.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy")
    }
    function snapLabel(n) { return n === "" ? Tr.t("Now") : Backups.when(Backups.snapTime(n)) }

    Process {
        id: sp
        stdout: StdioCollector {
            onStreamFinished: {
                tmApp.snaps = text.split("\n").filter(x => x !== "")
                if (tmApp.snap !== "" && tmApp.snaps.indexOf(tmApp.snap) < 0) tmApp.snap = ""
                tmApp.loadDir()
            }
        }
    }
    Process {
        id: dirp
        onExited: if (tmApp.dirAgain) Qt.callLater(tmApp.startDir)
        stdout: StdioCollector {
            onStreamFinished: {
                if (tmApp.dirAgain) return
                const out = []
                for (const l of text.split("\n")) {
                    const a = l.split("\t")
                    if (a.length < 4) continue
                    const n = a.slice(3).join("\t")
                    out.push({ n: n, p: tmApp.listedDir + "/" + n, dir: a[0] === "d", size: parseInt(a[1]) || 0, mtime: parseFloat(a[2]) || 0 })
                }
                out.sort((x, y) => (y.dir - x.dir) || x.n.localeCompare(y.n, undefined, { numeric: true, sensitivity: "base" }))
                tmApp.entries = out
                tmApp.loading = false
            }
        }
    }

    LazyLoader {
        active: tmApp.shown
        AppWin {
            id: win
            open: tmApp.shown
            title: "Backups"
            implicitWidth: 1040
            implicitHeight: 680
            tint: "transparent"
            onCloseRequested: tmApp.shown = false

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: "#0b1026" }
                    GradientStop { position: 0.6; color: "#121a3a" }
                    GradientStop { position: 1; color: "#1d1440" }
                }
                Repeater {
                    model: 7
                    delegate: Rectangle {
                        required property int index
                        readonly property real k: Math.pow(0.82, index + 1)
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -parent.height * 0.18 * (1 - k)
                        width: parent.width * 0.78 * k; height: parent.height * 0.72 * k
                        radius: 22 * k
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.rgba(0.55, 0.65, 1, 0.16 * k)
                    }
                }
            }

            Item {
                id: v
                anchors.fill: parent
                focus: true
                Component.onCompleted: forceActiveFocus()
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Escape) tmApp.shown = false
                    else if (e.key === Qt.Key_Space) tmApp.quickLook()
                    else if (e.key === Qt.Key_Backspace || (e.key === Qt.Key_Up && (e.modifiers & Qt.ControlModifier))) tmApp.up()
                    else if (e.key === Qt.Key_Up || e.key === Qt.Key_Down) {
                        const i = tmApp.entries.findIndex(x => x.p === tmApp.sel)
                        const j = Math.max(0, Math.min(tmApp.entries.length - 1, i + (e.key === Qt.Key_Down ? 1 : -1)))
                        if (tmApp.entries[j]) { tmApp.sel = tmApp.entries[j].p; list.positionViewAtIndex(j, ListView.Contain) }
                    }
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { const s = tmApp.selected(); if (s && s.dir) tmApp.enter(s) }
                    else return
                    e.accepted = true
                }

                Item {
                    id: bar
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 14; rightMargin: 14; topMargin: 12 }
                    height: 40
                    Capsule {
                        id: navC
                        anchors.verticalCenter: parent.verticalCenter
                        IconBtn { icon: "close"; fg: "white"; onClicked: tmApp.shown = false }
                        IconBtn { icon: "back"; fg: "white"; active: tmApp.rel !== ""; onClicked: tmApp.up() }
                    }
                    Column {
                        anchors.centerIn: parent
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Backups"
                            color: "white"; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: tmApp.snapLabel(tmApp.snap) + "  ·  ~/" + tmApp.rel
                            color: Qt.rgba(1, 1, 1, 0.6); font.family: Theme.font; font.pixelSize: Theme.tSubhead
                        }
                    }
                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        MacBtn { text: Tr.t("Back Up Now"); fg: "white"; visible: !Backups.running && Backups.destOk; onClicked: Backups.backupNow() }
                        MacBtn { text: Tr.t("Stop Backup") + " (" + Math.round(Backups.pct) + "%)"; fg: "white"; visible: Backups.running; onClicked: Backups.stop() }
                        MacBtn {
                            text: Tr.t("Restore")
                            tintOn: tmApp.snap !== "" && tmApp.sel !== ""
                            fg: "white"
                            opacity: tintOn ? 1 : 0.45
                            onClicked: if (tintOn) tmApp.restoreSel()
                        }
                    }
                }

                Rectangle {
                    id: card
                    anchors { left: parent.left; top: bar.bottom; bottom: parent.bottom; right: tl.left; margins: 18; rightMargin: 10 }
                    radius: 18
                    color: Theme.dark ? Qt.rgba(0.11, 0.11, 0.13, 0.92) : Qt.rgba(0.97, 0.97, 0.98, 0.95)
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
                    clip: true

                    Row {
                        id: hdr
                        x: 14; y: 10
                        width: parent.width - 28; height: 22
                        Text { width: hdr.width - 290; text: Tr.t("Name"); color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold }
                        Text { width: 190; text: Tr.t("Date Modified"); color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold }
                        Text { width: 100; horizontalAlignment: Text.AlignRight; text: Tr.t("Size"); color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold }
                    }
                    Rectangle { anchors { left: parent.left; right: parent.right; top: hdr.bottom } height: 1; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08) }

                    ListView {
                        id: list
                        anchors { left: parent.left; right: parent.right; top: hdr.bottom; bottom: parent.bottom; margins: 6; topMargin: 4 }
                        clip: true
                        model: tmApp.entries
                        boundsBehavior: Theme.bounce
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property bool isSel: tmApp.sel === modelData.p
                            width: list.width; height: 28; radius: 7
                            color: isSel ? Theme.accent : (index % 2 ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.025) : Qt.rgba(0, 0, 0, 0.025)) : "transparent")
                            FileGlyph { x: 8; anchors.verticalCenter: parent.verticalCenter; size: 18; entry: row.modelData; onAccent: row.isSel }
                            Text {
                                x: 34; width: list.width - 290 - 26; anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.n; elide: Text.ElideMiddle
                                color: row.isSel ? "white" : Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody
                            }
                            Text {
                                x: list.width - 290 + 8; width: 190; anchors.verticalCenter: parent.verticalCenter
                                text: Fmt.date(row.modelData.mtime)
                                color: row.isSel ? "white" : Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                            }
                            Text {
                                x: list.width - 100 - 8; width: 100; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.dir ? "—" : Fmt.size(row.modelData.size)
                                color: row.isSel ? "white" : Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: { tmApp.sel = row.modelData.p; v.forceActiveFocus() }
                                onDoubleClicked: { if (row.modelData.dir) tmApp.enter(row.modelData); else tmApp.quickLook() }
                            }
                        }
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 10
                        visible: !tmApp.loading && tmApp.entries.length === 0
                        Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "backups"; size: 44; color: Theme.fg2; reactive: false }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            horizontalAlignment: Text.AlignHCenter
                            width: Math.min(card.width - 60, 420); wrapMode: Text.WordWrap
                            text: !Backups.destOk ? Backups.statusText
                                : tmApp.snaps.length === 0 ? Tr.t("No backups yet. The first backup copies everything, later ones only the changes.")
                                : Tr.t("This folder is empty in this backup.")
                            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody
                        }
                        MacBtn {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: !Backups.destOk
                            text: Tr.t("Backups Settings…")
                            onClicked: { tmApp.shown = false; Quickshell.execDetached(["lazure-settings", "backups"]) }
                        }
                    }
                }

                Item {
                    id: tl
                    anchors { right: parent.right; top: bar.bottom; bottom: parent.bottom; rightMargin: 10; topMargin: 18; bottomMargin: 18 }
                    width: 150
                    readonly property var items: tmApp.snaps.slice().reverse().concat([""])
                    ListView {
                        id: tlv
                        anchors.fill: parent
                        clip: true
                        model: tl.items
                        spacing: 0
                        verticalLayoutDirection: ListView.BottomToTop
                        boundsBehavior: Theme.bounce
                        delegate: Item {
                            id: tk
                            required property var modelData
                            required property int index
                            readonly property string name: tl.items[tl.items.length - 1 - index]
                            readonly property bool cur: tmApp.snap === name
                            readonly property bool hov: tma.containsMouse
                            readonly property string day: tk.name === "" ? "" : tmApp.dayLabel(tk.name)
                            readonly property string prevDay: {
                                const j = tl.items.length - 1 - index - 1
                                return j >= 0 && tl.items[j] !== "" ? tmApp.dayLabel(tl.items[j]) : ""
                            }
                            readonly property bool newDay: name === "" || day !== prevDay
                            width: tlv.width; height: newDay ? 26 : 12
                            Rectangle {
                                anchors.right: parent.right; anchors.rightMargin: 4
                                anchors.verticalCenter: parent.verticalCenter
                                height: tk.cur ? 4 : 3; radius: 2
                                width: tk.cur ? 46 : tk.hov ? 36 : tk.newDay ? 24 : 14
                                color: tk.cur ? "white" : Qt.rgba(1, 1, 1, tk.hov ? 0.85 : tk.newDay ? 0.55 : 0.32)
                                Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                            }
                            Text {
                                anchors.right: parent.right; anchors.rightMargin: 58
                                anchors.verticalCenter: parent.verticalCenter
                                visible: tk.newDay || tk.cur || tk.hov
                                text: tk.cur || tk.hov ? tmApp.snapLabel(tk.name) : (tk.name === "" ? Tr.t("Now") : tk.day)
                                color: tk.cur ? "white" : Qt.rgba(1, 1, 1, tk.hov ? 0.9 : 0.6)
                                font.family: Theme.font; font.pixelSize: tk.cur ? 12 : 11; font.weight: tk.cur ? Font.Bold : Font.Medium
                            }
                            MouseArea { id: tma; anchors.fill: parent; hoverEnabled: true; onClicked: { tmApp.snap = tk.name; v.forceActiveFocus() } }
                        }
                    }
                }
            }
        }
    }
}
