pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: tm
    readonly property string dir: Quickshell.env("HOME") + "/.local/state/lazure-settings"
    property var s: ({})
    property var disks: []
    property bool showMenu: false
    property bool featureOn: false

    readonly property bool running: s.state === "running"
    readonly property bool failed: s.state === "error"
    readonly property real pct: running ? (parseFloat(s.pct) || 0) : 0
    readonly property string dest: s.dest || ""
    readonly property string root: s.root || ""
    readonly property bool destOk: s.ok === "0"
    readonly property bool auto: s.auto === "on"
    readonly property double last: (parseFloat(s.last) || 0) * 1000
    readonly property int count: parseInt(s.count) || 0
    readonly property double free: parseFloat(s.free) || 0
    readonly property double total: parseFloat(s.total) || 0

    function run(args) { Quickshell.execDetached(["lazure-backup"].concat(args)) }
    function backupNow() { s = Object.assign({}, s, { state: "running", pct: "0" }); run(["now"]) }
    function stop() { run(["stop"]) }
    function refresh() { run(["refresh"]) }
    function setDest(p) { run(["set-dest", p]) }
    function setAuto(on) { s = Object.assign({}, s, { auto: on ? "on" : "off" }); run(["auto-set", on ? "on" : "off"]) }
    function setShowMenu(on) {
        showMenu = on
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1"; echo "$2" > "$1/backups-menu"', "_", dir, on ? "on" : "off"])
    }
    function setEnabled(on) {
        featureOn = on
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1"; echo "$2" > "$1/experimental-backups"', "_", dir, on ? "on" : "off"])
        if (on) refresh()
    }
    function restore(p) { run(["restore", p]) }
    function loadDisks() { if (!dp.running) dp.running = true }

    function size(b) {
        if (!(b > 0)) return ""
        const u = ["B", "KB", "MB", "GB", "TB"]
        let i = 0
        while (b >= 1000 && i < u.length - 1) { b /= 1000; i++ }
        return (b >= 100 || i === 0 ? Math.round(b) : b.toFixed(1)) + " " + u[i]
    }
    function when(ms) {
        if (!(ms > 0)) return Tr.t("Never")
        const d = new Date(ms), t = new Date()
        const y = new Date(); y.setDate(t.getDate() - 1)
        const hm = Qt.formatTime(d, "HH:mm")
        if (d.toDateString() === t.toDateString()) return Tr.t("Today") + ", " + hm
        if (d.toDateString() === y.toDateString()) return Tr.t("Yesterday") + ", " + hm
        return d.toLocaleDateString(Tr.loc, "d MMM yyyy") + ", " + hm
    }
    function snapTime(n) {
        const m = /^(\d{4})-(\d\d)-(\d\d)-(\d\d)(\d\d)(\d\d)$/.exec(n || "")
        return m ? new Date(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +m[6]).getTime() : 0
    }
    readonly property string statusText: {
        if (running) return Tr.t("Backing up…") + (pct > 0 ? " " + Math.round(pct) + "%" : "")
        if (!destOk) return Tr.t(s.destmsg || "No backup disk selected")
        if (failed) return Tr.t("Backup failed") + (s.msg ? ": " + s.msg : "")
        return Tr.t("Latest backup: ") + when(last)
    }

    FileView {
        id: sf
        path: tm.dir + "/backup-status"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const o = {}
            for (const l of sf.text().split("\n")) {
                const i = l.indexOf("=")
                if (i > 0) o[l.slice(0, i)] = l.slice(i + 1)
            }
            tm.s = o
        }
    }
    FileView {
        id: ef
        path: tm.dir + "/experimental-backups"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { tm.featureOn = ef.text().trim() === "on"; if (tm.featureOn) tm.refresh() }
    }
    FileView {
        id: mf
        path: tm.dir + "/backups-menu"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: tm.showMenu = mf.text().trim() === "on"
    }
    Process {
        id: dp
        command: ["lazure-backup", "disks"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = []
                for (const l of text.split("\n")) {
                    const a = l.split("\t")
                    if (a.length < 4 || a[0] === "") continue
                    out.push({ path: a[0], fs: a[1], size: parseFloat(a[2]) || 0, free: parseFloat(a[3]) || 0 })
                }
                tm.disks = out
            }
        }
    }
}
