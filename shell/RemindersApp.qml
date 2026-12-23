import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: rm
    property bool shown: false
    property var lists: [ { id: "rem", name: "Reminders", color: Theme.blue } ]
    property var items: []
    property string view: "today"
    property bool showDone: false
    property var fired: ({})
    property var now: new Date()
    readonly property string dataPath: Quickshell.env("HOME") + "/.local/share/lazure-reminders/data.json"
    readonly property var palette: ["#ff453a", "#ff9f0a", "#ffd60a", "#30d158", "#0a84ff", "#bf5af2", "#ff375f", "#8e8e93"]

    IpcHandler {
        target: "reminders"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { rm.shown = !rm.shown }
        function open(): void { rm.shown = true }
        function close(): void { rm.shown = false }
    }

    FileView {
        id: dataFile
        path: rm.dataPath
        printErrors: false
        onLoaded: {
            try {
                const o = JSON.parse(dataFile.text())
                if (Array.isArray(o.lists) && o.lists.length > 0) rm.lists = o.lists
                if (Array.isArray(o.items)) rm.items = o.items
            } catch (e) {}
        }
    }
    property string pendingJson: ""
    Process {
        id: saver
        stdinEnabled: true
        command: ["sh", "-c", 'mkdir -p "$(dirname "$1")"; cat > "$1"', "_", rm.dataPath]
        onStarted: { saver.write(rm.pendingJson); saver.stdinEnabled = false }
        onExited: saver.stdinEnabled = true
    }
    Timer {
        id: saveT
        interval: 300
        onTriggered: {
            if (saver.running) { saveT.restart(); return }
            rm.pendingJson = JSON.stringify({ lists: rm.lists, items: rm.items })
            saver.running = true
        }
    }
    function touch() { items = items.slice(); saveT.restart() }

    Timer {
        interval: 30000; repeat: true; running: true
        onTriggered: {
            rm.now = new Date()
            const t = Date.now()
            for (const it of rm.items) {
                if (it.done || !it.due || it.due > t || rm.fired[it.id] || t - it.due > 3600000) continue
                rm.fired[it.id] = true
                Quickshell.execDetached(["notify-send", "-i", "appointment-soon", "Reminder", it.title])
            }
        }
    }

    function sod(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()) }
    function listById(id) { for (const l of lists) if (l.id === id) return l; return lists[0] }
    function dayEnd() { return sod(new Date()).getTime() + 86400000 }
    function isToday(it) { return it.due > 0 && it.due < dayEnd() }
    function count(v) {
        let n = 0
        for (const it of items) {
            if (it.done) continue
            if (v === "today" && isToday(it)) n++
            else if (v === "sched" && it.due > 0) n++
            else if (v === "all") n++
            else if (v === "flag" && it.flag) n++
            else if (v.indexOf("list:") === 0 && it.list === v.slice(5)) n++
        }
        return n
    }
    readonly property var visibleItems: {
        const v = view
        const a = items.filter(it => {
            if (it.done && !showDone) return false
            if (v === "today") return isToday(it)
            if (v === "sched") return it.due > 0
            if (v === "flag") return it.flag
            if (v.indexOf("list:") === 0) return it.list === v.slice(5)
            return true
        })
        a.sort((x, y) => (x.done ? 1 : 0) - (y.done ? 1 : 0) || (x.due || 9e15) - (y.due || 9e15))
        return a
    }
    readonly property string viewTitle: {
        if (view === "today") return "Today"
        if (view === "sched") return "Scheduled"
        if (view === "all") return "All"
        if (view === "flag") return "Flagged"
        return listById(view.slice(5)).name
    }
    readonly property color viewColor: {
        if (view === "today") return Theme.blue
        if (view === "sched") return Theme.red
        if (view === "all") return "#8e8e93"
        if (view === "flag") return Theme.orange
        return listById(view.slice(5)).color
    }
    function add(title, due) {
        const t = title.trim()
        if (t === "") return
        const lid = view.indexOf("list:") === 0 ? view.slice(5) : lists[0].id
        let d = due
        if (d === 0 && view === "today") d = dayEnd() - 3600000 * 15
        items = [{ id: "r" + Date.now().toString(36) + Math.floor(Math.random() * 99), list: lid, title: t, due: d,
                   flag: view === "flag", done: false }].concat(items)
        saveT.restart()
    }
    function update(id, patch) { items = items.map(i => i.id === id ? Object.assign({}, i, patch) : i); saveT.restart() }
    function remove(id) { items = items.filter(i => i.id !== id); saveT.restart() }
    function addList(name) {
        const n = name.trim()
        if (n === "") return
        const l = { id: "l" + Date.now().toString(36), name: n, color: palette[lists.length % palette.length] }
        lists = lists.concat([l]); view = "list:" + l.id; saveT.restart()
    }
    function removeList(id) {
        if (lists.length <= 1) return
        lists = lists.filter(l => l.id !== id)
        items = items.filter(i => i.list !== id)
        if (view === "list:" + id) view = "today"
        saveT.restart()
    }
    function fmtDue(ms) {
        const d = new Date(ms), t = sod(new Date()).getTime(), ds = sod(d).getTime()
        const hm = (d.getHours() === 0 && d.getMinutes() === 0) ? "" : ", " + Tr.loc.toString(d, "HH:mm")
        if (ds === t) return "Today" + hm
        if (ds === t + 86400000) return "Tomorrow" + hm
        if (ds === t - 86400000) return "Yesterday" + hm
        return Tr.loc.toString(d, "ddd, MMM d") + hm
    }

    component SmartCard: Item {
        id: sc
        property string label: ""
        property string icon: ""
        property color tint: Theme.blue
        property int num: 0
        property bool sel: false
        signal clicked()
        Glass { anchors.fill: parent; radius: 16; hovered: sm.containsMouse; pressed: sm.pressed; rim: sc.sel ? 1.4 : 0.8 }
        Rectangle { anchors.fill: parent; radius: 16; color: sc.tint; opacity: sc.sel ? 0.28 : 0; Behavior on opacity { NumberAnimation { duration: 160 } } }
        Rectangle {
            x: 10; y: 10; width: 28; height: 28; radius: 14; color: sc.tint
            Icon { anchors.centerIn: parent; name: sc.icon; size: 14; color: "white" }
        }
        Text {
            anchors.right: parent.right; anchors.rightMargin: 12; y: 6
            text: sc.num; color: Theme.fg
            font.family: Theme.font; font.pixelSize: 24; font.letterSpacing: Theme.tracking(24); font.weight: Font.Bold
        }
        Text {
            x: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 8
            text: sc.label; color: Theme.fg2
            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
        }
        MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; onClicked: sc.clicked() }
    }

    AppWin {
        id: win
        open: rm.shown
        title: "Reminders"
        implicitWidth: 900
        implicitHeight: 640
        onCloseRequested: rm.shown = false
        onOpened: rm.now = new Date()

        Item {
            id: side
            width: 270; height: parent.height
            Rectangle { anchors.fill: parent; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0, 0, 0, 0.03) }
            Rectangle { x: parent.width - 1; width: 1; height: parent.height; color: Theme.stroke }
            TrafficLights { x: 18; y: 16; z: 5; onClose: rm.shown = false }
            Grid {
                x: 14; y: 46; columns: 2; spacing: 10
                readonly property real cw: (side.width - 28 - 10) / 2
                SmartCard { width: parent.cw; height: 62; label: "Today"; icon: "clock"; tint: Theme.blue; num: rm.count("today"); sel: rm.view === "today"; onClicked: rm.view = "today" }
                SmartCard { width: parent.cw; height: 62; label: "Scheduled"; icon: "bell"; tint: Theme.red; num: rm.count("sched"); sel: rm.view === "sched"; onClicked: rm.view = "sched" }
                SmartCard { width: parent.cw; height: 62; label: "All"; icon: "tiling"; tint: Theme.gray; num: rm.count("all"); sel: rm.view === "all"; onClicked: rm.view = "all" }
                SmartCard { width: parent.cw; height: 62; label: "Flagged"; icon: "bolt"; tint: Theme.orange; num: rm.count("flag"); sel: rm.view === "flag"; onClicked: rm.view = "flag" }
            }
            Text {
                x: 18; y: 190; text: "My Lists"
                color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
            }
            ListView {
                x: 8; y: 214; width: parent.width - 16; height: parent.height - 214 - 56
                clip: true; spacing: 2
                boundsBehavior: Theme.bounce
                model: rm.lists
                delegate: Item {
                    id: lr
                    required property var modelData
                    readonly property bool cur: rm.view === "list:" + modelData.id
                    width: ListView.view.width; height: 36
                    Rectangle { anchors.fill: parent; radius: 10; color: lr.cur ? Theme.accent : (lm.containsMouse ? Theme.hover : "transparent"); opacity: lr.cur ? 0.9 : 1 }
                    Rectangle { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; radius: 11; color: lr.modelData.color
                        Icon { anchors.centerIn: parent; name: "check"; size: 11; color: "white" } }
                    Text {
                        x: 40; width: parent.width - 90; anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight; text: lr.modelData.name
                        color: lr.cur ? "white" : Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody
                    }
                    Text {
                        anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                        text: rm.count("list:" + lr.modelData.id)
                        color: lr.cur ? "white" : Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody
                    }
                    MouseArea {
                        id: lm; anchors.fill: parent; hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: m => { if (m.button === Qt.RightButton) rm.removeList(lr.modelData.id); else rm.view = "list:" + lr.modelData.id }
                    }
                }
            }
            Item {
                x: 14; y: parent.height - 48; width: parent.width - 28; height: 34
                MacField {
                    id: newList
                    anchors.left: parent.left; anchors.right: addL.left; anchors.rightMargin: 8
                    height: 34; placeholder: "Add List (right-click to delete)"; fontSize: 12
                    onAccepted: { rm.addList(text); text = "" }
                }
                MacBtn { id: addL; anchors.right: parent.right; height: 34; icon: "plus"; onClicked: { rm.addList(newList.text); newList.text = "" } }
            }
        }

        Item {
            x: side.width; width: parent.width - side.width; height: parent.height
            Text {
                x: 30; y: 22; text: rm.viewTitle
                color: rm.viewColor; font.family: Theme.font; font.pixelSize: 32; font.letterSpacing: Theme.tracking(32); font.weight: Font.Bold
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 30; y: 20
                text: rm.count(rm.view)
                color: rm.viewColor; font.family: Theme.font; font.pixelSize: 36; font.letterSpacing: Theme.tracking(36); font.weight: Font.Bold
            }
            MacBtn {
                x: 30; y: 70
                text: rm.showDone ? "Hide Completed" : "Show Completed"
                fontSize: 12; implicitHeight: 28
                onClicked: rm.showDone = !rm.showDone
            }

            ListView {
                x: 20; y: 112; width: parent.width - 40; height: parent.height - 112 - 90
                clip: true
                boundsBehavior: Theme.bounce
                model: rm.visibleItems
                delegate: Item {
                    id: ir
                    required property var modelData
                    readonly property color lc: rm.listById(modelData.list).color
                    width: ListView.view.width; height: 48
                    Rectangle { x: 44; y: parent.height - 1; width: parent.width - 44; height: 1; color: Theme.stroke }
                    Rectangle {
                        x: 10; anchors.verticalCenter: parent.verticalCenter
                        width: 22; height: 22; radius: 11
                        color: ir.modelData.done ? ir.lc : "transparent"
                        border.width: 2; border.color: ir.lc
                        Behavior on color { ColorAnimation { duration: 160 } }
                        Icon { anchors.centerIn: parent; name: "check"; size: 11; color: "white"; opacity: ir.modelData.done ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 140 } } }
                        MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: rm.update(ir.modelData.id, { done: !ir.modelData.done }) }
                    }
                    Column {
                        x: 44; width: parent.width - 44 - 90; anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: ir.modelData.title
                            color: ir.modelData.done ? Theme.fg2 : Theme.fg
                            font.family: Theme.font; font.pixelSize: 14
                            font.strikeout: false
                        }
                        Text {
                            visible: ir.modelData.due > 0
                            text: rm.fmtDue(ir.modelData.due)
                            color: !ir.modelData.done && ir.modelData.due < Date.now() ? Theme.red : Theme.fg2
                            font.family: Theme.font; font.pixelSize: Theme.tSubhead
                        }
                    }
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Item {
                            width: 28; height: 28
                            Icon { anchors.centerIn: parent; name: "bolt"; size: 14; color: ir.modelData.flag ? Theme.orange : Theme.fg2; opacity: ir.modelData.flag || im.containsMouse ? 1 : 0.35 }
                            MouseArea { id: im; anchors.fill: parent; hoverEnabled: true; onClicked: rm.update(ir.modelData.id, { flag: !ir.modelData.flag }) }
                        }
                        Item {
                            width: 28; height: 28
                            Icon { anchors.centerIn: parent; name: "close"; size: 14; reactive: false; color: Theme.fg2; opacity: dm.containsMouse ? 1 : 0.35 }
                            MouseArea { id: dm; anchors.fill: parent; hoverEnabled: true; onClicked: rm.remove(ir.modelData.id) }
                        }
                    }
                }
                Text {
                    visible: rm.visibleItems.length === 0
                    anchors.centerIn: parent
                    text: "No Reminders"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: 14
                }
            }

            Item {
                id: addBar
                property int dueChoice: 0
                x: 30; y: parent.height - 78; width: parent.width - 60; height: 64
                MacField {
                    id: titleIn
                    width: parent.width; height: 34
                    placeholder: "New Reminder…"; fontSize: 14
                    onAccepted: {
                        let d = 0
                        const t = rm.sod(new Date()).getTime()
                        if (addBar.dueChoice === 1) d = t + 9 * 3600000
                        else if (addBar.dueChoice === 2) d = t + 86400000 + 9 * 3600000
                        rm.add(text, d)
                        text = ""
                    }
                }
                Row {
                    y: 40; spacing: 8
                    Repeater {
                        model: [ { t: "No Date", v: 0 }, { t: "Today", v: 1 }, { t: "Tomorrow", v: 2 } ]
                        delegate: MacBtn {
                            required property var modelData
                            text: modelData.t; fontSize: 12; implicitHeight: 24
                            tintOn: addBar.dueChoice === modelData.v; tintColor: rm.viewColor
                            onClicked: addBar.dueChoice = modelData.v
                        }
                    }
                }
            }
        }
    }
}
