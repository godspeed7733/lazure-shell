import QtQuick

Glass {
    id: p
    property string kind: "clock"
    property real pw: 160
    property real ph: 160
    property var wg: null
    readonly property real k: width / pw
    radius: Theme.widgetRadius * k
    veil: Math.max(Theme.widgetVeil, Theme.glassVeil)
    readonly property bool more: ["battery", "world", "upnext", "screentime", "sun", "moon", "network", "storage", "year"].indexOf(kind) >= 0
    readonly property bool tinted: Theme.widgetStyle === "tinted"
    readonly property bool wide: pw > 250
    readonly property date now: new Date()
    readonly property color fgC: Theme.glassFg
    readonly property color fg2C: Theme.glassFg2
    readonly property color faintC: Qt.rgba(1, 1, 1, 0.20)

    Rectangle {
        anchors.fill: parent; radius: p.radius
        visible: p.tinted && p.kind !== "weather" && p.kind !== "photos"
        color: Theme.glassDark ? Qt.rgba(0.09, 0.09, 0.12, 0.38) : Qt.rgba(1, 1, 1, 0.40)
    }
    Item {
        width: p.pw; height: p.ph
        scale: p.k; transformOrigin: Item.TopLeft

        Loader {
            anchors.fill: parent
            active: p.more
            sourceComponent: WidgetMore { w: p.wg; kind: p.kind; demo: true }
        }

        Item {
            visible: p.kind === "clock"
            anchors.fill: parent
            Item {
                visible: Math.abs(p.pw - p.ph) < 20
                anchors.centerIn: parent
                width: Math.min(p.pw, p.ph) - 20; height: width
                Rectangle { anchors.fill: parent; radius: width / 2; color: "#f2f2f7"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.1) }
                Repeater {
                    model: 12
                    delegate: Text {
                        required property int index
                        readonly property real a: (index + 1) * Math.PI / 6
                        x: parent.width / 2 + Math.sin(a) * parent.width * 0.37 - width / 2
                        y: parent.height / 2 - Math.cos(a) * parent.height * 0.37 - height / 2
                        text: index + 1; color: "#1d1d1f"
                        font.family: Theme.font; font.pixelSize: parent.width * 0.11; font.weight: Font.DemiBold
                    }
                }
                Rectangle {
                    x: parent.width / 2 - 2.5; y: parent.height / 2 - parent.height * 0.24
                    width: 5; height: parent.height * 0.26; radius: 2.5; color: "#1d1d1f"
                    transformOrigin: Item.Bottom
                    rotation: (p.now.getHours() % 12 + p.now.getMinutes() / 60) * 30
                }
                Rectangle {
                    x: parent.width / 2 - 2; y: parent.height / 2 - parent.height * 0.36
                    width: 4; height: parent.height * 0.38; radius: 2; color: "#1d1d1f"
                    transformOrigin: Item.Bottom
                    rotation: p.now.getMinutes() * 6
                }
                Rectangle {
                    x: parent.width / 2 - 0.75; y: parent.height / 2 - parent.height * 0.40
                    width: 1.5; height: parent.height * 0.46; color: Theme.orange
                    transformOrigin: Item.Bottom
                    rotation: 205
                }
                Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: Theme.orange }
            }
            Column {
                visible: Math.abs(p.pw - p.ph) >= 20
                anchors.centerIn: parent
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(p.now, "HH:mm"); color: p.fgC
                    font.family: Theme.font; font.pixelSize: p.ph * 0.42; font.weight: Font.Bold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: p.now.toLocaleDateString(Tr.loc, "dddd, d MMMM"); color: p.fg2C
                    font.family: Theme.font; font.pixelSize: Theme.tBody
                }
            }
        }

        Item {
            visible: p.kind === "weather"
            anchors.fill: parent
            readonly property bool tall: p.ph > 250
            Rectangle {
                anchors.fill: parent; radius: Theme.widgetRadius
                visible: p.tinted; opacity: 0.86
                gradient: Gradient {
                    GradientStop { position: 0; color: "#3b6fb6" }
                    GradientStop { position: 1; color: "#6d93c9" }
                }
            }
            Row {
                x: 16; y: 12
                spacing: 4
                Text { text: p.wg && p.wg.wxPlace ? p.wg.wxPlace.name : "London"; color: "white"; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold }
                Text { text: "↗"; color: Qt.rgba(1, 1, 1, 0.8); font.family: Theme.font; font.pixelSize: Theme.tSubhead; anchors.verticalCenter: parent.verticalCenter }
            }
            Text {
                x: 14; y: 28
                text: "12°"; color: "white"
                font.family: Theme.font; font.pixelSize: p.wide ? 50 : 44
                font.letterSpacing: Theme.tracking(p.wide ? 50 : 44); font.weight: Font.Light
            }
            Text { id: wxpG; x: parent.width - width - 14; y: 12; text: "☀️"; font.pixelSize: p.wide ? 30 : 24 }
            Column {
                x: 14; width: parent.width - 28; y: wxpG.y + wxpG.height + 4
                Text {
                    visible: p.wide
                    width: parent.width; horizontalAlignment: Text.AlignRight
                    text: Tr.tc("weather", "Clear"); color: "white"
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                }
                Text {
                    width: parent.width; horizontalAlignment: Text.AlignRight
                    text: p.wide ? "H:15°  L:6°" : "↑15°"
                    color: p.wide ? Qt.rgba(1, 1, 1, 0.75) : "white"
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                }
                Text {
                    visible: !p.wide
                    width: parent.width; horizontalAlignment: Text.AlignRight
                    text: "↓6°"; color: Qt.rgba(1, 1, 1, 0.75)
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                }
            }
            Column {
                visible: !p.wide
                x: 16; anchors.bottom: parent.bottom; anchors.bottomMargin: 12
                spacing: 6
                Column {
                    spacing: -1
                    Text { text: Tr.t("Precipitation"); color: "white"; font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.DemiBold }
                    Text { text: Tr.t("None for %1 days").arg(2); color: Qt.rgba(1, 1, 1, 0.75); font.family: Theme.font; font.pixelSize: Theme.tCaption }
                }
                Column {
                    spacing: -1
                    Text { text: Tr.t("Wind"); color: "white"; font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.DemiBold }
                    Text { text: "4 km/h NE"; color: Qt.rgba(1, 1, 1, 0.75); font.family: Theme.font; font.pixelSize: Theme.tCaption }
                }
            }
            Rectangle { id: wxpSep; visible: p.wide; x: 16; y: 88; width: parent.width - 32; height: 1; color: Qt.rgba(1, 1, 1, 0.18) }
            Row {
                id: wxpHours
                visible: p.wide
                x: 14; y: wxpSep.y + 10; width: parent.width - 28
                Repeater {
                    model: [["12", "☀️", 12], ["13", "☀️", 13], ["14", "⛅", 13], ["15", "⛅", 11], ["16", "☁️", 10], ["17", "☁️", 9]]
                    delegate: Column {
                        required property var modelData
                        width: wxpHours.width / 6
                        spacing: 3
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData[0] + ":00"; color: Qt.rgba(1, 1, 1, 0.8); font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.Medium }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData[1]; font.pixelSize: 19 }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData[2] + "°"; color: "white"; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold }
                    }
                }
            }
            Rectangle { id: wxpSep2; visible: parent.tall; x: 16; y: 176; width: parent.width - 32; height: 1; color: Qt.rgba(1, 1, 1, 0.18) }
            Column {
                visible: parent.tall
                x: 16; y: wxpSep2.y + 8; width: parent.width - 32
                Repeater {
                    model: [[1, "⛅", 9, 19, 0.0, 0.55], [2, "☁️", 6, 16, 0.0, 0.40],
                            [3, "⛅", 9, 19, 0.0, 0.55], [4, "☀️", 12, 21, 0.18, 0.75], [5, "🌧️", 9, 14, 0.0, 0.30]]
                    delegate: Item {
                        required property var modelData
                        width: parent.width; height: 26
                        Text { x: 0; width: 34; anchors.verticalCenter: parent.verticalCenter; text: Tr.loc.dayName(parent.modelData[0], Locale.ShortFormat); color: "white"; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium }
                        Text { x: 38; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData[1]; font.pixelSize: 16 }
                        Text { x: 66; width: 34; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData[2] + "°"; color: Qt.rgba(1, 1, 1, 0.7); font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium }
                        Rectangle {
                            x: 108; width: parent.width - 108 - 44; height: 4; radius: 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: Qt.rgba(1, 1, 1, 0.22)
                            Rectangle {
                                x: parent.width * parent.parent.modelData[4]
                                width: Math.max(4, parent.width * (parent.parent.modelData[5] - parent.parent.modelData[4]))
                                height: parent.height; radius: 2; color: Qt.rgba(1, 1, 1, 0.85)
                            }
                        }
                        Text { x: parent.width - 36; width: 36; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: parent.modelData[3] + "°"; color: "white"; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium }
                    }
                }
            }
        }

        Item {
            visible: p.kind === "calendar"
            anchors.fill: parent
            Column {
                visible: p.wide
                x: 16; y: 14
                Text { text: Tr.loc.dayName(p.now.getDay(), Locale.LongFormat).toUpperCase(); color: Theme.red; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Bold }
                Text { text: p.now.getDate(); color: p.fgC; font.family: Theme.font; font.pixelSize: 40; font.letterSpacing: Theme.tracking(40); font.weight: Font.Light }
                Text { text: Tr.t("No Events Today"); color: p.fg2C; font.family: Theme.font; font.pixelSize: Theme.tSubhead }
            }
            Item {
                id: grid
                x: p.wide ? p.pw - 176 : 10; y: 12
                width: p.wide ? 164 : p.pw - 20; height: p.ph - 24
                readonly property int first: (new Date(p.now.getFullYear(), p.now.getMonth(), 1).getDay() + 6) % 7
                readonly property int days: new Date(p.now.getFullYear(), p.now.getMonth() + 1, 0).getDate()
                Text { visible: !p.wide; text: p.now.toLocaleDateString(Tr.loc, "MMMM").toUpperCase(); color: Theme.red; font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.Bold }
                Grid {
                    y: p.wide ? 2 : 16
                    columns: 7
                    columnSpacing: 0; rowSpacing: 1
                    Repeater {
                        model: 7 + grid.first + grid.days
                        delegate: Item {
                            required property int index
                            readonly property int d: index - 7 - grid.first + 1
                            width: grid.width / 7; height: (grid.height - 18) / 7
                            Rectangle {
                                anchors.centerIn: parent
                                visible: parent.d === p.now.getDate()
                                width: Math.min(parent.width, parent.height) + 1; height: width; radius: width / 2; color: Theme.red
                            }
                            Text {
                                anchors.centerIn: parent
                                text: index < 7 ? Tr.loc.dayName((index + 1) % 7, Locale.NarrowFormat) : (parent.d >= 1 ? parent.d : "")
                                color: index < 7 ? p.fg2C : (parent.d === p.now.getDate() ? "white" : p.fgC)
                                font.family: Theme.font; font.pixelSize: 9; font.weight: index < 7 ? Font.Bold : Font.Medium
                            }
                        }
                    }
                }
            }
        }

        Item {
            visible: p.kind === "reminders"
            anchors.fill: parent
            Rectangle { x: 14; y: 14; width: 28; height: 28; radius: 14; color: Theme.blue
                Icon { anchors.centerIn: parent; name: "check"; size: 14; color: "white"; reactive: false } }
            Text { x: p.wide ? 150 - width : p.pw - width - 16; y: 10; text: "3"; color: p.fgC; font.family: Theme.font; font.pixelSize: Theme.tLargeTitle; font.letterSpacing: Theme.tracking(26); font.weight: Font.Bold }
            Column {
                x: 14; anchors.bottom: parent.bottom; anchors.bottomMargin: 14
                Text { text: Tr.t("Today"); color: p.fgC; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
                Text { text: Tr.t("Reminders"); color: Theme.blue; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
            }
            Column {
                visible: p.wide
                x: 170; y: 16; width: p.pw - 186
                spacing: 9
                Repeater {
                    model: ["Buy milk", "Call mum", "Finish report"]
                    delegate: Row {
                        required property string modelData
                        spacing: 8
                        Rectangle { width: 14; height: 14; radius: 7; color: "transparent"; border.width: 1.5; border.color: p.fg2C }
                        Text { text: Tr.t(modelData); color: p.fgC; font.family: Theme.font; font.pixelSize: Theme.tCallout }
                    }
                }
            }
            Rectangle { visible: p.wide; x: 160; y: 14; width: 1; height: p.ph - 28; color: p.faintC }
        }

        Item {
            visible: p.kind === "system"
            anchors.fill: parent
            Text { x: 14; y: 12; text: "CPU"; color: p.fg2C; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Bold }
            Text { x: 14; y: 26; text: "23%"; color: p.fgC; font.family: Theme.font; font.pixelSize: Theme.tTitle1; font.weight: Font.Bold }
            Row {
                x: 14; y: 62; height: 40
                spacing: 3
                Repeater {
                    model: [10, 18, 14, 30, 22, 35, 28, 16, 24, 40, 26, 19, 23, 31, 20, 27, 18, 36, 25, 23, 29, 15, 21, 33, 24, 18]
                    delegate: Rectangle {
                        required property int modelData
                        required property int index
                        visible: index < (p.wide ? 26 : 10)
                        anchors.bottom: parent.bottom
                        width: 9; height: modelData; radius: 2; color: Theme.green
                    }
                }
            }
            Row {
                x: 14; anchors.bottom: parent.bottom; anchors.bottomMargin: 14
                spacing: 16
                Column { Text { text: Tr.t("Memory"); color: p.fg2C; font.family: Theme.font; font.pixelSize: Theme.tCaption } Text { text: "6.1 GB"; color: p.fgC; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold } }
                Column { Text { text: Tr.t("Battery"); color: p.fg2C; font.family: Theme.font; font.pixelSize: Theme.tCaption } Text { text: "79%"; color: p.fgC; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold } }
            }
        }

        Item {
            visible: p.kind === "notes"
            anchors.fill: parent
            Text { x: 16; y: 14; text: Tr.t("Notes"); color: Theme.orange; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold }
            Text {
                x: 16; y: 38; width: p.pw - 32; height: p.ph - 50
                wrapMode: Text.WordWrap; elide: Text.ElideRight
                text: p.wg && p.wg.noteText !== "" ? p.wg.noteText : Tr.t("A quick note")
                color: p.fgC; font.family: Theme.font; font.pixelSize: Theme.tBody
            }
        }

        Item {
            visible: p.kind === "player"
            anchors.fill: parent
            Rectangle {
                x: 16; y: 16; width: 56; height: 56; radius: 10
                gradient: Gradient {
                    GradientStop { position: 0; color: "#ff6b8b" }
                    GradientStop { position: 1; color: "#7a3cff" }
                }
                Icon { anchors.centerIn: parent; name: "music"; size: 22; color: "white"; reactive: false }
            }
            Column {
                x: 84; y: 22
                Text { text: Tr.t("Song Title"); color: p.fgC; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold }
                Text { text: Tr.t("Artist"); color: p.fg2C; font.family: Theme.font; font.pixelSize: Theme.tCallout }
            }
            Rectangle { x: 16; y: 92; width: p.pw - 32; height: 4; radius: 2; color: p.faintC
                Rectangle { width: parent.width * 0.4; height: 4; radius: 2; color: p.fgC } }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; y: 116
                spacing: 34
                Text { text: "⏮"; color: p.fgC; font.pixelSize: 20 }
                Text { text: "▶"; color: p.fgC; font.pixelSize: Theme.tTitle1 }
                Text { text: "⏭"; color: p.fgC; font.pixelSize: 20 }
            }
        }

        Item {
            visible: p.kind === "photos"
            anchors.fill: parent
            Rectangle {
                anchors.fill: parent; radius: Theme.widgetRadius
                gradient: Gradient {
                    GradientStop { position: 0; color: "#2f6ea8" }
                    GradientStop { position: 0.55; color: "#7fb3d5" }
                    GradientStop { position: 0.56; color: "#3f7a52" }
                    GradientStop { position: 1; color: "#1f4a33" }
                }
            }
            Rectangle {
                x: p.pw * 0.68; y: p.ph * 0.14
                width: p.ph * 0.16; height: width; radius: width / 2
                color: "#ffd97a"
            }
            Canvas {
                anchors.fill: parent
                Component.onCompleted: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    ctx.fillStyle = "#2b5c42"
                    ctx.beginPath()
                    ctx.moveTo(0, height * 0.70)
                    ctx.lineTo(width * 0.30, height * 0.44)
                    ctx.lineTo(width * 0.58, height * 0.70)
                    ctx.closePath(); ctx.fill()
                    ctx.fillStyle = "#24503a"
                    ctx.beginPath()
                    ctx.moveTo(width * 0.42, height * 0.72)
                    ctx.lineTo(width * 0.74, height * 0.40)
                    ctx.lineTo(width, height * 0.72)
                    ctx.closePath(); ctx.fill()
                }
            }
        }

        Item {
            id: tm
            visible: p.kind === "timer"
            anchors.fill: parent
            readonly property real side: Math.min(p.pw, p.ph)
            Canvas {
                id: tmRing
                width: p.wide ? tm.side * 0.58 : tm.side * 0.62
                height: width
                x: p.wide ? 18 : (p.pw - width) / 2
                y: p.wide ? (p.ph - height) / 2 : 12
                antialiasing: true
                Component.onCompleted: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const cx = width / 2, cy = height / 2
                    const sw = Math.max(2, width * 0.09)
                    const r = cx - sw / 2 - 1
                    const top = -Math.PI / 2
                    const end = top - 0.65 * 2 * Math.PI
                    const c = Theme.orange
                    ctx.beginPath(); ctx.arc(cx, cy, r, end, top)
                    ctx.strokeStyle = Qt.rgba(c.r, c.g, c.b, 0.25); ctx.lineWidth = sw; ctx.stroke()
                    ctx.beginPath(); ctx.arc(cx, cy, r, top - 2 * Math.PI, end)
                    ctx.strokeStyle = c; ctx.lineWidth = sw; ctx.lineCap = "round"; ctx.stroke()
                }
            }
            Text {
                visible: !p.wide
                x: tmRing.x; y: tmRing.y; width: tmRing.width; height: tmRing.height
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                text: "04:12"; color: p.fgC
                font.family: Theme.font; font.pixelSize: 22; font.weight: Font.Medium
            }
            Text {
                visible: p.wide
                x: tmRing.x + tmRing.width + 18
                anchors.verticalCenter: parent.verticalCenter
                text: "04:12"; color: p.fgC
                font.family: Theme.font; font.pixelSize: 52; font.weight: Font.Light
            }
            Row {
                anchors.horizontalCenter: p.wide ? undefined : parent.horizontalCenter
                x: p.wide ? p.pw - width - 18 : 0
                y: p.wide ? p.ph - height - 16 : tmRing.y + tmRing.height + 10
                spacing: 10
                Repeater {
                    model: ["pause", "close"]
                    delegate: Rectangle {
                        required property string modelData
                        width: 30; height: 30; radius: 15
                        color: p.faintC
                        Icon { anchors.centerIn: parent; name: parent.modelData; size: 13; color: p.fgC; reactive: false }
                    }
                }
            }
        }
    }
}
