import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: so

    property string st: "idle"
    property string txt: ""
    property string heardTxt: ""
    property bool want: false
    readonly property bool alive: want || fadeT.running
    readonly property bool busy: st === "listening" || st === "thinking" || st === "heard"

    property real lvl: 0
    property bool voice: false
    Timer { id: voiceHold; interval: 500; onTriggered: so.voice = false }
    function setLevel(v) {
        lvl = v
        if (v > 0.32) { voice = true; voiceHold.restart() }
    }
    property bool voiceOn: true
    FileView {
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/sori.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { so.voiceOn = JSON.parse(text()).voice !== false } catch (e) {} }
    }
    readonly property bool showCard: st === "error" || st === "download" || st === "enroll" || ((st === "answer" || st === "done") && !voiceOn)

    Process {
        id: chan
        running: true
        command: ["sh", "-c", 'f="${XDG_RUNTIME_DIR:-/tmp}/sori-ui.fifo"; [ -p "$f" ] || { rm -f "$f"; mkfifo -m 600 "$f"; }; exec cat "$f"']
        stdout: SplitParser {
            onRead: line => {
                const p = line.split("\t")
                if (p[0] === "level") so.setLevel(parseFloat(p[1]) || 0)
                else if (p[0] === "state") so.setState(p[1] || "idle", p.slice(2).join("\t"))
            }
        }
        onExited: chanT.restart()
    }
    Timer { id: chanT; interval: 400; onTriggered: chan.running = true }

    Timer { id: hideT; onTriggered: so.want = false }
    Timer { id: fadeT; interval: 420 }
    onWantChanged: if (!want) fadeT.restart()

    function setState(s, t) {
        st = s
        txt = t || ""
        hideT.stop()
        if (s !== "listening") { voice = false; lvl = 0 }
        if (s === "idle" || s === "off") { want = false; heardTxt = ""; return }
        if (s === "listening" || s === "enroll" || s === "download") heardTxt = ""
        if (s === "heard") heardTxt = txt
        want = true
        if (s === "done") { hideT.interval = voiceOn ? 450 : Math.min(9000, 3500 + txt.length * 45); hideT.restart() }
        else if (s === "error") { hideT.interval = 6000; hideT.restart() }
        else if (s === "enroll" && txt === "done") { hideT.interval = 2500; hideT.restart() }
        else { hideT.interval = 30000; hideT.restart() }
    }

    IpcHandler {
        target: "sori"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function state(s: string, t: string): void { so.setState(s, t) }
        function talk(): void { so.setState("listening", ""); talkProc.running = false; talkProc.running = true }
        function enroll(): void { Quickshell.execDetached(["systemctl", "--user", "kill", "--kill-whom=main", "-s", "USR2", "sori.service"]) }
        function test(): void { so.setState("answer", "It's 12 degrees and partly cloudy.") ; so.heardTxt = "what's the weather today?" }
    }

    Process {
        id: talkProc
        command: ["sh", "-c", 'systemctl --user is-active -q sori.service || exit 3; '
                            + 'exec systemctl --user kill --kill-whom=main -s USR1 sori.service']
        onExited: code => { if (code !== 0) so.setState("error", "off") }
    }

    readonly property string title: {
        switch (st) {
        case "listening": return Tr.t("Listening…")
        case "thinking":  return Tr.t("Thinking…")
        case "heard":     return Tr.t("Thinking…")
        case "download":  return Tr.t("Downloading voice models…")
        case "enroll":    return txt === "done" ? Tr.t("Sori knows your voice now") : Tr.t("Say:")
        case "error":     return txt === "off" ? Tr.t("Sori is off") : Tr.t("Something went wrong")
        default:          return "Sori"
        }
    }
    readonly property string body: {
        if (st === "enroll") {
            if (txt === "done") return ""
            const p = txt.split("|")
            return "„" + (p[1] || "Sori") + "”"
        }
        if (st === "error") {
            if (txt === "off") return Tr.t("Switch Sori on in Settings › Sori.")
            if (txt === "enroll-timeout") return Tr.t("I didn't hear anything – try again from Settings.")
            if (txt.indexOf("model-dir|") === 0) return Tr.t("Sori's model folder isn't available – is the drive mounted?") + "\n" + txt.slice(10)
            if (txt.indexOf("no-space|") === 0) return Tr.t("Not enough free space for Sori's models:") + "\n" + txt.slice(9)
            return txt
        }
        if (st === "download") return txt
        if (st === "listening") return heardTxt
        return st === "heard" || st === "thinking" ? "" : txt
    }
    readonly property string enrollStep: st === "enroll" && txt !== "done" ? (txt.split("|")[0] || "") : ""

    PanelWindow {
            id: win
            visible: so.alive
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-sori"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region { item: so.showCard ? card : null }

            ShaderEffect {
                id: glow
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 190
                property real t: 0
                property real lift: so.voice ? 1 : 0
                Behavior on lift { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                property real lvlS: so.lvl
                Behavior on lvlS { NumberAnimation { duration: 140 } }
                property real level: so.st === "thinking" || so.st === "heard" ? 0.22 + 0.05 * Math.sin(t * 3.0)
                                   : (so.st === "listening" || so.st === "enroll" ? 0.04 + 0.30 * lift + 0.06 * lvlS : 0)
                property real mode: so.st === "thinking" || so.st === "heard" ? 1 : 0
                property real aspect: width / Math.max(1, height) * 0.08
                Behavior on mode { NumberAnimation { duration: Theme.dur(500) } }
                fragmentShader: Qt.resolvedUrl("sori.frag.qsb")
                opacity: so.want && (so.busy || so.st === "enroll") ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.dur(380); easing.type: Easing.OutCubic } }
                NumberAnimation on t { from: 0; to: 628.3; duration: Theme.dur(628300); loops: Animation.Infinite; running: glow.opacity > 0 }
            }

            Glass {
                id: card
                anchors { top: parent.top; right: parent.right; topMargin: 40; rightMargin: 12 }
                width: 380
                height: Math.max(76, col.implicitHeight + 28)
                radius: 22
                opacity: so.want && so.showCard ? 1 : 0
                scale: so.want && so.showCard ? 1 : 0.92
                transformOrigin: Item.TopRight
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 260; easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.3 } }
                Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                MouseArea { anchors.fill: parent; onClicked: so.want = false }

                Item {
                    id: orb
                    x: 16; y: 16
                    width: 44; height: 44
                    property real a: 0
                    property real pulse: 1
                    NumberAnimation on a { from: 0; to: 360; duration: so.st === "thinking" || so.st === "heard" ? 1600 : 5200; loops: Animation.Infinite; running: so.want }
                    SequentialAnimation on pulse {
                        running: so.want && (so.st === "listening" || so.st === "enroll"); loops: Animation.Infinite
                        NumberAnimation { to: 1.12; duration: Theme.dur(700); easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0.94; duration: Theme.dur(700); easing.type: Easing.InOutSine }
                    }
                    Rectangle {
                        anchors.fill: parent; radius: width / 2
                        color: Theme.dark ? "#16161c" : "#f2f1f7"
                        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                    }
                    Repeater {
                        model: [["#2ee6c8", 0], ["#8a5cff", 120], ["#ff7a59", 240]]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property real ang: (orb.a + modelData[1]) * Math.PI / 180
                            width: 24 * orb.pulse; height: width; radius: width / 2
                            x: orb.width / 2 - width / 2 + Math.cos(ang) * 6.5
                            y: orb.height / 2 - height / 2 + Math.sin(ang) * 6.5
                            color: modelData[0]
                            opacity: 0.78
                        }
                    }
                    Rectangle {
                        width: 12; height: 7; radius: 4; x: 10; y: 8; rotation: -25
                        color: Qt.rgba(1, 1, 1, 0.55)
                    }
                    visible: so.st !== "error"
                }
                Rectangle {
                    visible: so.st === "error"
                    x: 16; y: 16; width: 44; height: 44; radius: 22
                    color: Theme.danger
                    Text { anchors.centerIn: parent; text: "!"; color: "white"; font.family: Theme.font; font.pixelSize: 24; font.letterSpacing: Theme.tracking(24); font.weight: Font.Bold }
                }

                Column {
                    id: col
                    x: 72; y: 14
                    width: parent.width - 72 - 16
                    spacing: 3
                    Row {
                        spacing: 8
                        Text {
                            text: so.title
                            color: so.st === "error" ? Theme.danger : Theme.fg2
                            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                        }
                        Text { visible: so.enrollStep !== ""; text: so.enrollStep; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout }
                    }
                    Text {
                        visible: so.heardTxt !== "" && ["heard", "thinking", "answer", "done"].indexOf(so.st) >= 0
                        width: parent.width
                        text: "„" + so.heardTxt + "”"
                        color: Theme.fg2
                        font.family: Theme.font; font.pixelSize: Theme.tBody; font.italic: true
                        wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                    }
                    Text {
                        visible: text !== ""
                        width: parent.width
                        text: so.body
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: so.st === "enroll" ? 22 : 15
                        font.weight: so.st === "enroll" ? Font.Bold : Font.Medium
                        wrapMode: Text.Wrap; maximumLineCount: 8; elide: Text.ElideRight
                        lineHeight: 1.08
                    }
                    Row {
                        visible: (so.st === "listening" && so.heardTxt === "") || so.st === "thinking"
                        spacing: 4; height: 22
                        Repeater {
                            model: 5
                            delegate: Rectangle {
                                required property int index
                                width: 4; radius: 2
                                height: 6
                                anchors.verticalCenter: parent.verticalCenter
                                color: Theme.fg2
                                SequentialAnimation on height {
                                    running: so.want; loops: Animation.Infinite
                                    PauseAnimation { duration: index * 90 }
                                    NumberAnimation { to: so.st === "thinking" ? 8 : 16; duration: 260; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 5; duration: 260; easing.type: Easing.InOutSine }
                                }
                            }
                        }
                    }
                }
            }
        }
}
