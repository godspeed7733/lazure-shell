import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: nt
    property bool shown: false
    property var notes: []
    property string sel: ""
    property string query: ""
    property bool loading: false
    readonly property string dataPath: Quickshell.env("HOME") + "/.local/share/lazure-notes/notes.json"

    IpcHandler {
        target: "notes"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { nt.shown = !nt.shown }
        function open(): void { nt.shown = true }
        function close(): void { nt.shown = false }
        function newNote(): void { nt.shown = true; nt.newNote() }
    }

    FileView {
        id: dataFile
        path: nt.dataPath
        printErrors: false
        onLoaded: {
            try {
                const o = JSON.parse(dataFile.text())
                if (Array.isArray(o.notes)) nt.notes = o.notes
            } catch (e) {}
            nt.ensureSel()
        }
    }
    property string pendingJson: ""
    Process {
        id: saver
        stdinEnabled: true
        command: ["sh", "-c", 'mkdir -p "$(dirname "$1")"; cat > "$1"', "_", nt.dataPath]
        onStarted: { saver.write(nt.pendingJson); saver.stdinEnabled = false }
        onExited: saver.stdinEnabled = true
    }
    Timer {
        id: saveT
        interval: 400
        onTriggered: {
            if (saver.running) { saveT.restart(); return }
            nt.pendingJson = JSON.stringify({ notes: nt.notes })
            saver.running = true
        }
    }

    function byId(id) { for (const n of notes) if (n.id === id) return n; return null }
    function titleOf(n) {
        const l = (n.body || "").split("\n")[0].trim()
        return l === "" ? "New Note" : l
    }
    function previewOf(n) {
        const ls = (n.body || "").split("\n")
        for (let i = 1; i < ls.length; i++) if (ls[i].trim() !== "") return ls[i].trim()
        return "No additional text"
    }
    function newNote() {
        const n = { id: "n" + Date.now().toString(36), body: "", mod: Date.now(), pinned: false }
        notes = [n].concat(notes)
        sel = n.id
        saveT.restart()
    }
    function setBody(id, body) {
        notes = notes.map(n => n.id === id ? Object.assign({}, n, { body: body, mod: Date.now() }) : n)
        saveT.restart()
    }
    function togglePin(id) {
        notes = notes.map(n => n.id === id ? Object.assign({}, n, { pinned: !n.pinned }) : n)
        saveT.restart()
    }
    function remove(id) {
        const i = shownList.findIndex(n => n.id === id)
        notes = notes.filter(n => n.id !== id)
        const l = shownList
        sel = l.length > 0 ? l[Math.min(Math.max(i, 0), l.length - 1)].id : ""
        saveT.restart()
        ensureSel()
    }
    function ensureSel() {
        if (byId(sel) !== null) return
        if (notes.length === 0) { if (shown) newNote(); return }
        sel = shownList.length > 0 ? shownList[0].id : notes[0].id
    }
    readonly property var shownList: {
        const q = query.trim().toLowerCase()
        const a = notes.filter(n => q === "" || (n.body || "").toLowerCase().indexOf(q) >= 0)
        a.sort((x, y) => (y.pinned ? 1 : 0) - (x.pinned ? 1 : 0) || y.mod - x.mod)
        return a
    }
    function fmtDate(ms) { return Tr.loc.toString(new Date(ms), "MMMM d, yyyy 'at' HH:mm") }
    function fmtShort(ms) {
        const d = new Date(ms), n = new Date()
        if (d.toDateString() === n.toDateString()) return Tr.loc.toString(d, "HH:mm")
        if (n.getTime() - ms < 6 * 86400000) return Tr.loc.toString(d, "dddd")
        return Tr.loc.toString(d, "dd/MM/yyyy")
    }

    AppWin {
        id: win
        open: nt.shown
        title: "Notes"
        implicitWidth: 920
        implicitHeight: 620
        onCloseRequested: nt.shown = false
        onOpened: nt.ensureSel()

        Item {
            id: side
            x: 0; y: 0; width: 290; height: parent.height
            Rectangle { anchors.fill: parent; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0, 0, 0, 0.03) }
            Rectangle { x: parent.width - 1; width: 1; height: parent.height; color: Theme.stroke }

            TrafficLights { x: 18; y: 16; z: 5; onClose: nt.shown = false }
            MacField {
                id: search
                x: 14; y: 44; width: parent.width - 28
                placeholder: "Search"
                onEdited: nt.query = text
            }
            ListView {
                id: list
                x: 8; y: 88; width: parent.width - 16; height: parent.height - 96
                clip: true
                spacing: 2
                boundsBehavior: Theme.bounce
                model: nt.shownList
                delegate: Item {
                    id: row
                    required property var modelData
                    readonly property bool cur: nt.sel === modelData.id
                    width: ListView.view.width; height: 62
                    Rectangle {
                        anchors.fill: parent; radius: 12
                        color: row.cur ? Theme.yellow : (rm.containsMouse ? Theme.hover : "transparent")
                        opacity: row.cur ? 0.9 : 1
                    }
                    Column {
                        x: 12; y: 9; width: parent.width - 24
                        spacing: 2
                        Row {
                            width: parent.width; spacing: 6
                            Text {
                                width: parent.width - (row.modelData.pinned ? 18 : 0)
                                elide: Text.ElideRight
                                text: nt.titleOf(row.modelData)
                                color: row.cur ? "#1c1c1e" : Theme.fg
                                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                            }
                            Text { visible: row.modelData.pinned; text: "📌"; font.pixelSize: Theme.tSubhead }
                        }
                        Row {
                            spacing: 8; width: parent.width
                            Text {
                                text: nt.fmtShort(row.modelData.mod)
                                color: row.cur ? "#3a3a3c" : Theme.fg
                                font.family: Theme.font; font.pixelSize: Theme.tCallout
                            }
                            Text {
                                width: parent.width - 60; elide: Text.ElideRight
                                text: nt.previewOf(row.modelData)
                                color: row.cur ? "#3a3a3c" : Theme.fg2
                                font.family: Theme.font; font.pixelSize: Theme.tCallout
                            }
                        }
                    }
                    MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; onClicked: nt.sel = row.modelData.id }
                }
                Text {
                    visible: nt.shownList.length === 0
                    anchors.centerIn: parent
                    text: nt.query !== "" ? "No Results" : "No Notes"
                    color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody
                }
            }
        }

        Item {
            id: ed
            x: side.width; y: 0; width: parent.width - side.width; height: parent.height
            readonly property var cur: nt.byId(nt.sel)

            Row {
                id: tools
                anchors.right: parent.right; anchors.rightMargin: 16
                y: 14; spacing: 8
                MacBtn { icon: "plus"; text: "New"; onClicked: { nt.query = ""; search.text = ""; nt.newNote() } }
                MacBtn {
                    text: ed.cur && ed.cur.pinned ? "Unpin" : "Pin"
                    tintOn: ed.cur !== null && ed.cur.pinned; tintColor: Theme.orange
                    onClicked: if (ed.cur) nt.togglePin(ed.cur.id)
                }
                MacBtn {
                    id: delBtn
                    property bool ask: false
                    text: ask ? "Delete?" : "Delete"
                    tintOn: ask; tintColor: Theme.danger
                    onClicked: { if (!ask) { ask = true; askT.restart() } else { ask = false; if (ed.cur) nt.remove(ed.cur.id) } }
                    Timer { id: askT; interval: 2500; onTriggered: delBtn.ask = false }
                }
            }

            Item {
                visible: ed.cur !== null
                x: 0; y: 56; width: parent.width; height: parent.height - 56
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 0
                    text: ed.cur ? nt.fmtDate(ed.cur.mod) : ""
                    color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                }
                TextInput {
                    id: titleIn
                    x: 34; y: 28; width: parent.width - 68
                    color: Theme.fg; selectionColor: Theme.highlight
                    font.family: Theme.font; font.pixelSize: 24; font.letterSpacing: Theme.tracking(24); font.weight: Font.Bold
                    clip: true
                    onTextEdited: ed.push()
                    Keys.onReturnPressed: { bodyIn.forceActiveFocus(); bodyIn.cursorPosition = 0 }
                    Keys.onDownPressed: { bodyIn.forceActiveFocus(); bodyIn.cursorPosition = 0 }
                    Text {
                        visible: titleIn.text === "" && !bodyIn.activeFocus
                        text: "New Note"; color: Theme.fg2; font: titleIn.font
                    }
                }
                Flickable {
                    x: 34; y: 72; width: parent.width - 68; height: parent.height - 84
                    contentWidth: width; contentHeight: bodyIn.implicitHeight + 40
                    clip: true
                    boundsBehavior: Theme.bounce
                    TextEdit {
                        id: bodyIn
                        width: parent.width
                        wrapMode: TextEdit.Wrap
                        color: Theme.fg; selectionColor: Theme.highlight
                        font.family: Theme.font; font.pixelSize: Theme.tTitle3
                        textFormat: TextEdit.PlainText
                        onTextChanged: ed.push()
                        Keys.onUpPressed: e => { if (cursorRectangle.y < 4) { titleIn.forceActiveFocus(); titleIn.cursorPosition = titleIn.text.length } else e.accepted = false }
                    }
                }
            }

            property string loadedId: ""
            function load() {
                nt.loading = true
                const n = ed.cur
                loadedId = n ? n.id : ""
                const b = n ? (n.body || "") : ""
                const i = b.indexOf("\n")
                titleIn.text = i >= 0 ? b.slice(0, i) : b
                bodyIn.text = i >= 0 ? b.slice(i + 1) : ""
                nt.loading = false
                if (n && b === "") titleIn.forceActiveFocus()
            }
            function push() {
                if (nt.loading || loadedId === "") return
                nt.setBody(loadedId, titleIn.text + "\n" + bodyIn.text)
            }
            Connections { target: nt; function onSelChanged() { if (nt.sel !== ed.loadedId) ed.load() } }
            Component.onCompleted: load()
        }
    }
}
