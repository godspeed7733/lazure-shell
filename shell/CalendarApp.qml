import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: cal

    property bool shown: false
    property string view: "month"
    property var anchor: new Date()
    property var now: new Date()
    property bool h24: true
    property int rev: 0
    readonly property int weekStart: 1

    readonly property string dataPath: Quickshell.env("HOME") + "/.local/share/lazure-calendar/data.json"
    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/lazure-settings"
    property real hourH: 52
    readonly property var palette: ["#ff453a", "#ff9f0a", "#ffd60a", "#30d158", "#0a84ff", "#bf5af2", "#ff375f", "#8e8e93"]

    property var calendars: [
        { id: "home", name: "Home", color: Theme.blue, on: true },
        { id: "work", name: "Work", color: Theme.orange, on: true }
    ]
    property var events: []
    property var draft: null
    property var lastDraft: ({ id: "", title: "", location: "", notes: "", allDay: false, start: 0, end: 3600000,
                               cal: "home", repeat: "none", alert: -1, isNew: true })
    Timer { id: closeFade; interval: 340 }
    onDraftChanged: { if (draft !== null) lastDraft = draft; else closeFade.restart() }
    readonly property var dr: draft !== null ? draft : lastDraft
    property var fired: ({})

    IpcHandler {
        target: "calendar"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { cal.shown = !cal.shown }
        function open(): void { cal.shown = true }
        function close(): void { cal.shown = false }
        function newEvent(): void { cal.shown = true; cal.openNew(new Date(), false) }
    }

    function sod(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()) }
    function addDays(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n, d.getHours(), d.getMinutes()) }
    function addMonths(d, n) {
        const r = new Date(d.getFullYear(), d.getMonth() + n, 1, d.getHours(), d.getMinutes())
        r.setDate(Math.min(d.getDate(), new Date(r.getFullYear(), r.getMonth() + 1, 0).getDate()))
        return r
    }
    function weekStartOf(d) { const x = sod(d); return addDays(x, -((x.getDay() - weekStart + 7) % 7)) }
    function sameDay(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate() }
    function loc(d, f) { return Tr.loc.toString(d, f) }
    function fmtTime(ms) { return loc(new Date(ms), h24 ? "HH:mm" : "h:mm AP") }
    function fmtDate(ms) { return loc(new Date(ms), "ddd, MMM d, yyyy") }

    FileView {
        id: c24
        path: cal.stateDir + "/clock24"
        watchChanges: true
        printErrors: false
        onFileChanged: c24.reload()
        onLoaded: cal.h24 = c24.text().trim() !== "off"
    }

    FileView {
        id: dataFile
        path: cal.dataPath
        printErrors: false
        onLoaded: {
            try {
                const o = JSON.parse(dataFile.text())
                if (Array.isArray(o.calendars) && o.calendars.length > 0) cal.calendars = o.calendars
                if (Array.isArray(o.events)) cal.events = o.events
                cal.rev++
            } catch (e) {}
        }
    }
    property string pendingJson: ""
    Process {
        id: saver
        stdinEnabled: true
        command: ["sh", "-c", 'mkdir -p "$(dirname "$1")"; cat > "$1"', "_", cal.dataPath]
        onStarted: { saver.write(cal.pendingJson); saver.stdinEnabled = false }
        onExited: saver.stdinEnabled = true
    }
    Timer {
        id: saveT
        interval: 300
        onTriggered: {
            if (saver.running) { saveT.restart(); return }
            cal.pendingJson = JSON.stringify({ calendars: cal.calendars, events: cal.events })
            saver.running = true
        }
    }
    function touch() { rev++; saveT.restart() }

    function calById(id) { for (const c of calendars) if (c.id === id) return c; return calendars[0] }
    function colorOf(ev) { return calById(ev.cal).color }
    function setCalOn(id, on) { calendars = calendars.map(c => c.id === id ? Object.assign({}, c, { on: on }) : c); touch() }
    function addCalendar(name) {
        const n = name.trim()
        if (n === "") return
        const color = palette[calendars.length % palette.length]
        calendars = calendars.concat([{ id: "c" + Date.now(), name: n, color: color, on: true }])
        touch()
    }
    function cycleCalColor(id) {
        calendars = calendars.map(c => {
            if (c.id !== id) return c
            const i = palette.indexOf(c.color)
            return Object.assign({}, c, { color: palette[(i + 1) % palette.length] })
        })
        touch()
    }
    function calHasEvents(id) { for (const e of events) if (e.cal === id) return true; return false }
    function removeCalendar(id) {
        if (calendars.length <= 1 || calHasEvents(id)) return
        calendars = calendars.filter(c => c.id !== id)
        touch()
    }

    function occurrences(a, b, all) {
        const out = []
        for (const ev of events) {
            if (!all && !calById(ev.cal).on) continue
            const dur = ev.end - ev.start
            if (ev.repeat === "none" || !ev.repeat) {
                if (ev.start < b && ev.end > a) out.push({ ev: ev, s: ev.start, e: ev.end })
                continue
            }
            const st = new Date(ev.start)
            const ref = new Date(a - dur)
            let n = 0
            if (ev.repeat === "daily") n = Math.max(0, Math.floor((a - dur - ev.start) / 86400000) - 1)
            else if (ev.repeat === "weekly") n = Math.max(0, Math.floor((a - dur - ev.start) / (7 * 86400000)) - 1)
            else if (ev.repeat === "monthly") n = Math.max(0, (ref.getFullYear() - st.getFullYear()) * 12 + ref.getMonth() - st.getMonth() - 1)
            else n = Math.max(0, ref.getFullYear() - st.getFullYear() - 1)
            for (let g = 0; g < 800; g++, n++) {
                let s
                if (ev.repeat === "daily") s = new Date(st.getFullYear(), st.getMonth(), st.getDate() + n, st.getHours(), st.getMinutes())
                else if (ev.repeat === "weekly") s = new Date(st.getFullYear(), st.getMonth(), st.getDate() + 7 * n, st.getHours(), st.getMinutes())
                else if (ev.repeat === "monthly") {
                    s = new Date(st.getFullYear(), st.getMonth() + n, st.getDate(), st.getHours(), st.getMinutes())
                    if (s.getDate() !== st.getDate()) continue
                } else {
                    s = new Date(st.getFullYear() + n, st.getMonth(), st.getDate(), st.getHours(), st.getMinutes())
                    if (s.getMonth() !== st.getMonth()) continue
                }
                const sm = s.getTime()
                if (sm >= b) break
                if (sm + dur > a) out.push({ ev: ev, s: sm, e: sm + dur })
            }
        }
        out.sort((x, y) => x.s - y.s || y.e - x.e)
        return out
    }
    function dayItems(day, r) {
        const a = sod(day).getTime()
        const b = sod(addDays(day, 1)).getTime()
        return occurrences(a, b, false)
    }
    function layoutDay(day, r) {
        const a = sod(day).getTime()
        const b = sod(addDays(day, 1)).getTime()
        const list = occurrences(a, b, false).filter(o => !o.ev.allDay).map(o => ({
            ev: o.ev, s: Math.max(o.s, a), e: Math.min(o.e, b), col: 0, n: 1, os: o.s }))
        let cluster = [], clusterEnd = 0
        const flush = () => {
            let cols = []
            for (const o of cluster) {
                let c = 0
                while (cols[c] !== undefined && cols[c] > o.s) c++
                cols[c] = o.e
                o.col = c
            }
            for (const o of cluster) o.n = Math.max(1, cols.length)
            cluster = []
        }
        for (const o of list) {
            if (cluster.length > 0 && o.s >= clusterEnd) { flush(); clusterEnd = 0 }
            cluster.push(o)
            clusterEnd = Math.max(clusterEnd, o.e)
        }
        flush()
        return list
    }
    function allDayItems(day, r) { return dayItems(day, r).filter(o => o.ev.allDay) }

    function openNew(day, allDay) {
        const t = new Date(day)
        let s
        if (allDay) s = sod(t).getTime()
        else {
            if (t.getHours() === 0 && t.getMinutes() === 0 && !sameDay(t, new Date())) t.setHours(9)
            else if (sameDay(t, new Date()) && t.getHours() === new Date().getHours() && t.getMinutes() !== 0) { t.setHours(t.getHours() + 1) }
            t.setMinutes(Math.round(t.getMinutes() / 15) * 15, 0, 0)
            s = t.getTime()
        }
        draft = { id: "", title: "", location: "", notes: "", allDay: allDay === true,
                  start: s, end: allDay ? addDays(new Date(s), 1).getTime() : s + 3600000,
                  cal: calendars[0].id, repeat: "none", alert: -1, isNew: true }
    }
    function openEdit(ev) { draft = Object.assign({}, ev, { isNew: false }) }
    function cancelEdit() { draft = null }
    function setDraft(k, v) { const o = Object.assign({}, draft); o[k] = v; draft = o }
    function saveDraft() {
        if (!draft) return
        const o = Object.assign({}, draft)
        delete o.isNew
        if (o.title.trim() === "") o.title = "New Event"
        if (o.end <= o.start) o.end = o.start + (o.allDay ? 86400000 : 900000)
        if (draft.isNew) { o.id = "e" + Date.now() + Math.floor(Math.random() * 1000); events = events.concat([o]) }
        else events = events.map(e => e.id === o.id ? o : e)
        draft = null
        touch()
    }
    function deleteDraft() {
        if (!draft || draft.isNew) { draft = null; return }
        events = events.filter(e => e.id !== draft.id)
        draft = null
        touch()
    }
    function setAllDay(on) {
        const o = Object.assign({}, draft)
        o.allDay = on
        const s = new Date(o.start)
        if (on) { o.start = sod(s).getTime(); o.end = addDays(sod(s), 1).getTime() }
        else { s.setHours(9, 0, 0, 0); o.start = s.getTime(); o.end = o.start + 3600000 }
        draft = o
    }
    function shift(which, unit, d) {
        const o = Object.assign({}, draft)
        const t = new Date(o[which])
        const durDays = Math.round((o.end - o.start) / 86400000)
        if (unit === "day") t.setDate(t.getDate() + d)
        else if (unit === "hour") t.setHours(t.getHours() + d)
        else t.setMinutes(t.getMinutes() + 5 * d)
        if (which === "start") {
            const dur = o.end - o.start
            o.start = t.getTime()
            o.end = o.allDay ? addDays(new Date(o.start), durDays).getTime() : o.start + dur
        } else {
            o.end = t.getTime()
            const minEnd = o.allDay ? addDays(new Date(o.start), 1).getTime() : o.start + 300000
            if (o.end < minEnd) o.end = minEnd
        }
        draft = o
    }

    function checkAlerts() {
        now = new Date()
        let any = false
        for (const e of events) if (e.alert >= 0 && !e.allDay) { any = true; break }
        if (!any) return
        const t = now.getTime()
        for (const o of occurrences(t - 120000, t + 2 * 86400000, true)) {
            if (o.ev.alert < 0 || o.ev.allDay) continue
            const trig = o.s - o.ev.alert * 60000
            const key = o.ev.id + "@" + o.s
            if (trig <= t && trig > t - 90000 && !fired[key]) {
                fired[key] = true
                Quickshell.execDetached(["notify-send", "-a", "Calendar", o.ev.title,
                    fmtTime(o.s) + (o.ev.location ? " · " + o.ev.location : "")])
            }
        }
    }
    Timer { interval: 30000; repeat: true; running: true; onTriggered: cal.checkAlerts() }

    function step(d) {
        if (view === "day") anchor = addDays(anchor, d)
        else if (view === "week") anchor = addDays(anchor, 7 * d)
        else if (view === "month") anchor = addMonths(anchor, d)
        else anchor = new Date(anchor.getFullYear() + d, anchor.getMonth(), 1)
    }
    function title() {
        const a = anchor
        if (view === "year") return String(a.getFullYear())
        if (view === "month") return loc(a, "MMMM") + " " + a.getFullYear()
        if (view === "day") return loc(a, "dddd, MMM d, yyyy")
        const s = weekStartOf(a), e = addDays(s, 6)
        return s.getMonth() === e.getMonth() ? loc(s, "MMM d") + " – " + e.getDate() + ", " + e.getFullYear()
                                              : loc(s, "MMM d") + " – " + loc(e, "MMM d") + ", " + e.getFullYear()
    }

    component Chip: Item {
        id: ch
        property string text: ""
        property bool sel: false
        property color selColor: Theme.accent
        signal clicked()
        height: 30; width: cht.implicitWidth + 26
        Glass {
            anchors.fill: parent; radius: 15
            rim: ch.sel ? 1.2 : 0.7
            hovered: chm.containsMouse; pressed: chm.pressed
        }
        Rectangle {
            anchors.fill: parent; radius: 15
            color: ch.selColor
            opacity: ch.sel ? 0.88 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
        }
        Text {
            id: cht
            anchors.centerIn: parent
            text: ch.text
            color: ch.sel ? "white" : Theme.fg
            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
            Behavior on color { ColorAnimation { duration: 150 } }
        }
        MouseArea { id: chm; anchors.fill: parent; hoverEnabled: true; onClicked: ch.clicked() }
    }
    component GBtn: Item {
        id: gb
        property string text: ""
        property real fontSize: 13
        property real radius: 18
        default property alias tint: tintHolder.data
        signal clicked()
        Glass {
            anchors.fill: parent; radius: gb.radius
            hovered: gbm.containsMouse; pressed: gbm.pressed
        }
        Item { id: tintHolder; anchors.fill: parent }
        Text {
            anchors.centerIn: parent
            text: gb.text
            color: Theme.fg
            font.family: Theme.font; font.pixelSize: gb.fontSize; font.weight: Font.Medium
        }
        MouseArea { id: gbm; anchors.fill: parent; hoverEnabled: true; onClicked: gb.clicked() }
    }
    component GToggle: Item {
        id: gt
        property bool on: false
        signal toggled()
        width: 58; height: 30
        Rectangle {
            anchors.fill: parent; radius: 15
            color: gt.on ? Theme.green : Theme.off
            Behavior on color { ColorAnimation { duration: 200 } }
        }
        GlassKnob {
            id: knob
            baseW: 38; height: 26; y: 2
            stretch: 8
            active: gtm.pressed
            x: (gt.on ? gt.width - baseW - 2 : 2) - extra / 2
            Behavior on x { NumberAnimation { duration: 260; easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.1 } }
        }
        MouseArea { id: gtm; anchors.fill: parent; hoverEnabled: true; onClicked: gt.toggled() }
    }
    component Nudge: Row {
        id: nd
        property string text: ""
        property real w: 120
        signal dec()
        signal inc()
        spacing: 4
        Item {
            width: 28; height: 28
            Glass { anchors.fill: parent; radius: 14; hovered: dma.containsMouse; pressed: dma.pressed }
            Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: "‹"; color: Theme.fg; font.pixelSize: 18 }
            MouseArea { id: dma; anchors.fill: parent; hoverEnabled: true; onClicked: nd.dec() }
        }
        Rectangle {
            width: nd.w; height: 28; radius: 14; color: Theme.off
            Text {
                anchors.centerIn: parent; text: nd.text; color: Theme.fg
                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
            }
        }
        Item {
            width: 28; height: 28
            Glass { anchors.fill: parent; radius: 14; hovered: ima.containsMouse; pressed: ima.pressed }
            Text { anchors.centerIn: parent; anchors.verticalCenterOffset: -1; text: "›"; color: Theme.fg; font.pixelSize: 18 }
            MouseArea { id: ima; anchors.fill: parent; hoverEnabled: true; onClicked: nd.inc() }
        }
    }

    FloatingWindow {
        id: win
        property bool closing: false
        visible: cal.shown || closing
        title: "Calendar"
        implicitWidth: 1100
        implicitHeight: 720
        color: "transparent"
        onVisibleChanged: { if (!visible) cal.shown = false; else { cal.anchor = new Date(); cal.now = new Date() } }
        Connections {
            target: cal
            function onShownChanged() {
                if (!cal.shown) { WinCap.closeOwn(); win.closing = true; closeT.restart() }
                else if (win.closing) { win.closing = false; closeT.stop() }
            }
        }
        Timer { id: closeT; interval: WinCap.holdMs; onTriggered: win.closing = false }

        Rectangle {
            anchors.fill: parent
            color: Theme.dark ? Qt.rgba(0.12, 0.12, 0.14, 0.82) : Qt.rgba(0.97, 0.97, 0.98, 0.86)

            Item {
                id: keys
                anchors.fill: parent
                focus: true
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        if (cal.draft) cal.cancelEdit(); else cal.shown = false
                        event.accepted = true
                    } else if (!cal.draft && !newCalInput.activeFocus) {
                        if (event.key === Qt.Key_Left) { cal.step(-1); event.accepted = true }
                        else if (event.key === Qt.Key_Right) { cal.step(1); event.accepted = true }
                        else if (event.key === Qt.Key_T) { cal.anchor = new Date(); event.accepted = true }
                        else if (event.key === Qt.Key_N) { cal.openNew(cal.anchor, false); event.accepted = true }
                        else if (event.key === Qt.Key_1) { cal.view = "day"; event.accepted = true }
                        else if (event.key === Qt.Key_2) { cal.view = "week"; event.accepted = true }
                        else if (event.key === Qt.Key_3) { cal.view = "month"; event.accepted = true }
                        else if (event.key === Qt.Key_4) { cal.view = "year"; event.accepted = true }
                    }
                }
            }

            Item {
                id: side
                x: 10; y: 10
                width: 226; height: parent.height - 20
                Glass { anchors.fill: parent; radius: 26 }

                TrafficLights { x: 18; y: 18; onClose: cal.shown = false }

                MiniMonth {
                    id: sideMonth
                    x: 14; y: 48
                    width: parent.width - 28
                    cell: (parent.width - 28) / 7
                    year: cal.anchor.getFullYear(); month: cal.anchor.getMonth()
                    selected: cal.anchor
                    titleSize: 14
                    onDayClicked: d => { cal.anchor = d; if (cal.view === "year") cal.view = "day" }
                }

                Text {
                    x: 20; y: sideMonth.y + sideMonth.height + 14
                    text: "Calendars"
                    color: Theme.fg2
                    font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                }
                Column {
                    id: calList
                    x: 10; y: sideMonth.y + sideMonth.height + 36
                    width: parent.width - 20
                    spacing: 2
                    Repeater {
                        model: cal.calendars
                        delegate: Item {
                            id: ci
                            required property var modelData
                            width: parent.width; height: 32
                            Rectangle {
                                anchors.fill: parent; radius: 16
                                color: Theme.hover
                                opacity: cim.containsMouse ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 140 } }
                            }
                            Rectangle {
                                id: dot
                                x: 8; anchors.verticalCenter: parent.verticalCenter
                                width: 16; height: 16; radius: 8
                                color: ci.modelData.on ? ci.modelData.color : "transparent"
                                border.width: 2; border.color: ci.modelData.color
                                scale: cim.pressed ? 0.85 : 1
                                Behavior on color { ColorAnimation { duration: 180 } }
                                Behavior on scale { NumberAnimation { duration: 120 } }
                                Icon {
                                    anchors.centerIn: parent
                                    name: "check"; size: 9; reactive: false; color: "white"
                                    opacity: ci.modelData.on ? 1 : 0
                                    scale: ci.modelData.on ? 1 : 0.3
                                    Behavior on opacity { NumberAnimation { duration: Theme.dur(160) } }
                                    Behavior on scale { NumberAnimation { duration: Theme.dur(200); easing.type: Theme.ease(Easing.OutBack) } }
                                }
                            }
                            Text {
                                anchors.left: dot.right; anchors.leftMargin: 10
                                anchors.right: del.left; anchors.rightMargin: 4
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                text: ci.modelData.name
                                color: Theme.fg
                                font.family: Theme.font; font.pixelSize: Theme.tBody
                            }
                            MouseArea {
                                id: cim
                                anchors.fill: parent; hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: m => {
                                    if (m.button === Qt.RightButton) cal.cycleCalColor(ci.modelData.id)
                                    else cal.setCalOn(ci.modelData.id, !ci.modelData.on)
                                }
                            }
                            Icon {
                                id: del
                                anchors.right: parent.right; anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                visible: cim.containsMouse && cal.calendars.length > 1 && !cal.calHasEvents(ci.modelData.id)
                                name: "close"; size: 13; reactive: false; color: Theme.fg2
                                MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: cal.removeCalendar(ci.modelData.id) }
                            }
                        }
                    }
                    Item {
                        width: parent.width; height: 32
                        Row {
                            visible: !addIn.visible
                            x: 8; anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            Text { text: "+"; color: Theme.accent; font.pixelSize: 16; font.weight: Font.Bold }
                            Text {
                                text: "Add Calendar"; color: Theme.accent
                                font.family: Theme.font; font.pixelSize: Theme.tBody
                            }
                        }
                        MouseArea { anchors.fill: parent; visible: !addIn.visible; onClicked: { addIn.visible = true; newCalInput.forceActiveFocus() } }
                        Rectangle {
                            id: addIn
                            visible: false
                            anchors.fill: parent; radius: 16; color: Theme.off
                            TextInput {
                                id: newCalInput
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.fg
                                font.family: Theme.font; font.pixelSize: Theme.tBody
                                onAccepted: { cal.addCalendar(text); text = ""; addIn.visible = false; keys.forceActiveFocus() }
                                Keys.onEscapePressed: { text = ""; addIn.visible = false; keys.forceActiveFocus() }
                            }
                        }
                    }
                }

                Item {
                    x: 20; width: parent.width - 40; height: 44
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 16
                    Text {
                        text: "Hour height"; color: Theme.fg2
                        font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                    }
                    Item {
                        id: zt
                        y: 18; width: parent.width; height: 26
                        readonly property real frac: Math.max(0, Math.min(1, (cal.hourH - 36) / 60))
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width; height: 6; radius: 3; color: Theme.off
                            Rectangle {
                                height: parent.height; radius: 3; color: Theme.accent
                                width: zknob.x + zknob.width / 2
                            }
                        }
                        GlassKnob {
                            id: zknob
                            baseW: 34; height: 26; plainIdle: true
                            active: zma.pressed
                            anchors.verticalCenter: parent.verticalCenter
                            x: zt.frac * (zt.width - baseW) - extra / 2
                        }
                        MouseArea {
                            id: zma
                            anchors.fill: parent; anchors.margins: -4
                            hoverEnabled: true
                            function setFrom(mx) {
                                const f = Math.max(0, Math.min(1, (mx - zknob.baseW / 2) / (zt.width - zknob.baseW)))
                                cal.hourH = 36 + f * 60
                            }
                            onPressed: m => setFrom(m.x)
                            onPositionChanged: m => { if (pressed) setFrom(m.x) }
                        }
                    }
                }
            }

            Item {
                id: main
                x: 246; width: parent.width - 246; height: parent.height

                Item {
                    id: tb
                    width: parent.width; height: 60
                    Text {
                        id: ttl
                        x: 20; anchors.verticalCenter: parent.verticalCenter
                        text: cal.title()
                        color: Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.tTitle1; font.weight: Font.Bold
                        onTextChanged: { opacity = 0.2; fadeIn.restart() }
                        NumberAnimation { id: fadeIn; target: ttl; property: "opacity"; to: 1; duration: 260; easing.type: Easing.OutCubic }
                    }
                    Item {
                        id: seg
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: 60
                        width: 4 * 66 + 8; height: 38
                        Glass { anchors.fill: parent; radius: 19 }
                        readonly property int idx: ["day", "week", "month", "year"].indexOf(cal.view)
                        Glass {
                            id: ind
                            y: 4; height: 30; width: 66; radius: 15; rim: 1.3
                            x: 4 + seg.idx * 66
                            Behavior on x { NumberAnimation { duration: Theme.dur(320); easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 0.7 } }
                            Rectangle { anchors.fill: parent; radius: 15; color: Qt.rgba(1, 1, 1, Theme.dark ? 0.16 : 0.55) }
                        }
                        Row {
                            x: 4; y: 4
                            Repeater {
                                model: [{ k: "day", t: "Day" }, { k: "week", t: "Week" }, { k: "month", t: "Month" }, { k: "year", t: "Year" }]
                                delegate: Item {
                                    required property var modelData
                                    readonly property bool sel: cal.view === modelData.k
                                    width: 66; height: 30
                                    Text {
                                        anchors.centerIn: parent; text: parent.modelData.t
                                        color: Theme.fg
                                        font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: parent.sel ? Font.DemiBold : Font.Normal
                                    }
                                    MouseArea { anchors.fill: parent; onClicked: cal.view = parent.modelData.k }
                                }
                            }
                        }
                    }
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        GBtn { width: 36; height: 36; radius: 18; text: "+"; fontSize: 22; onClicked: cal.openNew(cal.anchor, false) }
                        GBtn { width: 36; height: 36; radius: 18; text: "‹"; fontSize: 22; onClicked: cal.step(-1) }
                        GBtn { width: 70; height: 36; radius: 18; text: "Today"; onClicked: cal.anchor = new Date() }
                        GBtn { width: 36; height: 36; radius: 18; text: "›"; fontSize: 22; onClicked: cal.step(1) }
                    }
                }

                Item {
                    id: monthV
                    opacity: cal.view === "month" ? 1 : 0
                    visible: opacity > 0.01
                    scale: cal.view === "month" ? 1 : 0.98
                    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }
                    y: tb.height; width: parent.width; height: parent.height - tb.height
                    readonly property var first: new Date(cal.anchor.getFullYear(), cal.anchor.getMonth(), 1)
                    readonly property var gridStart: cal.weekStartOf(first)
                    readonly property int dim: new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate()
                    readonly property int offset: (first.getDay() - cal.weekStart + 7) % 7
                    readonly property int rows: Math.ceil((offset + dim) / 7)
                    readonly property real headH: 26
                    readonly property real cw: width / 7
                    readonly property real ch: (height - headH) / rows

                    Row {
                        Repeater {
                            model: 7
                            delegate: Text {
                                required property int index
                                width: monthV.cw; height: monthV.headH
                                horizontalAlignment: Text.AlignRight; rightPadding: 10
                                verticalAlignment: Text.AlignVCenter
                                text: cal.loc(cal.addDays(monthV.gridStart, index), "ddd").toUpperCase()
                                color: Theme.fg2
                                font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold
                            }
                        }
                    }
                    Grid {
                        y: monthV.headH
                        columns: 7
                        Repeater {
                            model: monthV.rows * 7
                            delegate: Item {
                                id: mc
                                required property int index
                                readonly property var day: cal.addDays(monthV.gridStart, index)
                                readonly property bool inMonth: day.getMonth() === monthV.first.getMonth()
                                readonly property bool isToday: cal.sameDay(day, cal.now)
                                readonly property var items: cal.dayItems(day, cal.rev)
                                readonly property int slots: Math.max(0, Math.floor((height - 30) / 19))
                                width: monthV.cw; height: monthV.ch

                                Rectangle {
                                    anchors.fill: parent
                                    color: "transparent"
                                    border.width: 0.5; border.color: Theme.stroke
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    color: mc.inMonth ? "transparent" : Qt.rgba(0, 0, 0, Theme.dark ? 0.12 : 0.04)
                                }
                                Rectangle {
                                    anchors.fill: parent; anchors.margins: 1; radius: 6
                                    color: Theme.hover
                                    opacity: mcm.containsMouse ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: 140 } }
                                }
                                MouseArea {
                                    id: mcm
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: cal.anchor = mc.day
                                    onDoubleClicked: cal.openNew(mc.day, false)
                                }
                                Rectangle {
                                    id: dnum
                                    anchors.right: parent.right; anchors.rightMargin: 6; y: 5
                                    height: 22; radius: 11
                                    color: mc.isToday ? Theme.red : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: mc.day.getDate() === 1 && !mc.isToday ? cal.loc(mc.day, "MMM d") : mc.day.getDate()
                                        color: mc.isToday ? "white" : (mc.inMonth ? Theme.fg : Theme.fg2)
                                        font.family: Theme.font; font.pixelSize: Theme.tCallout
                                        font.weight: mc.isToday ? Font.Bold : Font.Medium
                                    }
                                    width: mc.day.getDate() === 1 && !mc.isToday ? dtx.implicitWidth + 8 : 22
                                    Text { id: dtx; visible: false; text: cal.loc(mc.day, "MMM d"); font.pixelSize: Theme.tCallout; font.family: Theme.font }
                                }
                                Column {
                                    x: 4; y: 28
                                    width: parent.width - 8
                                    spacing: 1
                                    Repeater {
                                        model: mc.items.length > mc.slots ? mc.items.slice(0, Math.max(0, mc.slots - 1)) : mc.items
                                        delegate: Rectangle {
                                            id: chip
                                            required property var modelData
                                            readonly property color c: cal.colorOf(modelData.ev)
                                            width: parent.width; height: 18; radius: 5
                                            color: modelData.ev.allDay ? c : (chipMa.containsMouse ? Theme.hover : "transparent")
                                            Rectangle {
                                                visible: !chip.modelData.ev.allDay
                                                x: 2; anchors.verticalCenter: parent.verticalCenter
                                                width: 3; height: parent.height - 6; radius: 1.5; color: chip.c
                                            }
                                            Text {
                                                anchors.left: parent.left; anchors.leftMargin: chip.modelData.ev.allDay ? 6 : 9
                                                anchors.right: tm.visible ? tm.left : parent.right; anchors.rightMargin: 4
                                                anchors.verticalCenter: parent.verticalCenter
                                                elide: Text.ElideRight
                                                text: chip.modelData.ev.title
                                                color: chip.modelData.ev.allDay ? "white" : Theme.fg
                                                font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                                            }
                                            Text {
                                                id: tm
                                                visible: !chip.modelData.ev.allDay && chip.width > 90
                                                anchors.right: parent.right; anchors.rightMargin: 4
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: cal.fmtTime(chip.modelData.s)
                                                color: Theme.fg2
                                                font.family: Theme.font; font.pixelSize: Theme.tCaption
                                            }
                                            MouseArea {
                                                id: chipMa
                                                anchors.fill: parent; hoverEnabled: true
                                                onClicked: cal.openEdit(chip.modelData.ev)
                                            }
                                        }
                                    }
                                    Text {
                                        visible: mc.items.length > mc.slots && mc.slots > 0
                                        leftPadding: 5
                                        text: (mc.items.length - Math.max(0, mc.slots - 1)) + " more"
                                        color: Theme.fg2
                                        font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    id: weekV
                    opacity: (cal.view === "week" || cal.view === "day") ? 1 : 0
                    visible: opacity > 0.01
                    scale: (cal.view === "week" || cal.view === "day") ? 1 : 0.98
                    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }
                    y: tb.height; width: parent.width; height: parent.height - tb.height
                    readonly property int cols: cal.view === "day" ? 1 : 7
                    readonly property var first: cal.view === "day" ? cal.sod(cal.anchor) : cal.weekStartOf(cal.anchor)
                    readonly property real gutter: 56
                    readonly property real colW: (width - gutter) / cols
                    readonly property real headH: 50
                    readonly property int adMax: {
                        let m = 0
                        for (let i = 0; i < cols; i++) m = Math.max(m, cal.allDayItems(cal.addDays(first, i), cal.rev).length)
                        return m
                    }
                    readonly property real adH: adMax > 0 ? Math.min(adMax, 4) * 20 + 8 : 0

                    Row {
                        x: weekV.gutter
                        Repeater {
                            model: weekV.cols
                            delegate: Item {
                                id: wh
                                required property int index
                                readonly property var day: cal.addDays(weekV.first, index)
                                readonly property bool isToday: cal.sameDay(day, cal.now)
                                width: weekV.colW; height: weekV.headH
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter; y: 4
                                    text: cal.loc(wh.day, "ddd").toUpperCase()
                                    color: wh.isToday ? Theme.red : Theme.fg2
                                    font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold
                                }
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter; y: 20
                                    width: 28; height: 28; radius: 14
                                    color: wh.isToday ? Theme.red : "transparent"
                                    Text {
                                        anchors.centerIn: parent
                                        text: wh.day.getDate()
                                        color: wh.isToday ? "white" : Theme.fg
                                        font.family: Theme.font; font.pixelSize: 16; font.weight: Font.Medium
                                    }
                                }
                            }
                        }
                    }
                    Item {
                        id: adRow
                        y: weekV.headH; width: parent.width; height: weekV.adH
                        visible: weekV.adH > 0
                        Text {
                            x: 0; width: weekV.gutter - 8; y: 4
                            horizontalAlignment: Text.AlignRight
                            text: "all-day"; color: Theme.fg2
                            font.family: Theme.font; font.pixelSize: Theme.tCaption
                        }
                        Repeater {
                            model: weekV.cols
                            delegate: Column {
                                id: adc
                                required property int index
                                x: weekV.gutter + index * weekV.colW + 2; y: 4
                                width: weekV.colW - 4
                                spacing: 2
                                Repeater {
                                    model: cal.allDayItems(cal.addDays(weekV.first, adc.index), cal.rev).slice(0, 4)
                                    delegate: Rectangle {
                                        id: ab
                                        required property var modelData
                                        width: parent.width; height: 18; radius: 5
                                        color: cal.colorOf(modelData.ev)
                                        Text {
                                            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 4
                                            verticalAlignment: Text.AlignVCenter
                                            elide: Text.ElideRight
                                            text: ab.modelData.ev.title; color: "white"
                                            font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                                        }
                                        MouseArea { anchors.fill: parent; onClicked: cal.openEdit(ab.modelData.ev) }
                                    }
                                }
                            }
                        }
                    }
                    Rectangle {
                        y: weekV.headH + weekV.adH; width: parent.width; height: 1; color: Theme.stroke
                    }

                    Flickable {
                        id: fl
                        y: weekV.headH + weekV.adH + 1
                        width: parent.width; height: parent.height - y
                        contentHeight: 24 * cal.hourH + 20
                        clip: true
                        boundsBehavior: Theme.bounce
                        Component.onCompleted: scrollToNow()
                        function scrollToNow() {
                            const h = cal.sameDay(cal.anchor, new Date()) ? Math.max(0, new Date().getHours() - 2) : 7
                            contentY = Math.min(h * cal.hourH, Math.max(0, contentHeight - height))
                        }
                        Connections {
                            target: cal
                            function onViewChanged() { fl.scrollToNow() }
                            function onShownChanged() { if (cal.shown) fl.scrollToNow() }
                        }

                        Repeater {
                            model: 24
                            delegate: Item {
                                required property int index
                                y: 10 + index * cal.hourH; width: weekV.width; height: 1
                                Text {
                                    x: 0; width: weekV.gutter - 8; y: -7
                                    horizontalAlignment: Text.AlignRight
                                    visible: index > 0
                                    text: cal.h24 ? (index < 10 ? "0" : "") + index + ":00"
                                                  : (index % 12 === 0 ? 12 : index % 12) + (index < 12 ? " AM" : " PM")
                                    color: Theme.fg2
                                    font.family: Theme.font; font.pixelSize: Theme.tCaption
                                }
                                Rectangle { x: weekV.gutter; width: weekV.width - weekV.gutter; height: 1; color: Theme.stroke }
                            }
                        }
                        Repeater {
                            model: weekV.cols
                            delegate: Item {
                                id: dc
                                required property int index
                                readonly property var day: cal.addDays(weekV.first, index)
                                readonly property bool isToday: cal.sameDay(day, cal.now)
                                x: weekV.gutter + index * weekV.colW; y: 10
                                width: weekV.colW; height: 24 * cal.hourH

                                Rectangle { width: 1; height: parent.height; color: Theme.stroke; visible: dc.index > 0 }
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: m => {
                                        const mins = Math.floor(m.y / cal.hourH * 2) * 30
                                        const d = new Date(dc.day.getFullYear(), dc.day.getMonth(), dc.day.getDate(), 0, mins)
                                        cal.openNew(d, false)
                                    }
                                }
                                Repeater {
                                    model: cal.layoutDay(dc.day, cal.rev)
                                    delegate: Rectangle {
                                        id: eb
                                        required property var modelData
                                        readonly property color c: cal.colorOf(modelData.ev)
                                        readonly property var dayStart: cal.sod(dc.day).getTime()
                                        x: modelData.col / modelData.n * dc.width + 2
                                        width: dc.width / modelData.n - 4
                                        y: (modelData.s - dayStart) / 3600000 * cal.hourH + 1
                                        height: Math.max(20, (modelData.e - modelData.s) / 3600000 * cal.hourH - 2)
                                        radius: 7
                                        color: Qt.rgba(c.r, c.g, c.b, Theme.dark ? 0.32 : 0.22)
                                        clip: true
                                        Rectangle { width: 4; height: parent.height; color: eb.c }
                                        Column {
                                            x: 10; y: 3
                                            width: parent.width - 14
                                            Text {
                                                width: parent.width; elide: Text.ElideRight
                                                text: eb.modelData.ev.title
                                                color: Theme.fg
                                                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                                            }
                                            Text {
                                                visible: eb.height > 38
                                                width: parent.width; elide: Text.ElideRight
                                                text: cal.fmtTime(eb.modelData.os) + (eb.modelData.ev.location ? " · " + eb.modelData.ev.location : "")
                                                color: Theme.fg2
                                                font.family: Theme.font; font.pixelSize: Theme.tSubhead
                                            }
                                        }
                                        MouseArea { anchors.fill: parent; onClicked: cal.openEdit(eb.modelData.ev) }
                                    }
                                }
                                Rectangle {
                                    visible: dc.isToday
                                    y: (cal.now.getHours() * 60 + cal.now.getMinutes()) / 60 * cal.hourH - 1
                                    width: parent.width; height: 2; color: Theme.red
                                    Rectangle { x: -4; y: -3; width: 8; height: 8; radius: 4; color: Theme.red }
                                }
                            }
                        }
                    }
                }

                Flickable {
                    id: yearV
                    opacity: cal.view === "year" ? 1 : 0
                    visible: opacity > 0.01
                    scale: cal.view === "year" ? 1 : 0.98
                    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }
                    y: tb.height; width: parent.width; height: parent.height - tb.height
                    contentHeight: yg.height + 30
                    clip: true
                    boundsBehavior: Theme.bounce
                    Grid {
                        id: yg
                        x: 24; y: 6
                        columns: 4
                        columnSpacing: 20; rowSpacing: 20
                        readonly property real mw: (yearV.width - 48 - 3 * 20) / 4
                        Repeater {
                            model: 12
                            delegate: MiniMonth {
                                required property int index
                                year: cal.anchor.getFullYear(); month: index
                                width: yg.mw; cell: yg.mw / 7
                                titleSize: 15
                                onDayClicked: d => { cal.anchor = d; cal.view = "day" }
                                onTitleClicked: { cal.anchor = new Date(year, index, 1); cal.view = "month" }
                            }
                        }
                    }
                }
            }

            Item {
                id: editor
                anchors.fill: parent
                visible: cal.draft !== null || closeFade.running
                Keys.onEscapePressed: cal.cancelEdit()
                onVisibleChanged: if (visible) titleIn.forceActiveFocus(); else keys.forceActiveFocus()

                Rectangle {
                    anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.30)
                    opacity: cal.draft !== null ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 220 } }
                    MouseArea { anchors.fill: parent; onClicked: cal.cancelEdit() }
                }

                Item {
                    id: cardWrap
                    width: 440
                    height: Math.min(parent.height - 40, ecol.implicitHeight + 40)
                    anchors.centerIn: parent
                    opacity: cal.draft !== null ? 1 : 0
                    scale: cal.draft !== null ? 1 : 0.93
                    transformOrigin: Item.Center
                    Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: Theme.dur(320); easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 0.9 } }
                    MouseArea { anchors.fill: parent }
                  Item {
                    id: card
                    anchors.fill: parent
                    Glass { anchors.fill: parent; radius: 28; rim: 1.1 }
                    Rectangle { anchors.fill: parent; radius: 28; color: Theme.dark ? Qt.rgba(0.1, 0.1, 0.12, 0.55) : Qt.rgba(1, 1, 1, 0.55) }

                    Column {
                        id: ecol
                        x: 20; y: 18
                        width: parent.width - 40
                        spacing: 12

                        TextInput {
                            id: titleIn
                            width: parent.width
                            text: cal.dr ? cal.dr.title : ""
                            color: Theme.fg
                            font.family: Theme.font; font.pixelSize: Theme.tTitle1; font.weight: Font.Bold
                            clip: true
                            onTextChanged: if (cal.dr && cal.dr.title !== text) cal.setDraft("title", text)
                            Keys.onReturnPressed: cal.saveDraft()
                            Text {
                                visible: titleIn.text === ""
                                text: "New Event"; color: Theme.fg2; font: titleIn.font
                            }
                        }
                        TextInput {
                            id: locIn
                            width: parent.width
                            text: cal.dr ? cal.dr.location : ""
                            color: Theme.fg
                            font.family: Theme.font; font.pixelSize: 14
                            clip: true
                            onTextChanged: if (cal.dr && cal.dr.location !== text) cal.setDraft("location", text)
                            Text {
                                visible: locIn.text === ""
                                text: "Add Location"; color: Theme.fg2; font: locIn.font
                            }
                        }
                        Rectangle { width: parent.width; height: 1; color: Theme.stroke }

                        Item {
                            width: parent.width; height: 28
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "All-day"; color: Theme.fg
                                font.family: Theme.font; font.pixelSize: 14
                            }
                            GToggle {
                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                on: cal.dr && cal.dr.allDay
                                onToggled: cal.setAllDay(!cal.draft.allDay)
                            }
                        }
                        Item {
                            width: parent.width; height: 30
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Starts"; color: Theme.fg
                                font.family: Theme.font; font.pixelSize: 14
                            }
                            Row {
                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                spacing: 8
                                Nudge {
                                    w: 124; text: cal.dr ? cal.fmtDate(cal.dr.start) : ""
                                    onDec: cal.shift("start", "day", -1); onInc: cal.shift("start", "day", 1)
                                }
                                Nudge {
                                    visible: cal.dr && !cal.dr.allDay
                                    w: 44; text: cal.dr ? cal.loc(new Date(cal.dr.start), "HH") : ""
                                    onDec: cal.shift("start", "hour", -1); onInc: cal.shift("start", "hour", 1)
                                }
                                Nudge {
                                    visible: cal.dr && !cal.dr.allDay
                                    w: 36; text: cal.dr ? cal.loc(new Date(cal.dr.start), "mm") : ""
                                    onDec: cal.shift("start", "min", -1); onInc: cal.shift("start", "min", 1)
                                }
                            }
                        }
                        Item {
                            width: parent.width; height: 30
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Ends"; color: Theme.fg
                                font.family: Theme.font; font.pixelSize: 14
                            }
                            Row {
                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                spacing: 8
                                Nudge {
                                    w: 124
                                    text: cal.dr ? cal.fmtDate(cal.dr.allDay ? cal.addDays(new Date(cal.dr.end), -1).getTime() : cal.dr.end) : ""
                                    onDec: cal.shift("end", "day", -1); onInc: cal.shift("end", "day", 1)
                                }
                                Nudge {
                                    visible: cal.dr && !cal.dr.allDay
                                    w: 44; text: cal.dr ? cal.loc(new Date(cal.dr.end), "HH") : ""
                                    onDec: cal.shift("end", "hour", -1); onInc: cal.shift("end", "hour", 1)
                                }
                                Nudge {
                                    visible: cal.dr && !cal.dr.allDay
                                    w: 36; text: cal.dr ? cal.loc(new Date(cal.dr.end), "mm") : ""
                                    onDec: cal.shift("end", "min", -1); onInc: cal.shift("end", "min", 1)
                                }
                            }
                        }
                        Rectangle { width: parent.width; height: 1; color: Theme.stroke }

                        Column {
                            width: parent.width; spacing: 6
                            Text { text: "Calendar"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
                            Flow {
                                width: parent.width; spacing: 6
                                Repeater {
                                    model: cal.calendars
                                    delegate: Chip {
                                        required property var modelData
                                        text: modelData.name
                                        sel: cal.dr && cal.dr.cal === modelData.id
                                        selColor: modelData.color
                                        onClicked: cal.setDraft("cal", modelData.id)
                                    }
                                }
                            }
                        }
                        Column {
                            width: parent.width; spacing: 6
                            Text { text: "Repeat"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
                            Flow {
                                width: parent.width; spacing: 6
                                Repeater {
                                    model: [{ k: "none", t: "Never" }, { k: "daily", t: "Daily" }, { k: "weekly", t: "Weekly" }, { k: "monthly", t: "Monthly" }, { k: "yearly", t: "Yearly" }]
                                    delegate: Chip {
                                        required property var modelData
                                        text: modelData.t
                                        sel: cal.dr && (cal.dr.repeat || "none") === modelData.k
                                        onClicked: cal.setDraft("repeat", modelData.k)
                                    }
                                }
                            }
                        }
                        Column {
                            width: parent.width; spacing: 6
                            visible: cal.dr && !cal.dr.allDay
                            Text { text: "Alert"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
                            Flow {
                                width: parent.width; spacing: 6
                                Repeater {
                                    model: [{ v: -1, t: "None" }, { v: 0, t: "At time" }, { v: 5, t: "5 min" }, { v: 15, t: "15 min" },
                                            { v: 30, t: "30 min" }, { v: 60, t: "1 hour" }, { v: 1440, t: "1 day" }]
                                    delegate: Chip {
                                        required property var modelData
                                        text: modelData.t
                                        sel: cal.dr && cal.dr.alert === modelData.v
                                        onClicked: cal.setDraft("alert", modelData.v)
                                    }
                                }
                            }
                        }
                        Rectangle { width: parent.width; height: 70; radius: 10; color: Theme.off
                            TextEdit {
                                id: notesIn
                                anchors.fill: parent; anchors.margins: 8
                                text: cal.dr ? cal.dr.notes : ""
                                color: Theme.fg; wrapMode: TextEdit.Wrap; clip: true
                                font.family: Theme.font; font.pixelSize: Theme.tBody
                                onTextChanged: if (cal.dr && cal.dr.notes !== text) cal.setDraft("notes", text)
                                Text { visible: notesIn.text === ""; text: "Add Notes"; color: Theme.fg2; font: notesIn.font }
                            }
                        }
                        Text {
                            visible: cal.dr && cal.dr.repeat && cal.dr.repeat !== "none" && !cal.dr.isNew
                            text: "Changes apply to all occurrences."
                            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                        }

                        Item {
                            width: parent.width; height: 34
                            GBtn {
                                visible: cal.dr && !cal.dr.isNew
                                height: 34; width: 84; radius: 17
                                text: "Delete"
                                onClicked: cal.deleteDraft()
                                Rectangle { anchors.fill: parent; radius: 17; color: Theme.red; opacity: 0.28 }
                            }
                            Row {
                                anchors.right: parent.right
                                spacing: 8
                                GBtn { height: 34; width: 84; radius: 17; text: "Cancel"; onClicked: cal.cancelEdit() }
                                GBtn {
                                    height: 34; width: 84; radius: 17
                                    text: cal.dr && cal.dr.isNew ? "Add" : "Save"
                                    onClicked: cal.saveDraft()
                                    Rectangle { anchors.fill: parent; radius: 17; color: Theme.accent; opacity: 0.85; z: -1 }
                                }
                            }
                        }
                    }
                  }
                }
            }
        }
    }
}
