pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: stm
    readonly property string dataDir: Quickshell.env("HOME") + "/.local/share/lazure-screentime"
    readonly property string cfgPath: Quickshell.env("HOME") + "/.local/state/lazure-settings/screentime.json"

    property bool on: true
    property var limits: ({})
    property bool locked: false
    property bool idle: false
    property string cur: ""
    property string curTitle: ""
    property string curAddr: ""
    property var names: ({})

    property string day: dayKey(new Date())
    property var today: emptyDay()
    property int rev: 0
    property bool dirty: false
    property var ignored: ({})

    readonly property bool counting: on && !locked && !idle && cur !== ""

    function pad(n) { return n < 10 ? "0" + n : "" + n }
    function dayKey(d) { return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()) }
    function emptyDay() { const h = []; for (let i = 0; i < 24; i++) h.push(0); return { apps: {}, hours: h, notif: {} } }

    function keyOf(cls, title) {
        cls = (cls || "").toLowerCase()
        if (cls === "") return ""
        if (cls.indexOf("quickshell") >= 0 || cls === "org.quickshell") {
            const t = (title || "").split(" — ")[0].trim()
            return t === "" ? "" : "qs:" + t
        }
        return cls
    }
    function setActive(cls, title) {
        const k = keyOf(cls, title)
        cur = k; curTitle = title || ""
        if (k !== "" && !names[k]) {
            const n = Object.assign({}, names)
            n[k] = k.indexOf("qs:") === 0 ? k.slice(3) : prettyClass(cls)
            names = n
        }
    }
    function prettyClass(c) {
        const e = DesktopEntries.heuristicLookup(c)
        if (e && e.name) return e.name
        const s = (c || "").split(".").pop()
        return s.charAt(0).toUpperCase() + s.slice(1)
    }
    function nameOf(k) {
        if (names[k]) return names[k]
        if (k.indexOf("qs:") === 0) return k.slice(3)
        return prettyClass(k)
    }
    function iconOf(k) {
        if (k.indexOf("qs:") === 0) {
            const t = k.slice(3)
            const map = { "System Settings": "lazure-settings", "Calendar": "lazure-calendar", "Calculator": "lazure-calculator", "Notes": "lazure-notes",
                          "Reminders": "lazure-reminders", "Clock": "lazure-clock", "Weather": "lazure-weather", "Activity Monitor": "lazure-activity",
                          "Preview": "lazure-preview", "Photos": "lazure-photos", "Files": "lazure-files", "Store": "lazure-store", "Backups": "lazure-backups" }
            for (const p in map) if (t.indexOf(p) === 0) return Theme.appIcon(map[p])
            return Theme.appIcon("lazure-settings")
        }
        const e = DesktopEntries.heuristicLookup(k)
        return Theme.appIcon(e && e.icon ? e.icon : k)
    }

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (ev.name === "activewindow") {
                const d = ev.data || "", i = d.indexOf(",")
                stm.setActive(i < 0 ? d : d.slice(0, i), i < 0 ? "" : d.slice(i + 1))
            } else if (ev.name === "activewindowv2") stm.curAddr = ev.data ? "0x" + ev.data.replace(/^0x/, "") : ""
        }
    }
    Process {
        id: initP
        running: true
        command: ["hyprctl", "activewindow", "-j"]
        stdout: StdioCollector {
            onStreamFinished: { try { const o = JSON.parse(text); stm.setActive(o.class || "", o.title || ""); stm.curAddr = o.address || "" } catch (e) {} }
        }
    }

    Timer {
        interval: 5000; repeat: true; running: stm.on
        onTriggered: {
            const now = new Date()
            const dk = stm.dayKey(now)
            if (dk !== stm.day) { stm.save(); stm.day = dk; stm.today = stm.emptyDay(); stm.rev++ }
            if (!stm.counting) return
            const t = stm.today
            t.apps[stm.cur] = (t.apps[stm.cur] || 0) + 5
            if (!t.hours || t.hours.length !== 24) t.hours = stm.emptyDay().hours
            t.hours[now.getHours()] += 5
            stm.dirty = true
            stm.rev++
            stm.checkLimit()
        }
    }
    Timer { interval: 60000; repeat: true; running: true; onTriggered: if (stm.dirty) stm.save() }

    function noteNotification(n) {
        if (!on || !n) return
        const k = ((n.desktopEntry || n.appName || "") + "").toLowerCase().replace(/\.desktop$/, "")
        if (k === "") return
        today.notif = today.notif || {}
        today.notif[k] = (today.notif[k] || 0) + 1
        dirty = true; rev++
    }

    function save() {
        dirty = false
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && printf %s "$3" > "$1/$2.json.tmp" && mv "$1/$2.json.tmp" "$1/$2.json"',
                                 "_", dataDir, day, JSON.stringify(today)])
    }
    function saveCfg() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf %s "$2" > "$1"', "_", cfgPath, JSON.stringify({ on: on, limits: limits })])
    }
    function setOn(v) { on = v; saveCfg() }
    function setLimit(k, minutes) {
        const l = Object.assign({}, limits)
        if (minutes > 0) l[k] = minutes; else delete l[k]
        limits = l; saveCfg()
    }

    function total(d) { let s = 0; for (const k in (d.apps || {})) s += d.apps[k]; return s }
    function todayTotal() { void rev; return total(today) }
    function used(k) { void rev; return today.apps[k] || 0 }
    function fmt(sec) {
        sec = Math.round(sec)
        if (sec < 60) return sec > 0 ? "< 1" + Tr.t("m") : "0" + Tr.t("m")
        const h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60)
        return h > 0 ? h + Tr.t("h") + (m > 0 ? " " + m + Tr.t("m") : "") : m + Tr.t("m")
    }

    property var week: []
    function loadWeek() { if (!wk.running) wk.running = true }
    Process {
        id: wk
        command: ["sh", "-c", 'cd "$1" 2>/dev/null || exit 0; for i in 6 5 4 3 2 1; do d=$(date -d "-$i day" +%F); printf "%s\\t" "$d"; cat "$d.json" 2>/dev/null; echo; done', "_", stm.dataDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = []
                for (const l of text.split("\n")) {
                    const i = l.indexOf("\t")
                    if (i < 0) continue
                    let d = stm.emptyDay()
                    try { const o = JSON.parse(l.slice(i + 1)); if (o && o.apps) d = o } catch (e) {}
                    out.push({ day: l.slice(0, i), d: d })
                }
                out.push({ day: stm.day, d: stm.today })
                stm.week = out
            }
        }
    }

    property string limitHit: ""
    property var warned: ({})
    function checkLimit() {
        const k = cur, lim = limits[k]
        if (!lim) return
        const u = today.apps[k] || 0
        if ((ignored[k] || 0) > Date.now()) return
        if (u >= lim * 60 - 300 && u < lim * 60 && !warned[k + ":5"]) {
            const w = Object.assign({}, warned); w[k + ":5"] = true; warned = w
            Quickshell.execDetached(["notify-send", "-a", "Screen Time", "Screen Time", nameOf(k) + ": " + Tr.t("5 minutes left")])
        }
        if (u >= lim * 60) limitHit = k
    }
    function ignoreLimit(k, minutes) {
        const g = Object.assign({}, ignored)
        g[k] = minutes > 0 ? Date.now() + minutes * 60000 : new Date().setHours(23, 59, 59, 999)
        ignored = g
        limitHit = ""
    }
    function closeLimited() {
        if (curAddr !== "") Quickshell.execDetached(["hyprctl", "dispatch", "closewindow", "address:" + curAddr])
        limitHit = ""
    }
    onCurChanged: { if (limitHit !== "" && limitHit !== cur) limitHit = ""; checkLimit() }

    FileView {
        id: tf
        path: stm.dataDir + "/" + stm.day + ".json"
        printErrors: false
        onLoaded: {
            try {
                const o = JSON.parse(tf.text())
                if (o && o.apps) {
                    for (const k in stm.today.apps) o.apps[k] = (o.apps[k] || 0) + stm.today.apps[k]
                    if (!o.hours || o.hours.length !== 24) o.hours = stm.emptyDay().hours
                    o.notif = o.notif || {}
                    stm.today = o; stm.rev++
                }
            } catch (e) {}
        }
    }
    FileView {
        id: cf
        path: stm.cfgPath
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { const o = JSON.parse(cf.text()); stm.on = o.on !== false; stm.limits = o.limits || {} } catch (e) {} }
    }
    Component.onCompleted: {
        const c = Qt.createComponent("ScreenTimeIdle.qml")
        if (c.status === Component.Ready) c.createObject(stm)
        else console.log("ScreenTime: no IdleMonitor, idle time is not excluded")
    }
}
