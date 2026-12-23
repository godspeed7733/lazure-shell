import QtQuick
import QtMultimedia

Item {
    id: vv
    property string path: ""
    onPathChanged: { player.stop(); player.source = path !== "" ? "file://" + path : ""; if (path !== "") player.play() }
    function toggle() { if (player.playbackState === MediaPlayer.PlayingState) player.pause(); else player.play() }
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    property bool hot: true
    Component.onDestruction: player.stop()

    MediaPlayer {
        id: player
        videoOutput: out
        audioOutput: AudioOutput { id: audio; volume: 1.0 }
        onMediaStatusChanged: if (mediaStatus === MediaPlayer.EndOfMedia) { player.pause(); player.position = 0 }
    }
    VideoOutput { id: out; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectFit }

    Timer { id: hideT; interval: 2200; onTriggered: vv.hot = !vv.playing }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: { vv.hot = true; hideT.restart() }
        onClicked: vv.toggle()
    }
    onPlayingChanged: { hot = true; hideT.restart() }

    Rectangle {
        id: ctl
        anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 18
        width: Math.min(parent.width - 40, 560); height: 44; radius: 22
        color: Qt.rgba(0.1, 0.1, 0.11, 0.72)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12)
        opacity: vv.hot || !vv.playing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 200 } }
        Item {
            id: pp
            x: 8; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32
            Icon { anchors.centerIn: parent; name: vv.playing ? "pauseFill" : "playFill"; size: 16; color: "white"; reactive: false }
            MouseArea { anchors.fill: parent; onClicked: vv.toggle() }
        }
        Text {
            id: cur
            anchors.left: pp.right; anchors.leftMargin: 6; anchors.verticalCenter: parent.verticalCenter
            text: vv.fmt(player.position); color: "white"; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.features: { "tnum": 1 }
        }
        Item {
            id: track
            anchors { left: cur.right; right: tot.left; leftMargin: 10; rightMargin: 10; verticalCenter: parent.verticalCenter }
            height: 20
            readonly property real frac: player.duration > 0 ? player.position / player.duration : 0
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Qt.rgba(1, 1, 1, 0.25) }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width * track.frac; height: 4; radius: 2; color: "white" }
            Rectangle { x: parent.width * track.frac - 6; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: "white"; visible: sma.containsMouse || sma.pressed }
            MouseArea {
                id: sma
                anchors.fill: parent; hoverEnabled: true
                function seek(x) { if (player.duration > 0) player.position = Math.max(0, Math.min(1, x / width)) * player.duration }
                onPressed: m => seek(m.x)
                onPositionChanged: m => { if (pressed) seek(m.x) }
            }
        }
        Text {
            id: tot
            anchors.right: mute.left; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
            text: vv.fmt(player.duration); color: Qt.rgba(1, 1, 1, 0.7); font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.features: { "tnum": 1 }
        }
        Item {
            id: mute
            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32
            Icon { anchors.centerIn: parent; name: audio.muted ? "volMute" : "volHigh"; size: 15; color: "white"; reactive: false }
            MouseArea { anchors.fill: parent; onClicked: audio.muted = !audio.muted }
        }
    }
    function fmt(ms) {
        const s = Math.floor(ms / 1000), m = Math.floor(s / 60), h = Math.floor(m / 60)
        const p = n => n < 10 ? "0" + n : "" + n
        return (h > 0 ? h + ":" + p(m % 60) : m) + ":" + p(s % 60)
    }
}
