import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

Item {
    id: mp
    signal back()
    property bool active: false

    readonly property var sinkCands: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream)
    PwObjectTracker { objects: mp.sinkCands }
    readonly property var sinks: sinkCands.filter(n => n.audio)

    property var apps: []
    property string appsErr: ""
    Process {
        id: poll
        command: ["lazure-pactl", "-f", "json", "list", "sink-inputs"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const arr = JSON.parse(text)
                    mp.apps = arr.map(it => {
                        const p = it.properties || {}
                        let sum = 0, n = 0
                        for (const k in (it.volume || {})) { sum += it.volume[k].value; n++ }
                        return {
                            idx: it.index, muted: !!it.mute,
                            vol: n > 0 ? sum / n / 65536 : 0,
                            name: p["application.name"] || p["media.name"] || p["application.process.binary"] || "App",
                            icon: (p["application.icon_name"] || p["application.icon-name"] || p["application.process.binary"] || "").toLowerCase()
                        }
                    })
                    mp.appsErr = ""
                } catch (e) { mp.appsErr = "pactl output unreadable" }
            }
        }
        stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") mp.appsErr = text.trim().split("\n")[0] }
    }
    Timer {
        interval: 1000; repeat: true; triggeredOnStart: true
        running: mp.visible
        onTriggered: if (!poll.running) poll.running = true
    }
    function refreshSoon() { refreshT.restart() }
    Timer { id: refreshT; interval: 150; onTriggered: if (!poll.running) poll.running = true }
    function setVol(idx, v) {
        sendIdx = idx; sendV = v
        if (!sendT.running) sendT.start()
    }
    property int sendIdx: -1
    property real sendV: 0
    Timer { id: sendT; interval: 60; onTriggered: Quickshell.execDetached(["lazure-pactl", "set-sink-input-volume", String(mp.sendIdx), Math.round(mp.sendV * 100) + "%"]) }
    function toggleMute(idx) {
        Quickshell.execDetached(["lazure-pactl", "set-sink-input-mute", String(idx), "toggle"])
        refreshSoon()
    }
    function iconFor(nm) {
        if (nm === "") return ""
        if (Theme.userIcons[nm] !== undefined) return "file://" + Theme.userIcons[nm]
        return Quickshell.iconPath(nm, true)
    }

    height: col.height + 4

    component VSlider: Item {
        id: vs
        property real value: 0
        property bool muted: false
        signal moved(real v)
        height: 28
        readonly property real frac: Math.max(0, Math.min(1, value))
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 10; radius: 5; color: Theme.glassTrack }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: knob.x + knob.width / 2; height: 10; radius: 5
            color: vs.muted ? Theme.glassFg2 : "#f2f2f7"
        }
        GlassKnob {
            id: knob
            baseW: 36; height: 28
            plainIdle: true
            active: vsm.pressed
            anchors.verticalCenter: parent.verticalCenter
            x: vs.frac * (vs.width - baseW) - extra / 2
            Behavior on x { enabled: !vsm.pressed; NumberAnimation { duration: 100 } }
        }
        MouseArea {
            id: vsm
            anchors.fill: parent
            function setFrom(x) { vs.moved(Math.max(0, Math.min(1, (x - knob.baseW / 2) / (vs.width - knob.baseW)))) }
            onPressed: m => setFrom(m.x)
            onPositionChanged: m => { if (pressed) setFrom(m.x) }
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
                MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; onClicked: mp.back() }
            }
            Text {
                anchors.left: backBtn.right; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
                text: "Sound"; color: Theme.glassFg
                font.family: Theme.font; font.pixelSize: Theme.tTitle2; font.weight: Font.Bold
            }
        }

        Text { leftPadding: 6; text: "Output"; color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
        Item {
            width: parent.width
            height: Math.max(1, mp.sinks.length) * 44 + Math.max(0, mp.sinks.length - 1) * 6
            Repeater {
                model: mp.sinks
                delegate: Item {
                    id: sr
                    required property int index
                    required property var modelData
                    readonly property bool cur: Pipewire.defaultAudioSink === modelData
                    y: index * 50; width: parent.width; height: 44
                    Glass { anchors.fill: parent; radius: 22; hovered: sma.containsMouse; pressed: sma.pressed }
                    Rectangle { x: 6; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 16; color: sr.cur ? Theme.accent : Theme.glassOff
                        Icon { anchors.centerIn: parent; name: "volHigh"; size: 15; color: sr.cur ? "white" : Theme.glassFg } }
                    Text {
                        x: 50; width: parent.width - 80; anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight; text: sr.modelData.description || sr.modelData.nickname || sr.modelData.name
                        color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                    }
                    Icon { visible: sr.cur; anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter; name: "check"; size: 14; color: Theme.accent }
                    MouseArea { id: sma; anchors.fill: parent; hoverEnabled: true; onClicked: Pipewire.preferredDefaultAudioSink = sr.modelData }
                }
            }
        }

        Text { leftPadding: 6; text: "Apps"; color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
        Item {
            width: parent.width
            height: mp.apps.length === 0 ? 44 : mp.apps.length * 72 - 8
            Text {
                visible: mp.apps.length === 0
                anchors.centerIn: parent; width: parent.width - 20; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                text: mp.appsErr !== "" ? mp.appsErr : "No app is playing sound"; color: Theme.glassFg2
                font.family: Theme.font; font.pixelSize: Theme.tBody
            }
            Repeater {
                model: mp.apps
                delegate: Item {
                    id: ar
                    required property int index
                    required property var modelData
                    readonly property string ic: mp.iconFor(modelData.icon)
                    property real dragV: -1
                    Timer { id: dragT; interval: 1200; onTriggered: ar.dragV = -1 }
                    y: index * 72; width: parent.width; height: 64
                    Glass { anchors.fill: parent; radius: 22 }
                    Rectangle {
                        x: 12; y: 12; width: 40; height: 40; radius: 12; color: Theme.glassOff
                        Image {
                            anchors.centerIn: parent; width: 28; height: 28
                            visible: ar.ic !== ""
                            source: ar.ic
                            sourceSize: Qt.size(56, 56)
                            fillMode: Image.PreserveAspectFit
                        }
                        Icon { visible: ar.ic === ""; anchors.centerIn: parent; name: "music"; size: 16; color: Theme.glassFg }
                    }
                    Text {
                        x: 64; y: 10; width: parent.width - 64 - 56
                        elide: Text.ElideRight; text: ar.modelData.name
                        color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                    }
                    VSlider {
                        x: 64; y: 30; width: parent.width - 64 - 56
                        value: ar.dragV >= 0 ? ar.dragV : ar.modelData.vol
                        muted: ar.modelData.muted
                        onMoved: v => { ar.dragV = v; dragT.restart(); mp.setVol(ar.modelData.idx, v) }
                    }
                    Item {
                        anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        width: 36; height: 36
                        Rectangle { anchors.fill: parent; radius: 18; color: ar.modelData.muted ? Theme.accent : Theme.glassOff }
                        Icon { anchors.centerIn: parent; name: ar.modelData.muted ? "volMute" : "volLow"; size: 15; color: ar.modelData.muted ? "white" : Theme.glassFg }
                        MouseArea { anchors.fill: parent; onClicked: mp.toggleMute(ar.modelData.idx) }
                    }
                }
            }
        }
    }
}
