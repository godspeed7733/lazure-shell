import QtQuick

Column {
    id: v
    property int mode: 0
    property int selDay: 6
    property string openKey: ""
    spacing: 12

    Component.onCompleted: ScreenTime.loadWeek()
    onModeChanged: if (mode === 1) ScreenTime.loadWeek()

    readonly property var dayData: {
        void ScreenTime.rev
        if (mode === 0 || selDay === 6 || !ScreenTime.week[selDay]) return ScreenTime.today
        return ScreenTime.week[selDay].d
    }
    readonly property var weekTotals: {
        void ScreenTime.rev
        return ScreenTime.week.map((w, i) => i === ScreenTime.week.length - 1 ? ScreenTime.total(ScreenTime.today) : ScreenTime.total(w.d))
    }
    readonly property real weekAvg: {
        const t = weekTotals.filter(x => x > 0)
        return t.length ? t.reduce((a, b) => a + b, 0) / t.length : 0
    }
    readonly property var apps: {
        void ScreenTime.rev
        const sum = {}
        const src = mode === 1 && selDay < 0 ? ScreenTime.week.map((w, i) => i === ScreenTime.week.length - 1 ? ScreenTime.today : w.d) : [dayData]
        for (const d of src) for (const k in (d.apps || {})) sum[k] = (sum[k] || 0) + d.apps[k]
        return Object.keys(sum).map(k => ({ k: k, s: sum[k] })).sort((a, b) => b.s - a.s).slice(0, 12)
    }
    readonly property var notifs: {
        void ScreenTime.rev
        const n = dayData.notif || {}
        return Object.keys(n).map(k => ({ k: k, c: n[k] })).sort((a, b) => b.c - a.c).slice(0, 6)
    }
    readonly property real dayTotal: { void ScreenTime.rev; return ScreenTime.total(dayData) }

    function dayName(i) {
        const w = ScreenTime.week[i]
        if (!w) return ""
        const p = w.day.split("-"), d = new Date(+p[0], +p[1] - 1, +p[2])
        return Tr.loc.dayName(d.getDay(), Locale.NarrowFormat)
    }
    function dayTitle(i) {
        if (i === 6 || i < 0) return i < 0 ? Tr.t("This Week") : Tr.t("Today")
        const w = ScreenTime.week[i]
        if (!w) return ""
        const p = w.day.split("-"), d = new Date(+p[0], +p[1] - 1, +p[2])
        return d.toLocaleDateString(Tr.loc, "dddd, d MMMM")
    }

    Segmented {
        anchors.horizontalCenter: parent.horizontalCenter
        model: [Tr.t("Day"), Tr.t("Week")]
        currentIndex: v.mode
        onActivated: i => { v.mode = i; v.selDay = i === 1 ? -1 : 6 }
    }

    Rectangle {
        width: parent.width; height: 236; radius: 12
        color: Theme.card

        Column {
            x: 16; y: 14
            spacing: 2
            Text {
                text: v.mode === 0 ? Tr.t("Today") : (v.selDay < 0 ? Tr.t("Daily Average") : v.dayTitle(v.selDay))
                color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
            }
            Text {
                text: ScreenTime.fmt(v.mode === 1 && v.selDay < 0 ? v.weekAvg : v.dayTotal)
                color: Theme.fg; font.family: Theme.font; font.pixelSize: 28; font.letterSpacing: Theme.tracking(28); font.weight: Font.Bold
            }
        }

        Item {
            id: chart
            x: 16; y: 84
            width: parent.width - 32 - 34; height: 120
            readonly property var vals: v.mode === 0 ? (v.dayData.hours || []) : v.weekTotals
            readonly property int n: v.mode === 0 ? 24 : 7
            readonly property real unit: v.mode === 0 ? 3600 : 3600 * 4
            readonly property real maxV: {
                let m = unit
                for (const x of vals) m = Math.max(m, x)
                return Math.ceil(m / unit) * unit
            }
            Repeater {
                model: 3
                delegate: Item {
                    required property int index
                    y: chart.height * index / 2
                    width: chart.width; height: 1
                    Rectangle { width: parent.width; height: 1; color: Theme.stroke; opacity: index === 2 ? 1 : 0.6 }
                    Text {
                        x: parent.width + 6; anchors.verticalCenter: parent.verticalCenter
                        text: index === 2 ? "0" : ScreenTime.fmt(chart.maxV * (1 - index / 2))
                        color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCaption
                    }
                }
            }
            Row {
                visible: v.mode === 1 && v.weekAvg > 0
                y: chart.height * (1 - v.weekAvg / chart.maxV)
                spacing: 4
                Repeater { model: Math.max(0, Math.floor(chart.width / 8)); delegate: Rectangle { width: 4; height: 1.5; color: Theme.green } }
            }
            Row {
                anchors.bottom: parent.bottom
                spacing: v.mode === 0 ? 3 : 14
                readonly property real bw: (chart.width - spacing * (chart.n - 1)) / chart.n
                Repeater {
                    model: chart.n
                    delegate: Item {
                        id: bar
                        required property int index
                        readonly property real val: chart.vals[index] || 0
                        readonly property bool sel: v.mode === 1 && v.selDay === index
                        width: parent.bw; height: chart.height
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width; radius: Math.min(4, width / 2)
                            height: Math.max(bar.val > 0 ? 2 : 0, chart.height * bar.val / chart.maxV)
                            color: Theme.accent
                            opacity: v.mode === 1 && v.selDay >= 0 && !bar.sel ? 0.45 : 1
                            Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: v.mode === 1
                            onClicked: v.selDay = v.selDay === bar.index ? -1 : bar.index
                        }
                    }
                }
            }
            Repeater {
                model: v.mode === 0 ? [0, 6, 12, 18] : [0, 1, 2, 3, 4, 5, 6]
                delegate: Text {
                    required property int modelData
                    readonly property real bw: v.mode === 0 ? (chart.width - 3 * 23) / 24 : (chart.width - 14 * 6) / 7
                    x: v.mode === 0 ? modelData * (bw + 3) : modelData * (bw + 14) + bw / 2 - width / 2
                    y: chart.height + 5
                    text: v.mode === 0 ? (modelData < 10 ? "0" : "") + modelData : v.dayName(modelData)
                    color: v.mode === 1 && v.selDay === modelData ? Theme.fg : Theme.fg2
                    font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: v.mode === 1 && v.selDay === modelData ? Font.Bold : Font.Normal
                }
            }
        }
    }

    Text {
        leftPadding: 10; topPadding: 12
        text: Tr.t("Most Used")
        color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
    }
    Rectangle {
        width: parent.width; radius: 14
        height: appCol.implicitHeight + 12
        color: Theme.card
        Column {
            id: appCol
            x: 6; y: 6; width: parent.width - 12
            Text {
                visible: v.apps.length === 0
                width: parent.width; height: 44
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                text: Tr.t("No usage recorded yet")
                color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody
            }
            Repeater {
                model: v.apps
                delegate: Column {
                    id: ar
                    required property var modelData
                    required property int index
                    readonly property int lim: ScreenTime.limits[modelData.k] || 0
                    readonly property bool open: v.openKey === modelData.k
                    width: appCol.width
                    Item {
                        width: parent.width; height: 44
                        Rectangle { anchors.fill: parent; radius: 10; color: ama.containsMouse || ar.open ? Theme.hover : "transparent" }
                        Image {
                            id: aic
                            x: 8; anchors.verticalCenter: parent.verticalCenter
                            width: 26; height: 26; sourceSize: Qt.size(52, 52)
                            source: ScreenTime.iconOf(ar.modelData.k)
                            asynchronous: true
                        }
                        Text {
                            id: an
                            anchors.left: aic.right; anchors.leftMargin: 10; y: 6
                            width: parent.width * 0.45
                            text: ScreenTime.nameOf(ar.modelData.k); elide: Text.ElideRight
                            color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                        }
                        Rectangle {
                            anchors.left: an.left; y: 27
                            width: Math.max(4, (parent.width - an.x - 120) * ar.modelData.s / Math.max(1, v.apps[0].s)); height: 5; radius: 2.5
                            color: Theme.accent; opacity: 0.85
                        }
                        Row {
                            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            Rectangle {
                                visible: ar.lim > 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: limT.implicitWidth + 12; height: 18; radius: 9
                                color: ScreenTime.used(ar.modelData.k) >= ar.lim * 60 ? Theme.danger : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.2)
                                Text { id: limT; anchors.centerIn: parent; text: ScreenTime.fmt(ar.lim * 60); color: ScreenTime.used(ar.modelData.k) >= ar.lim * 60 ? "white" : Theme.accent; font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.DemiBold }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: ScreenTime.fmt(ar.modelData.s)
                                color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                            }
                        }
                        MouseArea { id: ama; anchors.fill: parent; hoverEnabled: true; onClicked: v.openKey = ar.open ? "" : ar.modelData.k }
                    }
                    Item {
                        visible: ar.open
                        width: parent.width; height: 40
                        Text {
                            x: 44; anchors.verticalCenter: parent.verticalCenter
                            text: Tr.t("Daily limit")
                            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                        Row {
                            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            Repeater {
                                model: [0, 15, 30, 60, 120, 180]
                                delegate: Rectangle {
                                    required property int modelData
                                    readonly property bool on: ar.lim === modelData
                                    width: chipT.implicitWidth + 16; height: 24; radius: 12
                                    color: on ? Theme.accent : (cma.containsMouse ? Theme.hover : "transparent")
                                    border.width: on ? 0 : 1; border.color: Theme.stroke
                                    Text { id: chipT; anchors.centerIn: parent; text: modelData === 0 ? Tr.t("Off") : ScreenTime.fmt(modelData * 60); color: parent.on ? "white" : Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium }
                                    MouseArea { id: cma; anchors.fill: parent; hoverEnabled: true; onClicked: ScreenTime.setLimit(ar.modelData.k, modelData) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Text {
        visible: v.notifs.length > 0
        leftPadding: 10; topPadding: 12
        text: Tr.t("Notifications")
        color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
    }
    Rectangle {
        visible: v.notifs.length > 0
        width: parent.width; radius: 14
        height: nCol.implicitHeight + 12
        color: Theme.card
        Column {
            id: nCol
            x: 6; y: 6; width: parent.width - 12
            Repeater {
                model: v.notifs
                delegate: Item {
                    required property var modelData
                    width: nCol.width; height: 36
                    Image {
                        id: nic
                        x: 8; anchors.verticalCenter: parent.verticalCenter
                        width: 22; height: 22; sourceSize: Qt.size(44, 44)
                        source: ScreenTime.iconOf(modelData.k); asynchronous: true
                    }
                    Text {
                        anchors.left: nic.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        text: ScreenTime.nameOf(modelData.k)
                        color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody
                    }
                    Text {
                        anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        text: modelData.c
                        color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                    }
                }
            }
        }
    }
}
