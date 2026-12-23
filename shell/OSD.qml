import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire

Scope {
    id: o

    property string kind: "volume"
    property real level: 0
    property bool muted: false
    property bool want: false
    property bool ready: false
    readonly property bool alive: want || fadeT.running

    Timer { interval: 2000; running: true; onTriggered: o.ready = true }
    Timer { id: hideT; interval: 1500; onTriggered: o.want = false }
    Timer { id: fadeT; interval: 320 }

    onWantChanged: if (!want) fadeT.restart()

    property bool notchOn: true
    property bool notchHud: true
    FileView {
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/notch"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: o.notchOn = text().trim() !== "off"
    }
    FileView {
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/notch-hud"
        watchChanges: true; printErrors: false
        onFileChanged: reload()
        onLoaded: o.notchHud = text().trim() !== "off"
    }
    function show() {
        if (notchOn && notchHud) { LocalIpc.run(["notch", "hud", kind, String(level), muted ? "1" : "0"]); return }
        want = true
        hideT.restart()
    }

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: sink ? sink.audio : null
    PwObjectTracker { objects: o.sink ? [o.sink] : [] }

    function showVolume() {
        if (!audio) return
        kind = "volume"
        level = audio.volume
        muted = audio.muted
        show()
    }
    Connections {
        target: o.audio
        function onVolumeChanged() { if (o.ready) o.showVolume() }
        function onMutedChanged()  { if (o.ready) o.showVolume() }
    }

    IpcHandler {
        target: "osd"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function brightness(v: string): void {
            o.kind = "brightness"
            o.level = Math.max(0, Math.min(1, parseFloat(v) || 0))
            o.muted = false
            o.show()
        }
        function volume(): void { o.showVolume() }
    }

    readonly property string iconName: kind === "brightness"
        ? (level < 0.5 ? "sunLow" : "sunHigh")
        : (muted || level <= 0.001 ? "volMute" : (level < 0.5 ? "volLow" : "volHigh"))

    LazyLoader {
        active: o.alive

        PanelWindow {
            id: win
            anchors { bottom: true }
            margins { bottom: 130 }
            implicitWidth: 280
            implicitHeight: 64
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-osd"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            Glass {
                id: panel
                anchors.fill: parent
                radius: 32
                opacity: o.want ? 1 : 0
                scale: o.want ? 1 : 0.94
                transformOrigin: Item.Center
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                Icon {
                    x: 22; anchors.verticalCenter: parent.verticalCenter
                    name: o.iconName; size: 22; color: Theme.fg
                }
                Rectangle {
                    id: track
                    x: 62; width: parent.width - 62 - 26
                    height: 8; radius: 4
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.rgba(1, 1, 1, Theme.dark ? 0.20 : 0.45)
                    Rectangle {
                        height: parent.height; radius: 4
                        width: Math.max(parent.height, parent.width * Math.min(1, o.muted ? 0 : o.level))
                        color: Theme.dark ? "#f5f5f7" : "#ffffff"
                        Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }
    }
}
