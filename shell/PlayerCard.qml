import QtQuick
import QtQuick.Effects
import Quickshell.Services.Mpris

Item {
    id: pc
    property var p: null
    property var lines: []
    property int idx: -1
    property string lyricState: "idle"
    property bool lyricsOn: false

    readonly property int lineH: 30
    readonly property real hue: {
        const s = p ? ((p.trackTitle || "") + (p.trackArtist || "")) : ""
        let h = 0
        for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) % 360
        return h / 360
    }
    function fmt(sec) {
        if (!(sec >= 0)) return "0:00"
        const s = Math.floor(sec)
        return Math.floor(s / 60) + ":" + ("0" + (s % 60)).slice(-2)
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.widgetRadius
        color: pc.p ? Qt.hsla(pc.hue, 0.38, Theme.dark ? 0.26 : 0.36, 0.88) : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.dur(400) } }
    }

    Text {
        visible: !pc.p
        anchors.centerIn: parent
        text: "Not Playing"
        color: Theme.glassFg2
        font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Medium
    }

    Item {
        visible: pc.p !== null
        anchors.fill: parent

        Item {
            id: head
            anchors.fill: parent
            opacity: pc.lyricsOn ? 0 : 1
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

            Item {
                id: art
                x: 16; y: 16; width: 58; height: 58
                Rectangle { anchors.fill: parent; radius: 12; color: Qt.rgba(1, 1, 1, 0.14) }
                Image {
                    anchors.fill: parent
                    source: pc.p && pc.p.trackArtUrl ? pc.p.trackArtUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(160, 160)
                    visible: status === Image.Ready
                    layer.enabled: visible
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: artMask }
                }
                Rectangle { id: artMask; width: 58; height: 58; radius: 12; visible: false; layer.enabled: true }
            }
            Column {
                anchors.left: art.right; anchors.leftMargin: 14
                anchors.right: parent.right; anchors.rightMargin: 60
                anchors.verticalCenter: art.verticalCenter
                spacing: 2
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: pc.p ? (pc.p.trackTitle || "Unknown") : ""
                    color: "white"
                    font.family: Theme.font; font.pixelSize: 16; font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: pc.p ? (pc.p.trackArtist || "") : ""
                    color: Qt.rgba(1, 1, 1, 0.62)
                    font.family: Theme.font; font.pixelSize: Theme.tBody
                }
            }

            Item {
                x: 16; y: 98; width: parent.width - 32; height: 12
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width; height: 4; radius: 2
                    color: Qt.rgba(1, 1, 1, 0.25)
                    Rectangle {
                        height: parent.height; radius: 2
                        color: Qt.rgba(1, 1, 1, 0.85)
                        width: pc.p && pc.p.length > 0 ? parent.width * Math.max(0, Math.min(1, pc.p.position / pc.p.length)) : 0
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: pc.p !== null && pc.p.canSeek && pc.p.length > 0
                    onClicked: m => { pc.p.position = pc.p.length * Math.max(0, Math.min(1, m.x / width)) }
                }
            }
            Text {
                x: 16; y: 112
                text: pc.p ? pc.fmt(pc.p.position) : ""
                color: Qt.rgba(1, 1, 1, 0.55)
                font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 16; y: 112
                text: pc.p && pc.p.length > 0 ? "-" + pc.fmt(pc.p.length - pc.p.position) : ""
                color: Qt.rgba(1, 1, 1, 0.55)
                font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
            }
        }

        Item {
            id: lyr
            x: 16; y: 14
            width: parent.width - 32 - 44; height: pc.lineH * 3
            clip: true
            opacity: pc.lyricsOn ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

            ListView {
                id: lv
                anchors.fill: parent
                visible: pc.lines.length > 0
                interactive: false
                model: pc.lines
                property bool animOn: false
                contentY: Math.max(-pc.lineH, (pc.idx - 1) * pc.lineH)
                Behavior on contentY {
                    enabled: lv.animOn
                    NumberAnimation { duration: Theme.dur(520); easing.type: Easing.OutCubic }
                }
                onModelChanged: { animOn = false; animT.restart() }
                Timer { id: animT; interval: 80; onTriggered: lv.animOn = true }

                delegate: Item {
                    id: ln
                    required property var modelData
                    required property int index
                    readonly property int dist: Math.abs(index - pc.idx)
                    width: lv.width; height: pc.lineH
                    opacity: dist === 0 ? 1 : (dist === 1 ? 0.42 : 0.18)
                    scale: dist === 0 ? 1 : 0.82
                    transformOrigin: Item.Left
                    Behavior on opacity { NumberAnimation { duration: Theme.dur(420); easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: Theme.dur(420); easing.type: Easing.OutCubic } }
                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        text: ln.modelData.text
                        color: "white"
                        font.family: Theme.font; font.weight: Font.Bold
                        font.pixelSize: 21
                    }
                }
            }
            Text {
                visible: pc.lines.length === 0
                anchors.verticalCenter: parent.verticalCenter
                text: pc.lyricState === "loading" ? "Loading lyrics…"
                    : pc.lyricState === "plain" ? "Lyrics are not time-synced"
                    : pc.lyricState === "none" ? "No lyrics available" : ""
                color: Qt.rgba(1, 1, 1, 0.55)
                font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Medium
            }
        }

        Rectangle {
            id: lyBtn
            width: 34; height: 34; radius: 17
            x: parent.width - width - 16; y: 14
            color: pc.lyricsOn ? Qt.rgba(1, 1, 1, 0.34) : Qt.rgba(1, 1, 1, 0.16)
            scale: lyMa.pressed ? 0.9 : 1
            Behavior on color { ColorAnimation { duration: 180 } }
            Behavior on scale { NumberAnimation { duration: 100 } }
            Canvas {
                anchors.centerIn: parent
                width: 20; height: 20
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    c.strokeStyle = "white"; c.fillStyle = "white"
                    c.lineWidth = 1.8; c.lineJoin = "round"; c.lineCap = "round"
                    c.beginPath()
                    c.moveTo(5, 3.5); c.lineTo(15, 3.5)
                    c.quadraticCurveTo(18, 3.5, 18, 6.5); c.lineTo(18, 11.5)
                    c.quadraticCurveTo(18, 14.5, 15, 14.5); c.lineTo(9, 14.5)
                    c.lineTo(5.5, 17.5); c.lineTo(5.5, 14.5)
                    c.quadraticCurveTo(2, 14.5, 2, 11.5); c.lineTo(2, 6.5)
                    c.quadraticCurveTo(2, 3.5, 5, 3.5)
                    c.stroke()
                    c.beginPath(); c.moveTo(6, 7.5); c.lineTo(14, 7.5); c.moveTo(6, 10.5); c.lineTo(11.5, 10.5); c.stroke()
                }
            }
            MouseArea { id: lyMa; anchors.fill: parent; anchors.margins: -4; onClicked: pc.lyricsOn = !pc.lyricsOn }
        }

        Item {
            x: 16; y: 142; width: parent.width - 32; height: 34
            Text {
                anchors.left: parent.left; anchors.leftMargin: 4; anchors.verticalCenter: parent.verticalCenter
                text: "⇄"
                color: "white"
                opacity: pc.p && pc.p.shuffle ? 1 : 0.55
                font.pixelSize: 20
                MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: if (pc.p && pc.p.shuffleSupported) pc.p.shuffle = !pc.p.shuffle }
            }
            Row {
                anchors.centerIn: parent
                spacing: 38
                Icon {
                    name: "prev"; size: 24; color: "white"
                    MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: pc.p.previous() }
                }
                Icon {
                    name: pc.p && pc.p.isPlaying ? "pause" : "play"; size: 28; color: "white"
                    MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: pc.p.togglePlaying() }
                }
                Icon {
                    name: "next"; size: 24; color: "white"
                    MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: pc.p.next() }
                }
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                text: pc.p && pc.p.loopState === MprisLoopState.Track ? "↻¹" : "↻"
                color: "white"
                opacity: pc.p && pc.p.loopState !== MprisLoopState.None ? 1 : 0.55
                font.pixelSize: 20
                MouseArea {
                    anchors.fill: parent; anchors.margins: -10
                    onClicked: {
                        if (!pc.p || !pc.p.loopSupported) return
                        pc.p.loopState = pc.p.loopState === MprisLoopState.None ? MprisLoopState.Playlist : MprisLoopState.None
                    }
                }
            }
        }
    }
}
