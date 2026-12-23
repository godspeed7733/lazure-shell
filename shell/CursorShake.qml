import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: cs

    property bool enabled: true
    property string src: ""
    property real iw: 0
    property real ih: 0
    property real xh: 0
    property real yh: 0
    property real nom: 24
    property real px: 0
    property real py: 0
    property int level: 0
    property bool armed: false
    property bool shown: false

    readonly property real base: parseInt(Quickshell.env("XCURSOR_SIZE")) || 24
    readonly property real unit: base / Math.max(1, nom)
    property real k: 1
    Behavior on k { NumberAnimation { duration: cs.level > 0 ? 220 : 280; easing.type: Easing.OutCubic } }

    FileView {
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/cursor-shake"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: cs.enabled = text().trim() !== "off"
        onLoadFailed: cs.enabled = true
    }

    Process {
        id: daemon
        running: cs.enabled
        command: ["lazure-cursor-shake-daemon"]
        stdout: SplitParser {
            onRead: line => {
                const f = line.split(" ")
                switch (f[0]) {
                case "p": cs.px = +f[1]; cs.py = +f[2]; break
                case "g":
                    cs.level = +f[1]
                    if (cs.level > 0) cs.shown = true
                    cs.k = 1 + cs.level * 0.6
                    break
                case "h": cs.shown = false; cs.level = 0; cs.k = 1; break
                case "a": cs.armed = true; break
                case "d": cs.armed = false; break
                case "img":
                    if (f[1] === "-") { cs.src = ""; cs.iw = 24; cs.ih = 24; cs.xh = 4; cs.yh = 2; cs.nom = 24; break }
                    cs.src = "file://" + f[1] + "?" + Date.now()
                    cs.iw = +f[2]; cs.ih = +f[3]; cs.xh = +f[4]; cs.yh = +f[5]; cs.nom = +f[6] || 24
                    break
                }
            }
        }
        onExited: { cs.shown = false; cs.armed = false; if (cs.enabled) retry.restart() }
    }
    Timer { id: retry; interval: 3000; onTriggered: if (cs.enabled && !daemon.running) daemon.running = true }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: ov
            required property var modelData
            screen: modelData
            visible: cs.armed || cs.shown
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "cursor-shake"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            color: "transparent"
            mask: Region {}

            Item {
                visible: cs.shown
                x: cs.px - ov.modelData.x - cs.xh * cs.unit * cs.k
                y: cs.py - ov.modelData.y - cs.yh * cs.unit * cs.k
                width: (cs.src ? cs.iw : 24) * cs.unit * cs.k
                height: (cs.src ? cs.ih : 24) * cs.unit * cs.k

                Image {
                    anchors.fill: parent
                    visible: cs.src !== ""
                    source: cs.src
                    smooth: true
                    mipmap: true
                }
                Canvas {
                    anchors.fill: parent
                    visible: cs.src === ""
                    onWidthChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d"), s = width / 24
                        c.reset()
                        c.scale(s, s)
                        c.beginPath()
                        c.moveTo(4, 2); c.lineTo(4, 19); c.lineTo(8.5, 15); c.lineTo(11.5, 21.5)
                        c.lineTo(14, 20.5); c.lineTo(11, 14); c.lineTo(17, 14); c.closePath()
                        c.fillStyle = "black"; c.fill()
                        c.lineWidth = 1.4; c.strokeStyle = "white"; c.stroke()
                    }
                }
            }
        }
    }
}
