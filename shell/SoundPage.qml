import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

Item {
    id: pg
    property bool active: false
    property real radius: 24
    signal back
    signal openSettings
    signal openMixer

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
    PwObjectTracker { objects: pg.sinks.concat(pg.sink ? [pg.sink] : []).concat(pg.sources) }
    readonly property real vol: sink && sink.audio ? sink.audio.volume : 0
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var sources: Pipewire.nodes.values.filter(n => !n.isSink && !n.isStream && n.audio
                                                                && !/monitor|capture_internal/i.test(n.name || ""))

    property var btCards: []
    readonly property var btCard: btCards.length > 0 ? btCards[0] : null
    readonly property bool btMic: !!btCard && btCard.profile.indexOf("headset") === 0
    readonly property bool btOff: !!btCard && (btCard.profile === "off" || btCard.profile === "")
    property bool btBusy: false
    property var btKnown: null
    property bool reclaiming: false
    FileView {
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/bt-headphones"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const l = text().split("\n")[0].split("\t")
            pg.btKnown = l.length === 2 ? { mac: l[0], name: l[1] } : null
        }
        onLoadFailed: pg.btKnown = null
    }
    Process {
        id: reclaimP
        command: ["lazure-audio-reclaim", "now"]
        onExited: pg.reclaiming = false
    }
    function reclaim() { if (reclaiming) return; reclaiming = true; reclaimP.running = true }
    Process {
        id: btP
        command: ["sh", "-c", 'lazure-pactl list cards 2>/dev/null | awk \'/^Card #/{n="";d=""} /^[ \t]+Name: /{n=$2} /device.description = /{s=$0; sub(/.*= "/,"",s); sub(/"$/,"",s); d=s} /^[ \t]+Active Profile: /{if (n ~ /^bluez_card/) print n "\t" $3 "\t" d}\'']
        stdout: StdioCollector {
            onStreamFinished: {
                const out = []
                for (const l of text.split("\n")) {
                    const x = l.split("\t")
                    if (x.length >= 2 && x[0] !== "") out.push({ card: x[0], profile: x[1], name: x[2] || "Bluetooth" })
                }
                if (JSON.stringify(out) !== JSON.stringify(pg.btCards)) pg.btCards = out
            }
        }
    }
    Timer { interval: 2000; repeat: true; running: pg.active; triggeredOnStart: true; onTriggered: if (!btP.running) btP.running = true }
    function setProfile(on) {
        if (!btCard) return
        btBusy = true
        btBusyT.restart()
        Quickshell.execDetached(["sh", "-c", on
            ? 'for p in headset-head-unit headset-head-unit-msbc headset-head-unit-cvsd; do lazure-pactl set-card-profile "$1" $p 2>/dev/null && exit 0; done'
            : 'for p in a2dp-sink a2dp-sink-sbc_xq a2dp-sink-aac a2dp-sink-sbc; do lazure-pactl set-card-profile "$1" $p 2>/dev/null && exit 0; done', "_", btCard.card])
    }
    function setBtMic(on) { setProfile(on) }
    Timer { id: btBusyT; interval: 2500; onTriggered: { pg.btBusy = false; if (!btP.running) btP.running = true } }
    readonly property bool muted: !!sink && !!sink.audio && sink.audio.muted

    height: col.implicitHeight + 20

    Rectangle {
        anchors.fill: parent
        radius: pg.radius
        color: Theme.glassDark ? Qt.rgba(0.17, 0.17, 0.18, 0.58) : Qt.rgba(0.96, 0.96, 0.97, 0.66)
        border.width: 1
        border.color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
    }

    function nameOf(n) { return n ? (n.description || n.nickname || n.name || "") : "" }
    function iconOf(n) {
        const s = (nameOf(n) + " " + (n ? n.name : "")).toLowerCase()
        if (/head|airpods|buds|bluez|bluetooth/.test(s)) return "headphones"
        if (/hdmi|displayport|monitor|tv/.test(s)) return "computer"
        return "volHigh"
    }

    component Sep: Rectangle { width: parent ? parent.width : 0; height: 1; color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08) }
    component MenuRow: Item {
        id: mr
        property string text
        signal clicked()
        width: parent ? parent.width : 300
        height: 32
        Rectangle { anchors.fill: parent; radius: 10; color: mma.containsMouse ? Theme.glassHover : "transparent" }
        Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: mr.text; color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium }
        MouseArea { id: mma; anchors.fill: parent; hoverEnabled: true; onClicked: mr.clicked() }
    }

    Column {
        id: col
        x: 10; y: 10
        width: parent.width - 20
        spacing: 2

        Item {
            width: parent.width; height: 40
            Item {
                id: backB
                anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 28
                opacity: bma.containsMouse ? 1 : 0.55
                Icon { anchors.centerIn: parent; name: "back"; size: 12; color: Theme.glassFg; reactive: false }
                MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; onClicked: pg.back() }
            }
            Text {
                anchors.left: backB.right; anchors.leftMargin: 2; anchors.verticalCenter: parent.verticalCenter
                text: Tr.t("Sound")
                color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
            }
        }

        Item {
            id: row
            width: parent.width; height: 40
            Item {
                id: lo
                x: 10
                width: 22; height: parent.height
                Icon { anchors.centerIn: parent; name: pg.muted ? "volMute" : "volLow"; size: 13; color: Theme.glassFg2 }
                MouseArea { anchors.fill: parent; onClicked: if (pg.sink && pg.sink.audio) pg.sink.audio.muted = !pg.sink.audio.muted }
            }
            Icon {
                id: hi
                anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                name: "volHigh"; size: 18; color: Theme.glassFg2
            }
            Item {
                id: area
                anchors.left: lo.right; anchors.leftMargin: 8
                anchors.right: hi.left; anchors.rightMargin: 10
                height: parent.height
                readonly property real frac: Math.max(0, Math.min(1, pg.muted ? 0 : pg.vol))

                Rectangle {
                    width: parent.width; height: 10; radius: 5
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.glassTrack
                }
                Rectangle {
                    height: 10; radius: 5
                    anchors.verticalCenter: parent.verticalCenter
                    width: knob.x + knob.width / 2
                    color: "#f2f2f7"
                }
                GlassKnob {
                    id: knob
                    baseW: 36; height: 28
                    plainIdle: true
                    active: ma.pressed
                    anchors.verticalCenter: parent.verticalCenter
                    x: area.frac * (area.width - baseW) - extra / 2
                    Behavior on x { enabled: !ma.pressed; NumberAnimation { duration: 100 } }
                }
                MouseArea {
                    id: ma
                    anchors.fill: parent
                    function setFrom(mx) {
                        if (!pg.sink || !pg.sink.audio) return
                        pg.sink.audio.muted = false
                        pg.sink.audio.volume = Math.max(0, Math.min(1, (mx - knob.baseW / 2) / (area.width - knob.baseW)))
                    }
                    onPressed: mouse => setFrom(mouse.x)
                    onPositionChanged: mouse => { if (pressed) setFrom(mouse.x) }
                }
            }
        }

        Item { width: 1; height: 2 }
        Sep { x: 10; width: parent.width - 20 }
        Text {
            width: parent.width
            topPadding: 8; bottomPadding: 3; leftPadding: 10
            text: Tr.t("Output")
            color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
        }
        Text {
            visible: pg.sinks.length === 0
            leftPadding: 10; bottomPadding: 6
            text: Tr.t("No output device")
            color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
        }
        Repeater {
            model: pg.sinks
            delegate: Item {
                id: sr
                required property var modelData
                readonly property bool on: pg.sink === modelData
                width: col.width; height: 36
                Rectangle { anchors.fill: parent; radius: 10; color: sma.containsMouse ? Theme.glassHover : "transparent" }
                Rectangle {
                    id: dot
                    x: 6; anchors.verticalCenter: parent.verticalCenter
                    width: 26; height: 26; radius: 13
                    color: sr.on ? Theme.accent : (Theme.glassDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08))
                    Icon { anchors.centerIn: parent; name: pg.iconOf(sr.modelData); size: 13; color: sr.on ? "white" : Theme.glassFg; reactive: false }
                }
                Text {
                    anchors.left: dot.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 20
                    text: pg.nameOf(sr.modelData); elide: Text.ElideRight
                    color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                }
                MouseArea { id: sma; anchors.fill: parent; hoverEnabled: true; onClicked: Pipewire.preferredDefaultAudioSink = sr.modelData }
            }
        }

        Item {
            visible: !!pg.btKnown && pg.btCards.length === 0
            width: col.width; height: 46
            Rectangle { anchors.fill: parent; radius: 10; color: hereMa.containsMouse ? Theme.glassHover : "transparent" }
            Rectangle {
                id: hereDot
                x: 6; anchors.verticalCenter: parent.verticalCenter
                width: 26; height: 26; radius: 13
                color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)
                Icon { anchors.centerIn: parent; name: "headphones"; size: 13; color: Theme.glassFg; reactive: false }
            }
            Column {
                anchors.left: hereDot.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 20
                Text { width: parent.width; elide: Text.ElideRight; text: pg.btKnown ? pg.btKnown.name : ""; color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium }
                Text { text: pg.reclaiming ? Tr.t("Connecting…") : Tr.t("Not connected · click to use here"); color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead }
            }
            MouseArea { id: hereMa; anchors.fill: parent; hoverEnabled: true; onClicked: pg.reclaim() }
        }

        Item { width: 1; height: 2; visible: pg.sources.length > 1 }
        Sep { x: 10; width: parent.width - 20; visible: pg.sources.length > 1 }
        Text {
            visible: pg.sources.length > 1
            width: parent.width
            topPadding: 8; bottomPadding: 3; leftPadding: 10
            text: Tr.t("Input")
            color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
        }
        Repeater {
            model: pg.sources.length > 1 ? pg.sources : []
            delegate: Item {
                id: srr
                required property var modelData
                readonly property bool on: pg.source === modelData
                readonly property bool bt: /bluez/i.test(modelData.name || "")
                readonly property bool vi: (modelData.name || "") === "rnnoise_source"
                width: col.width; height: 36
                Rectangle { anchors.fill: parent; radius: 10; color: srma.containsMouse ? Theme.glassHover : "transparent" }
                Rectangle {
                    id: sdot
                    x: 6; anchors.verticalCenter: parent.verticalCenter
                    width: 26; height: 26; radius: 13
                    color: srr.on ? Theme.accent : (Theme.glassDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08))
                    Icon { anchors.centerIn: parent; name: srr.bt ? "headphones" : srr.vi ? "waveform" : "mic"; size: 13; color: srr.on ? "white" : Theme.glassFg; reactive: false }
                }
                Column {
                    anchors.left: sdot.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 20
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: srr.bt ? (pg.btCard ? pg.btCard.name : Tr.t("Bluetooth Microphone")) : srr.vi ? Tr.t("Voice Isolation") : pg.nameOf(srr.modelData)
                        color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                    }
                    Text {
                        visible: srr.bt || srr.vi
                        text: srr.vi ? Tr.t("Built-in microphone with noise reduction") : Tr.t("Switches to call quality while in use")
                        color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                    }
                }
                MouseArea { id: srma; anchors.fill: parent; hoverEnabled: true; onClicked: Pipewire.preferredDefaultAudioSource = srr.modelData }
            }
        }

        Item {
            visible: pg.btOff
            width: parent.width; height: 36
            Rectangle { anchors.fill: parent; radius: 10; color: bOffMa.containsMouse ? Theme.glassHover : "transparent" }
            Rectangle {
                id: offDot
                x: 6; anchors.verticalCenter: parent.verticalCenter
                width: 26; height: 26; radius: 13
                color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)
                Icon { anchors.centerIn: parent; name: "headphones"; size: 13; color: Theme.glassFg; reactive: false }
            }
            Column {
                anchors.left: offDot.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 20
                Text { width: parent.width; elide: Text.ElideRight; text: pg.btCard ? pg.btCard.name : ""; color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium }
                Text { text: pg.btBusy ? Tr.t("Switching…") : Tr.t("Connected · no audio – click to use"); color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead }
            }
            MouseArea { id: bOffMa; anchors.fill: parent; hoverEnabled: true; onClicked: pg.setProfile(false) }
        }

        Item {
            visible: !!pg.btCard && !pg.btOff
            width: parent.width; height: 46
            Rectangle {
                id: micDot
                x: 6; anchors.verticalCenter: parent.verticalCenter
                width: 26; height: 26; radius: 13
                color: pg.btMic ? Theme.accent : (Theme.glassDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08))
                Icon { anchors.centerIn: parent; name: "mic"; size: 13; color: pg.btMic ? "white" : Theme.glassFg; reactive: false }
            }
            Column {
                anchors.left: micDot.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 60
                Text { width: parent.width; elide: Text.ElideRight; text: Tr.t("Use Headphone Microphone"); color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium }
                Text { width: parent.width; elide: Text.ElideRight; text: pg.btBusy ? Tr.t("Switching…") : Tr.t("Lower audio quality while on"); color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead }
            }
            Toggle {
                anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                checked: pg.btMic
                onToggled: pg.setBtMic(!pg.btMic)
            }
        }

        Item { width: 1; height: 4 }
        Sep { x: 10; width: parent.width - 20 }
        Item { width: 1; height: 4 }
        MenuRow { text: Tr.t("App Volumes…"); onClicked: pg.openMixer() }
        MenuRow { text: Tr.t("Sound Settings…"); onClicked: pg.openSettings() }
    }
}
