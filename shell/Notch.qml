import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Bluetooth

Scope {
    id: notch

    readonly property string prefPath: Quickshell.env("HOME") + "/.local/state/lazure-settings/notch"
    property var ck: null
    property var rm: null
    property bool enabled: true
    FileView {
        id: pref
        path: notch.prefPath
        watchChanges: true
        printErrors: false
        onFileChanged: pref.reload()
        onLoaded: notch.enabled = pref.text().trim() !== "off"
    }
    property bool peekOn: true
    FileView {
        id: peekPref
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/notch-peek"
        watchChanges: true
        printErrors: false
        onFileChanged: peekPref.reload()
        onLoaded: notch.peekOn = peekPref.text().trim() !== "off"
    }
    property bool hudOn: true
    property bool focusOn: true
    property bool audioOn: true
    property bool chargeOn: true
    property bool lyricsOn: true
    property bool shelfOn: true
    property bool liveOn: true
    component Pref: FileView {
        property string key
        property var apply: v => {}
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/" + key
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: apply(text().trim() !== "off")
        onLoadFailed: apply(true)
    }
    Pref { key: "notch-hud"; apply: v => notch.hudOn = v }
    Pref { key: "notch-focus"; apply: v => notch.focusOn = v }
    Pref { key: "notch-audio"; apply: v => notch.audioOn = v }
    Pref { key: "notch-charge"; apply: v => notch.chargeOn = v }
    Pref { key: "notch-lyrics"; apply: v => notch.lyricsOn = v }
    Pref { key: "notch-shelf"; apply: v => notch.shelfOn = v }
    Pref { key: "notch-live"; apply: v => notch.liveOn = v }

    readonly property bool tmOn: ck !== null && (ck.tmRun || ck.tmLeft < ck.tmSet * 1000)
    readonly property string live: !liveOn ? "" : Rec.on ? "rec" : tmOn ? "timer" : ""
    property double now: 0
    Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: Rec.on; onTriggered: notch.now = Date.now() }
    readonly property string recText: fmt((now - Rec.since) / 1000)
    readonly property string tmText: ck ? ck.fmtSecs(ck.tmRemain()) : ""
    readonly property string liveText: live === "rec" ? recText : live === "timer" ? tmText : ""
    Connections {
        target: notch.ck
        function onTmDone() { notch.showAct({ kind: "timer", icon: "clock", color: Theme.orange, title: Tr.t("Timer"), right: Tr.t("Time's up"), level: -1 }, 6000) }
    }

    property var wx: null
    property double wxAt: 0
    property var wxPlace: null
    FileView {
        path: Quickshell.env("HOME") + "/.local/share/lazure-weather/places.json"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: { try { const o = JSON.parse(text()); if (o.places && o.places.length && o.places[0].lat !== undefined) { notch.wxPlace = o.places[0]; notch.wxAt = 0 } } catch (e) {} }
    }
    Process {
        id: wxProc
        stdout: StdioCollector {
            onStreamFinished: { try { const o = JSON.parse(text); if (o.current) notch.wx = { temp: Math.round(o.current.temperature_2m), code: o.current.weather_code, day: o.current.is_day === 1 } } catch (e) {} }
        }
    }
    function refreshWx() {
        if (!wxPlace || wxProc.running || Date.now() - wxAt < 1800000) return
        wxAt = Date.now()
        wxProc.command = ["curl", "-s", "--max-time", "10", "https://api.open-meteo.com/v1/forecast?latitude=" + wxPlace.lat
                          + "&longitude=" + wxPlace.lon + "&current=temperature_2m,weather_code,is_day&timezone=auto"]
        wxProc.running = true
    }
    function wxEmoji(c, day) {
        if (c === 0) return day ? "☀️" : "🌙"
        if (c === 1 || c === 2) return day ? "⛅" : "☁️"
        if (c === 45 || c === 48) return "🌫️"
        if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82)) return "🌧️"
        if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "🌨️"
        if (c >= 95) return "⛈️"
        return "☁️"
    }

    readonly property var phones: {
        const ds = Bluetooth.devices.values
        for (let i = 0; i < ds.length; i++) {
            const d = ds[i]
            if (d.connected && d.batteryAvailable && (/audio|head|ear/i.test(d.icon || "") || /airpods|beats|buds/i.test(d.deviceName || d.name || "")))
                return { name: d.deviceName || d.name, bat: Math.round(d.battery * 100), pods: /airpods|beats/i.test(d.deviceName || d.name || "") }
        }
        return null
    }

    property var lyr: []
    property string lyrKey: ""
    property var lyrCache: ({})
    property real pos: 0
    readonly property int lyrIdx: {
        if (lyr.length === 0) return -1
        let i = -1
        for (let k = 0; k < lyr.length; k++) { if (lyr[k].t <= pos + 0.25) i = k; else break }
        return i
    }
    readonly property string lyrNow: lyrIdx >= 0 ? lyr[lyrIdx].s : ""
    readonly property string lyrNext: lyrIdx + 1 < lyr.length ? lyr[lyrIdx + 1].s : ""
    Timer {
        interval: 400; repeat: true
        running: notch.lyricsOn && notch.playing && notch.lyr.length > 0 && notch.expanded && notch.view === "music"
        onTriggered: { if (notch.p && notch.p.positionSupported) { notch.p.positionChanged(); notch.pos = notch.p.position } }
    }
    function lyrFetch() {
        if (!lyricsOn || !p) { lyr = []; return }
        const title = p.trackTitle || "", artist = p.trackArtist || ""
        const key = artist + "\u0001" + title
        if (key === lyrKey) return
        lyrKey = key
        lyr = []
        if (title === "") return
        if (lyrCache[key] !== undefined) { lyr = lyrCache[key]; return }
        const dur = p.length > 0 ? Math.round(p.length) : 0
        lyrProc.key = key
        lyrProc.command = ["curl", "-s", "--max-time", "8", "-G", "-A", "lazure-shell",
            "--data-urlencode", "track_name=" + title, "--data-urlencode", "artist_name=" + artist]
            .concat(p.trackAlbum ? ["--data-urlencode", "album_name=" + p.trackAlbum] : [])
            .concat(dur > 0 ? ["--data-urlencode", "duration=" + dur] : [])
            .concat(["https://lrclib.net/api/get"])
        lyrProc.running = true
    }
    Process {
        id: lyrProc
        property string key: ""
        stdout: StdioCollector {
            onStreamFinished: {
                let out = []
                try {
                    const o = JSON.parse(text)
                    for (const line of String(o.syncedLyrics || "").split("\n")) {
                        const m = /^\[(\d+):(\d+(?:\.\d+)?)\](.*)$/.exec(line.trim())
                        if (m) out.push({ t: (+m[1]) * 60 + (+m[2]), s: m[3].trim() })
                    }
                } catch (e) {}
                const c = Object.assign({}, notch.lyrCache); c[lyrProc.key] = out; notch.lyrCache = c
                if (lyrProc.key === notch.lyrKey) notch.lyr = out
            }
        }
    }
    Timer { id: lyrT; interval: 600; onTriggered: notch.lyrFetch() }
    onPChanged: lyrT.restart()
    onLyricsOnChanged: { lyrKey = ""; lyrT.restart() }

    property var shelf: []
    readonly property string shelfPath: Quickshell.env("HOME") + "/.local/state/lazure-settings/notch-shelf.json"
    FileView {
        path: notch.shelfPath; printErrors: false
        onLoaded: { try { const a = JSON.parse(text()); if (Array.isArray(a)) notch.shelf = a } catch (e) {} }
    }
    function saveShelf() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$2")" && printf "%s" "$1" > "$2"', "_", JSON.stringify(shelf), shelfPath])
    }
    function shelfAdd(urls) {
        const a = shelf.slice()
        for (const u of urls) {
            let p = String(u)
            if (p.indexOf("file://") === 0) p = decodeURIComponent(p.slice(7))
            if (p === "" || p[0] !== "/" || a.indexOf(p) >= 0) continue
            a.push(p)
        }
        shelf = a; saveShelf()
    }
    function shelfRemove(p) { shelf = shelf.filter(x => x !== p); saveShelf() }
    function shelfClear() { shelf = []; saveShelf() }
    property bool dropping: false
    onDroppingChanged: if (dropping) { leaveT.stop(); view = "shelf"; hovered = true } else leaveT.restart()

    property var act: null
    property bool ready: false
    Timer { interval: 2500; running: true; onTriggered: notch.ready = true }
    Timer { id: actT; onTriggered: notch.act = null }
    function showAct(a, ms) {
        if (!enabled || !ready) return
        act = a
        actT.interval = ms
        actT.restart()
    }
    function away(name, mac) {
        showAct({ kind: "away", icon: "headphones", color: "white", title: name, sub: Tr.t("Connected to another device"),
                  img: /airpods|beats/i.test(name) ? Qt.resolvedUrl("icons/airpods/bud-pro.svg") : "", right: "", level: -1, mac: mac }, 7000)
    }
    function bringBack() {
        if (!act || act.kind !== "away") return
        const a = act
        showAct({ kind: "audio", icon: "headphones", color: "white", title: a.title, img: a.img, right: Tr.t("Connecting…"), level: -1, mac: a.mac }, 50000)
        BtConnect.start(a.mac)
    }
    Connections {
        target: BtConnect
        function onDone(mac, ok) {
            if (!ok && notch.act && notch.act.mac === mac) notch.showAct(Object.assign({}, notch.act, { right: Tr.t("Couldn’t connect") }), 3500)
        }
    }
    function hud(kind, level, muted) {
        const v = Math.max(0, Math.min(1, level))
        const icon = kind === "brightness" ? (v < 0.5 ? "sunLow" : "sunHigh") : (muted || v <= 0.001 ? "volMute" : (v < 0.5 ? "volLow" : "volHigh"))
        showAct({ kind: kind, icon: icon, color: "white", level: muted ? 0 : v, right: Math.round((muted ? 0 : v) * 100) + "" }, 1500)
    }
    Connections {
        target: Focus
        function onModeChanged() {
            if (!notch.focusOn) return
            if (Focus.active) notch.showAct({ kind: "focus", icon: Focus.icon, color: Focus.color, title: Focus.name, right: Tr.t("On") }, 2200)
            else notch.showAct({ kind: "focus", icon: "moon", color: Qt.rgba(1, 1, 1, 0.55), title: Tr.t("Focus"), right: Tr.t("Off") }, 1800)
        }
    }
    Instantiator {
        model: Bluetooth.devices
        delegate: Connections {
            required property var modelData
            target: modelData
            function onConnectedChanged() {
                const d = modelData
                if (!notch.audioOn || !d.connected) return
                const n = d.deviceName || d.name || ""
                const pods = /airpods|beats/i.test(n)
                if (!pods && !/audio|head|ear/i.test(d.icon || "")) return
                notch.showAct({ kind: "audio", icon: "headphones", color: "white", title: n,
                                img: pods ? Qt.resolvedUrl("icons/airpods/bud-pro.svg") : "",
                                right: d.batteryAvailable ? Math.round(d.battery * 100) + "%" : Tr.t("Connected"),
                                level: d.batteryAvailable ? d.battery : -1 }, 3200)
            }
            function onBatteryChanged() {
                if (notch.act && notch.act.kind === "audio" && modelData.connected && modelData.batteryAvailable)
                    notch.act = Object.assign({}, notch.act, { right: Math.round(modelData.battery * 100) + "%", level: modelData.battery })
            }
        }
    }
    property string acPath: ""
    property int acOnline: -1
    Process {
        running: true
        command: ["sh", "-c", 'for p in /sys/class/power_supply/*; do [ "$(cat "$p/type" 2>/dev/null)" = Mains ] && { echo "$p/online"; break; }; done']
        stdout: StdioCollector { onStreamFinished: notch.acPath = text.trim() }
    }
    FileView {
        id: acF
        path: notch.acPath
        printErrors: false
        onLoaded: {
            const v = parseInt(acF.text().trim())
            if (isNaN(v)) return
            if (notch.acOnline !== -1 && v !== notch.acOnline && notch.chargeOn) {
                notch.refreshBat()
                notch.showAct({ kind: "charge", icon: "bolt", color: v ? Theme.green : "white",
                                title: v ? Tr.t("Charging") : Tr.t("On Battery"), right: "", level: -1 }, 2400)
            }
            notch.acOnline = v
        }
    }
    Timer { interval: 3000; repeat: true; running: notch.acPath !== "" && notch.enabled; onTriggered: acF.reload() }
    onBatChanged: if (act && act.kind === "charge") act = Object.assign({}, act, { right: bat + "%" })

    IpcHandler {
        target: "notch"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function away(name: string, mac: string): void { if (notch.audioOn) notch.away(name, mac) }
        function hud(kind: string, level: string, muted: string): void { notch.hud(kind, parseFloat(level) || 0, muted === "1") }
        function toggle(): void {
            notch.enabled = !notch.enabled
            Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf %s "$2" > "$1"', "_", notch.prefPath, notch.enabled ? "on" : "off"])
        }
    }

    readonly property var p: {
        const l = Mpris.players.values
        for (let i = 0; i < l.length; i++) if (l[i].isPlaying) return l[i]
        return l.length > 0 ? l[0] : null
    }
    readonly property bool has: p !== null && ((p.trackTitle || "") !== "" || p.isPlaying)
    readonly property bool playing: p !== null && p.isPlaying
    readonly property string art: p && p.trackArtUrl ? ("" + p.trackArtUrl) : ""
    function fmt(s) {
        s = Math.max(0, Math.floor(s || 0))
        return Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + (s % 60)
    }

    property bool hovered: false
    property bool peek: false
    readonly property bool expanded: hovered || peek
    property string view: "home"
    Timer { id: peekT; interval: 2600; onTriggered: notch.peek = false }
    Timer { id: leaveT; interval: 380; onTriggered: notch.hovered = false }
    function hoverIn() {
        leaveT.stop()
        if (act && act.kind === "away") { actT.stop(); return }
        if (!hovered) {
            view = playing ? "music" : tmOn ? "timer" : (view === "shelf" && shelf.length > 0 ? "shelf" : "home")
            refreshWx()
            if (lyrKey === "") lyrT.restart()
            selDay = today; weekPos = 0
            refreshBat()
        }
        hovered = true
    }
    function hoverOut() {
        if (act && act.kind === "away") { actT.interval = 2500; actT.restart(); return }
        leaveT.restart()
    }
    Connections {
        target: notch.p
        function onTrackTitleChanged() {
            lyrT.restart()
            if (notch.has && notch.peekOn && !notch.hovered) { notch.view = "music"; notch.peek = true; peekT.restart() }
        }
    }

    property var today: new Date()
    Timer { interval: 60000; running: true; repeat: true; onTriggered: { const d = new Date(); if (!notch.sameDay(d, notch.today)) notch.today = d } }
    Timer { interval: 600000; running: true; repeat: true; triggeredOnStart: true; onTriggered: Quickshell.execDetached(["lazure-set-wallpaper", "--dynamic", "tick"]) }
    property real weekPos: 0
    property var selDay: new Date()
    function sod(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()) }
    function addDays(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n) }
    function weekStartOf(d) { const x = sod(d); return addDays(x, -((x.getDay() + 6) % 7)) }
    function sameDay(a, b) { return !!a && !!b && a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate() }

    property var calendars: []
    property var events: []
    property int rev: 0
    property bool h24: true
    FileView {
        id: calFile
        path: Quickshell.env("HOME") + "/.local/share/lazure-calendar/data.json"
        watchChanges: true
        printErrors: false
        onFileChanged: calFile.reload()
        onLoaded: {
            try {
                const o = JSON.parse(calFile.text())
                notch.calendars = Array.isArray(o.calendars) ? o.calendars : []
                notch.events = Array.isArray(o.events) ? o.events : []
                notch.rev++
            } catch (e) {}
        }
    }
    FileView {
        id: c24
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/clock24"
        watchChanges: true
        printErrors: false
        onFileChanged: c24.reload()
        onLoaded: notch.h24 = c24.text().trim() !== "off"
    }
    function calOf(id) { for (const c of calendars) if (c.id === id) return c; return calendars.length > 0 ? calendars[0] : { on: true, color: Theme.blue } }
    function occurrences(a, b) {
        const out = []
        for (const ev of events) {
            if (calOf(ev.cal).on === false) continue
            const dur = ev.end - ev.start
            if (!ev.repeat || ev.repeat === "none") { if (ev.start < b && ev.end > a) out.push({ ev: ev, s: ev.start, e: ev.end }); continue }
            const st = new Date(ev.start)
            const ref = new Date(a - dur)
            let n = 0
            if (ev.repeat === "daily") n = Math.max(0, Math.floor((a - dur - ev.start) / 86400000) - 1)
            else if (ev.repeat === "weekly") n = Math.max(0, Math.floor((a - dur - ev.start) / (7 * 86400000)) - 1)
            else if (ev.repeat === "monthly") n = Math.max(0, (ref.getFullYear() - st.getFullYear()) * 12 + ref.getMonth() - st.getMonth() - 1)
            else n = Math.max(0, ref.getFullYear() - st.getFullYear() - 1)
            for (let g = 0; g < 400; g++, n++) {
                let s
                if (ev.repeat === "daily") s = new Date(st.getFullYear(), st.getMonth(), st.getDate() + n, st.getHours(), st.getMinutes())
                else if (ev.repeat === "weekly") s = new Date(st.getFullYear(), st.getMonth(), st.getDate() + 7 * n, st.getHours(), st.getMinutes())
                else if (ev.repeat === "monthly") { s = new Date(st.getFullYear(), st.getMonth() + n, st.getDate(), st.getHours(), st.getMinutes()); if (s.getDate() !== st.getDate()) continue }
                else { s = new Date(st.getFullYear() + n, st.getMonth(), st.getDate(), st.getHours(), st.getMinutes()); if (s.getMonth() !== st.getMonth()) continue }
                const sm = s.getTime()
                if (sm >= b) break
                if (sm + dur > a) out.push({ ev: ev, s: sm, e: sm + dur })
            }
        }
        out.sort((x, y) => (y.ev.allDay === true) - (x.ev.allDay === true) || x.s - y.s)
        return out
    }
    function tfmt(ms) { return Tr.loc.toString(new Date(ms), h24 ? "HH:mm" : "h:mm AP") }
    function dayEvents(day, r) {
        const a = sod(day).getTime(), b = addDays(sod(day), 1).getTime()
        return occurrences(a, b).map(o => ({
            title: o.ev.title || "New Event", location: o.ev.location || "",
            color: calOf(o.ev.cal).color || Theme.blue,
            t1: o.ev.allDay ? "All day" : tfmt(o.s), t2: o.ev.allDay ? "" : tfmt(o.e)
        }))
    }
    function hasEvents(day, r) { const a = sod(day).getTime(); return occurrences(a, a + 86400000).length > 0 || dayReminders(day).length > 0 }
    function dayReminders(day) {
        if (!rm) return []
        const a = sod(day).getTime(), b = addDays(day, 1).getTime(), td = sameDay(day, today)
        return rm.items.filter(i => !i.done && i.due > 0 && i.due < b && (i.due >= a || td)).sort((x, y) => x.due - y.due).map(i => ({
            rem: i.id, title: i.title, location: Tr.t(rm.listById(i.list).name), color: rm.listById(i.list).color,
            t1: i.due < a ? Tr.t("Overdue") : new Date(i.due).getHours() + new Date(i.due).getMinutes() > 0 ? tfmt(i.due) : "", t2: ""
        }))
    }

    property int bat: -1
    property bool charging: false
    function refreshBat() { if (!batP.running) batP.running = true }
    Process {
        id: batP
        command: ["sh", "-c", 'for b in /sys/class/power_supply/BAT*; do [ -r "$b/capacity" ] && { cat "$b/capacity"; cat "$b/status"; break; }; done']
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n")
                const c = parseInt(l[0])
                notch.bat = isNaN(c) ? -1 : c
                notch.charging = /^(Charging|Full)/.test((l[1] || "").trim())
            }
        }
    }
    Timer { interval: 60000; repeat: true; running: notch.expanded; onTriggered: notch.refreshBat() }
    Component.onCompleted: refreshBat()

    LazyLoader {
        active: notch.enabled

        PanelWindow {
            id: win
            anchors { top: true }
            margins { top: 0 }
            implicitWidth: 700
            implicitHeight: 240
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-notch"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region { item: body.pill }

            NotchBody {
                id: body
                anchors.fill: parent
                nt: notch
                property bool on: false
                Component.onCompleted: on = true
                vis: on && notch.enabled
            }
        }
    }
}
