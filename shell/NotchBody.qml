import QtQuick
import "fmt.js" as Fmt
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io

Item {
    id: nb
    property var nt: null
    property bool vis: true
    readonly property alias pill: pill

    readonly property bool exp: !!nt && nt.expanded
    readonly property bool music: !!nt && nt.has
    readonly property string view: !nt ? "home" : (nt.view === "music" && music ? "music" : nt.view === "timer" ? "timer" : (nt.view === "shelf" && nt.shelfOn ? "shelf" : "home"))
    readonly property real barH: 30
    readonly property bool act: !!nt && nt.act !== null && !exp
    property var la: ({ kind: "", icon: "", color: "white", title: "", sub: "", right: "", level: -1, img: "" })
    readonly property bool awayKind: la.kind === "away"
    Connections { target: nb.nt; function onActChanged() { if (nb.nt.act) nb.la = nb.nt.act } }
    readonly property bool levelKind: la.kind === "volume" || la.kind === "brightness"
    readonly property string live: nt ? nt.live : ""
    readonly property bool compact: music || live !== ""
    readonly property color liveColor: live === "rec" ? Theme.red : Theme.orange
    readonly property bool focusDot: !!nt && nt.focusOn && Focus.active && !exp && !compact && !act

    component RoundImg: Item {
        id: ri
        property url source
        property real radius: 10
        property int px: 96
        readonly property bool ready: im.status === Image.Ready
        Rectangle { anchors.fill: parent; radius: ri.radius; color: Qt.rgba(1, 1, 1, 0.14) }
        Image {
            id: im
            anchors.fill: parent; source: ri.source
            sourceSize: Qt.size(ri.px, ri.px); fillMode: Image.PreserveAspectCrop; asynchronous: true
            opacity: ri.ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.dur(300) } }
            layer.enabled: true
            layer.effect: MultiEffect { maskEnabled: true; maskSource: rmask }
        }
        Rectangle { id: rmask; anchors.fill: parent; radius: ri.radius; visible: false; layer.enabled: true }
    }
    component Eq: Row {
        id: eq
        property bool running: false
        property color barColor: "white"
        spacing: 2
        height: 14
        Repeater {
            model: 4
            delegate: Rectangle {
                id: bar
                required property int index
                width: 2.5; radius: 1.25; color: eq.barColor
                anchors.bottom: parent.bottom
                height: 4
                SequentialAnimation on height {
                    running: eq.running; loops: Animation.Infinite
                    NumberAnimation { to: 14 - bar.index * 2; duration: 260 + bar.index * 70; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 4 + bar.index; duration: Theme.dur(300) + bar.index * 60; easing.type: Easing.InOutSine }
                }
            }
        }
    }
    component Ctl: Item {
        id: ct
        property string icon: "play"
        property int sz: 16
        property bool on: true
        signal clicked()
        width: sz + 26; height: sz + 20
        opacity: on ? 1 : 0.35
        scale: cm.pressed ? 0.84 : 1
        Behavior on scale { NumberAnimation { duration: 110; easing.type: Theme.ease(Easing.OutBack) } }
        Icon { anchors.centerIn: parent; name: ct.icon; size: ct.sz; color: "white"; reactive: false }
        MouseArea { id: cm; anchors.fill: parent; enabled: ct.on; onClicked: ct.clicked() }
    }
    component Tab: Item {
        id: tb
        property string icon
        property bool on: false
        signal clicked()
        width: 28; height: 26
        Rectangle { anchors.fill: parent; radius: 8; color: tma.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent" }
        Icon { anchors.centerIn: parent; name: tb.icon; size: 15; color: "white"; reactive: false; opacity: tb.on ? 1 : 0.5 }
        MouseArea { id: tma; anchors.fill: parent; hoverEnabled: true; onClicked: tb.clicked() }
    }

    component RecDot: Rectangle {
        id: rd
        width: 8; height: 8; radius: 4; color: Theme.red
        SequentialAnimation on opacity {
            running: rd.visible && Rec.on; loops: Animation.Infinite
            NumberAnimation { to: 0.35; duration: Theme.dur(800); easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: Theme.dur(800); easing.type: Easing.InOutSine }
        }
    }
    component Btn: Rectangle {
        id: bt
        property string label
        property bool primary: false
        signal clicked()
        width: Math.max(46, btT.implicitWidth + 24); height: 32; radius: 16
        color: primary ? (btMa.containsMouse ? Qt.lighter(Theme.orange, 1.15) : Theme.orange) : Qt.rgba(1, 1, 1, btMa.containsMouse ? 0.24 : 0.14)
        scale: btMa.pressed ? 0.93 : 1
        Behavior on scale { NumberAnimation { duration: 110; easing.type: Theme.ease(Easing.OutBack) } }
        Text { id: btT; anchors.centerIn: parent; text: bt.label; color: bt.primary ? "black" : "white"; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
        MouseArea { id: btMa; anchors.fill: parent; hoverEnabled: true; onClicked: bt.clicked() }
    }

    Rectangle {
        id: pill
        readonly property real topOff: 26
        readonly property real w: !nb.vis ? 120 : nb.exp ? 640 : nb.act ? (nb.levelKind ? 300 : nb.awayKind ? 360 : 340) : nb.compact ? (nb.live !== "" && nb.nt.liveText.length > 5 ? 262 : 236) : 196
        readonly property real h: !nb.vis ? 0 : nb.exp ? 190 : nb.act ? (nb.awayKind ? 48 : 36) : nb.compact ? 34 : nb.barH
        width: w
        height: topOff + h
        x: (parent.width - width) / 2
        y: -topOff + (!nb.vis ? -4 : 0)
        radius: nb.exp ? 26 : nb.act ? 16 : nb.compact ? 15 : 11
        color: "#000000"
        opacity: nb.vis ? 1 : 0
        clip: true
        Behavior on width { NumberAnimation { duration: Theme.dur(420); easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 0.8 } }
        Behavior on height { NumberAnimation { duration: Theme.dur(420); easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 0.8 } }
        Behavior on radius { NumberAnimation { duration: Theme.dur(300) } }
        Behavior on opacity { NumberAnimation { duration: 250 } }

        HoverHandler {
            onHoveredChanged: { if (!nb.nt) return; if (hovered) nb.nt.hoverIn(); else nb.nt.hoverOut() }
        }
        DropArea {
            anchors.fill: parent
            enabled: !!nb.nt && nb.nt.shelfOn
            keys: ["text/uri-list"]
            onEntered: nb.nt.dropping = true
            onExited: nb.nt.dropping = false
            onDropped: drop => {
                if (drop.hasUrls) { nb.nt.shelfAdd(drop.urls); drop.accept(Qt.CopyAction) }
                nb.nt.dropping = false
            }
        }

        Icon {
            x: 13; y: pill.topOff + (nb.barH - 13) / 2
            name: Focus.icon; size: 13; color: Focus.color; reactive: false
            opacity: nb.focusDot ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 260 } }
        }

        Item {
            id: actView
            y: pill.topOff; width: parent.width; height: nb.awayKind ? 48 : 36
            opacity: nb.act ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: nb.act ? 240 : 120 } }
            Item {
                id: actIcon
                x: 14; y: (actView.height - 22) / 2; width: 22; height: 22
                scale: nb.act ? 1 : 0.6
                Behavior on scale { NumberAnimation { duration: Theme.dur(380); easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 2 } }
                Image {
                    visible: nb.la.img !== "" && nb.la.img !== undefined
                    anchors.fill: parent; source: nb.la.img || ""; sourceSize: Qt.size(44, 44)
                    fillMode: Image.PreserveAspectFit
                }
                Icon {
                    visible: !nb.la.img
                    anchors.centerIn: parent; name: nb.la.icon || "bell"; size: 15
                    color: nb.la.color || "white"; reactive: false
                }
            }
            Column {
                visible: !nb.levelKind
                x: 44; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 44 - (nb.awayKind ? 54 : rightT.implicitWidth + 30)
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: nb.la.title || ""
                    color: "white"; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                }
                Text {
                    visible: !!nb.la.sub
                    width: parent.width; elide: Text.ElideRight
                    text: nb.la.sub || ""
                    color: Qt.rgba(1, 1, 1, 0.6); font.family: Theme.font; font.pixelSize: Theme.tSubhead
                }
            }
            Rectangle {
                visible: nb.awayKind
                anchors.right: parent.right; anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 30; height: 30; radius: 15
                color: backMa.pressed ? Qt.rgba(1, 1, 1, 0.32) : (backMa.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.16))
                scale: backMa.pressed ? 0.88 : 1
                Behavior on scale { NumberAnimation { duration: 120; easing.type: Theme.ease(Easing.OutBack) } }
                Icon { anchors.centerIn: parent; name: "uturn"; size: 15; color: "white"; reactive: false }
                MouseArea { id: backMa; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: nb.nt.bringBack() }
            }
            Rectangle {
                visible: nb.levelKind
                x: 46; width: parent.width - 46 - 52
                height: 6; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(1, 1, 1, 0.22)
                Rectangle {
                    height: parent.height; radius: 3
                    width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, nb.la.level)))
                    color: "white"
                    Behavior on width { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                }
            }
            Text {
                id: rightT
                visible: !nb.awayKind
                anchors.right: parent.right; anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                text: nb.la.right || ""
                color: nb.la.kind === "focus" ? (nb.la.color || "white") : (nb.la.kind === "charge" ? Theme.green : Qt.rgba(1, 1, 1, 0.75))
                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold; font.features: { "tnum": 1 }
            }
        }

        Item {
            y: pill.topOff; width: parent.width; height: 34
            opacity: !nb.exp && nb.compact && !nb.act ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 180 } }
            RoundImg { x: 10; y: 6; width: 22; height: 22; radius: 6; px: 64; source: nb.nt ? nb.nt.art : ""; visible: nb.music && nb.nt.art !== "" }
            Icon { visible: nb.music && nb.nt.art === ""; x: 14; y: 10; name: "music"; size: 13; color: "white"; reactive: false }
            Eq { visible: nb.live === ""; anchors.right: parent.right; anchors.rightMargin: 14; y: 10; running: !!nb.nt && nb.nt.playing && !nb.exp; barColor: Theme.green }
            RecDot { visible: nb.live === "rec"; x: nb.music ? liveT.x - 14 : 16; y: 13 }
            Icon { visible: nb.live === "timer" && !nb.music; x: 13; y: 9; name: "clock"; size: 16; color: nb.liveColor; reactive: false }
            Text {
                id: liveT
                visible: nb.live !== ""
                anchors.right: parent.right; anchors.rightMargin: 14; y: 9
                text: nb.nt ? nb.nt.liveText : ""
                opacity: nb.live === "timer" && !nb.nt.ck.tmRun ? 0.55 : 1
                color: nb.liveColor; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold; font.features: { "tnum": 1 }
            }
        }

        Item {
            id: big
            y: pill.topOff; width: 640; height: 190
            x: (parent.width - width) / 2
            opacity: nb.exp ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: nb.exp ? 280 : 110 } }

            Row {
                x: 16; y: 3; spacing: 2
                Tab { icon: "home"; on: nb.view === "home"; onClicked: nb.nt.view = "home" }
                Tab { visible: nb.music; icon: "music"; on: nb.view === "music"; onClicked: nb.nt.view = "music" }
                Tab { icon: "clock"; on: nb.view === "timer"; onClicked: nb.nt.view = "timer" }
                Tab { visible: !!nb.nt && nb.nt.shelfOn; icon: "folder"; on: nb.view === "shelf"; onClicked: nb.nt.view = "shelf" }
            }
            Row {
                id: statusRow
                anchors.right: batRow.left; anchors.rightMargin: 16; y: 6
                spacing: 14
                Rectangle {
                    visible: Rec.on
                    width: recRow.width + 18; height: 22; radius: 11
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.rgba(1, 0.27, 0.23, recMa.containsMouse && Rec.own ? 0.42 : 0.26)
                    Row {
                        id: recRow
                        anchors.centerIn: parent; spacing: 7
                        RecDot { anchors.verticalCenter: parent.verticalCenter }
                        Text { text: nb.nt ? nb.nt.recText : ""; color: "white"; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
                        Rectangle { visible: Rec.own; anchors.verticalCenter: parent.verticalCenter; width: 9; height: 9; radius: 2; color: "white" }
                    }
                    MouseArea { id: recMa; anchors.fill: parent; hoverEnabled: true; enabled: Rec.own; onClicked: Quickshell.execDetached(["lazure-record-toggle"]) }
                }
                Row {
                    visible: !!nb.nt && nb.nt.phones !== null
                    spacing: 5
                    Image {
                        visible: !!nb.nt && !!nb.nt.phones && nb.nt.phones.pods
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16; height: 16; sourceSize: Qt.size(32, 32); fillMode: Image.PreserveAspectFit
                        source: Qt.resolvedUrl("icons/airpods/bud-pro.svg")
                    }
                    Icon {
                        visible: !!nb.nt && !!nb.nt.phones && !nb.nt.phones.pods
                        anchors.verticalCenter: parent.verticalCenter
                        name: "headphones"; size: 14; color: "white"; reactive: false
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: nb.nt && nb.nt.phones ? nb.nt.phones.bat + "%" : ""
                        color: "white"; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                    }
                }
                Row {
                    visible: !!nb.nt && nb.nt.wx !== null
                    spacing: 4
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: nb.nt && nb.nt.wx ? nb.nt.wxEmoji(nb.nt.wx.code, nb.nt.wx.day) : ""
                        font.pixelSize: 14
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: nb.nt && nb.nt.wx ? nb.nt.wx.temp + "°" : ""
                        color: "white"; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                    }
                    TapHandler { onTapped: LocalIpc.run(["weather", "open"]) }
                }
            }
            Row {
                id: batRow
                anchors.right: parent.right; anchors.rightMargin: 20; y: 7
                spacing: 7
                visible: !!nb.nt && nb.nt.bat >= 0
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: nb.nt ? nb.nt.bat + "%" : ""
                    color: "white"; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                }
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 27; height: 13
                    readonly property bool chg: !!nb.nt && nb.nt.charging
                    readonly property color fillC: chg ? Theme.green : (nb.nt && nb.nt.bat <= 15 ? Theme.red : "white")
                    Rectangle {
                        width: 24; height: 13; radius: 3.8
                        color: "transparent"
                        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.5)
                        Rectangle {
                            x: 2; y: 2; height: parent.height - 4; radius: 2
                            width: Math.max(2, (parent.width - 4) * Math.max(0, nb.nt ? nb.nt.bat : 0) / 100)
                            color: parent.parent.fillC
                        }
                    }
                    Rectangle { x: 24.5; y: 4.5; width: 1.8; height: 4; radius: 0.9; color: Qt.rgba(1, 1, 1, 0.5) }
                    Icon { visible: parent.chg; x: 6; y: 0; name: "bolt"; size: 13; color: "black"; reactive: false }
                }
            }

            Item {
                id: home
                anchors.fill: parent
                opacity: nb.view === "home" ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 180 } }

                Item {
                    id: cal
                    x: 24; y: 40; width: 300; height: 140
                    readonly property real colW: width / 7
                    readonly property var mid: nb.nt ? nb.nt.weekStartOf(nb.nt.addDays(nb.nt.today, 7 * Math.round(nb.nt.weekPos))) : new Date()
                    readonly property var refDay: nb.nt ? nb.nt.addDays(mid, 3) : new Date()

                    Row {
                        y: 2; spacing: 6
                        Text {
                            text: nb.nt ? Tr.loc.toString(cal.refDay, "MMMM") : ""
                            color: "white"; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.Bold
                        }
                        Text {
                            anchors.baseline: parent.children[0].baseline
                            text: nb.nt ? cal.refDay.getFullYear() : ""
                            color: Qt.rgba(1, 1, 1, 0.8); font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                        }
                    }
                    Row {
                        anchors.right: parent.right; y: 0
                        spacing: 4
                        Ctl { icon: "back"; sz: 12; width: 28; height: 26; onClicked: nb.nt.weekPos -= 1 }
                        Ctl { icon: "chevron"; sz: 12; width: 28; height: 26; onClicked: nb.nt.weekPos += 1 }
                    }
                    Row {
                        y: 36
                        Repeater {
                            model: [1, 2, 3, 4, 5, 6, 0].map(d => Tr.loc.dayName(d, Locale.NarrowFormat).toUpperCase())
                            delegate: Text {
                                required property var modelData
                                width: cal.colW; horizontalAlignment: Text.AlignHCenter
                                text: modelData
                                color: Qt.rgba(1, 1, 1, 0.55); font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold
                            }
                        }
                    }
                    Item {
                        id: strip
                        y: 50; width: parent.width; height: 86
                        clip: true
                        readonly property real rowH: 40
                        property real pos: nb.nt ? nb.nt.weekPos : 0
                        Behavior on pos { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                        readonly property int base: Math.round(pos)
                        Repeater {
                            model: 5
                            delegate: Row {
                                id: wk
                                required property int index
                                readonly property int k: strip.base + index - 2
                                readonly property real off: k - strip.pos
                                readonly property var start: nb.nt ? nb.nt.weekStartOf(nb.nt.addDays(nb.nt.today, 7 * k)) : new Date()
                                y: strip.height / 2 - strip.rowH / 2 + off * strip.rowH
                                opacity: Math.max(0, 1 - Math.abs(off) * 0.78)
                                Repeater {
                                    model: 7
                                    delegate: Item {
                                        id: dc
                                        required property int index
                                        readonly property var day: nb.nt ? nb.nt.addDays(wk.start, index) : new Date()
                                        readonly property bool isToday: !!nb.nt && nb.nt.sameDay(day, nb.nt.today)
                                        readonly property bool isSel: !!nb.nt && nb.nt.sameDay(day, nb.nt.selDay)
                                        readonly property bool hasEv: !!nb.nt && nb.nt.hasEvents(day, nb.nt.rev)
                                        width: cal.colW; height: strip.rowH
                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 32; height: 32; radius: 16
                                            color: dc.isToday ? Theme.accent : "transparent"
                                            border.width: dc.isSel && !dc.isToday ? 1.5 : 0
                                            border.color: Qt.rgba(1, 1, 1, 0.7)
                                        }
                                        Text {
                                            anchors.centerIn: parent
                                            text: dc.day.getDate()
                                            color: "white"; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
                                        }
                                        Rectangle {
                                            visible: dc.hasEv && !dc.isToday
                                            anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 5
                                            width: 4; height: 4; radius: 2; color: Qt.rgba(1, 1, 1, 0.55)
                                        }
                                        MouseArea { anchors.fill: parent; onClicked: nb.nt.selDay = dc.day }
                                    }
                                }
                            }
                        }
                        WheelHandler {
                            onWheel: e => { if (nb.nt) nb.nt.weekPos += e.angleDelta.y < 0 ? 1 : -1 }
                        }
                    }
                }

                Item {
                    id: evs
                    x: 352; y: 42; width: 640 - 352 - 24; height: 150
                    readonly property var items: nb.nt ? nb.nt.dayEvents(nb.nt.selDay, nb.nt.rev).concat(nb.nt.dayReminders(nb.nt.selDay)) : []
                    Text {
                        visible: evs.items.length === 0
                        y: 4
                        text: nb.nt && nb.nt.sameDay(nb.nt.selDay, nb.nt.today) ? Tr.t("No events today") : Tr.t("No events")
                        color: Qt.rgba(1, 1, 1, 0.5); font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                    }
                    Column {
                        width: parent.width
                        spacing: 8
                        Repeater {
                            model: evs.items.slice(0, 3)
                            delegate: Item {
                                id: er
                                required property var modelData
                                width: evs.width; height: 40
                                readonly property bool rem: er.modelData.rem !== undefined
                                readonly property int tx: rem ? 26 : 12
                                Rectangle { visible: !er.rem; x: 0; y: 2; width: 3; height: parent.height - 4; radius: 1.5; color: er.modelData.color }
                                Text {
                                    x: er.tx; y: 2; width: parent.width - x - 56
                                    text: er.modelData.title; elide: Text.ElideRight
                                    color: "white"; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold
                                }
                                Text {
                                    x: er.tx; y: 21; width: parent.width - x - 56
                                    visible: er.modelData.location !== ""
                                    text: er.modelData.location; elide: Text.ElideRight
                                    color: Qt.rgba(1, 1, 1, 0.55); font.family: Theme.font; font.pixelSize: Theme.tSubhead
                                }
                                Column {
                                    anchors.right: parent.right; y: 1
                                    Text { anchors.right: parent.right; text: er.modelData.t1; color: Qt.rgba(1, 1, 1, 0.85); font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
                                    Text { anchors.right: parent.right; text: er.modelData.t2; color: Qt.rgba(1, 1, 1, 0.5); font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold; font.features: { "tnum": 1 } }
                                }
                                MouseArea { anchors.fill: parent; onClicked: LocalIpc.run([er.rem ? "reminders" : "calendar", "open"]) }
                                Rectangle {
                                    id: tick
                                    property bool on: false
                                    visible: er.rem
                                    y: 3; width: 17; height: 17; radius: 8.5
                                    color: on ? er.modelData.color : "transparent"
                                    border.width: 1.5; border.color: er.modelData.color
                                    Behavior on color { ColorAnimation { duration: 140 } }
                                    Icon { anchors.centerIn: parent; name: "check"; size: 11; color: "white"; reactive: false; visible: tick.on }
                                    MouseArea { anchors.fill: parent; anchors.margins: -7; onClicked: { tick.on = true; tickT.start() } }
                                    Timer { id: tickT; interval: 450; onTriggered: nb.nt.rm.update(er.modelData.rem, { done: true }) }
                                }
                            }
                        }
                        Text {
                            visible: evs.items.length > 3
                            x: 12
                            text: "+" + (evs.items.length - 3) + Tr.t(" more")
                            color: Qt.rgba(1, 1, 1, 0.55); font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                    }
                }
            }

            Item {
                id: tmV
                anchors.fill: parent
                opacity: nb.view === "timer" ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 180 } }
                readonly property var ck: nb.nt ? nb.nt.ck : null
                readonly property bool on: !!nb.nt && nb.nt.tmOn
                Shape {
                    x: 24; y: 42; width: 124; height: 124
                    preferredRendererType: Shape.CurveRenderer
                    component Arc: ShapePath {
                        property real part: 1
                        strokeWidth: 7; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                        PathAngleArc { centerX: 62; centerY: 62; radiusX: 58; radiusY: 58; startAngle: -90; sweepAngle: 360 * part }
                    }
                    Arc { strokeColor: Qt.rgba(1, 1, 1, 0.16) }
                    Arc { strokeColor: tmV.on ? Theme.orange : "transparent"; part: tmV.ck ? tmV.ck.tmRemain() / (tmV.ck.tmSet * 1000) : 0 }
                }
                Text {
                    x: 24; y: 42; width: 124; height: 124
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    text: nb.nt ? nb.nt.tmText : ""
                    color: "white"; font.family: Theme.font; font.pixelSize: text.length > 5 ? 24 : 30; font.weight: Font.Medium; font.features: { "tnum": 1 }
                }
                WheelHandler { enabled: !tmV.on; onWheel: e => tmV.step(e.angleDelta.y > 0 ? 60 : -60) }
                function step(s) { ck.tmSetSecs(Math.max(60, ck.tmSet + s)) }
                Text {
                    x: 172; y: 44
                    text: Tr.t("Timer")
                    color: "white"; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.Bold
                }
                Text {
                    x: 172; y: 68
                    text: !tmV.on ? Tr.t("Pick a length, or scroll to set it")
                        : !tmV.ck.tmRun ? Tr.t("Paused") : Tr.t("Ends at") + " " + nb.nt.tfmt(tmV.ck.tmEnd)
                    color: Qt.rgba(1, 1, 1, 0.6); font.family: Theme.font; font.pixelSize: Theme.tBody
                }
                Row {
                    visible: !tmV.on
                    x: 172; y: 94; spacing: 7
                    Repeater {
                        model: [1, 3, 5, 10, 15, 25, 45, 60]
                        Btn { required property int modelData; label: modelData; onClicked: { tmV.ck.tmSetSecs(modelData * 60); tmV.ck.tmStart() } }
                    }
                }
                Row {
                    visible: !tmV.on
                    x: 172; y: 134; spacing: 7
                    Btn { label: "−1"; onClicked: tmV.step(-60) }
                    Btn { label: "+1"; onClicked: tmV.step(60) }
                    Btn { label: Tr.t("Start"); primary: true; onClicked: tmV.ck.tmStart() }
                }
                Row {
                    visible: tmV.on
                    x: 172; y: 114; spacing: 8
                    Btn { label: Tr.t("Cancel"); onClicked: tmV.ck.tmCancel() }
                    Btn { label: tmV.ck && tmV.ck.tmRun ? Tr.t("Pause") : Tr.t("Resume"); primary: true; onClicked: tmV.ck.tmRun ? tmV.ck.tmPause() : tmV.ck.tmStart() }
                    Btn { label: "+1:00"; onClicked: tmV.ck.tmAdd(60) }
                }
            }

            Item {
                id: shelfV
                anchors.fill: parent
                opacity: nb.view === "shelf" ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 180 } }
                readonly property var items: nb.nt ? nb.nt.shelf : []

                Rectangle {
                    visible: shelfV.items.length === 0 || (nb.nt && nb.nt.dropping)
                    x: 24; y: 44; width: parent.width - 48; height: 128; radius: 18
                    color: nb.nt && nb.nt.dropping ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                    border.width: 1.5; border.color: Qt.rgba(1, 1, 1, nb.nt && nb.nt.dropping ? 0.6 : 0.25)
                    Column {
                        anchors.centerIn: parent; spacing: 8
                        Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "folder"; size: 26; color: "white"; reactive: false; opacity: 0.8 }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: nb.nt && nb.nt.dropping ? Tr.t("Drop to keep it here") : Tr.t("Drag files here to keep them at hand")
                            color: Qt.rgba(1, 1, 1, 0.7); font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                        }
                    }
                }
                ListView {
                    id: shelfList
                    visible: shelfV.items.length > 0 && !(nb.nt && nb.nt.dropping)
                    x: 24; y: 46; width: parent.width - 48 - 96; height: 126
                    orientation: ListView.Horizontal
                    spacing: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: shelfV.items
                    delegate: Item {
                        id: sh
                        required property string modelData
                        readonly property string name: modelData.slice(modelData.lastIndexOf("/") + 1)
                        width: 84; height: 120
                        Rectangle { anchors.fill: parent; radius: 12; color: shMa.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent" }
                        FileGlyph {
                            id: shIcon
                            anchors.horizontalCenter: parent.horizontalCenter; y: 10
                            size: 52; thumb: true
                            entry: ({ n: sh.name, p: sh.modelData, dir: false })
                        }
                        Text {
                            x: 4; y: 70; width: parent.width - 8
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideMiddle
                            text: sh.name
                            color: "white"; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                        }
                        Item {
                            id: shDrag
                            Drag.dragType: Drag.None
                            Drag.supportedActions: Qt.CopyAction
                            Drag.mimeData: ({ "text/uri-list": "file://" + sh.modelData.split("/").map(encodeURIComponent).join("/") + "\r\n",
                                              "text/plain": sh.modelData })
                            Drag.imageSource: Fmt.isImage(sh.name) ? "file://" + sh.modelData : ""
                            Drag.onDragFinished: shDrag.Drag.active = false
                        }
                        MouseArea {
                            id: shMa
                            anchors.fill: parent
                            hoverEnabled: true
                            property real px: 0
                            property real py: 0
                            onPressed: m => { px = m.x; py = m.y }
                            onPositionChanged: m => {
                                if (pressed && !shDrag.Drag.active && Math.abs(m.x - px) + Math.abs(m.y - py) > 6) {
                                    shDrag.Drag.active = true
                                    Qt.callLater(() => shDrag.Drag.startDrag(Qt.CopyAction))
                                }
                            }
                            onClicked: Quickshell.execDetached(["xdg-open", sh.modelData])
                        }
                        Rectangle {
                            visible: shMa.containsMouse
                            x: parent.width - 22; y: 4; width: 18; height: 18; radius: 9
                            color: Qt.rgba(1, 1, 1, xMa.containsMouse ? 0.4 : 0.25)
                            Icon { anchors.centerIn: parent; name: "close"; size: 14; reactive: false; color: "white" }
                            MouseArea { id: xMa; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; onClicked: nb.nt.shelfRemove(sh.modelData) }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent; acceptedButtons: Qt.NoButton
                        onWheel: w => { shelfList.contentX = Math.max(0, Math.min(Math.max(0, shelfList.contentWidth - shelfList.width), shelfList.contentX - (w.angleDelta.y || w.angleDelta.x) / 2)) }
                    }
                }
                Column {
                    visible: shelfList.visible
                    anchors.right: parent.right; anchors.rightMargin: 22; y: 56
                    spacing: 10
                    Repeater {
                        model: [{ k: "drop", icon: "lazdrop", t: "LazDrop" }, { k: "clear", icon: "trash", t: Tr.tc("shelf", "Clear") }]
                        delegate: Item {
                            id: sb
                            required property var modelData
                            width: 84; height: 44
                            Rectangle { anchors.fill: parent; radius: 12; color: Qt.rgba(1, 1, 1, sbMa.pressed ? 0.24 : (sbMa.containsMouse ? 0.18 : 0.12)) }
                            Column {
                                anchors.centerIn: parent; spacing: 2
                                Icon { anchors.horizontalCenter: parent.horizontalCenter; name: sb.modelData.icon; size: 15; color: "white"; reactive: false }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: sb.modelData.t; color: "white"; font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.DemiBold }
                            }
                            MouseArea {
                                id: sbMa; anchors.fill: parent; hoverEnabled: true
                                onClicked: {
                                    if (sb.modelData.k === "drop") LocalIpc.run(["lazdrop", "share", nb.nt.shelf.join("\n")])
                                    else nb.nt.shelfClear()
                                }
                            }
                        }
                    }
                }
            }

            Item {
                id: mus
                anchors.fill: parent
                opacity: nb.view === "music" ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 180 } }
                readonly property var p: nb.nt ? nb.nt.p : null

                Timer {
                    interval: 500; repeat: true
                    running: nb.exp && nb.view === "music" && !!nb.nt && nb.nt.playing
                    onTriggered: if (mus.p && mus.p.positionSupported) mus.p.positionChanged()
                }
                RoundImg {
                    x: 24; y: 42; width: 124; height: 124; radius: 20; px: 256
                    source: nb.nt ? nb.nt.art : ""; visible: !!nb.nt && nb.nt.art !== ""
                    scale: nb.nt && nb.nt.playing ? 1 : 0.92
                    Behavior on scale { NumberAnimation { duration: Theme.dur(400); easing.type: Theme.ease(Easing.OutBack) } }
                }
                Rectangle {
                    visible: !nb.nt || nb.nt.art === ""
                    x: 24; y: 42; width: 124; height: 124; radius: 20; color: Qt.rgba(1, 1, 1, 0.14)
                    Icon { anchors.centerIn: parent; name: "music"; size: 40; color: "white"; reactive: false }
                }
                Column {
                    x: 172; y: nb.nt && nb.nt.lyricsOn && nb.nt.lyrNow !== "" ? 40 : 50
                    width: parent.width - 172 - 70; spacing: 2
                    Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: mus.p ? (mus.p.trackTitle || "Not Playing") : ""
                        color: "white"; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.Bold
                    }
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: mus.p ? (mus.p.trackArtist || "") : ""
                        color: Qt.rgba(1, 1, 1, 0.65); font.family: Theme.font; font.pixelSize: 14
                    }
                    Text {
                        id: lyrT
                        visible: !!nb.nt && nb.nt.lyricsOn && nb.nt.lyrNow !== ""
                        width: parent.width; elide: Text.ElideRight
                        text: nb.nt ? nb.nt.lyrNow : ""
                        color: "white"; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold
                        onTextChanged: lyrIn.restart()
                        ParallelAnimation {
                            id: lyrIn
                            NumberAnimation { target: lyrT; property: "opacity"; from: 0.15; to: 1; duration: 260; easing.type: Easing.OutCubic }
                            NumberAnimation { target: lyrShift; property: "y"; from: 6; to: 0; duration: Theme.dur(320); easing.type: Theme.ease(Easing.OutBack) }
                        }
                        transform: Translate { id: lyrShift }
                    }
                }
                Eq { x: parent.width - 48; y: 56; running: nb.exp && !!nb.nt && nb.nt.playing; barColor: Theme.green }
                Item {
                    x: 172; y: 108; width: parent.width - 172 - 24; height: 24
                    visible: !!mus.p && mus.p.length > 0
                    Rectangle {
                        y: 3; width: parent.width; height: 5; radius: 2.5; color: Qt.rgba(1, 1, 1, 0.25)
                        Rectangle {
                            height: parent.height; radius: 2.5; color: "white"
                            width: mus.p && mus.p.length > 0 ? parent.width * Math.max(0, Math.min(1, mus.p.position / mus.p.length)) : 0
                        }
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -7
                            enabled: !!mus.p && mus.p.canSeek && mus.p.positionSupported
                            onClicked: m => { mus.p.position = mus.p.length * Math.max(0, Math.min(1, (m.x - 7) / (width - 14))) }
                        }
                    }
                    Text { y: 13; text: mus.p && nb.nt ? nb.nt.fmt(mus.p.position) : ""; color: Qt.rgba(1, 1, 1, 0.55); font.family: Theme.font; font.pixelSize: Theme.tSubhead }
                    Text { y: 13; anchors.right: parent.right; text: mus.p && nb.nt ? "-" + nb.nt.fmt(mus.p.length - mus.p.position) : ""; color: Qt.rgba(1, 1, 1, 0.55); font.family: Theme.font; font.pixelSize: Theme.tSubhead }
                }
                Row {
                    x: 172 + (parent.width - 172 - 24 - width) / 2; y: 138
                    spacing: 22
                    Ctl { icon: "prev"; sz: 17; on: !!mus.p && mus.p.canGoPrevious; onClicked: mus.p.previous() }
                    Ctl { icon: nb.nt && nb.nt.playing ? "pause" : "play"; sz: 23; onClicked: mus.p.togglePlaying() }
                    Ctl { icon: "next"; sz: 17; on: !!mus.p && mus.p.canGoNext; onClicked: mus.p.next() }
                }
            }
        }
    }
}
