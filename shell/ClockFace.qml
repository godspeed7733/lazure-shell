// Clock face geometry adapted from liquidglass-kde-widgets (https://github.com/jaxparrow07/liquidglass-kde-widgets)
// Copyright (c) jaxparrow07, GPL-3.0. Modified for Lazure Shell.
import QtQuick

Item {
    id: f
    property string style: "digital"
    property var date: new Date()
    property bool h24: true
    property string city: ""
    property color txt: Theme.fg
    property color txt2: Theme.fg2
    property string worldTime: ""
    property string worldRel: ""
    property string worldShort: ""
    property var zones: []
    readonly property real nowMs: f.date.getTime()
    readonly property real localOff: -f.date.getTimezoneOffset()

    readonly property string timeText: Tr.loc.toString(f.date, f.h24 ? "HH:mm" : "h:mm")

    function sdBox(px, py, hx, hy, r) {
        const qx = Math.abs(px) - (hx - r), qy = Math.abs(py) - (hy - r)
        const mx = Math.max(qx, 0), my = Math.max(qy, 0)
        return Math.sqrt(mx * mx + my * my) + Math.min(Math.max(qx, qy), 0) - r
    }
    function rayHit(size, dx, dy, inset, tileR) {
        const hx = size / 2 - inset, hy = size / 2 - inset, r = Math.max(1, tileR - inset)
        let lo = 0, hi = Math.max(hx, hy) * 1.5
        for (let i = 0; i < 18; i++) {
            const m = (lo + hi) * 0.5
            if (f.sdBox(m * dx, m * dy, hx, hy, r) < 0) lo = m; else hi = m
        }
        return (lo + hi) * 0.5
    }

    component Hand: Item {
        id: hd
        property real len: 10
        property real stem: 4
        property real stemW: 2
        property real pillW: 5
        property color ink: f.txt
        width: 0; height: 0
        transformOrigin: Item.TopLeft
        Rectangle { x: -hd.stemW / 2; y: -hd.stem; width: hd.stemW; height: hd.stem; color: hd.ink }
        Rectangle {
            x: -hd.pillW / 2; y: -hd.len
            width: hd.pillW; height: Math.max(hd.pillW, hd.len - hd.stem)
            radius: hd.pillW / 2; color: hd.ink
        }
    }

    Column {
        visible: f.style === "digital"
        anchors.centerIn: parent
        spacing: -2
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: f.timeText
            color: f.txt
            font.family: Theme.font; font.pixelSize: 54; font.letterSpacing: Theme.tracking(54); font.weight: Font.Bold
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Tr.loc.toString(f.date, "dddd, MMMM d")
            color: f.txt2
            font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Medium
        }
    }

    Item {
        visible: f.style === "bold"
        anchors.fill: parent
        Rectangle {
            anchors.fill: parent
            radius: Theme.widgetRadius
            color: Theme.dark ? "#2c2c2e" : "#f5f5f7"
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 12
            text: f.city !== "" ? f.city.toUpperCase() : "LOCAL"
            color: Theme.dark ? "#98989d" : "#6e6e73"
            font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.Bold; font.letterSpacing: 1
        }
        Text {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 6
            text: f.timeText
            color: Theme.dark ? "#f5f5f7" : "#1c1c1e"
            font.family: Theme.font; font.pixelSize: 40; font.letterSpacing: Theme.tracking(40); font.weight: Font.Bold
        }
    }

    Item {
        id: dial
        visible: f.style === "analog"
        anchors.centerIn: parent
        width: Math.min(parent.width, parent.height) - 18
        height: width
        readonly property real cx: width / 2
        readonly property real cy: height / 2
        readonly property real hAng: ((f.date.getHours() % 12) + f.date.getMinutes() / 60) * 30
        readonly property real mAng: f.date.getMinutes() * 6

        Rectangle {
            anchors.fill: parent; radius: width / 2
            color: Theme.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.45)
            border.width: 1; border.color: Theme.stroke
        }
        Repeater {
            model: 12
            delegate: Rectangle {
                required property int index
                readonly property bool big: index % 3 === 0
                width: big ? 3 : 2; height: big ? 9 : 6; radius: width / 2
                color: big ? f.txt : f.txt2
                x: dial.cx - width / 2
                y: 5
                transformOrigin: Item.Top
                transform: Rotation {
                    origin.x: width / 2; origin.y: dial.cy - 5
                    angle: index * 30
                }
            }
        }
        Rectangle {
            width: 5; height: dial.height * 0.27; radius: 2.5
            color: f.txt
            x: dial.cx - width / 2; y: dial.cy - height
            transformOrigin: Item.Bottom
            rotation: dial.hAng
        }
        Rectangle {
            width: 3.5; height: dial.height * 0.39; radius: 1.75
            color: f.txt
            x: dial.cx - width / 2; y: dial.cy - height
            transformOrigin: Item.Bottom
            rotation: dial.mAng
        }
        Rectangle {
            width: 9; height: 9; radius: 4.5
            color: Theme.accent
            x: dial.cx - 4.5; y: dial.cy - 4.5
        }
    }

    Column {
        visible: f.style === "world"
        x: 18; anchors.verticalCenter: parent.verticalCenter
        spacing: 0
        Text {
            text: (f.city !== "" ? f.city : "Local").toUpperCase()
            color: Theme.accent
            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Bold; font.letterSpacing: 1
        }
        Text {
            text: f.worldTime !== "" ? f.worldTime : f.timeText
            color: f.txt
            font.family: Theme.font; font.pixelSize: 50; font.letterSpacing: Theme.tracking(50); font.weight: Font.Bold
        }
        Text {
            text: f.worldRel
            color: f.txt2
            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
        }
    }

    component Dial: Item {
        id: d
        property real nowMs: 0
        property real off: 0
        property bool seconds: true
        property bool numerals: false
        property bool ticks: true
        property string label: ""
        readonly property real tz: nowMs + off * 60000
        readonly property real hourOfDay: ((tz / 3600000) % 24 + 24) % 24
        readonly property bool night: hourOfDay < 6 || hourOfDay >= 19
        readonly property color face: night ? "#2b2b30" : "#ffffff"
        readonly property color ink: night ? "#f2f2f7" : "#1c1c1e"
        readonly property color inkSoft: night ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0, 0, 0, 0.35)
        readonly property real r: Math.min(width, height) / 2
        readonly property real sAng: Math.floor(tz / 1000) * 6
        readonly property real mAng: tz / 60000 * 6
        readonly property real hAng: tz / 3600000 * 30

        Rectangle {
            anchors.centerIn: parent
            width: d.r * 2; height: d.r * 2; radius: d.r
            color: d.face
            border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.18)
            Behavior on color { ColorAnimation { duration: Theme.dur(600) } }
        }
        Repeater {
            model: d.ticks ? 60 : 12
            delegate: Rectangle {
                required property int index
                readonly property int step: d.ticks ? 5 : 1
                readonly property bool major: index % step === 0
                width: major ? Math.max(1.5, d.r * 0.035) : Math.max(1, d.r * 0.018)
                height: major ? d.r * 0.10 : d.r * 0.05
                radius: width / 2
                color: major ? d.ink : d.inkSoft
                x: d.width / 2 - width / 2
                y: d.height / 2 - d.r + d.r * 0.05
                transform: Rotation { origin.x: width / 2; origin.y: d.r - d.r * 0.05; angle: index * (d.ticks ? 6 : 30) }
            }
        }
        Repeater {
            model: d.numerals ? 12 : 0
            delegate: Text {
                required property int index
                readonly property real a: (index + 1) * Math.PI / 6
                text: index + 1
                color: d.ink
                font.family: Theme.font; font.pixelSize: d.r * 0.2; font.weight: Font.DemiBold
                x: d.width / 2 + Math.sin(a) * d.r * 0.70 - width / 2
                y: d.height / 2 - Math.cos(a) * d.r * 0.70 - height / 2
            }
        }
        Text {
            visible: d.label !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            y: d.height / 2 - d.r * 0.42
            text: d.label
            color: d.inkSoft
            font.family: Theme.font; font.pixelSize: d.r * 0.17; font.weight: Font.Bold; font.letterSpacing: 0.5
        }
        Rectangle {
            width: Math.max(3, d.r * 0.075); height: d.r * 0.50; radius: width / 2; color: d.ink
            x: d.width / 2 - width / 2; y: d.height / 2 - height
            transformOrigin: Item.Bottom; rotation: d.hAng
        }
        Rectangle {
            width: Math.max(2.4, d.r * 0.055); height: d.r * 0.74; radius: width / 2; color: d.ink
            x: d.width / 2 - width / 2; y: d.height / 2 - height
            transformOrigin: Item.Bottom; rotation: d.mAng
        }
        Rectangle {
            id: sec
            visible: d.seconds
            property real ang: d.sAng
            Behavior on ang { NumberAnimation { duration: 260; easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.4 } }
            width: Math.max(1.2, d.r * 0.025); height: d.r * 0.94; radius: width / 2; color: Theme.accent
            x: d.width / 2 - width / 2; y: d.height / 2 - d.r * 0.80
            transform: Rotation { origin.x: sec.width / 2; origin.y: d.r * 0.80; angle: sec.ang }
        }
        Rectangle { width: d.r * 0.12; height: width; radius: width / 2; color: d.seconds ? Theme.accent : d.ink; anchors.centerIn: parent }
    }

    function zoneRel(z) {
        const dayDiff = Math.floor((f.nowMs + z.off * 60000) / 86400000) - Math.floor((f.nowMs + f.localOff * 60000) / 86400000)
        const dh = (z.off - f.localOff) / 60
        return (dayDiff === 0 ? "Today" : (dayDiff > 0 ? "Tomorrow" : "Yesterday")) + "\n" + (dh >= 0 ? "+" : "") + (Number.isInteger(dh) ? dh : dh.toFixed(1)) + "HRS"
    }
    function zoneAt(i) { return f.zones.length > i ? f.zones[i] : { city: "Local", abbr: "LOC", off: f.localOff } }

    Item {
        id: tk
        visible: f.style === "ticks"
        anchors.fill: parent
        readonly property int sec: f.date.getSeconds()
        readonly property bool wide: width > height * 1.5
        readonly property real d: Math.min(width, height)
        readonly property real oInset: 7
        readonly property real tileR: Theme.widgetRadius
        function rayHit(dx, dy, inset) { return f.rayHit(d, dx, dy, inset, tileR) }
        Item {
            id: ring
            x: 0; y: 0; width: tk.d; height: tk.d
            Repeater {
                model: 60
                delegate: Rectangle {
                    required property int index
                    readonly property bool major: index % 5 === 0
                    readonly property real ang: index * 6 * Math.PI / 180
                    readonly property real dx: Math.sin(ang)
                    readonly property real dy: -Math.cos(ang)
                    readonly property real tOut: tk.rayHit(dx, dy, tk.oInset)
                    readonly property real tIn:  tk.rayHit(dx, dy, tk.oInset + (major ? 11 : 7))
                    width: major ? 2.5 : 1.8
                    height: Math.max(2, tOut - tIn)
                    radius: width / 2
                    color: f.txt
                    opacity: index <= tk.sec ? 0.95 : 0.25
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                    x: ring.width / 2 + dx * (tOut + tIn) * 0.5 - width / 2
                    y: ring.height / 2 + dy * (tOut + tIn) * 0.5 - height / 2
                    rotation: index * 6
                }
            }
            Column {
                anchors.centerIn: parent
                width: tk.d - 46
                spacing: -2
                Text {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                    visible: f.city !== ""
                    text: f.city.toUpperCase(); color: f.txt2
                    elide: Text.ElideRight
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead
                    font.weight: Font.DemiBold; font.letterSpacing: 0.6
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: f.timeText
                    color: f.txt
                    fontSizeMode: Text.Fit; minimumPixelSize: 12
                    font.family: Theme.font; font.pixelSize: tk.d * 0.40; font.weight: Font.Light
                    font.letterSpacing: 0
                }
                Text {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                    visible: f.city !== "" && f.worldShort !== ""
                    text: f.worldShort; color: f.txt2
                    elide: Text.ElideRight
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                }
            }
        }
        Column {
            visible: tk.wide
            x: tk.d + 4; width: parent.width - tk.d - 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            Text {
                text: Tr.loc.toString(f.date, "dddd").toUpperCase()
                color: Theme.red
                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
            }
            Text {
                text: f.date.getDate()
                color: f.txt
                font.family: Theme.font; font.pixelSize: 54; font.letterSpacing: Theme.tracking(54); font.weight: Font.Black
            }
            Text {
                text: Tr.loc.toString(f.date, "MMMM yyyy")
                color: f.txt2
                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
            }
        }
    }

    Item {
        id: bt
        visible: f.style === "batons"
        anchors.fill: parent
        readonly property real r: Math.min(width, height) / 2
        readonly property real cx: width / 2
        readonly property real cy: height / 2
        readonly property real outR: r * 0.81
        readonly property real hAng: (f.date.getHours() % 12 + f.date.getMinutes() / 60 + f.date.getSeconds() / 3600) * 30
        readonly property real mAng: (f.date.getMinutes() + f.date.getSeconds() / 60) * 6
        readonly property real sAng: f.date.getSeconds() * 6

        Repeater {
            model: 12
            delegate: Rectangle {
                required property int index
                width: Math.max(2, bt.r * 0.039); height: bt.r * 0.198
                radius: width / 2
                color: f.txt; opacity: 0.75
                x: bt.cx - width / 2
                y: bt.cy - bt.outR
                transform: Rotation { origin.x: width / 2; origin.y: bt.outR; angle: index * 30 }
            }
        }
        Hand {
            x: bt.cx; y: bt.cy; rotation: bt.hAng
            len: bt.r * 0.50; stem: bt.r * 0.17; stemW: Math.max(1.6, bt.r * 0.030); pillW: Math.max(3, bt.r * 0.064)
        }
        Hand {
            x: bt.cx; y: bt.cy; rotation: bt.mAng
            len: bt.r * 0.769; stem: bt.r * 0.17; stemW: Math.max(1.4, bt.r * 0.026); pillW: Math.max(2.6, bt.r * 0.050)
        }
        Item {
            id: btSec
            x: bt.cx; y: bt.cy; width: 0; height: 0
            transformOrigin: Item.TopLeft
            property real ang: bt.sAng
            Behavior on ang { NumberAnimation { duration: 260; easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.4 } }
            rotation: ang
            Rectangle {
                width: Math.max(1.2, bt.r * 0.022); height: bt.r * 0.95
                x: -width / 2; y: -bt.r * 0.81; radius: width / 2
                color: Theme.orange
            }
        }
        Rectangle {
            width: Math.max(5, bt.r * 0.10); height: width; radius: width / 2
            color: Theme.orange
            x: bt.cx - width / 2; y: bt.cy - height / 2
        }
    }

    Item {
        id: sq
        visible: f.style === "square"
        anchors.fill: parent
        readonly property real d: Math.min(width, height)
        readonly property real r: d / 2
        readonly property real tileR: Theme.widgetRadius
        readonly property real oInset: 8
        readonly property real hourIn: r * 0.699
        readonly property real hAng: (f.date.getHours() % 12 + f.date.getMinutes() / 60 + f.date.getSeconds() / 3600) * 30
        readonly property real mAng: (f.date.getMinutes() + f.date.getSeconds() / 60) * 6
        readonly property real sAng: f.date.getSeconds() * 6

        Item {
            id: sqr
            anchors.centerIn: parent
            width: sq.d; height: sq.d
            Repeater {
                model: 60
                delegate: Rectangle {
                    required property int index
                    readonly property bool major: index % 5 === 0
                    readonly property real ang: index * 6 * Math.PI / 180
                    readonly property real dx: Math.sin(ang)
                    readonly property real dy: -Math.cos(ang)
                    readonly property real tOut: f.rayHit(sq.d, dx, dy, sq.oInset, sq.tileR)
                    readonly property real tIn: major ? sq.hourIn : Math.max(0, tOut - sq.d * 0.030)
                    width: major ? 2.4 : 1.8
                    height: Math.max(2, tOut - tIn)
                    radius: width / 2
                    color: f.txt
                    opacity: major ? 0.85 : 0.24
                    x: sqr.width / 2 + dx * (tOut + tIn) * 0.5 - width / 2
                    y: sqr.height / 2 + dy * (tOut + tIn) * 0.5 - height / 2
                    rotation: index * 6
                }
            }
            Repeater {
                model: [0, 3, 6, 9]
                delegate: Text {
                    required property int modelData
                    readonly property real a: modelData * Math.PI / 6
                    readonly property real dist: sq.r * 0.538
                    text: modelData === 0 ? "12" : modelData
                    color: f.txt; opacity: 0.85
                    font.family: Theme.font; font.pixelSize: Math.max(10, sq.r * 0.20); font.weight: Font.Medium
                    x: sqr.width / 2 + Math.sin(a) * dist - width / 2
                    y: sqr.height / 2 - Math.cos(a) * dist - height / 2
                }
            }
            Text {
                visible: f.city !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                y: sqr.height / 2 - sq.r * 0.336 - height / 2
                text: f.city.toUpperCase(); color: f.txt; opacity: 0.55
                font.family: Theme.font; font.pixelSize: Math.max(7, sq.r * 0.14); font.weight: Font.Medium
            }
            Text {
                visible: f.city !== "" && f.worldShort !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                y: sqr.height / 2 + sq.r * 0.336 - height / 2
                text: f.worldShort; color: f.txt; opacity: 0.55
                font.family: Theme.font; font.pixelSize: Math.max(7, sq.r * 0.14); font.weight: Font.Medium
            }
            Hand {
                x: sqr.width / 2; y: sqr.height / 2; rotation: sq.hAng
                len: sq.r * 0.575; stem: sq.r * 0.18; stemW: Math.max(1.6, sq.r * 0.030); pillW: Math.max(3, sq.r * 0.064)
            }
            Hand {
                x: sqr.width / 2; y: sqr.height / 2; rotation: sq.mAng
                len: sq.r * 0.88; stem: sq.r * 0.18; stemW: Math.max(1.4, sq.r * 0.026); pillW: Math.max(2.6, sq.r * 0.050)
            }
            Item {
                id: sqSec
                x: sqr.width / 2; y: sqr.height / 2; width: 0; height: 0
                transformOrigin: Item.TopLeft
                property real ang: sq.sAng
                Behavior on ang { NumberAnimation { duration: 260; easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.4 } }
                rotation: ang
                Rectangle {
                    width: Math.max(1.2, sq.r * 0.022); height: sq.r * 1.06
                    x: -width / 2; y: -sq.r * 0.92; radius: width / 2
                    color: Theme.orange
                }
            }
            Rectangle {
                width: Math.max(5, sq.r * 0.10); height: width; radius: width / 2
                color: Theme.orange
                x: sqr.width / 2 - width / 2; y: sqr.height / 2 - height / 2
            }
        }
    }

    Dial {
        visible: f.style === "analog"
        anchors.centerIn: parent
        width: Math.min(parent.width, parent.height) - 14; height: width
        nowMs: f.nowMs; off: f.localOff; numerals: true; ticks: true
    }

    Dial {
        visible: f.style === "city"
        anchors.centerIn: parent
        width: Math.min(parent.width, parent.height) - 14; height: width
        nowMs: f.nowMs; off: f.zoneAt(0).off; numerals: false; ticks: true
        label: f.zoneAt(0).abbr
    }

    Row {
        visible: f.style === "dials"
        anchors.centerIn: parent
        spacing: 12
        Repeater {
            model: 4
            delegate: Column {
                required property int index
                readonly property var zn: f.zoneAt(index)
                spacing: 4
                Dial {
                    width: 70; height: 70
                    nowMs: f.nowMs; off: parent.zn.off; numerals: true; ticks: false
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: parent.zn.city; color: f.txt
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Bold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: f.zoneRel(parent.zn); color: f.txt2; lineHeight: 0.9
                    font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.DemiBold
                }
            }
        }
    }

    Grid {
        visible: f.style === "quad"
        anchors.centerIn: parent
        columns: 2; spacing: 6
        Repeater {
            model: 4
            delegate: Dial {
                required property int index
                width: 56; height: 56
                nowMs: f.nowMs; off: f.zoneAt(index).off; numerals: false; ticks: false; seconds: false
                label: f.zoneAt(index).abbr
            }
        }
    }
}
