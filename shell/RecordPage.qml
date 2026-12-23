import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: rp
    signal back()
    signal toggleRec()
    property bool active: false
    property bool recording: false

    readonly property string confPath: Quickshell.env("HOME") + "/.local/state/lazure-settings/rec.conf"
    readonly property var defaults: ({ AREA: "screen", AUDIO: "off", QUALITY: "medium", FPS: "30", COUNTDOWN: "0", HW: "off" })
    property var cfg: Object.assign({}, defaults)

    FileView {
        path: rp.confPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const o = Object.assign({}, rp.defaults)
            for (const l of text().split("\n")) {
                const i = l.indexOf("=")
                if (i > 0) o[l.slice(0, i).trim()] = l.slice(i + 1).trim()
            }
            rp.cfg = o
        }
    }
    function setOpt(k, v) {
        const o = Object.assign({}, cfg)
        o[k] = v
        cfg = o
        const txt = Object.keys(o).map(x => x + "=" + o[x]).join("\n") + "\n"
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf %s "$2" > "$1"', "_", confPath, txt])
    }

    height: col.height + 4

    component Seg: Item {
        id: sg
        property var options: []
        property string value: ""
        signal pick(string k)
        height: 36
        Glass { anchors.fill: parent; radius: 18 }
        Row {
            anchors.fill: parent; anchors.margins: 3
            Repeater {
                model: sg.options
                delegate: Item {
                    required property var modelData
                    readonly property bool sel: sg.value === modelData.k
                    width: parent.width / Math.max(1, sg.options.length); height: parent.height
                    Rectangle { anchors.fill: parent; radius: height / 2; color: Theme.accent; opacity: parent.sel ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 140 } } }
                    Text {
                        anchors.centerIn: parent; text: parent.modelData.t
                        color: parent.sel ? "white" : Theme.glassFg
                        font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                    }
                    MouseArea { anchors.fill: parent; onClicked: sg.pick(parent.modelData.k) }
                }
            }
        }
    }

    Column {
        id: col
        width: parent.width
        spacing: 10

        Item {
            width: parent.width; height: 38
            Item {
                id: backBtn
                width: 38; height: 38
                Glass { anchors.fill: parent; radius: 19; hovered: bma.containsMouse; pressed: bma.pressed }
                Icon { anchors.centerIn: parent; name: "back"; size: 14; color: Theme.glassFg }
                MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; onClicked: rp.back() }
            }
            Text {
                anchors.left: backBtn.right; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
                text: "Record"; color: Theme.glassFg
                font.family: Theme.font; font.pixelSize: Theme.tTitle2; font.weight: Font.Bold
            }
        }

        Item {
            width: parent.width; height: 48
            Rectangle {
                anchors.fill: parent; radius: 24
                color: rp.recording ? Theme.danger : Theme.red
                opacity: ba.pressed ? 0.8 : 1
            }
            Row {
                anchors.centerIn: parent; spacing: 8
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: rp.recording ? 2 : 6; color: "white" }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: rp.recording ? "Stop Recording" : "Start Recording"; color: "white"
                    font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
                }
            }
            MouseArea { id: ba; anchors.fill: parent; onClicked: rp.toggleRec() }
        }

        Text { leftPadding: 6; text: "Area"; color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
        Seg {
            width: parent.width
            options: [{ k: "screen", t: "Screen" }, { k: "window", t: "Window" }, { k: "region", t: "Selection" }]
            value: rp.cfg.AREA
            onPick: k => rp.setOpt("AREA", k)
        }

        Text { leftPadding: 6; text: "Audio"; color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
        Seg {
            width: parent.width
            options: [{ k: "off", t: "None" }, { k: "system", t: "System" }, { k: "mic", t: "Mic" }, { k: "both", t: "System + Mic" }]
            value: rp.cfg.AUDIO
            onPick: k => rp.setOpt("AUDIO", k)
        }

        Text { leftPadding: 6; text: "Quality"; color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
        Seg {
            width: parent.width
            options: [{ k: "low", t: "Small" }, { k: "medium", t: "Medium" }, { k: "high", t: "High" }]
            value: rp.cfg.QUALITY
            onPick: k => rp.setOpt("QUALITY", k)
        }

        Text { leftPadding: 6; text: "Frame rate"; color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
        Seg {
            width: parent.width
            options: [{ k: "30", t: "30 fps" }, { k: "60", t: "60 fps" }]
            value: rp.cfg.FPS
            onPick: k => rp.setOpt("FPS", k)
        }

        Text { leftPadding: 6; text: "Countdown"; color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
        Seg {
            width: parent.width
            options: [{ k: "0", t: "None" }, { k: "3", t: "3 s" }, { k: "5", t: "5 s" }, { k: "10", t: "10 s" }]
            value: rp.cfg.COUNTDOWN
            onPick: k => rp.setOpt("COUNTDOWN", k)
        }

        Item {
            width: parent.width; height: 52
            Glass { anchors.fill: parent; radius: 22 }
            Text {
                x: 16; y: 9; text: "Hardware Encoding"; color: Theme.glassFg
                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
            }
            Text {
                x: 16; y: 28; text: "Uses the GPU (VAAPI) – less CPU load"; color: Theme.glassFg2
                font.family: Theme.font; font.pixelSize: Theme.tSubhead
            }
            Rectangle {
                id: sw
                anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                width: 44; height: 26; radius: 13
                readonly property bool on: rp.cfg.HW === "on"
                color: on ? Theme.green : Theme.glassOff
                Behavior on color { ColorAnimation { duration: 140 } }
                Rectangle {
                    y: 2; x: sw.on ? parent.width - width - 2 : 2
                    width: 22; height: 22; radius: 11; color: "white"
                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }
                MouseArea { anchors.fill: parent; onClicked: rp.setOpt("HW", sw.on ? "off" : "on") }
            }
        }

        Item {
            width: parent.width; height: 44
            Glass { anchors.fill: parent; radius: 22; hovered: oa.containsMouse; pressed: oa.pressed }
            Text {
                anchors.centerIn: parent; text: "Open Recordings Folder"; color: Theme.glassFg
                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
            }
            MouseArea {
                id: oa; anchors.fill: parent; hoverEnabled: true
                onClicked: Quickshell.execDetached(["sh", "-c", 'xdg-open "$HOME/Videos"'])
            }
        }
    }
}
