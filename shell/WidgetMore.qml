import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth

Item {
    id: m
    property var w: null
    property string kind: ""
    property bool demo: false
    readonly property bool wide: width > 250
    readonly property date now: w ? w.clock.date : new Date()

    readonly property color fg: Theme.glassFg
    readonly property color fg2: Theme.glassFg2
    readonly property color faint: Qt.rgba(1, 1, 1, 0.20)

    function clockText(d) { return Tr.loc.toString(d, !w || w.h24 ? "HH:mm" : "h:mm AP") }
    function dur(sec) {
        const h = Math.floor(sec / 3600), mi = Math.floor((sec % 3600) / 60)
        return h > 0 ? h + Tr.tc("wdg", "h") + " " + mi + Tr.tc("wdg", "m") : mi + Tr.tc("wdg", "m")
    }
    function bytes(b) {
        const u = ["B", "KB", "MB", "GB", "TB"]
        let i = 0
        while (b >= 1000 && i < 4) { b /= 1000; i++ }
        return Number(b).toLocaleString(Tr.loc, "f", b >= 100 || i < 2 ? 0 : 1) + " " + u[i]
    }

    Loader {
        anchors.fill: parent
        sourceComponent: ({ battery: batC, world: worldC, screentime: scrC, sun: sunC, moon: moonC,
                            upnext: nextC, storage: stoC, network: netC, year: yearC })[m.kind] || null
    }

    component T: Text {
        color: m.fg
        font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
    }
    component Head: Text {
        color: m.fg2
        font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
    }
    component Ring: Item {
        id: rg
        property real frac: 0
        property color ink: Theme.green
        property real line: 6
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: m.faint; strokeWidth: rg.line; fillColor: "transparent"
                PathAngleArc { centerX: rg.width / 2; centerY: rg.height / 2; radiusX: (rg.width - rg.line) / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: rg.frac > 0.004 ? rg.ink : "transparent"; strokeWidth: rg.line; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: rg.width / 2; centerY: rg.height / 2; radiusX: (rg.width - rg.line) / 2; radiusY: radiusX; startAngle: -90; sweepAngle: 360 * Math.min(1, rg.frac) }
            }
        }
    }

    Component {
        id: batC
        Item {
            id: bt
            function iconOf(d) {
                const i = (d.icon || "") + " " + (d.deviceName || d.name || "")
                return /airpods|buds|earbud/i.test(i) ? "earbuds" : /audio|head/i.test(i) ? "headphones" : /mouse/i.test(i) ? "mouse"
                     : /keyboard/i.test(i) ? "keyboard" : /phone/i.test(i) ? "phone" : /gaming|gamepad|controller/i.test(i) ? "gamepad" : "bluetooth"
            }
            readonly property var list: {
                if (m.demo) return [{ n: Tr.t("Computer"), v: 0.82, i: "computer", c: true }, { n: Tr.t("Headphones"), v: 0.64, i: "headphones" },
                                    { n: Tr.t("Mouse"), v: 0.47, i: "mouse" }, { n: Tr.t("Keyboard"), v: 0.16, i: "keyboard" }]
                const o = []
                if (m.w.bat >= 0) o.push({ n: Tr.t("Computer"), v: m.w.bat / 100, i: "computer", c: m.w.batPlugged })
                for (const d of Bluetooth.devices.values)
                    if (d.connected && d.batteryAvailable) o.push({ n: d.name || d.deviceName, v: d.battery, i: iconOf(d), c: false })
                return o.slice(0, 4)
            }
            readonly property int slots: m.wide ? 4 : (list.length <= 1 ? 1 : 4)
            T { anchors.centerIn: parent; visible: bt.list.length === 0; text: Tr.t("No Batteries"); color: m.fg2 }
            Repeater {
                model: bt.list.length > 0 ? bt.slots : 0
                delegate: Item {
                    id: cell
                    required property int index
                    readonly property var d: bt.list[index] || null
                    readonly property real dia: m.wide ? 62 : bt.slots === 1 ? 92 : 58
                    width: m.wide ? 76 : dia; height: m.wide ? 118 : dia
                    x: m.wide ? 16 + index * 76 : bt.slots === 1 ? (bt.width - dia) / 2 : 17 + (index % 2) * 68
                    y: m.wide ? 22 : bt.slots === 1 ? 18 : 17 + Math.floor(index / 2) * 68
                    Ring {
                        x: (cell.width - width) / 2
                        width: cell.dia; height: cell.dia
                        frac: cell.d ? cell.d.v : 0
                        ink: cell.d && cell.d.v <= 0.2 && !cell.d.c ? Theme.red : Theme.green
                        Icon { anchors.centerIn: parent; visible: cell.d !== null; name: cell.d ? cell.d.i : ""; size: cell.dia * 0.40; color: m.fg; reactive: false }
                        Rectangle {
                            visible: cell.d !== null && cell.d.c === true
                            anchors.horizontalCenter: parent.horizontalCenter; y: -5
                            width: 16; height: 16; radius: 8; color: Theme.green
                            Icon { anchors.centerIn: parent; name: "bolt"; size: 10; color: "white"; reactive: false }
                        }
                    }
                    T {
                        visible: m.wide && cell.d !== null
                        anchors.horizontalCenter: parent.horizontalCenter; y: 72
                        text: cell.d ? Math.round(cell.d.v * 100) + "%" : ""
                        font.pixelSize: 17; font.weight: Font.DemiBold
                    }
                    T {
                        visible: m.wide && cell.d !== null
                        width: 72; x: 2; y: 95
                        horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        text: cell.d ? cell.d.n : ""; color: m.fg2; font.pixelSize: Theme.tSubhead
                    }
                }
            }
            T {
                visible: !m.wide && bt.slots === 1 && bt.list.length > 0
                anchors.horizontalCenter: parent.horizontalCenter; y: 120
                text: bt.list.length > 0 ? Math.round(bt.list[0].v * 100) + "%" : ""
                font.pixelSize: 20; font.weight: Font.DemiBold
            }
        }
    }

    Component {
        id: worldC
        Item {
            id: wo
            readonly property var offs: [0, -300, 540, 660]
            Repeater {
                model: m.w ? m.w.zones.slice(0, 4) : []
                delegate: Item {
                    id: z
                    required property var modelData
                    required property int index
                    readonly property real off: m.demo && m.w.zoneOffs.length === 0 ? wo.offs[index] : modelData.off
                    readonly property real mins: { const u = m.now.getTime() / 60000 + off; return ((u % 1440) + 1440) % 1440 }
                    readonly property bool day: mins >= 360 && mins < 1080
                    readonly property int diff: Math.round((off + m.now.getTimezoneOffset()) / 30) / 2
                    readonly property real dia: m.wide ? 66 : 58
                    readonly property color ink: day ? "#1c1c1e" : "white"
                    width: m.wide ? 76 : dia; height: m.wide ? 118 : dia
                    x: m.wide ? 16 + index * 76 : 17 + (index % 2) * 68
                    y: m.wide ? 20 : 17 + Math.floor(index / 2) * 68
                    Rectangle {
                        id: dial
                        x: (z.width - width) / 2
                        width: z.dia; height: z.dia; radius: width / 2
                        color: z.day ? Qt.rgba(1, 1, 1, 0.90) : Qt.rgba(0.07, 0.07, 0.09, 0.72)
                        border.width: z.day ? 0 : 1; border.color: Qt.rgba(1, 1, 1, 0.22)
                        Repeater {
                            model: 12
                            delegate: Rectangle {
                                required property int index
                                readonly property real a: index * Math.PI / 6
                                width: index % 3 === 0 ? 3.4 : 2; height: width; radius: width / 2
                                x: dial.width / 2 + Math.sin(a) * dial.width * 0.41 - width / 2
                                y: dial.height / 2 - Math.cos(a) * dial.height * 0.41 - height / 2
                                color: z.ink; opacity: index % 3 === 0 ? 0.9 : 0.45
                            }
                        }
                        Rectangle {
                            width: 3.6; height: dial.height * 0.24; radius: 1.8; color: z.ink; antialiasing: true
                            x: dial.width / 2 - width / 2; y: dial.height / 2 - height
                            transformOrigin: Item.Bottom; rotation: z.mins / 2
                        }
                        Rectangle {
                            width: 2.4; height: dial.height * 0.35; radius: 1.2; color: z.ink; antialiasing: true
                            x: dial.width / 2 - width / 2; y: dial.height / 2 - height
                            transformOrigin: Item.Bottom; rotation: (z.mins % 60) * 6
                        }
                        Rectangle { anchors.centerIn: parent; width: 5; height: 5; radius: 2.5; color: Theme.orange }
                    }
                    T {
                        visible: m.wide
                        width: 74; x: 1; y: 76
                        horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        text: z.modelData.city; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold
                    }
                    T {
                        visible: m.wide
                        anchors.horizontalCenter: parent.horizontalCenter; y: 93
                        text: z.diff === 0 ? Tr.t("Today") : (z.diff > 0 ? "+" : "−") + Math.abs(z.diff).toLocaleString(Tr.loc, "f", Number.isInteger(z.diff) ? 0 : 1) + " " + Tr.tc("wdg", "h")
                        color: m.fg2; font.pixelSize: Theme.tSubhead
                    }
                }
            }
        }
    }

    Component {
        id: scrC
        Item {
            id: sc
            readonly property var hours: {
                if (m.demo) return [0, 0, 0, 0, 0, 0, 0, 600, 1500, 2700, 3100, 2200, 900, 2600, 3300, 2900, 1700, 800, 1900, 1200, 0, 0, 0, 0]
                ScreenTime.rev
                return (ScreenTime.today.hours || []).slice()
            }
            readonly property real total: hours.reduce((a, b) => a + b, 0)
            readonly property real peak: Math.max(900, Math.max.apply(null, hours.concat([0])))
            readonly property var apps: {
                if (m.demo) return [{ n: Tr.t("Browser"), i: Theme.appIcon("lazure-browser"), s: 9240 }, { n: Tr.t("Photos"), i: Theme.appIcon("lazure-photos"), s: 4860 }, { n: Tr.t("Notes"), i: Theme.appIcon("lazure-notes"), s: 2580 }]
                ScreenTime.rev
                const a = ScreenTime.today.apps || {}
                return Object.keys(a).sort((x, y) => a[y] - a[x]).slice(0, 3).map(k => ({ n: ScreenTime.nameOf(k), i: ScreenTime.iconOf(k), s: a[k] }))
            }
            Head { x: 16; y: 13; text: Tr.t("Screen Time") }
            T { x: 16; y: 29; text: m.dur(sc.total); font.pixelSize: 25; font.letterSpacing: Theme.tracking(25); font.weight: Font.DemiBold }
            Item {
                id: chart
                x: 16; y: 72; width: 128; height: 56
                Rectangle { y: parent.height; width: parent.width; height: 1; color: m.faint }
                Repeater {
                    model: 24
                    delegate: Rectangle {
                        required property int index
                        readonly property real v: sc.hours[index] || 0
                        x: index * 128 / 24 + 0.7; width: 128 / 24 - 1.4; radius: Math.min(1.8, height / 2)
                        height: v > 0 ? Math.max(3, v / sc.peak * 54) : 0
                        y: chart.height - height
                        color: index === m.now.getHours() && !m.demo ? "white" : Theme.blue
                    }
                }
                Repeater {
                    model: [0, 6, 12, 18]
                    delegate: T { required property int modelData; x: modelData * 128 / 24; y: 60; text: modelData; color: m.fg2; font.pixelSize: Theme.tCaption }
                }
            }
            Rectangle { visible: m.wide; x: 163; y: 18; width: 1; height: parent.height - 36; color: m.faint }
            T { visible: m.wide && sc.apps.length === 0; x: 180; y: 70; text: Tr.t("No Data Yet"); color: m.fg2 }
            Repeater {
                model: m.wide ? sc.apps : []
                delegate: Item {
                    required property var modelData
                    required property int index
                    x: 178; y: 17 + index * 43; width: 142; height: 40
                    Image { y: 5; width: 28; height: 28; source: parent.modelData.i; sourceSize: Qt.size(56, 56) }
                    T { x: 37; y: 3; width: 105; elide: Text.ElideRight; text: parent.modelData.n; font.weight: Font.DemiBold }
                    T { x: 37; y: 19; text: m.dur(parent.modelData.s); color: m.fg2; font.pixelSize: Theme.tSubhead }
                }
            }
        }
    }

    function sunTimes(day, lat, lon, offMin) {
        const r = Math.PI / 180
        const n = Math.round((Date.UTC(day.getFullYear(), day.getMonth(), day.getDate()) - Date.UTC(2000, 0, 1)) / 86400000)
        const J = n - lon / 360 + 0.0008
        const M = (357.5291 + 0.98560028 * J) % 360
        const C = 1.9148 * Math.sin(M * r) + 0.02 * Math.sin(2 * M * r) + 0.0003 * Math.sin(3 * M * r)
        const L = (M + C + 282.9372) % 360
        const noon = J + 0.0053 * Math.sin(M * r) - 0.0069 * Math.sin(2 * L * r)
        const dec = Math.asin(Math.sin(L * r) * Math.sin(23.4397 * r))
        const ch = (Math.sin(-0.833 * r) - Math.sin(lat * r) * Math.sin(dec)) / (Math.cos(lat * r) * Math.cos(dec))
        const half = ch >= 1 ? 0 : ch <= -1 ? 720 : Math.acos(ch) / r * 4
        const mid = (noon - n + 0.5) * 1440 + offMin
        return { rise: mid - half, set: mid + half, noon: mid, half: half, lat: lat * r, dec: dec }
    }
    Component {
        id: sunC
        Item {
            id: su
            readonly property var place: m.w ? m.w.wxPlace : { name: "Budapest", lat: 47.4979, lon: 19.0402 }
            readonly property real off: m.w && m.w.wxData && m.w.wxData.utc_offset_seconds !== undefined ? m.w.wxData.utc_offset_seconds / 60 : -m.now.getTimezoneOffset()
            readonly property real mins: { const u = m.now.getTime() / 60000 + off; return ((u % 1440) + 1440) % 1440 }
            readonly property var s: m.sunTimes(new Date(m.now.getFullYear(), m.now.getMonth(), m.now.getDate()), place.lat, place.lon, off)
            readonly property bool up: mins >= s.rise && mins < s.set
            readonly property real nextAt: mins < s.rise ? s.rise : up ? s.set : s.rise
            function hm(v) { const d = new Date(2000, 0, 1); d.setMinutes(Math.round(((v % 1440) + 1440) % 1440)); return m.clockText(d) }

            Row {
                x: 16; y: 13; spacing: 5
                Icon { anchors.verticalCenter: parent.verticalCenter; name: su.up ? "sunLow" : "sunHigh"; size: 13; color: m.fg2; reactive: false }
                Head { text: Tr.t(su.up ? "Sunset" : "Sunrise") }
            }
            T { x: 16; y: 29; text: su.hm(su.nextAt); font.pixelSize: m.wide ? 34 : 28; font.letterSpacing: Theme.tracking(30); font.weight: Font.Light }
            Item {
                id: sky
                readonly property real pw: m.wide ? 304 : 128
                readonly property real amp: 26
                x: 16; y: 72; width: pw; height: 56
                readonly property real hy: Math.max(0, Math.min(height, height / 2 + amp * Math.tan(su.s.lat) * Math.tan(su.s.dec)))
                function py(t) { return height / 2 - amp * Math.cos((t - su.s.noon) / 720 * Math.PI) }
                function poly(from, to) {
                    const o = []
                    for (let i = 0; i <= 48; i++) { const t = from + (to - from) * i / 48; o.push(Qt.point(t / 1440 * pw, py(t))) }
                    return o
                }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath { strokeColor: Qt.rgba(1, 1, 1, 0.30); strokeWidth: 3; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                        PathPolyline { path: sky.poly(0, 1440) } }
                    ShapePath { strokeColor: su.s.half > 0 ? Theme.yellow : "transparent"; strokeWidth: 3; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                        PathPolyline { path: sky.poly(Math.max(0, su.s.rise), Math.min(1440, su.s.set)) } }
                }
                Rectangle { y: sky.hy; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.45) }
                Rectangle {
                    x: su.mins / 1440 * sky.pw - width / 2; y: sky.py(su.mins) - height / 2
                    width: 24; height: 24; radius: 12; color: su.up ? Qt.rgba(1, 0.84, 0.1, 0.35) : "transparent"
                    Rectangle { anchors.centerIn: parent; width: 13; height: 13; radius: 6.5; color: su.up ? "#fff3b0" : "#dfe6f5"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.18) }
                }
            }
            T { visible: !m.wide; x: 16; y: 135; width: parent.width - 32; elide: Text.ElideRight; font.pixelSize: Theme.tSubhead; color: m.fg2
                text: Tr.t(su.up ? "Sunrise" : "Sunset") + " " + su.hm(su.up ? su.s.rise : su.s.set) }
            Column {
                visible: m.wide
                x: 170; y: 14; width: 150
                spacing: 2
                T { width: 150; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; text: su.place.name; font.weight: Font.DemiBold }
                T { width: 150; horizontalAlignment: Text.AlignRight; color: m.fg2; font.pixelSize: Theme.tSubhead; text: Tr.t("Daylight") + " " + m.dur(su.s.half * 120) }
            }
            T { visible: m.wide; x: 16; y: 135; color: m.fg2; font.pixelSize: Theme.tSubhead; text: "↑ " + su.hm(su.s.rise) }
            T { visible: m.wide; x: 16; y: 135; width: 304; horizontalAlignment: Text.AlignRight; color: m.fg2; font.pixelSize: Theme.tSubhead; text: "↓ " + su.hm(su.s.set) }
        }
    }

    readonly property real synodic: 29.530588853
    function moonAge(ms) {
        const d = ms / 86400000 + 2440587.5 - 2451545.0, r = Math.PI / 180
        const D = (297.8502 + 12.19074912 * d) * r, M = (357.5291 + 0.98560028 * d) * r, A = (134.9634 + 13.06499295 * d) * r, F = (93.2721 + 13.22935024 * d) * r
        const l = 6.289 * Math.sin(A) + 1.274 * Math.sin(2 * D - A) + 0.658 * Math.sin(2 * D) - 0.186 * Math.sin(M) - 0.114 * Math.sin(2 * F) + 0.214 * Math.sin(2 * A) - 1.915 * Math.sin(M) - 0.020 * Math.sin(2 * M)
        const e = ((D / r + l) % 360 + 360) % 360
        return e / 360 * synodic
    }
    function moonNext(ms, target) {
        let t = ms + (((target * synodic - moonAge(ms)) % synodic) + synodic) % synodic * 86400000
        for (let i = 0; i < 4; i++) {
            let e = target * synodic - moonAge(t)
            if (e > synodic / 2) e -= synodic; if (e < -synodic / 2) e += synodic
            t += e * 86400000
        }
        return t
    }
    Component {
        id: moonC
        Item {
            id: mo
            readonly property real age: m.moonAge(m.now.getTime())
            readonly property real ph: age / m.synodic
            readonly property real lit: (1 - Math.cos(ph * 2 * Math.PI)) / 2
            readonly property string label: ph < 0.02 || ph > 0.98 ? "New Moon" : ph < 0.23 ? "Waxing Crescent" : ph < 0.27 ? "First Quarter" : ph < 0.48 ? "Waxing Gibbous"
                                          : ph < 0.52 ? "Full Moon" : ph < 0.73 ? "Waning Gibbous" : ph < 0.77 ? "Last Quarter" : "Waning Crescent"
            function dt(t) { return Tr.loc.toString(new Date(m.moonNext(m.now.getTime(), t)), Tr.lang.indexOf("hu") === 0 ? "MMM d." : "d MMM") }
            Canvas {
                id: disc
                readonly property real dia: m.wide ? 116 : 88
                x: m.wide ? 20 : (parent.width - width) / 2; y: m.wide ? 22 : 15
                width: dia; height: dia
                renderStrategy: Canvas.Cooperative
                property real ph: mo.ph
                onPhChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d"), R = width / 2
                    c.reset()
                    c.translate(R, R)
                    c.beginPath(); c.arc(0, 0, R - 1, 0, Math.PI * 2); c.fillStyle = "rgba(10,12,20,0.55)"; c.fill()
                    const wax = ph < 0.5, k = Math.cos(ph * 2 * Math.PI), q = R - 1
                    c.beginPath()
                    for (let i = 0; i <= 40; i++) { const a = -Math.PI / 2 + Math.PI * i / 40, x = Math.cos(a) * q * (wax ? 1 : -1); if (i === 0) c.moveTo(x, Math.sin(a) * q); else c.lineTo(x, Math.sin(a) * q) }
                    for (let i = 40; i >= 0; i--) { const a = -Math.PI / 2 + Math.PI * i / 40; c.lineTo(Math.cos(a) * q * k * (wax ? 1 : -1), Math.sin(a) * q) }
                    c.closePath()
                    c.save(); c.clip()
                    const g = c.createRadialGradient(-R * 0.25, -R * 0.3, R * 0.1, 0, 0, R * 1.1)
                    g.addColorStop(0, "#ffffff"); g.addColorStop(0.7, "#e6e8ee"); g.addColorStop(1, "#b9bdc9")
                    c.fillStyle = g; c.fillRect(-R, -R, 2 * R, 2 * R)
                    for (const s of [[-0.34, -0.36, 0.27], [0.12, -0.40, 0.19], [0.36, -0.20, 0.20], [-0.50, 0.02, 0.24], [0.52, 0.06, 0.13], [-0.18, 0.34, 0.17], [0.20, -0.02, 0.13]]) {
                        const x = s[0] * R, y = s[1] * R, q2 = s[2] * R * 1.35, f = c.createRadialGradient(x, y, 0, x, y, q2)
                        f.addColorStop(0, "rgba(116,124,144,0.50)"); f.addColorStop(0.55, "rgba(116,124,144,0.34)"); f.addColorStop(1, "rgba(116,124,144,0)")
                        c.fillStyle = f; c.beginPath(); c.arc(x, y, q2, 0, Math.PI * 2); c.fill()
                    }
                    c.fillStyle = "rgba(255,255,255,0.55)"
                    c.beginPath(); c.arc(-0.04 * R, 0.70 * R, 0.06 * R, 0, Math.PI * 2); c.fill()
                    c.restore()
                }
            }
            T { visible: !m.wide; y: 109; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Tr.t(mo.label); font.weight: Font.DemiBold }
            T { visible: !m.wide; y: 126; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Math.round(mo.lit * 100) + "%"; color: m.fg2; font.pixelSize: Theme.tSubhead }
            Column {
                visible: m.wide
                x: 156; y: 20; width: 164
                spacing: 1
                T { width: 164; elide: Text.ElideRight; text: Tr.t(mo.label); font.pixelSize: 17; font.weight: Font.DemiBold }
                T { text: Tr.t("%1 illuminated").arg(Math.round(mo.lit * 100) + "%"); color: m.fg2 }
            }
            Rectangle { visible: m.wide; x: 156; y: 74; width: 164; height: 1; color: m.faint }
            Repeater {
                model: m.wide ? [["Full Moon", 0.5], ["New Moon", 0]] : []
                delegate: Item {
                    required property var modelData
                    required property int index
                    x: 156; y: 86 + index * 27; width: 164; height: 20
                    Rectangle { y: 2; width: 14; height: 14; radius: 7; color: parent.index === 0 ? "#f2f3f7" : Qt.rgba(0.04, 0.05, 0.08, 0.6); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.45) }
                    T { x: 22; text: Tr.t(parent.modelData[0]) }
                    T { width: 164; horizontalAlignment: Text.AlignRight; text: mo.dt(parent.modelData[1]); color: m.fg2 }
                }
            }
        }
    }

    Component {
        id: nextC
        Item {
            id: nx
            readonly property var list: {
                const t0 = m.now, day = i => new Date(t0.getFullYear(), t0.getMonth(), t0.getDate() + i)
                if (m.demo) return [{ day: 0, d: day(0), title: Tr.t("Team Meeting"), color: Theme.blue, allDay: false, s: day(0).getTime() + 14 * 3600000, e: day(0).getTime() + 15 * 3600000 },
                                    { day: 1, d: day(1), title: Tr.t("Dinner"), color: Theme.orange, allDay: false, s: day(1).getTime() + 19 * 3600000, e: day(1).getTime() + 21 * 3600000 },
                                    { day: 3, d: day(3), title: Tr.t("Birthday"), color: Theme.pink, allDay: true, s: day(3).getTime(), e: 0 }]
                m.w.calEvents; m.w.calCals
                const o = []
                for (let i = 0; i < 14 && o.length < 3; i++)
                    for (const e of m.w.eventsOn(day(i))) {
                        if (o.length >= 3) break
                        if (i === 0 && !e.allDay && e.e < t0.getTime()) continue
                        if (i > 0 && !e.allDay && e.s < day(i).getTime()) continue
                        o.push(Object.assign({ day: i, d: day(i) }, e))
                    }
                return o
            }
            function when(e) { return e.day === 0 ? Tr.t("Today") : e.day === 1 ? Tr.t("Tomorrow") : Tr.loc.toString(e.d, "dddd") }
            function time(e) { return e.allDay ? Tr.t("All day") : m.clockText(new Date(e.s)) + (e.e > e.s ? " – " + m.clockText(new Date(e.e)) : "") }
            Head { x: 16; y: 13; text: Tr.t("Up Next") }
            T { visible: nx.list.length === 0; x: 16; y: 62; width: parent.width - 32; wrapMode: Text.WordWrap; text: Tr.t("No Upcoming Events"); font.pixelSize: 15; color: m.fg2 }
            Item {
                visible: !m.wide && nx.list.length > 0
                anchors.fill: parent
                readonly property var e: nx.list[0] || null
                Rectangle { x: 16; y: 42; width: 4; height: 100; radius: 2; color: parent.e ? parent.e.color : "transparent" }
                T { x: 28; y: 41; width: 118; elide: Text.ElideRight; text: parent.e ? nx.when(parent.e) : ""; font.weight: Font.DemiBold; color: m.fg2 }
                T { x: 28; y: 59; width: 118; height: 60; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; text: parent.e ? parent.e.title : ""; font.pixelSize: 16; font.weight: Font.DemiBold }
                T { x: 28; y: 126; width: 118; elide: Text.ElideRight; text: parent.e ? nx.time(parent.e) : ""; color: m.fg2 }
            }
            Repeater {
                model: m.wide ? nx.list : []
                delegate: Item {
                    required property var modelData
                    required property int index
                    x: 16; y: 37 + index * 38; width: 304; height: 34
                    Rectangle { width: 4; height: 32; radius: 2; color: parent.modelData.color }
                    T { x: 14; width: 180; elide: Text.ElideRight; text: parent.modelData.title; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold }
                    T { x: 14; y: 17; width: 180; elide: Text.ElideRight; text: nx.time(parent.modelData); color: m.fg2; font.pixelSize: Theme.tSubhead }
                    T { width: 304; horizontalAlignment: Text.AlignRight; text: nx.when(parent.modelData); color: m.fg2 }
                }
            }
        }
    }

    Component {
        id: stoC
        Item {
            id: st
            property var vols: m.demo ? [{ n: Tr.t("System"), size: 512e9, free: 184e9 }, { n: Tr.t("Home"), size: 1000e9, free: 612e9 }] : []
            readonly property real size: vols.reduce((a, v) => a + v.size, 0)
            readonly property real free: vols.reduce((a, v) => a + v.free, 0)
            readonly property real used: size > 0 ? 1 - free / size : 0
            function ink(u) { return u > 0.92 ? Theme.red : u > 0.8 ? Theme.orange : Theme.blue }
            Process {
                id: df
                command: ["sh", "-c", 'df -B1 --output=source,size,avail / "$HOME" | tail -n +2']
                stdout: StdioCollector {
                    onStreamFinished: {
                        const o = [], seen = {}
                        for (const l of text.trim().split("\n")) {
                            const p = l.trim().split(/\s+/)
                            if (p.length < 3 || seen[p[0]] || !(Number(p[1]) > 0)) continue
                            seen[p[0]] = true
                            o.push({ n: Tr.t(o.length === 0 ? "System" : "Home"), size: Number(p[1]), free: Number(p[2]) })
                        }
                        st.vols = o
                    }
                }
            }
            Timer { interval: 300000; repeat: true; triggeredOnStart: true; running: !m.demo && m.visible; onTriggered: if (!df.running) df.running = true }

            Ring {
                x: m.wide ? 20 : 34; y: m.wide ? 24 : 16
                width: m.wide ? 112 : 92; height: width; line: m.wide ? 11 : 9
                frac: st.used; ink: st.ink(st.used)
                Column {
                    anchors.centerIn: parent
                    T { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(st.used * 100) + "%"; font.pixelSize: m.wide ? 24 : 21; font.weight: Font.DemiBold }
                    T { visible: m.wide; anchors.horizontalCenter: parent.horizontalCenter; text: Tr.t("Used"); color: m.fg2; font.pixelSize: Theme.tSubhead }
                }
            }
            T { visible: !m.wide; y: 116; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Tr.t("Storage"); font.weight: Font.DemiBold }
            T { visible: !m.wide; y: 132; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Tr.t("%1 free").arg(m.bytes(st.free)); color: m.fg2; font.pixelSize: Theme.tSubhead }
            Head { visible: m.wide; x: 156; y: 20; text: Tr.t("Storage") }
            Repeater {
                model: m.wide ? st.vols : []
                delegate: Item {
                    id: vol
                    required property var modelData
                    required property int index
                    readonly property real u: 1 - modelData.free / modelData.size
                    x: 156; y: 46 + index * 48; width: 164; height: 42
                    T { text: vol.modelData.n; font.weight: Font.DemiBold }
                    T { width: 164; horizontalAlignment: Text.AlignRight; text: Tr.t("%1 free").arg(m.bytes(vol.modelData.free)); color: m.fg2; font.pixelSize: Theme.tSubhead }
                    Rectangle {
                        y: 22; width: 164; height: 7; radius: 3.5; color: m.faint
                        Rectangle { width: Math.max(7, 164 * vol.u); height: 7; radius: 3.5; color: st.ink(vol.u) }
                    }
                }
            }
        }
    }

    Component {
        id: netC
        Item {
            id: ne
            property var last: null
            property var rx: m.demo ? [0.2, 0.3, 0.8, 1.6, 2.4, 2.1, 1.2, 0.9, 1.4, 2.8, 4.1, 5.2, 4.6, 3.1, 2.2, 2.6, 3.4, 4.8, 5.6, 4.9, 3.6, 2.4, 1.8, 2.1, 3.0, 4.2, 5.0, 4.4, 3.8, 4.2].map(v => v * 1e6) : []
            property var tx: m.demo ? [0.1, 0.1, 0.2, 0.3, 0.4, 0.5, 0.4, 0.3, 0.3, 0.6, 0.8, 1.1, 0.9, 0.6, 0.5, 0.6, 0.7, 0.9, 1.2, 1.0, 0.7, 0.5, 0.4, 0.5, 0.6, 0.8, 1.0, 0.9, 0.8, 0.9].map(v => v * 1e6) : []
            readonly property real down: rx.length > 0 ? rx[rx.length - 1] : 0
            readonly property real up: tx.length > 0 ? tx[tx.length - 1] : 0
            readonly property real peak: Math.max(20000, Math.max.apply(null, rx.concat(tx, [0])))
            function read(txt) {
                let r = 0, t = 0
                for (const l of txt.split("\n")) {
                    const i = l.indexOf(":")
                    if (i < 0 || !/^(e|w)/.test(l.slice(0, i).trim())) continue
                    const p = l.slice(i + 1).trim().split(/\s+/).map(Number)
                    r += p[0]; t += p[8]
                }
                const now = Date.now()
                if (last !== null && now > last.t) {
                    const k = 1000 / (now - last.t)
                    rx = rx.concat([Math.max(0, r - last.r) * k]).slice(-30)
                    tx = tx.concat([Math.max(0, t - last.x) * k]).slice(-30)
                }
                last = { t: now, r: r, x: t }
            }
            FileView { id: dev; path: m.demo ? "" : "/proc/net/dev"; printErrors: false; onLoaded: ne.read(dev.text()) }
            Timer { interval: 2000; repeat: true; running: !m.demo && m.visible; onTriggered: dev.reload() }
            function line(a, w, h) {
                const o = [], n = 30 - a.length
                for (let i = 0; i < a.length; i++) o.push(Qt.point((n + i) / 29 * w, h - a[i] / ne.peak * (h - 3) - 1))
                return o.length > 1 ? o : [Qt.point(0, h - 1), Qt.point(w, h - 1)]
            }
            function area(a, w, h) { const l = line(a, w, h); return l.concat([Qt.point(l[l.length - 1].x, h), Qt.point(l[0].x, h), l[0]]) }
            Head { x: 16; y: 13; text: Tr.t("Network") }
            Row {
                x: 16; y: 34; spacing: 6
                T { text: "↓"; color: Theme.blue; font.pixelSize: 17; font.weight: Font.Bold }
                T { text: m.bytes(ne.down) + "/s"; font.pixelSize: 17; font.weight: Font.DemiBold }
            }
            Row {
                x: m.wide ? 176 : 16; y: m.wide ? 34 : 57; spacing: 6
                T { text: "↑"; color: Theme.green; font.pixelSize: 17; font.weight: Font.Bold }
                T { text: m.bytes(ne.up) + "/s"; font.pixelSize: 17; font.weight: Font.DemiBold }
            }
            Item {
                id: gr
                readonly property real gw: m.wide ? 304 : 128
                readonly property real gh: m.wide ? 72 : 52
                x: 16; y: m.wide ? 70 : 90; width: gw; height: gh
                Rectangle { y: parent.height; width: parent.width; height: 1; color: m.faint }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath { strokeColor: "transparent"; fillColor: Qt.rgba(Theme.blue.r, Theme.blue.g, Theme.blue.b, 0.35); PathPolyline { path: ne.area(ne.rx, gr.gw, gr.gh) } }
                    ShapePath { strokeColor: Theme.blue; strokeWidth: 2; fillColor: "transparent"; joinStyle: ShapePath.RoundJoin; PathPolyline { path: ne.line(ne.rx, gr.gw, gr.gh) } }
                    ShapePath { strokeColor: Theme.green; strokeWidth: 2; fillColor: "transparent"; joinStyle: ShapePath.RoundJoin; PathPolyline { path: ne.line(ne.tx, gr.gw, gr.gh) } }
                }
            }
        }
    }

    Component {
        id: yearC
        Item {
            id: ye
            readonly property int yr: m.now.getFullYear()
            readonly property int days: Math.round((Date.UTC(yr + 1, 0, 1) - Date.UTC(yr, 0, 1)) / 86400000)
            readonly property int doy: Math.round((Date.UTC(yr, m.now.getMonth(), m.now.getDate()) - Date.UTC(yr, 0, 1)) / 86400000)
            Head { x: 16; y: 13; text: ye.yr }
            T { visible: m.wide; x: 16; y: 13; width: 304; horizontalAlignment: Text.AlignRight; text: Tr.t("%1 days left").arg(ye.days - ye.doy - 1); font.weight: Font.DemiBold }
            T { visible: !m.wide; x: 16; y: 28; text: Math.floor(ye.doy / ye.days * 100) + "%"; font.pixelSize: 26; font.weight: Font.DemiBold; font.letterSpacing: Theme.tracking(26) }
            Canvas {
                x: 16; y: m.wide ? 40 : 66
                width: m.wide ? 304 : 128; height: m.wide ? 106 : 80
                renderStrategy: Canvas.Cooperative
                property int doy: ye.doy
                property color accent: Theme.accent
                onDoyChanged: requestPaint()
                onAccentChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    const n = m.wide ? 372 : 60, cols = m.wide ? 31 : 12, rows = n / cols
                    const sx = width / cols, sy = height / rows, r = Math.min(sx, sy) * 0.36
                    const cur = m.wide ? m.now.getMonth() * 31 + m.now.getDate() - 1 : Math.floor(doy / ye.days * n)
                    for (let i = 0; i < n; i++) {
                        if (m.wide && i % 31 >= new Date(ye.yr, Math.floor(i / 31) + 1, 0).getDate()) continue
                        c.beginPath()
                        c.arc((i % cols + 0.5) * sx, (Math.floor(i / cols) + 0.5) * sy, i === cur ? r * 1.25 : r, 0, Math.PI * 2)
                        c.fillStyle = i === cur ? accent : i < cur ? "rgba(255,255,255,0.92)" : "rgba(255,255,255,0.24)"
                        c.fill()
                    }
                }
            }
        }
    }
}
