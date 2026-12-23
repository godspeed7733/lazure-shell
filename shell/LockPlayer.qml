import QtQuick
import QtQuick.Effects
import Quickshell.Services.Mpris

Item {
    id: lp
    property var p: null
    property bool open: false
    property real intro: 1
    property var lensImg: null
    signal setOpen(bool o)

    anchors.fill: parent
    readonly property bool has: p !== null && ((p.trackTitle || "") !== "" || p.isPlaying)
    readonly property bool playing: p !== null && p.isPlaying
    readonly property string art: p && p.trackArtUrl ? ("" + p.trackArtUrl) : ""

    property real bm: open && has ? 1 : 0
    Behavior on bm { NumberAnimation { duration: Theme.dur(560); easing.type: Easing.InOutCubic } }
    function mix(a, b, t) { return a + (b - a) * t }

    property bool lensCtx: true
    property var lensSrc: lp.lensImg
    property real lensBaseX: 0
    property real lensBaseY: 0

    readonly property real topY: lp.height * 0.075 + 214
    readonly property real coverTop: lp.height * 0.075 + 206
    readonly property real bigH: 128
    readonly property real coverS: Math.max(160, Math.min(lp.height * 0.46, 520, lp.width * 0.5,
                                                    lp.height - 56 - coverTop - 16 - bigH))

    function fmt(s) {
        s = Math.max(0, Math.floor(s || 0))
        return Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + (s % 60)
    }
    Timer {
        interval: 500; repeat: true
        running: lp.has && lp.playing
        onTriggered: if (lp.p && lp.p.positionSupported) lp.p.positionChanged()
    }

    MouseArea { anchors.fill: parent; enabled: lp.open && lp.has; onClicked: lp.setOpen(false) }

    component RoundImg: Item {
        id: ri
        property url source
        property real radius: 12
        property int px: 128
        readonly property bool ready: im.status === Image.Ready
        Rectangle { anchors.fill: parent; radius: ri.radius; color: "#3b3b41"; visible: !ri.ready }
        Image {
            id: im
            anchors.fill: parent; source: ri.source
            sourceSize: Qt.size(ri.px, ri.px); fillMode: Image.PreserveAspectCrop; asynchronous: true
            opacity: ri.ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.dur(400) } }
            layer.enabled: true
            layer.effect: MultiEffect { maskEnabled: true; maskSource: rmask }
        }
        Rectangle { id: rmask; anchors.fill: parent; radius: ri.radius; visible: false; layer.enabled: true }
    }

    component Ctl: Item {
        id: ct
        property string icon: "play"
        property int sz: 18
        property bool enabledX: true
        signal clicked()
        width: sz + 24; height: sz + 24
        opacity: enabledX ? 1 : 0.35
        scale: cma.pressed ? 0.84 : 1
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Theme.ease(Easing.OutBack) } }
        Icon { anchors.centerIn: parent; name: ct.icon; size: ct.sz; color: "white"; reactive: false }
        MouseArea { id: cma; anchors.fill: parent; enabled: ct.enabledX; onClicked: ct.clicked() }
    }

    Item {
        id: card
        readonly property bool on: lp.has
        readonly property real m: lp.bm
        width: lp.mix(392, 340, m)
        height: lp.mix(184, lp.bigH, m)
        x: (lp.width - width) / 2
        y: lp.mix(lp.topY + (on ? 0 : 14), lp.coverTop + lp.coverS + 16, m)
        opacity: on ? lp.intro : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 260 } }
        scale: on ? 1 : 0.94
        Behavior on scale { NumberAnimation { duration: Theme.dur(320); easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.1 } }

        Glass { id: glass; anchors.fill: parent; radius: lp.mix(36, 30, card.m); rim: 0.8 }

        Item {
            id: tx
            readonly property real maxW: lp.mix(card.width - 90 - 60, card.width - 2 * 62, card.m)
            readonly property real w1: Math.min(t1.implicitWidth, maxW)
            readonly property real w2: Math.min(t2.implicitWidth, maxW)
            readonly property real cw: Math.max(w1, w2)
            x: lp.mix(90, (card.width - cw) / 2, card.m)
            y: lp.mix(29, 15, card.m)
            width: cw; height: 40
            Text {
                id: t1
                x: lp.mix(0, (tx.cw - width) / 2, card.m)
                width: tx.w1; elide: Text.ElideRight
                text: lp.p ? (lp.p.trackTitle || "Not Playing") : ""
                color: "white"; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.DemiBold
            }
            Text {
                id: t2
                x: lp.mix(0, (tx.cw - width) / 2, card.m)
                y: 21
                width: tx.w2; elide: Text.ElideRight
                text: lp.p ? (lp.p.trackArtist || "") : ""
                color: Qt.rgba(1, 1, 1, 0.68); font.family: Theme.font; font.pixelSize: Theme.tBody
            }
        }

        Item {
            id: expBtn
            width: 30; height: 30
            x: card.width - 18 - width; y: 15
            scale: expMa.pressed ? 0.88 : 1
            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
            Glass { anchors.fill: parent; radius: 15; rim: 0.6 }
            Rectangle {
                anchors.fill: parent; radius: 15
                color: "white"; opacity: lp.open ? 0.30 : 0.10
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }
            Canvas {
                id: expIcon
                anchors.centerIn: parent
                width: 16; height: 16
                property bool big: lp.open
                onBigChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    c.strokeStyle = "white"; c.lineWidth = 1.7; c.lineJoin = "round"; c.lineCap = "round"
                    c.beginPath()
                    if (!big) {
                        c.moveTo(9.5, 2.5); c.lineTo(13.5, 2.5); c.lineTo(13.5, 6.5)
                        c.moveTo(13.5, 2.5); c.lineTo(9, 7)
                        c.moveTo(6.5, 13.5); c.lineTo(2.5, 13.5); c.lineTo(2.5, 9.5)
                        c.moveTo(2.5, 13.5); c.lineTo(7, 9)
                    } else {
                        c.moveTo(13, 6); c.lineTo(9.5, 6); c.lineTo(9.5, 2.5)
                        c.moveTo(9.5, 6); c.lineTo(14, 1.5)
                        c.moveTo(3, 10); c.lineTo(6.5, 10); c.lineTo(6.5, 13.5)
                        c.moveTo(6.5, 10); c.lineTo(2, 14.5)
                    }
                    c.stroke()
                }
            }
            MouseArea { id: expMa; anchors.fill: parent; anchors.margins: -4; onClicked: lp.setOpen(!lp.open) }
        }

        Item {
            id: prog
            x: 18; width: card.width - 36; height: 16
            y: lp.mix(100, 64, card.m)
            property real seekFrac: -1
            readonly property real frac: seekFrac >= 0 ? seekFrac
                : (lp.p && lp.p.length > 0 ? Math.max(0, Math.min(1, lp.p.position / lp.p.length)) : 0)
            Text {
                id: tEl
                anchors.verticalCenter: parent.verticalCenter
                width: 36
                text: lp.p ? lp.fmt(prog.seekFrac >= 0 ? lp.p.length * prog.seekFrac : lp.p.position) : ""
                color: Qt.rgba(1, 1, 1, 0.66); font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
            }
            Text {
                id: tRem
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                width: 40
                text: lp.p && lp.p.length > 0 ? "-" + lp.fmt(lp.p.length - (prog.seekFrac >= 0 ? lp.p.length * prog.seekFrac : lp.p.position)) : ""
                color: Qt.rgba(1, 1, 1, 0.66); font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
            }
            Item {
                id: bar
                x: tEl.width + 6; width: parent.width - tEl.width - tRem.width - 12; height: parent.height
                Rectangle {
                    id: track
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width; radius: height / 2
                    height: barMa.pressed ? 8 : 4
                    Behavior on height { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    color: Qt.rgba(1, 1, 1, 0.26)
                    Rectangle {
                        height: parent.height; radius: parent.radius
                        width: parent.width * prog.frac
                        color: Qt.rgba(1, 1, 1, 0.92)
                    }
                }
                MouseArea {
                    id: barMa
                    anchors.fill: parent; anchors.topMargin: -8; anchors.bottomMargin: -8
                    enabled: lp.p !== null && lp.p.canSeek && lp.p.positionSupported && lp.p.length > 0
                    onPressed: m => prog.seekFrac = Math.max(0, Math.min(1, m.x / width))
                    onPositionChanged: m => { if (pressed) prog.seekFrac = Math.max(0, Math.min(1, m.x / width)) }
                    onReleased: { if (prog.seekFrac >= 0 && lp.p) lp.p.position = lp.p.length * prog.seekFrac; prog.seekFrac = -1 }
                    onCanceled: prog.seekFrac = -1
                }
            }
        }

        Item {
            x: 18; width: card.width - 36; height: 40
            y: lp.mix(128, 86, card.m)
            Text {
                anchors.left: parent.left; anchors.leftMargin: 4; anchors.verticalCenter: parent.verticalCenter
                text: "⇄"; color: "white"
                opacity: lp.p && lp.p.shuffle ? 1 : 0.5
                font.pixelSize: Theme.tTitle2
                MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: if (lp.p && lp.p.shuffleSupported) lp.p.shuffle = !lp.p.shuffle }
            }
            Row {
                anchors.centerIn: parent
                spacing: 14
                Ctl { icon: "prev"; sz: 20; enabledX: lp.p && lp.p.canGoPrevious; onClicked: lp.p.previous() }
                Ctl { icon: lp.playing ? "pause" : "play"; sz: 24; onClicked: lp.p.togglePlaying() }
                Ctl { icon: "next"; sz: 20; enabledX: lp.p && lp.p.canGoNext; onClicked: lp.p.next() }
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                text: lp.p && lp.p.loopState === MprisLoopState.Track ? "↻¹" : "↻"; color: "white"
                opacity: lp.p && lp.p.loopState !== MprisLoopState.None ? 1 : 0.5
                font.pixelSize: Theme.tTitle2
                MouseArea {
                    anchors.fill: parent; anchors.margins: -10
                    onClicked: {
                        if (!lp.p || !lp.p.loopSupported) return
                        lp.p.loopState = lp.p.loopState === MprisLoopState.None ? MprisLoopState.Playlist : MprisLoopState.None
                    }
                }
            }
        }
    }

    Item {
        id: cover
        visible: card.visible
        opacity: card.opacity
        readonly property real m: lp.bm
        width: lp.mix(58, lp.coverS, m); height: width
        x: lp.mix(card.x + 18, (lp.width - lp.coverS) / 2, m)
        y: lp.mix(card.y + 18, lp.coverTop, m)
        scale: lp.playing ? 1 : 1 - 0.10 * m
        Behavior on scale { NumberAnimation { duration: Theme.dur(520); easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 0.8 } }

        Rectangle {
            visible: cover.m > 0.02
            x: 14; y: 28; width: cover.width - 28; height: cover.height - 28
            radius: coverImg.radius + 6
            color: "black"; opacity: 0.55 * cover.m
            layer.enabled: visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 40 }
        }
        RoundImg { id: coverImg; anchors.fill: parent; radius: lp.mix(11, 18, cover.m); px: 800; source: lp.art; visible: lp.art !== "" }
        Rectangle { anchors.fill: parent; radius: coverImg.radius; color: "#3b3b41"; visible: lp.art === "" }
        Icon { visible: lp.art === ""; anchors.centerIn: parent; name: "music"; size: lp.mix(22, 72, cover.m); color: "white"; reactive: false }
        Rectangle {
            anchors.fill: parent; radius: coverImg.radius; color: "transparent"
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
        }
        MouseArea { anchors.fill: parent; onClicked: lp.setOpen(!lp.open) }
    }
}
