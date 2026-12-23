import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: am
    property bool shown: false
    property string sortBy: "cpu"
    property string query: ""
    property var procs: []
    property real cpuTotal: 0
    property real memTotal: 0
    property real memUsed: 0
    property real swapTotal: 0
    property real swapUsed: 0
    property string load: ""
    property int selPid: -1
    property string askKill: ""

    IpcHandler {
        target: "activity"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { am.shown = !am.shown }
        function open(): void { am.shown = true }
        function close(): void { am.shown = false }
    }

    Process {
        id: snap
        command: ["sh", "-c", `export LC_ALL=C; top -bn2 -d1 -w512 -e k -E k -o %CPU 2>/dev/null; echo MEMINFO; grep -E '^(MemTotal|MemAvailable|SwapTotal|SwapFree):' /proc/meminfo; echo LOAD; cut -d' ' -f1-3 /proc/loadavg`]
        stdout: StdioCollector { onStreamFinished: am.parse(text) }
    }
    Timer {
        interval: 2000; repeat: true; running: am.shown; triggeredOnStart: true
        onTriggered: if (!snap.running) snap.running = true
    }

    function memKiB(s) {
        const m = /^([\d.]+)([kmgtKMGT]?)$/.exec(s)
        if (!m) return 0
        const v = parseFloat(m[1]), u = m[2].toLowerCase()
        return v * (u === "m" ? 1024 : u === "g" ? 1048576 : u === "t" ? 1073741824 : 1)
    }
    function parse(text) {
        const mi = text.indexOf("\nMEMINFO")
        const top = mi >= 0 ? text.slice(0, mi) : text
        const rest = mi >= 0 ? text.slice(mi) : ""
        const blocks = top.split(/\n?top - /)
        const b = blocks[blocks.length - 1]
        const lines = b.split("\n")
        const out = []
        let inList = false
        for (const l of lines) {
            if (l.indexOf("%Cpu") === 0) {
                const m = /([\d.]+)\s*id/.exec(l)
                if (m) cpuTotal = Math.max(0, Math.min(100, 100 - parseFloat(m[1])))
            }
            if (/^\s*PID\s+USER/.test(l)) { inList = true; continue }
            if (!inList) continue
            const f = l.trim().split(/\s+/)
            if (f.length < 12) continue
            out.push({ pid: parseInt(f[0]), user: f[1], mem: memKiB(f[5]), cpu: parseFloat(f[8]) || 0, name: f.slice(11).join(" ") })
        }
        if (out.length > 0) procs = out
        const g = k => { const m = new RegExp(k + ":\\s+(\\d+)").exec(rest); return m ? parseInt(m[1]) : 0 }
        memTotal = g("MemTotal"); memUsed = memTotal - g("MemAvailable")
        swapTotal = g("SwapTotal"); swapUsed = swapTotal - g("SwapFree")
        const li = rest.indexOf("LOAD\n")
        if (li >= 0) load = rest.slice(li + 5).trim()
    }

    readonly property var rows: {
        const q = query.trim().toLowerCase()
        const a = procs.filter(p => q === "" || p.name.toLowerCase().indexOf(q) >= 0 || String(p.pid).indexOf(q) >= 0)
        const s = sortBy
        a.sort((x, y) => s === "mem" ? y.mem - x.mem : s === "name" ? x.name.localeCompare(y.name) : s === "pid" ? x.pid - y.pid : y.cpu - x.cpu)
        return a
    }
    function fmtMem(k) {
        if (k >= 1048576) return (k / 1048576).toFixed(2) + " GB"
        if (k >= 1024) return (k / 1024).toFixed(1) + " MB"
        return Math.round(k) + " KB"
    }
    function kill(sig) {
        if (selPid <= 0) return
        Quickshell.execDetached(["kill", "-" + sig, String(selPid)])
        askKill = ""
        if (!snap.running) snap.running = true
    }

    component Th: Item {
        id: th
        property string text: ""
        property bool on: false
        signal clicked()
        Text {
            anchors.verticalCenter: parent.verticalCenter
            x: 12
            text: th.text + (th.on ? "  ▾" : "")
            color: th.on ? Theme.fg : Theme.fg2
            font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold
        }
        MouseArea { anchors.fill: parent; onClicked: th.clicked() }
    }

    AppWin {
        id: win
        open: am.shown
        title: "Activity Monitor"
        implicitWidth: 860
        implicitHeight: 620
        onCloseRequested: am.shown = false

        TrafficLights { x: 18; y: 23; z: 5; onClose: am.shown = false }
        Row {
            x: 86; y: 14; spacing: 6
            Repeater {
                model: [ { k: "cpu", t: "CPU" }, { k: "mem", t: "Memory" } ]
                delegate: MacBtn { required property var modelData; text: modelData.t; tintOn: am.sortBy === modelData.k; onClicked: am.sortBy = modelData.k }
            }
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 16; y: 14; spacing: 8
            MacBtn {
                text: am.askKill === "TERM" ? "Quit?" : "Quit"
                tintOn: am.askKill === "TERM"; tintColor: Theme.orange
                opacity: am.selPid > 0 ? 1 : 0.4
                onClicked: { if (am.selPid <= 0) return; if (am.askKill === "TERM") am.kill("TERM"); else { am.askKill = "TERM"; askT.restart() } }
            }
            MacBtn {
                text: am.askKill === "KILL" ? "Force Quit?" : "Force Quit"
                tintOn: am.askKill === "KILL"; tintColor: Theme.danger
                opacity: am.selPid > 0 ? 1 : 0.4
                onClicked: { if (am.selPid <= 0) return; if (am.askKill === "KILL") am.kill("KILL"); else { am.askKill = "KILL"; askT.restart() } }
            }
            MacField { width: 180; placeholder: "Search"; onEdited: am.query = text }
            Timer { id: askT; interval: 2500; onTriggered: am.askKill = "" }
        }

        Item {
            id: tbl
            x: 16; y: 60; width: parent.width - 32; height: parent.height - 60 - 130
            Rectangle { anchors.fill: parent; radius: 14; color: Theme.dark ? Qt.rgba(0, 0, 0, 0.18) : Qt.rgba(1, 1, 1, 0.55); border.width: 1; border.color: Theme.stroke }
            Item {
                id: head
                width: parent.width; height: 28
                Th { x: 0; width: parent.width - 420; height: parent.height; text: "Process Name"; on: am.sortBy === "name"; onClicked: am.sortBy = "name" }
                Th { x: parent.width - 420; width: 90; height: parent.height; text: "% CPU"; on: am.sortBy === "cpu"; onClicked: am.sortBy = "cpu" }
                Th { x: parent.width - 330; width: 110; height: parent.height; text: "Memory"; on: am.sortBy === "mem"; onClicked: am.sortBy = "mem" }
                Th { x: parent.width - 220; width: 80; height: parent.height; text: "PID"; on: am.sortBy === "pid"; onClicked: am.sortBy = "pid" }
                Th { x: parent.width - 140; width: 140; height: parent.height; text: "User" }
                Rectangle { y: parent.height - 1; width: parent.width; height: 1; color: Theme.stroke }
            }
            ListView {
                y: 28; width: parent.width; height: parent.height - 28 - 4
                clip: true
                boundsBehavior: Theme.bounce
                model: am.rows
                delegate: Item {
                    id: pr
                    required property int index
                    required property var modelData
                    readonly property bool cur: am.selPid === modelData.pid
                    width: ListView.view.width; height: 26
                    Rectangle {
                        anchors.fill: parent; anchors.leftMargin: 4; anchors.rightMargin: 4; radius: 7
                        color: pr.cur ? Theme.accent : (pr.index % 2 === 1 ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0, 0, 0, 0.03)) : "transparent")
                    }
                    readonly property color fg: pr.cur ? "white" : Theme.fg
                    Text { x: 12; width: parent.width - 432; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: pr.modelData.name; color: pr.fg; font.family: Theme.font; font.pixelSize: Theme.tCallout }
                    Text { x: parent.width - 420 + 12; anchors.verticalCenter: parent.verticalCenter; text: pr.modelData.cpu.toFixed(1); color: pr.fg; font.family: Theme.font; font.pixelSize: Theme.tCallout }
                    Text { x: parent.width - 330 + 12; anchors.verticalCenter: parent.verticalCenter; text: am.fmtMem(pr.modelData.mem); color: pr.fg; font.family: Theme.font; font.pixelSize: Theme.tCallout }
                    Text { x: parent.width - 220 + 12; anchors.verticalCenter: parent.verticalCenter; text: pr.modelData.pid; color: pr.fg; font.family: Theme.font; font.pixelSize: Theme.tCallout }
                    Text { x: parent.width - 140 + 12; width: 120; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: pr.modelData.user; color: pr.fg; font.family: Theme.font; font.pixelSize: Theme.tCallout }
                    MouseArea { anchors.fill: parent; onClicked: { am.selPid = pr.modelData.pid; am.askKill = "" } }
                }
            }
        }

        Item {
            x: 16; y: parent.height - 120; width: parent.width - 32; height: 108
            Glass { anchors.fill: parent; radius: 20 }
            Repeater {
                model: [
                    { t: "CPU", v: am.cpuTotal, txt: am.cpuTotal.toFixed(1) + "%", c: Theme.blue },
                    { t: "Memory", v: am.memTotal > 0 ? am.memUsed / am.memTotal * 100 : 0, txt: am.fmtMem(am.memUsed) + " / " + am.fmtMem(am.memTotal), c: Theme.green },
                    { t: "Swap", v: am.swapTotal > 0 ? am.swapUsed / am.swapTotal * 100 : 0, txt: am.swapTotal > 0 ? am.fmtMem(am.swapUsed) + " / " + am.fmtMem(am.swapTotal) : "none", c: Theme.orange }
                ]
                delegate: Item {
                    required property int index
                    required property var modelData
                    x: 20; y: 12 + index * 28; width: parent.width - 260; height: 24
                    Text { width: 64; anchors.verticalCenter: parent.verticalCenter; text: modelData.t; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
                    Rectangle {
                        x: 70; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 70 - 190; height: 8; radius: 4; color: Theme.off
                        Rectangle { width: parent.width * Math.min(1, modelData.v / 100); height: parent.height; radius: 4; color: modelData.c; Behavior on width { NumberAnimation { duration: Theme.dur(400); easing.type: Easing.OutCubic } } }
                    }
                    Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: modelData.txt; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tCallout }
                }
            }
            Column {
                anchors.right: parent.right; anchors.rightMargin: 24; anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Text { anchors.right: parent.right; text: "Processes: " + am.procs.length; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tCallout }
                Text { anchors.right: parent.right; text: "Load: " + am.load; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout }
            }
        }
    }
}
