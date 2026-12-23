import QtQuick
import Quickshell.Io

Item {
    id: pg
    property var pv: null
    property int page: 1
    property var size: ({ w: 612, h: 792 })
    property real zoomF: 1
    property int rot: 0
    property bool thumb: false
    property bool showHits: !thumb

    readonly property bool side: rot % 180 !== 0
    readonly property real pw: size.w * zoomF
    readonly property real ph: size.h * zoomF
    width: side ? ph : pw
    height: side ? pw : ph

    readonly property var steps: [36, 54, 72, 96, 120, 144, 192, 240, 288, 384]
    readonly property int dpi: {
        const want = 72 * zoomF * Screen.devicePixelRatio
        for (const s of steps) if (s >= want * 0.98) return s
        return steps[steps.length - 1]
    }
    property string src: ""
    property int srcDpi: 0
    onDpiChanged: renderT.restart()
    Component.onCompleted: renderT.restart()
    Timer { id: renderT; interval: pg.thumb ? 30 : 90; onTriggered: pg.render() }
    function render() {
        if (!pv || pv.cacheDir === "" || dpi === srcDpi) return
        if (proc.running) { renderT.restart(); return }
        pendingDpi = dpi
        proc.command = ["sh", "-c", 'mkdir -p "$4"; o="$4/p$2-r$3"; [ -s "$o.png" ] || pdftoppm -f "$2" -l "$2" -r "$3" -png -singlefile -aa yes -aaVector yes "$1" "$o.tmp" 2>/dev/null && mv -f "$o.tmp.png" "$o.png"; [ -s "$o.png" ] && echo "$o.png"',
                        "_", pv.path, "" + page, "" + dpi, pv.cacheDir]
        proc.running = true
    }
    property int pendingDpi: 0
    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: { const f = text.trim(); if (f !== "") { pg.src = "file://" + f; pg.srcDpi = pg.pendingDpi } }
        }
    }

    Item {
        id: paper
        width: pg.pw; height: pg.ph
        anchors.centerIn: parent
        rotation: pg.rot
        Rectangle {
            anchors.fill: parent; anchors.margins: -1
            radius: 2
            color: Qt.rgba(0, 0, 0, Theme.dark ? 0.5 : 0.16)
        }
        Rectangle { anchors.fill: parent; color: "white" }
        Image {
            anchors.fill: parent
            source: pg.src
            asynchronous: true; smooth: true; mipmap: pg.thumb
            fillMode: Image.Stretch
            cache: false
        }
        Repeater {
            model: {
                if (!pg.showHits || !pg.pv) return []
                const out = []
                const r = pg.pv.results
                for (let i = 0; i < r.length; i++) if (r[i].page === pg.page) for (const b of r[i].rects) out.push({ b: b, cur: i === pg.pv.resIdx })
                return out
            }
            delegate: Rectangle {
                required property var modelData
                x: modelData.b[0] * pg.zoomF - 1; y: modelData.b[1] * pg.zoomF - 1
                width: (modelData.b[2] - modelData.b[0]) * pg.zoomF + 2; height: (modelData.b[3] - modelData.b[1]) * pg.zoomF + 2
                radius: 2
                color: modelData.cur ? Qt.rgba(1, 0.62, 0.04, 0.55) : Qt.rgba(1, 0.86, 0.1, 0.42)
                border.width: modelData.cur ? 1 : 0; border.color: Theme.orange
            }
        }
    }
}
