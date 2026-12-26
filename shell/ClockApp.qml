import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: ck
    property bool shown: false
    property string tab: "world"
    property var cities: [ { name: "London", tz: "Europe/London" }, { name: "Budapest", tz: "Europe/Budapest" },
                           { name: "New York", tz: "America/New_York" }, { name: "Tokyo", tz: "Asia/Tokyo" } ]
    property var alarms: []
    property var times: ({})
    property bool addingCity: false
    property var nowD: new Date()
    readonly property string dataPath: Quickshell.env("HOME") + "/.local/share/lazure-clock/data.json"
    readonly property var presets: [
        ["Budapest", "Europe/Budapest"], ["London", "Europe/London"], ["Paris", "Europe/Paris"], ["Berlin", "Europe/Berlin"],
        ["Istanbul", "Europe/Istanbul"], ["Moscow", "Europe/Moscow"], ["Dubai", "Asia/Dubai"], ["Mumbai", "Asia/Kolkata"],
        ["Singapore", "Asia/Singapore"], ["Hong Kong", "Asia/Hong_Kong"], ["Tokyo", "Asia/Tokyo"], ["Seoul", "Asia/Seoul"],
        ["Sydney", "Australia/Sydney"], ["Auckland", "Pacific/Auckland"], ["New York", "America/New_York"],
        ["Chicago", "America/Chicago"], ["Los Angeles", "America/Los_Angeles"], ["Toronto", "America/Toronto"],
        ["Mexico City", "America/Mexico_City"], ["São Paulo", "America/Sao_Paulo"], ["Cairo", "Africa/Cairo"], ["Johannesburg", "Africa/Johannesburg"]
    ]

    IpcHandler {
        target: "clock"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { ck.shown = !ck.shown }
        function open(): void { ck.shown = true }
        function close(): void { ck.shown = false }
    }

    FileView {
        id: dataFile
        path: ck.dataPath
        printErrors: false
        onLoaded: {
            try {
                const o = JSON.parse(dataFile.text())
                if (Array.isArray(o.cities) && o.cities.length > 0) ck.cities = o.cities
                if (Array.isArray(o.alarms)) ck.alarms = o.alarms
            } catch (e) {}
            ck.refreshTimes()
        }
    }
    property string pendingJson: ""
    Process {
        id: saver
        stdinEnabled: true
        command: ["sh", "-c", 'mkdir -p "$(dirname "$1")"; cat > "$1"', "_", ck.dataPath]
        onStarted: { saver.write(ck.pendingJson); saver.stdinEnabled = false }
        onExited: saver.stdinEnabled = true
    }
    Timer {
        id: saveT
        interval: 300
        onTriggered: {
            if (saver.running) { saveT.restart(); return }
            ck.pendingJson = JSON.stringify({ cities: ck.cities, alarms: ck.alarms })
            saver.running = true
        }
    }
    function save() { cities = cities.slice(); alarms = alarms.slice(); saveT.restart() }

    Process {
        id: tzProc
        stdout: StdioCollector {
            onStreamFinished: {
                const o = {}
                for (const l of text.split("\n")) {
                    const p = l.split("|")
                    if (p.length < 4) continue
                    const hm = p[1].split(":")
                    const z = p[3]
                    const sign = z.charAt(0) === "-" ? -1 : 1
                    o[p[0]] = { h: parseInt(hm[0]), m: parseInt(hm[1]), day: p[2],
                                off: sign * (parseInt(z.slice(1, 3)) * 60 + parseInt(z.slice(3, 5))) }
                }
                ck.times = o
            }
        }
    }
    function refreshTimes() {
        if (tzProc.running) return
        let s = 'for d in "$TZDIR" /etc/zoneinfo /run/current-system/sw/share/zoneinfo /usr/share/zoneinfo; do [ -n "$d" ] && [ -d "$d" ] && { export TZDIR="$d"; break; }; done; \n'
        for (const c of cities) s += 'echo "' + c.tz + '|$(TZ=' + c.tz + ' date +%H:%M)|$(TZ=' + c.tz + ' date +%a)|$(TZ=' + c.tz + ' date +%z)"\n'
        tzProc.command = ["sh", "-c", s]
        tzProc.running = true
    }
    function localOff() { return -new Date().getTimezoneOffset() }
    function relText(tz) {
        const t = times[tz]
        if (!t) return ""
        const d = (t.off - localOff()) / 60
        const when = t.day === Tr.loc.toString(new Date(), "ddd") ? "Today" : (d > 0 ? "Tomorrow" : "Yesterday")
        const h = d === 0 ? "" : (", " + (d > 0 ? "+" : "") + (Number.isInteger(d) ? d : d.toFixed(1)) + "HRS")
        return when + h
    }
    function addCity(name, tz) {
        if (cities.some(c => c.tz === tz)) { cities = cities.filter(c => c.tz !== tz) }
        else cities = cities.concat([{ name: name, tz: tz }])
        saveT.restart(); refreshTimes()
    }
    Timer { interval: 20000; repeat: true; running: ck.shown && ck.tab === "world"; onTriggered: ck.refreshTimes() }
    onShownChanged: if (shown) refreshTimes()

    function pad(n) { return (n < 10 ? "0" : "") + n }
    function addAlarm(h, m, label, repeat) {
        alarms = alarms.concat([{ id: "a" + Date.now().toString(36), h: h, m: m, label: label || "Alarm", on: true, repeat: repeat }])
        alarms.sort((x, y) => x.h * 60 + x.m - (y.h * 60 + y.m))
        save()
    }
    function setAlarm(id, patch) { alarms = alarms.map(a => a.id === id ? Object.assign({}, a, patch) : a); save() }
    function removeAlarm(id) { alarms = alarms.filter(a => a.id !== id); save() }
    function ring(title, text) {
        Quickshell.execDetached(["notify-send", "-u", "critical", "-i", "alarm-clock", title, text])
        Quickshell.execDetached(["sh", "-c", "canberra-gtk-play -i alarm-clock-elapsed 2>/dev/null || paplay /run/current-system/sw/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga 2>/dev/null || true"])
    }
    SystemClock {
        id: minClock
        precision: SystemClock.Minutes
        onDateChanged: {
            ck.nowD = minClock.date
            const h = minClock.date.getHours(), m = minClock.date.getMinutes()
            for (const a of ck.alarms)
                if (a.on && a.h === h && a.m === m) {
                    ck.ring(a.label, ck.pad(h) + ":" + ck.pad(m))
                    if (!a.repeat) ck.setAlarm(a.id, { on: false })
                }
        }
    }

    property bool swRun: false
    property double swStart: 0
    property double swAcc: 0
    property double swNow: 0
    property var laps: []
    function swElapsed() { return swAcc + (swRun ? swNow - swStart : 0) }
    function swToggle() {
        if (swRun) { swAcc += Date.now() - swStart; swRun = false }
        else { swStart = Date.now(); swNow = swStart; swRun = true }
    }
    function swReset() { if (swRun) laps = [swElapsed()].concat(laps); else { swAcc = 0; laps = [] } }
    Timer { interval: 33; repeat: true; running: ck.swRun && ck.shown; onTriggered: ck.swNow = Date.now() }
    function fmtMs(ms) {
        const t = Math.floor(ms / 10), cs = t % 100, s = Math.floor(t / 100) % 60, m = Math.floor(t / 6000)
        return pad(m) + ":" + pad(s) + "," + pad(cs)
    }

    property int tmSet: 300
    property bool tmRun: false
    property double tmEnd: 0
    property double tmLeft: 300000
    property double tmNow: 0
    function tmRemain() { return tmRun ? Math.max(0, tmEnd - tmNow) : tmLeft }
    function tmStart() { if (!tmRun) { tmNow = Date.now(); tmEnd = tmNow + tmLeft; tmRun = true } }
    function tmPause() { if (tmRun) { tmLeft = Math.max(0, tmEnd - Date.now()); tmRun = false } }
    function tmCancel() { tmRun = false; tmLeft = tmSet * 1000 }
    function tmSetSecs(s) { tmSet = Math.max(1, s); if (!tmRun) tmLeft = tmSet * 1000 }
    function tmAdd(s) { tmSet += s; if (tmRun) tmEnd += s * 1000; else tmLeft += s * 1000 }
    signal tmDone()
    Timer {
        interval: 100; repeat: true; running: ck.tmRun
        onTriggered: {
            ck.tmNow = Date.now()
            if (ck.tmNow >= ck.tmEnd) { ck.tmRun = false; ck.tmLeft = ck.tmSet * 1000; ck.ring(Tr.t("Timer"), Tr.t("Time's up")); ck.tmDone() }
        }
    }
    function fmtSecs(ms) {
        const s = Math.ceil(ms / 1000), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60
        return (h > 0 ? h + ":" + pad(m) : m) + ":" + pad(s % 60)
    }

    component Face: Item {
        id: f
        property int hh: 0
        property int mm: 0
        property bool night: false
        Rectangle { anchors.fill: parent; radius: width / 2; color: f.night ? "#1c1c1e" : "#f5f5f7"; border.width: 1; border.color: Theme.stroke }
        Repeater {
            model: 12
            delegate: Rectangle {
                required property int index
                width: 2; height: index % 3 === 0 ? 6 : 3; radius: 1
                color: f.night ? "#d1d1d6" : "#3a3a3c"
                x: f.width / 2 - 1
                y: 4
                transform: Rotation { origin.x: 1; origin.y: f.height / 2 - 4; angle: index * 30 }
            }
        }
        Rectangle {
            width: 3; height: f.height * 0.26; radius: 1.5; color: f.night ? "white" : "#1c1c1e"
            x: f.width / 2 - 1.5; y: f.height / 2 - height
            transform: Rotation { origin.x: 1.5; origin.y: f.height * 0.26; angle: (f.hh % 12) * 30 + f.mm * 0.5 }
        }
        Rectangle {
            width: 2; height: f.height * 0.38; radius: 1; color: f.night ? "white" : "#1c1c1e"
            x: f.width / 2 - 1; y: f.height / 2 - height
            transform: Rotation { origin.x: 1; origin.y: f.height * 0.38; angle: f.mm * 6 }
        }
        Rectangle { width: 6; height: 6; radius: 3; color: Theme.orange; anchors.centerIn: parent }
    }

    AppWin {
        id: win
        open: ck.shown
        title: "Clock"
        implicitWidth: 760
        implicitHeight: 600
        onCloseRequested: ck.shown = false
        TrafficLights { x: 18; y: 18; z: 5; onClose: ck.shown = false }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16; spacing: 6
            Repeater {
                model: [ { k: "world", t: "World Clock" }, { k: "alarm", t: "Alarm" }, { k: "stopwatch", t: "Stopwatch" }, { k: "timer", t: "Timer" } ]
                delegate: MacBtn {
                    required property var modelData
                    text: modelData.t; tintOn: ck.tab === modelData.k
                    onClicked: ck.tab = modelData.k
                }
            }
        }

        Item {
            visible: ck.tab === "world"
            x: 0; y: 64; width: parent.width; height: parent.height - 64
            Flickable {
                anchors.fill: parent; anchors.margins: 24
                contentHeight: grid.height + 70
                clip: true
                boundsBehavior: Theme.bounce
                Grid {
                    id: grid
                    columns: 3; spacing: 16
                    readonly property real cw: (parent.width - 32) / 3
                    Repeater {
                        model: ck.cities
                        delegate: Item {
                            id: cc
                            required property var modelData
                            readonly property var t: ck.times[modelData.tz]
                            width: grid.cw; height: 210
                            Glass { anchors.fill: parent; radius: 22 }
                            Face {
                                anchors.horizontalCenter: parent.horizontalCenter; y: 16
                                width: 110; height: 110
                                hh: cc.t ? cc.t.h : 0; mm: cc.t ? cc.t.m : 0
                                night: cc.t ? (cc.t.h < 6 || cc.t.h >= 19) : false
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter; y: 138
                                width: parent.width - 20; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                                text: cc.modelData.name; color: Theme.fg
                                font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.DemiBold
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter; y: 160
                                text: cc.t ? ck.pad(cc.t.h) + ":" + ck.pad(cc.t.m) : "…"
                                color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tTitle1; font.weight: Font.Medium; font.letterSpacing: Theme.tracking(22)
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter; y: 188
                                text: ck.relText(cc.modelData.tz); color: Theme.fg2
                                font.family: Theme.font; font.pixelSize: Theme.tSubhead
                            }
                        }
                    }
                }
            }
            MacBtn {
                anchors.right: parent.right; anchors.rightMargin: 24; anchors.bottom: parent.bottom; anchors.bottomMargin: 16
                icon: "plus"; text: ck.addingCity ? "Done" : "Edit Cities"
                tintOn: ck.addingCity
                onClicked: ck.addingCity = !ck.addingCity
            }
            Item {
                id: picker
                visible: ck.addingCity
                anchors.fill: parent; anchors.margins: 24; anchors.bottomMargin: 60
                Glass { anchors.fill: parent; radius: 22 }
                Flow {
                    anchors.fill: parent; anchors.margins: 16; spacing: 8
                    Repeater {
                        model: ck.presets
                        delegate: MacBtn {
                            required property var modelData
                            text: modelData[0]; fontSize: 12; implicitHeight: 28
                            tintOn: ck.cities.some(c => c.tz === modelData[1])
                            onClicked: ck.addCity(modelData[0], modelData[1])
                        }
                    }
                }
            }
        }

        Item {
            visible: ck.tab === "alarm"
            x: 0; y: 64; width: parent.width; height: parent.height - 64
            property int nh: 7
            property int nm: 0
            id: alarmTab
            ListView {
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: 24; height: parent.height - 150
                clip: true; spacing: 8
                boundsBehavior: Theme.bounce
                model: ck.alarms
                delegate: Item {
                    id: ar
                    required property var modelData
                    width: ListView.view.width; height: 78
                    Glass { anchors.fill: parent; radius: 20 }
                    Text {
                        x: 22; anchors.verticalCenter: parent.verticalCenter
                        text: ck.pad(ar.modelData.h) + ":" + ck.pad(ar.modelData.m)
                        color: ar.modelData.on ? Theme.fg : Theme.fg2
                        font.family: Theme.font; font.pixelSize: 38; font.letterSpacing: Theme.tracking(38); font.weight: Font.Light
                    }
                    Text {
                        x: 150; anchors.verticalCenter: parent.verticalCenter
                        text: ar.modelData.label + (ar.modelData.repeat ? ", Every day" : "")
                        color: ar.modelData.on ? Theme.fg : Theme.fg2
                        font.family: Theme.font; font.pixelSize: 14
                    }
                    MacBtn {
                        anchors.right: tg.left; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                        text: "Delete"; fontSize: 12; implicitHeight: 26
                        onClicked: ck.removeAlarm(ar.modelData.id)
                    }
                    Item {
                        id: tg
                        anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter
                        width: 52; height: 30
                        Rectangle { anchors.fill: parent; radius: 15; color: ar.modelData.on ? Theme.green : Theme.off; Behavior on color { ColorAnimation { duration: 180 } } }
                        Rectangle {
                            y: 2; width: 26; height: 26; radius: 13; color: "white"
                            x: ar.modelData.on ? tg.width - 28 : 2
                            Behavior on x { NumberAnimation { duration: 200; easing.type: Theme.ease(Easing.OutBack) } }
                        }
                        MouseArea { anchors.fill: parent; onClicked: ck.setAlarm(ar.modelData.id, { on: !ar.modelData.on }) }
                    }
                }
                Text { visible: ck.alarms.length === 0; anchors.centerIn: parent; text: "No Alarms"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: 14 }
            }
            Item {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.margins: 24; height: 110
                Glass { anchors.fill: parent; radius: 22 }
                Row {
                    x: 20; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                    MacBtn { text: "−"; onClicked: alarmTab.nh = (alarmTab.nh + 23) % 24 }
                    Text { width: 54; horizontalAlignment: Text.AlignHCenter; anchors.verticalCenter: parent.verticalCenter; text: ck.pad(alarmTab.nh); color: Theme.fg; font.family: Theme.font; font.pixelSize: 40; font.letterSpacing: Theme.tracking(40); font.weight: Font.Light }
                    MacBtn { text: "+"; onClicked: alarmTab.nh = (alarmTab.nh + 1) % 24 }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: ":"; color: Theme.fg; font.pixelSize: 36; font.letterSpacing: Theme.tracking(36) }
                    MacBtn { text: "−"; onClicked: alarmTab.nm = (alarmTab.nm + 55) % 60 }
                    Text { width: 54; horizontalAlignment: Text.AlignHCenter; anchors.verticalCenter: parent.verticalCenter; text: ck.pad(alarmTab.nm); color: Theme.fg; font.family: Theme.font; font.pixelSize: 40; font.letterSpacing: Theme.tracking(40); font.weight: Font.Light }
                    MacBtn { text: "+"; onClicked: alarmTab.nm = (alarmTab.nm + 5) % 60 }
                }
                MacField { id: alLabel; x: 380; y: 14; width: 200; placeholder: "Label"; fontSize: 12 }
                MacBtn { id: alRep; x: 380; y: 60; text: "Every day"; fontSize: 12; implicitHeight: 28; tintOn: false; onClicked: tintOn = !tintOn }
                MacBtn {
                    anchors.right: parent.right; anchors.rightMargin: 20; anchors.verticalCenter: parent.verticalCenter
                    icon: "plus"; text: "Add Alarm"; tintOn: true
                    onClicked: { ck.addAlarm(alarmTab.nh, alarmTab.nm, alLabel.text.trim(), alRep.tintOn); alLabel.text = "" }
                }
            }
        }

        Item {
            visible: ck.tab === "stopwatch"
            x: 0; y: 64; width: parent.width; height: parent.height - 64
            Text {
                anchors.horizontalCenter: parent.horizontalCenter; y: 20
                text: { ck.swNow; return ck.fmtMs(ck.swElapsed()) }
                color: Theme.fg; font.family: Theme.font; font.pixelSize: 84; font.letterSpacing: Theme.tracking(84); font.weight: Font.Thin
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; y: 140; spacing: 16
                MacBtn { width: 110; height: 44; text: ck.swRun ? "Lap" : "Reset"; fontSize: 15; onClicked: ck.swReset() }
                MacBtn { width: 110; height: 44; text: ck.swRun ? "Stop" : "Start"; fontSize: 15; tintOn: true; tintColor: ck.swRun ? Theme.red : Theme.green; onClicked: ck.swToggle() }
            }
            ListView {
                x: 90; y: 210; width: parent.width - 180; height: parent.height - 230
                clip: true
                model: ck.laps
                delegate: Item {
                    required property int index
                    required property var modelData
                    width: ListView.view.width; height: 36
                    Rectangle { y: parent.height - 1; width: parent.width; height: 1; color: Theme.stroke }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Lap " + (ck.laps.length - index); color: Theme.fg2; font.family: Theme.font; font.pixelSize: 14 }
                    Text {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: ck.fmtMs(index + 1 < ck.laps.length ? modelData - ck.laps[index + 1] : modelData)
                        color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tTitle3
                    }
                }
            }
        }

        Item {
            visible: ck.tab === "timer"
            x: 0; y: 64; width: parent.width; height: parent.height - 64
            Canvas {
                id: ring
                anchors.horizontalCenter: parent.horizontalCenter; y: 10
                width: 300; height: 300
                property real frac: ck.tmSet > 0 ? ck.tmRemain() / (ck.tmSet * 1000) : 0
                onFracChanged: requestPaint()
                Connections { target: Theme; function onDarkChanged() { ring.requestPaint() } }
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    c.lineWidth = 10; c.lineCap = "round"
                    c.strokeStyle = Theme.dark ? "#3a3a3c" : "#d1d1d6"
                    c.beginPath(); c.arc(150, 150, 135, 0, Math.PI * 2); c.stroke()
                    if (frac > 0.002) {
                        c.strokeStyle = Theme.orange
                        c.beginPath(); c.arc(150, 150, 135, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.min(1, frac)); c.stroke()
                    }
                }
                Text {
                    anchors.centerIn: parent
                    text: { ck.tmNow; return ck.fmtSecs(ck.tmRemain()) }
                    color: Theme.fg; font.family: Theme.font; font.pixelSize: 56; font.letterSpacing: Theme.tracking(56); font.weight: Font.Light
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; y: 326; spacing: 8
                visible: !ck.tmRun
                MacBtn { text: "−1 min"; onClicked: ck.tmSetSecs(ck.tmSet - 60) }
                Repeater {
                    model: [60, 180, 300, 600, 900]
                    delegate: MacBtn { required property int modelData; text: (modelData / 60) + " min"; tintOn: ck.tmSet === modelData; onClicked: ck.tmSetSecs(modelData) }
                }
                MacBtn { text: "+1 min"; onClicked: ck.tmSetSecs(ck.tmSet + 60) }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; y: 384; spacing: 16
                MacBtn { width: 110; height: 44; text: "Cancel"; fontSize: 15; onClicked: ck.tmCancel() }
                MacBtn {
                    width: 110; height: 44; fontSize: 15; tintOn: true
                    text: ck.tmRun ? "Pause" : "Start"; tintColor: ck.tmRun ? Theme.orange : Theme.green
                    onClicked: ck.tmRun ? ck.tmPause() : ck.tmStart()
                }
            }
        }
    }
}
