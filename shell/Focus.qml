pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: f
    readonly property string dir: Quickshell.env("HOME") + "/.local/state/lazure-settings"

    readonly property var modes: [
        { id: "dnd",      name: "Do Not Disturb", icon: "moon",      color: Theme.indigo },
        { id: "sleep",    name: "Sleep",          icon: "bed",       color: "#30c7be" },
        { id: "personal", name: "Personal",       icon: "person",    color: Theme.purple },
        { id: "work",     name: "Work",           icon: "briefcase", color: Theme.blue }
    ]
    function def(id) { for (const m of modes) if (m.id === id) return m; return null }

    property string mode: ""
    property double until: 0
    property string by: "manual"
    property string last: "dnd"
    property var cfg: ({ modes: {}, schedules: [] })

    readonly property bool active: mode !== ""
    readonly property var cur: def(mode)
    readonly property string name: cur ? Tr.tc("focus", cur.name) : ""
    function label(m) { return m ? Tr.tc("focus", m.name) : "" }
    readonly property string icon: cur ? cur.icon : "moon"
    readonly property color color: cur ? cur.color : Theme.indigo
    property double now: Date.now()

    function untilText() {
        if (!active) return Tr.t("Off")
        if (until <= 0) return Tr.t("On")
        const d = new Date(until), t = new Date()
        const same = d.toDateString() === t.toDateString()
        return Tr.t("Until ") + (same ? "" : Tr.loc.dayName(d.getDay(), Locale.ShortFormat) + " ") + Qt.formatTime(d, "HH:mm")
    }

    function set(id, untilMs, src) {
        if (!def(id)) return
        mode = id; until = untilMs || 0; by = src || "manual"; last = id
        save()
    }
    function off() { mode = ""; until = 0; by = "manual"; save() }
    function toggle() { if (active) off(); else set(last || "dnd", 0) }
    function toggleMode(id) { if (mode === id) off(); else set(id, 0) }
    function forHour(id) { set(id, Date.now() + 3600 * 1000) }
    function eveningTs() {
        const d = new Date()
        if (d.getHours() < 19) { d.setHours(19, 0, 0, 0); return d.getTime() }
        d.setDate(d.getDate() + 1); d.setHours(7, 0, 0, 0); return d.getTime()
    }
    readonly property bool beforeEvening: new Date(now).getHours() < 19

    function save() {
        const st = JSON.stringify({ mode: mode, until: until, by: by, last: last, sched: lastSched === "?" ? "" : lastSched })
        Quickshell.execDetached(["sh", "-c",
            'mkdir -p "$1" && printf %s "$2" > "$1/focus-state.json.tmp" && mv "$1/focus-state.json.tmp" "$1/focus-state.json"; ' +
            'if [ -n "$3" ]; then touch "$1/dnd"; else rm -f "$1/dnd"; fi', "_", dir, st, mode])
    }
    function saveCfg() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && printf %s "$2" > "$1/focus.json"', "_", dir, JSON.stringify(cfg)])
    }

    function allowList(id) { const m = cfg.modes && cfg.modes[id]; return m && m.allow ? m.allow : [] }
    function setAllow(id, list) {
        const c = JSON.parse(JSON.stringify(cfg)); c.modes = c.modes || {}
        c.modes[id] = Object.assign({}, c.modes[id] || {}, { allow: list })
        cfg = c; saveCfg()
    }
    function schedule(id) {
        for (const s of (cfg.schedules || [])) if (s.mode === id) return s
        return { mode: id, from: id === "sleep" ? "22:30" : id === "work" ? "09:00" : "22:00", to: id === "sleep" ? "07:00" : id === "work" ? "17:00" : "07:00",
                 days: id === "work" ? [1, 2, 3, 4, 5] : [0, 1, 2, 3, 4, 5, 6], on: false }
    }
    function setSchedule(id, patch) {
        const c = JSON.parse(JSON.stringify(cfg))
        const list = (c.schedules || []).filter(s => s.mode !== id)
        list.push(Object.assign({}, schedule(id), patch, { mode: id }))
        c.schedules = list
        cfg = c; saveCfg()
        Qt.callLater(f.tick)
    }

    function allows(n) {
        if (!active) return true
        const key = ((n.desktopEntry || "") + " " + (n.appName || "")).toLowerCase()
        for (const a of allowList(mode)) {
            const s = ("" + a).trim().toLowerCase()
            if (s !== "" && key.indexOf(s) >= 0) return true
        }
        return false
    }

    function hm(s) { const p = ("" + s).split(":"); return (parseInt(p[0]) || 0) * 60 + (parseInt(p[1]) || 0) }
    function inWindow(s, d) {
        const m = d.getHours() * 60 + d.getMinutes(), a = hm(s.from), b = hm(s.to)
        const day = d.getDay(), prev = (day + 6) % 7
        const days = s.days || []
        if (a <= b) return days.indexOf(day) >= 0 && m >= a && m < b
        return (days.indexOf(day) >= 0 && m >= a) || (days.indexOf(prev) >= 0 && m < b)
    }
    function scheduledMode(d) {
        for (const s of (cfg.schedules || [])) if (s.on && def(s.mode) && inWindow(s, d)) return s.mode
        return ""
    }
    property string lastSched: "?"
    function tick() {
        now = Date.now()
        if (active && until > 0 && now >= until) off()
        const sm = scheduledMode(new Date())
        if (lastSched !== "?" && sm !== lastSched) {
            if (sm !== "") set(sm, 0, "schedule")
            else if (active && by === "schedule") off()
        } else if (lastSched === "?" && sm !== "" && !active) set(sm, 0, "schedule")
        if (sm !== lastSched) { lastSched = sm; save() }
    }
    Timer { interval: 20000; repeat: true; running: true; onTriggered: f.tick() }

    property bool loaded: false
    FileView {
        id: sf
        path: f.dir + "/focus-state.json"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const o = JSON.parse(sf.text())
                f.mode = f.def(o.mode) ? o.mode : ""; f.until = o.until || 0; f.by = o.by || "manual"
                if (f.def(o.last)) f.last = o.last
                if (!f.loaded && typeof o.sched === "string") f.lastSched = o.sched
            } catch (e) {}
            if (!f.loaded) { f.loaded = true; Qt.callLater(f.tick) }
        }
        onLoadFailed: {
            if (f.loaded) return
            f.loaded = true
            legacy.running = true
        }
    }
    Process {
        id: legacy
        command: ["sh", "-c", '[ -f "$HOME/.local/state/lazure-settings/dnd" ] && echo yes']
        stdout: StdioCollector { onStreamFinished: { if (text.trim() === "yes") f.set("dnd", 0); Qt.callLater(f.tick) } }
    }
    FileView {
        id: cf
        path: f.dir + "/focus.json"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { const o = JSON.parse(cf.text()); if (o && typeof o === "object") f.cfg = { modes: o.modes || {}, schedules: o.schedules || [] } } catch (e) {} }
    }
}
