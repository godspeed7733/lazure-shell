import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io
import "fmt.js" as Fmt

Item {
    id: v
    property string path: ""
    property bool busy: false
    property string busyText: Tr.t("Saving…")
    readonly property bool dirty: from > 0 || to < 1
    property real from: 0
    property real to: 1
    readonly property real len: Math.max(1, player.duration)
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState

    function revert() { from = 0; to = 1 }
    function seek(f) { player.position = Math.max(0, Math.min(1, f)) * len }
    function toggle() {
        if (playing) { player.pause(); return }
        if (player.position < from * len - 50 || player.position >= to * len - 50) seek(from)
        player.play()
    }
    function key(e, cmd) {
        if (e.key === Qt.Key_Space) toggle()
        else if (e.key === Qt.Key_Left) { player.pause(); seek(Math.max(from, (player.position - 100) / len)) }
        else if (e.key === Qt.Key_Right) { player.pause(); seek(Math.min(to, (player.position + 100) / len)) }
        else return false
        return true
    }
    function save(then) {
        if (!dirty) { then(); return }
        player.pause()
        busy = true
        cut.then = then
        cut.total = (to - from) * len / 1000
        cut.command = ["lazure-video", "trim", path, from > 0 ? (from * len / 1000).toFixed(3) : "0", (to * len / 1000).toFixed(3)]
        cut.running = true
    }
    Process {
        id: cut
        property var then: null
        property real total: 1
        stdout: SplitParser { onRead: l => v.busyText = Tr.t("Saving…") + " " + Math.min(99, Math.round(parseFloat(l) / cut.total * 100)) + "%" }
        onExited: code => {
            v.busy = false; v.busyText = Tr.t("Saving…")
            if (code === 0) then()
            else { Quickshell.execDetached(["notify-send", "-i", "media-record", Tr.t("The recording couldn’t be trimmed"), Fmt.base(v.path)]); player.source = ""; player.source = "file://" + v.path; player.pause() }
        }
    }

    readonly property int count: 12
    property var strip: []
    Process {
        running: v.path !== ""
        command: ["sh", "-c", 'd="${XDG_RUNTIME_DIR:-/tmp}/lazure-trim"; rm -rf "$d"; exec lazure-video strip "$1" "$d" "$2"', "_", v.path, v.count]
        stdout: SplitParser { onRead: l => v.strip = v.strip.concat([l]) }
    }

    MediaPlayer {
        id: player
        source: v.path !== "" ? "file://" + v.path : ""
        videoOutput: out
        audioOutput: AudioOutput {}
        Component.onCompleted: pause()
        onPositionChanged: if (v.playing && player.position >= v.to * v.len) { pause(); v.seek(v.from) }
        onMediaStatusChanged: if (mediaStatus === MediaPlayer.EndOfMedia) { pause(); v.seek(v.from) }
    }
    VideoOutput {
        id: out
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: track.top; leftMargin: 24; rightMargin: 24; topMargin: 4; bottomMargin: 18 }
        fillMode: VideoOutput.PreserveAspectFit
        MouseArea { anchors.fill: parent; onClicked: v.toggle() }
    }

    Item {
        id: track
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 24; rightMargin: 24; bottomMargin: 40 }
        height: 56
        Rectangle {
            id: pp
            width: 56; height: 56; radius: 12; color: ppm.containsMouse ? Theme.hover : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.08)
            Icon { anchors.centerIn: parent; name: v.playing ? "pauseFill" : "playFill"; size: 20; reactive: false }
            MouseArea { id: ppm; anchors.fill: parent; hoverEnabled: true; onClicked: v.toggle() }
        }
        Item {
            id: film
            anchors { left: pp.right; right: parent.right; leftMargin: 10 + grip; rightMargin: grip }
            height: 56
            readonly property real grip: 14
            Rectangle {
                anchors.fill: parent; clip: true
                color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.08)
                Row {
                    Repeater {
                        model: v.strip
                        Image { required property string modelData; width: film.width / v.count; height: film.height; source: "file://" + modelData; cache: false; fillMode: Image.PreserveAspectCrop }
                    }
                }
            }
            Rectangle { width: film.width * v.from; height: parent.height; color: Qt.rgba(0, 0, 0, 0.6) }
            Rectangle { x: film.width * v.to; width: film.width - x; height: parent.height; color: Qt.rgba(0, 0, 0, 0.6) }
            MouseArea {
                anchors.fill: parent
                onPressed: m => { player.pause(); v.seek(Math.max(v.from, Math.min(v.to, m.x / width))) }
                onPositionChanged: m => v.seek(Math.max(v.from, Math.min(v.to, m.x / width)))
            }
            Rectangle { x: film.width * Math.min(1, player.position / v.len) - 1.5; y: -3; width: 3; height: parent.height + 6; radius: 1.5; color: "white"; border.width: 0.5; border.color: Qt.rgba(0, 0, 0, 0.4) }
            Rectangle { x: film.width * v.from; width: film.width * (v.to - v.from); height: 3; color: "#ffcc00" }
            Rectangle { x: film.width * v.from; y: parent.height - 3; width: film.width * (v.to - v.from); height: 3; color: "#ffcc00" }
            component Grip: Rectangle {
                id: g
                property bool end: false
                x: end ? film.width * v.to : film.width * v.from - width
                width: film.grip; height: film.height
                color: "#ffcc00"
                topLeftRadius: end ? 0 : 7; bottomLeftRadius: end ? 0 : 7; topRightRadius: end ? 7 : 0; bottomRightRadius: end ? 7 : 0
                Icon { anchors.centerIn: parent; name: g.end ? "chevron" : "back"; size: 11; color: "#2a2200"; reactive: false }
                MouseArea {
                    anchors.fill: parent; anchors.leftMargin: -4; anchors.rightMargin: -4
                    cursorShape: Qt.SizeHorCursor
                    onPressed: player.pause()
                    onPositionChanged: m => {
                        const min = Math.min(0.5, 200 / v.len)
                        const f = (mapToItem(film, m.x, 0).x + (g.end ? -1 : 1) * film.grip / 2) / film.width
                        if (g.end) v.to = Math.max(v.from + min, f > 0.997 ? 1 : f); else v.from = Math.min(v.to - min, f < 0.003 ? 0 : f)
                        v.seek(g.end ? v.to : v.from)
                    }
                }
            }
            Grip {}
            Grip { end: true }
        }
        Text {
            anchors { top: film.bottom; topMargin: 8; left: film.left }
            text: Fmt.duration(player.position / 1000)
            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.features: { "tnum": 1 }
        }
        Text {
            anchors { top: film.bottom; topMargin: 8; right: film.right }
            text: Fmt.duration((v.to - v.from) * v.len / 1000)
            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.features: { "tnum": 1 }
        }
    }
}
