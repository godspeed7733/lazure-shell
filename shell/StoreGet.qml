import QtQuick

Item {
    id: g
    property var st: null
    property string appId: ""
    property bool big: false
    property bool onColor: false
    readonly property string phase: st ? st.stateOf(appId) : "get"
    readonly property real pct: st ? st.pctOf(appId) : -1
    readonly property color acc: Theme.accent

    implicitHeight: big ? 34 : 28
    implicitWidth: Math.max(big ? 96 : 70, row.implicitWidth + 28)
    width: implicitWidth; height: implicitHeight

    readonly property string label: {
        switch (phase) {
        case "installed": return "Open"
        case "update":    return "Update"
        case "queued":    return "Waiting"
        case "removing":  return "Removing…"
        case "working":   return pct >= 0 ? Math.round(pct * 100) + "%" : ""
        default:          return "Get"
        }
    }

    readonly property color bgColor: {
        const hv = ma.containsMouse
        if (onColor) {
            if (phase === "get" || phase === "update") return Qt.rgba(1, 1, 1, hv ? 1.0 : 0.9)
            if (phase === "installed") return Qt.rgba(1, 1, 1, hv ? 0.34 : 0.22)
            return Qt.rgba(0, 0, 0, 0.28)
        }
        if (phase === "get") return Qt.rgba(acc.r, acc.g, acc.b, hv ? 0.32 : 0.2)
        if (phase === "update") return hv ? Qt.lighter(acc, 1.12) : acc
        if (phase === "installed" && hv) return Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.2)
        return Theme.hover
    }
    readonly property color fgColor: {
        if (onColor) return phase === "get" || phase === "update" ? acc : "white"
        if (phase === "get") return acc
        if (phase === "update") return "white"
        if (phase === "queued" || phase === "removing") return Theme.fg2
        return Theme.fg
    }
    readonly property color ringColor: onColor ? "white" : acc

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: g.bgColor
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Item {
            id: ring
            visible: g.phase === "working"
            width: g.big ? 20 : 16; height: width
            anchors.verticalCenter: parent.verticalCenter
            Item {
                id: spin
                anchors.fill: parent
                RotationAnimator on rotation {
                    running: ring.visible && g.pct < 0
                    from: 0; to: 360; duration: Theme.dur(900); loops: Animation.Infinite
                }
                Canvas {
                    id: cv
                    anchors.fill: parent
                    onPaint: {
                        const c = getContext("2d")
                        c.reset()
                        const r = width / 2 - 1.5
                        c.lineWidth = 2
                        c.strokeStyle = Qt.rgba(g.ringColor.r, g.ringColor.g, g.ringColor.b, 0.3)
                        c.beginPath(); c.arc(width / 2, height / 2, r, 0, Math.PI * 2); c.stroke()
                        c.strokeStyle = g.ringColor
                        c.beginPath()
                        const sweep = g.pct >= 0 ? Math.max(0.04, g.pct) * Math.PI * 2 : Math.PI / 2
                        c.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + sweep)
                        c.stroke()
                    }
                    Connections { target: g; function onPctChanged() { cv.requestPaint() } }
                    Connections { target: g; function onRingColorChanged() { cv.requestPaint() } }
                }
            }
            Rectangle {
                anchors.centerIn: parent
                width: 5; height: 5; radius: 1.2
                color: g.ringColor
            }
        }
        Text {
            id: lbl
            visible: text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: g.label
            color: g.fgColor
            font.family: Theme.font; font.pixelSize: g.big ? 14 : 13; font.weight: Font.DemiBold
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        onClicked: {
            if (!g.st) return
            if (g.phase === "get") g.st.install(g.appId)
            else if (g.phase === "installed") g.st.launch(g.appId)
            else if (g.phase === "update") g.st.update(g.appId)
            else if (g.phase === "working" || g.phase === "queued") g.st.cancel(g.appId)
        }
    }
}
