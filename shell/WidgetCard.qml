// Adapted from liquidglass-kde-widgets (https://github.com/jaxparrow07/liquidglass-kde-widgets)
// Copyright (c) jaxparrow07, GPL-3.0. Modified for Lazure Shell.
import QtQuick

Glass {
    id: wc
    property var w: null
    property string kind: ""
    property real faceW: width
    property real faceH: height
    readonly property var clk: w.clock
    readonly property bool fluid: kind === "photos"
    readonly property bool tinted: Theme.widgetStyle === "tinted"

    radius: Theme.widgetRadius
    veil: Math.max(Theme.widgetVeil, Theme.glassVeil)

    property real shownW: 0
    property real shownH: 0
    property bool ready: false
    function sync() { shownW = faceW; shownH = faceH }
    Component.onCompleted: { sync(); ready = true }
    onFaceWChanged: faceChanged()
    onFaceHChanged: faceChanged()
    function faceChanged() {
        if (!ready) return
        if (fluid || !visible) sync(); else swap.restart()
    }
    SequentialAnimation {
        id: swap
        NumberAnimation { target: cont; property: "opacity"; to: 0; duration: Theme.dur(90); easing.type: Easing.InQuad }
        ScriptAction { script: wc.sync() }
        NumberAnimation { target: cont; property: "opacity"; to: 1; duration: Theme.dur(200); easing.type: Easing.OutCubic }
    }

    Rectangle {
        anchors.fill: parent
        radius: wc.radius
        visible: wc.tinted && wc.kind !== "weather" && wc.kind !== "photos"
        color: Theme.glassDark ? Qt.rgba(0.09, 0.09, 0.12, 0.38) : Qt.rgba(1, 1, 1, 0.40)
    }
    readonly property var sky: {
        const c = w.wxData ? w.wxData.current : null
        return w.wxGrad(c ? c.weather_code : 0, c ? c.is_day === 1 : true)
    }
    Rectangle {
        anchors.fill: parent
        radius: wc.radius
        visible: wc.kind === "weather" && opacity > 0
        opacity: wc.tinted ? 0.86 : 0
        Behavior on opacity { NumberAnimation { duration: 250 } }
        gradient: Gradient {
            GradientStop { position: 0; color: wc.sky[0] }
            GradientStop { position: 1; color: wc.sky[1] }
        }
    }

    Item {
        id: cont
        anchors.centerIn: parent
        width: wc.fluid ? wc.width : wc.shownW
        height: wc.fluid ? wc.height : wc.shownH
        scale: wc.fluid || width <= 0 || height <= 0 ? 1 : Math.min(wc.width / width, wc.height / height)
        Loader {
            anchors.fill: parent
            sourceComponent: ({ clock: clockC, weather: wxC, reminders: remC, calendar: calC, system: sysC, notes: notesC,
                                timer: timerC, photos: photosC, player: playerC })[wc.kind] || moreC
        }
    }

    Component { id: moreC; WidgetMore { w: wc.w; kind: wc.kind } }

    Component { id: timerC; TimerWidget {} }

    Component { id: photosC; PhotosWidget {} }

    Component {
        id: clockC
        ClockFace {
            txt: Theme.glassFg; txt2: Theme.glassFg2
            style: w.clockStyle
            date: clk.date
            h24: w.h24
            city: ["world", "bold", "ticks", "square"].indexOf(w.clockStyle) >= 0 ? w.clockCity : ""
            worldTime: w.worldTime
            worldRel: w.worldRel
            worldShort: w.worldShort
            zones: w.zones
        }
    }

    Component {
        id: wxC
        Item {
            id: wx
            readonly property bool wide: width > 250
            readonly property bool tall: height > 250
            readonly property var dd: w.wxData
            readonly property int code: dd ? dd.current.weather_code : 0
            readonly property bool day: dd ? dd.current.is_day === 1 : true
            readonly property int h0: {
                if (!dd) return 0
                const k = dd.current.time.slice(0, 13)
                const i = dd.hourly.time.findIndex(x => x.slice(0, 13) === k)
                return i < 0 ? 0 : i
            }
            readonly property int hours: (wide && dd !== null) ? 6 : 0
            function t(v) { return Math.round(v) + "°" }

            Row {
                x: 16; y: 12
                spacing: 4
                Text {
                    text: w.wxPlace.name
                    color: "white"
                    font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                }
                Text {
                    text: "↗"; color: Qt.rgba(1, 1, 1, 0.8)
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead; anchors.verticalCenter: parent.verticalCenter
                }
            }
            Text {
                x: 14; y: 28
                text: wx.dd ? wx.t(wx.dd.current.temperature_2m) : "–°"
                color: "white"
                font.family: Theme.font; font.pixelSize: wx.wide ? 50 : 44
                font.letterSpacing: Theme.tracking(wx.wide ? 50 : 44); font.weight: Font.Light
            }
            Text {
                id: wxGlyph
                x: parent.width - width - 14; y: 12
                text: wx.dd ? w.wxCode(wx.code) : ""
                font.pixelSize: wx.wide ? 30 : 24
            }
            Column {
                x: 14; width: parent.width - 28
                y: wxGlyph.y + wxGlyph.height + 4
                spacing: 0
                Text {
                    visible: wx.wide
                    width: parent.width; horizontalAlignment: Text.AlignRight
                    text: wx.dd ? Tr.tc("weather", w.wxLabel(wx.code)) : Tr.t("Loading…")
                    color: "white"
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                }
                Text {
                    visible: wx.wide
                    width: parent.width; horizontalAlignment: Text.AlignRight
                    text: wx.dd ? "H:" + wx.t(wx.dd.daily.temperature_2m_max[0]) + "  L:" + wx.t(wx.dd.daily.temperature_2m_min[0]) : ""
                    color: Qt.rgba(1, 1, 1, 0.75)
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                }
                Text {
                    visible: !wx.wide && wx.dd !== null
                    width: parent.width; horizontalAlignment: Text.AlignRight
                    text: wx.dd ? "↑" + wx.t(wx.dd.daily.temperature_2m_max[0]) : ""
                    color: "white"
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                }
                Text {
                    visible: !wx.wide && wx.dd !== null
                    width: parent.width; horizontalAlignment: Text.AlignRight
                    text: wx.dd ? "↓" + wx.t(wx.dd.daily.temperature_2m_min[0]) : ""
                    color: Qt.rgba(1, 1, 1, 0.75)
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                }
            }

            Column {
                visible: !wx.wide
                x: 16; width: parent.width - 32
                anchors.bottom: parent.bottom; anchors.bottomMargin: 12
                spacing: 6
                Column {
                    spacing: -1
                    Text {
                        text: Tr.t("Precipitation"); color: "white"
                        font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.DemiBold
                    }
                    Text {
                        text: w.wxPrecipText(); color: Qt.rgba(1, 1, 1, 0.75)
                        width: wx.width - 32; elide: Text.ElideRight
                        font.family: Theme.font; font.pixelSize: Theme.tCaption
                    }
                }
                Column {
                    spacing: -1
                    Text {
                        text: Tr.t("Wind"); color: "white"
                        font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.DemiBold
                    }
                    Text {
                        text: w.wxWindText(); color: Qt.rgba(1, 1, 1, 0.75)
                        font.family: Theme.font; font.pixelSize: Theme.tCaption
                    }
                }
            }

            Rectangle {
                id: wxSep
                visible: wx.wide
                x: 16; y: 88; width: parent.width - 32; height: 1
                color: Qt.rgba(1, 1, 1, 0.18)
            }
            Row {
                id: wxHours
                visible: wx.wide && wx.dd !== null
                x: 14; y: wxSep.y + 10
                width: parent.width - 28
                Repeater {
                    model: wx.hours
                    delegate: Column {
                        required property int index
                        readonly property int hi: wx.h0 + index
                        width: wxHours.width / wx.hours
                        spacing: 3
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: wx.dd.hourly.time[hi].slice(11, 13) + ":00"
                            color: Qt.rgba(1, 1, 1, 0.8)
                            font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.Medium
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: w.wxCode(wx.dd.hourly.weather_code[hi]); font.pixelSize: 19
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: wx.t(wx.dd.hourly.temperature_2m[hi])
                            color: "white"
                            font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold
                        }
                    }
                }
            }

            Rectangle {
                id: wxSep2
                visible: wx.tall
                x: 16; y: 176; width: parent.width - 32; height: 1
                color: Qt.rgba(1, 1, 1, 0.18)
            }
            Column {
                visible: wx.tall && wx.dd !== null
                x: 16; y: wxSep2.y + 8
                width: parent.width - 32
                spacing: 0
                Repeater {
                    model: wx.tall && wx.dd ? Math.min(5, wx.dd.daily.time.length - 1) : 0
                    delegate: Item {
                        required property int index
                        readonly property int di: index + 1
                        readonly property real lo: wx.dd.daily.temperature_2m_min[di]
                        readonly property real hi: wx.dd.daily.temperature_2m_max[di]
                        width: parent.width; height: 26
                        Text {
                            x: 0; anchors.verticalCenter: parent.verticalCenter
                            width: 34
                            text: w.wxDayName(wx.dd.daily.time[parent.di])
                            color: "white"
                            font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                        }
                        Text {
                            x: 38; anchors.verticalCenter: parent.verticalCenter
                            text: w.wxCode(wx.dd.daily.weather_code ? wx.dd.daily.weather_code[parent.di] : 3)
                            font.pixelSize: 16
                        }
                        Text {
                            x: 66; width: 34; anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            text: wx.t(parent.lo); color: Qt.rgba(1, 1, 1, 0.7)
                            font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                        }
                        Rectangle {
                            x: 108; width: parent.width - 108 - 44; height: 4; radius: 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: Qt.rgba(1, 1, 1, 0.22)
                            Rectangle {
                                readonly property real wlo: w.wxWeekLo
                                readonly property real whi: w.wxWeekHi
                                readonly property real span: Math.max(1, whi - wlo)
                                x: parent.width * (parent.parent.lo - wlo) / span
                                width: Math.max(4, parent.width * (parent.parent.hi - parent.parent.lo) / span)
                                height: parent.height; radius: 2
                                color: Qt.rgba(1, 1, 1, 0.85)
                            }
                        }
                        Text {
                            x: parent.width - 36; width: 36; anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            text: wx.t(parent.hi); color: "white"
                            font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                        }
                    }
                }
            }
        }
    }

    Component {
        id: calC
        Item {
            id: cal
            readonly property bool wide: width > 250
            readonly property var evs: { w.calEvents; w.calCals; return w.eventsOn(clk.date) }

            Text {
                visible: !cal.wide
                x: 16; y: 10
                text: Tr.loc.monthName(clk.date.getMonth(), Locale.LongFormat).toUpperCase()
                color: Theme.red
                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Bold
            }
            MiniMonth {
                txt: Theme.glassFg; txt2: Theme.glassFg2
                visible: !cal.wide
                x: (parent.width - width) / 2; y: 28
                year: clk.date.getFullYear(); month: clk.date.getMonth()
                showTitle: false; cell: 18
            }

            Column {
                visible: cal.wide
                x: 16; y: 14; width: 150
                spacing: 0
                Text {
                    text: Tr.loc.toString(clk.date, "dddd").toUpperCase()
                    color: Theme.red
                    font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Bold
                }
                Text {
                    text: clk.date.getDate()
                    color: Theme.glassFg
                    font.family: Theme.font; font.pixelSize: 44; font.letterSpacing: Theme.tracking(44); font.weight: Font.Bold
                }
                Text {
                    visible: cal.evs.length === 0
                    topPadding: 6
                    text: "No Events Today"
                    color: Theme.glassFg2
                    font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                }
                Repeater {
                    model: cal.wide ? cal.evs.slice(0, 2) : []
                    delegate: Row {
                        required property var modelData
                        topPadding: 4
                        spacing: 6
                        Rectangle { width: 3; height: 28; radius: 1.5; color: modelData.color }
                        Column {
                            Text {
                                width: 134; elide: Text.ElideRight
                                text: modelData.title; color: Theme.glassFg
                                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                            }
                            Text {
                                text: modelData.allDay ? "All day" : Tr.loc.toString(new Date(modelData.s), w.h24 ? "HH:mm" : "h:mm AP")
                                color: Theme.glassFg2
                                font.family: Theme.font; font.pixelSize: Theme.tSubhead
                            }
                        }
                    }
                }
            }
            Column {
                visible: cal.wide
                x: parent.width - width - 14; y: 7
                spacing: 1
                Text {
                    x: 2
                    text: Tr.loc.monthName(clk.date.getMonth(), Locale.LongFormat).toUpperCase()
                    color: Theme.red
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead
                    font.weight: Font.Bold; font.letterSpacing: 0.4
                }
                MiniMonth {
                    txt: Theme.glassFg; txt2: Theme.glassFg2
                    year: clk.date.getFullYear(); month: clk.date.getMonth()
                    showTitle: false; cell: 19
                }
            }
        }
    }

    Component {
        id: remC
        Item {
            id: rem
            readonly property bool wide: width > 250
            readonly property var due: { w.remItems; clk.date; return w.remDueToday() }
            readonly property int open: { w.remItems; return w.remOpen() }
            readonly property real headW: wide ? 124 : width

            Item {
                id: head
                x: 16; y: 14
                width: rem.headW - 16; height: rem.wide ? parent.height - 28 : 64

                Rectangle {
                    id: badge
                    width: 30; height: 30; radius: 15
                    color: Theme.blue
                    Icon { anchors.centerIn: parent; name: "check"; size: 15; color: "white"; reactive: false }
                }
                Text {
                    id: cntT
                    anchors.left: badge.right; anchors.leftMargin: 10
                    anchors.verticalCenter: badge.verticalCenter
                    visible: rem.due.length > 0
                    text: rem.due.length
                    color: Theme.glassFg
                    font.family: Theme.font; font.pixelSize: 30
                    font.letterSpacing: Theme.tracking(30); font.weight: Font.Bold
                }
                Text {
                    anchors.top: badge.bottom; anchors.topMargin: 8
                    width: parent.width; elide: Text.ElideRight
                    text: Tr.t("Today")
                    color: Theme.glassFg
                    font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                }
            }

            Item {
                id: body
                x: rem.wide ? rem.headW : 16
                y: rem.wide ? 16 : 84
                width: parent.width - x - 14
                height: parent.height - y - 12

                Text {
                    visible: rem.due.length === 0
                    width: parent.width; wrapMode: Text.Wrap
                    anchors.verticalCenter: rem.wide ? parent.verticalCenter : undefined
                    text: rem.open > 0 ? Tr.t("Nothing due today") : Tr.t("All done")
                    color: Theme.glassFg2
                    font.family: Theme.font; font.pixelSize: Theme.tBody
                }
                Column {
                    width: parent.width
                    spacing: rem.wide ? 8 : 6
                    Repeater {
                        model: rem.due.slice(0, rem.wide ? 4 : 2)
                        delegate: Item {
                            id: row
                            required property var modelData
                            readonly property bool late: modelData.due < Date.now()
                            width: body.width
                            height: rem.wide ? 26 : 18

                            Rectangle {
                                id: dot
                                y: 2; width: 13; height: 13; radius: 6.5
                                color: "transparent"
                                border.width: 1.5
                                border.color: row.late ? Theme.danger : Theme.blue
                            }
                            Text {
                                id: ttl
                                anchors.left: dot.right; anchors.leftMargin: 8
                                anchors.right: parent.right
                                elide: Text.ElideRight
                                text: row.modelData.title; color: Theme.glassFg
                                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                            }
                            Text {
                                visible: rem.wide
                                anchors.left: ttl.left; anchors.top: ttl.bottom
                                text: Tr.loc.toString(new Date(row.modelData.due), w.h24 ? "HH:mm" : "h:mm AP")
                                color: row.late ? Theme.danger : Theme.glassFg2
                                font.family: Theme.font; font.pixelSize: Theme.tSubhead
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: sysC
        Item {
            id: act
            readonly property bool wide: width > 250
            readonly property real cx: 14
            readonly property real cwid: (wide ? 168 : width) - 14 - 30
            readonly property real chTop: 74
            readonly property real chH: height - chTop - 26

            Text {
                x: 16; y: 12
                text: "CPU"; color: Theme.blue
                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Bold
            }
            Text {
                x: 14; y: 26
                text: Math.round(w.cpu * 100) + "%"
                color: Theme.glassFg
                font.family: Theme.font; font.pixelSize: 34; font.letterSpacing: Theme.tracking(34); font.weight: Font.Bold
            }
            Repeater {
                model: 3
                delegate: Item {
                    required property int index
                    x: act.cx; width: act.cwid + 24
                    y: act.chTop + index * act.chH / 2
                    Rectangle { width: act.cwid; height: 1; color: Theme.glassOff }
                    Text {
                        x: act.cwid + 4; y: -6
                        text: index === 0 ? "100" : (index === 1 ? "50" : "0")
                        color: Theme.glassFg2
                        font.family: Theme.font; font.pixelSize: Theme.tCaption
                    }
                }
            }
            Row {
                x: act.cx; y: act.chTop
                height: act.chH
                layoutDirection: Qt.RightToLeft
                width: act.cwid
                spacing: 1
                Repeater {
                    model: w.cpuHist.slice().reverse()
                    delegate: Item {
                        required property real modelData
                        width: (act.cwid - 29) / 30; height: act.chH
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width; radius: Math.min(2, width / 2)
                            height: Math.max(2, parent.height * modelData)
                            color: Theme.blue
                            Behavior on height { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }
            Text {
                x: act.cx; y: parent.height - 18
                text: "90s ago"; color: Theme.glassFg2
                font.family: Theme.font; font.pixelSize: Theme.tCaption
            }
            Text {
                x: act.cx + act.cwid - width; y: parent.height - 18
                text: "now"; color: Theme.glassFg2
                font.family: Theme.font; font.pixelSize: Theme.tCaption
            }

            Rectangle {
                visible: act.wide
                x: 168; y: 16; width: 1; height: parent.height - 32
                color: Theme.glassOff
            }
            Column {
                visible: act.wide
                x: 184; y: 22; width: parent.width - 184 - 16
                spacing: 16
                Repeater {
                    model: [
                        { n: "Memory", v: () => w.mem, c: Theme.purple },
                        { n: "Battery", v: () => w.bat >= 0 ? w.bat / 100 : 0, c: Theme.green, show: () => w.bat >= 0 }
                    ]
                    delegate: Column {
                        required property var modelData
                        width: parent.width; spacing: 6
                        visible: modelData.show === undefined || modelData.show()
                        Row {
                            width: parent.width
                            Text {
                                width: parent.width - 44
                                text: modelData.n; color: Theme.glassFg2
                                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                            }
                            Text {
                                width: 44; horizontalAlignment: Text.AlignRight
                                text: Math.round(modelData.v() * 100) + "%"; color: Theme.glassFg
                                font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
                            }
                        }
                        Rectangle {
                            width: parent.width; height: 8; radius: 4
                            color: Theme.glassTrack
                            Rectangle {
                                height: parent.height; radius: 4
                                width: Math.max(parent.height, parent.width * Math.min(1, modelData.v()))
                                color: modelData.c
                                Behavior on width { NumberAnimation { duration: Theme.dur(400); easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: notesC
        Item {
            Text {
                x: 16; y: 12
                text: "Notes"; color: Theme.orange
                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
            }
            TextEdit {
                id: te
                x: 16; y: 34
                width: parent.width - 32; height: parent.height - 46
                wrapMode: TextEdit.Wrap
                color: Theme.glassFg
                selectionColor: Theme.highlight
                font.family: Theme.font; font.pixelSize: Theme.tBody
                clip: true
                text: w.noteText
                onTextChanged: if (activeFocus && text !== w.noteText) { w.noteText = text; w.saveNote() }
                Text {
                    visible: te.text === "" && !te.activeFocus
                    text: Tr.t("Click to write…"); color: Theme.glassFg2
                    font: te.font
                }
            }
            MouseArea {
                anchors.fill: parent
                z: -1
                onClicked: te.forceActiveFocus()
            }
        }
    }

    Component {
        id: playerC
        PlayerCard {
            p: w.player
            lines: w.lyricLines
            idx: w.lyricIdx
            lyricState: w.lyricState
        }
    }
}
