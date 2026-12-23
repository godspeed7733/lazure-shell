// Adapted from liquidglass-kde-widgets (https://github.com/jaxparrow07/liquidglass-kde-widgets)
// Copyright (c) jaxparrow07, GPL-3.0. Modified for Lazure Shell.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io

Item {
    id: tw

    readonly property bool wide: width > 250
    readonly property real side: Math.min(width, height)

    readonly property int state0: TimerState.state0
    readonly property real remainingMs: TimerState.remainingMs
    readonly property real totalMs: TimerState.totalMs

    readonly property int mm: Math.floor(remainingMs / 60000)
    readonly property int ss: Math.floor((remainingMs % 60000) / 1000)
    readonly property real progress: totalMs > 0 ? (totalMs - remainingMs) / totalMs : 0
    readonly property color accent: Theme.orange

    component RollDigit: Item {
        id: rd
        property string value: "0"
        property real fs: 40
        property color col: "white"
        property real alpha: 1.0
        property bool motionBlur: !Theme.lowPower && !Theme.reduceMotion

        property string restV: value
        property string fromV: value
        property string toV: value
        property bool rolling: false
        property real p: 1
        property real sT: 0
        property real inS: 1
        property real outS: 1

        readonly property real glyphH: fmm.ascent + fmm.descent
        readonly property real springY: -Math.exp(-5.2 * sT) * Math.cos(7.6 * sT) * glyphH * 0.12
        readonly property real speed: Math.sin(Math.PI * Math.max(0, Math.min(1, p)))
        function cl(v) { return Math.max(0, Math.min(1, v)) }

        FontMetrics { id: fmm; font.family: Theme.font; font.pixelSize: rd.fs; font.weight: Font.Light }
        implicitWidth: fs * 0.72
        implicitHeight: fs * 1.7
        clip: true

        onValueChanged: {
            if (value === restV && !rolling) return
            fromV = rolling ? toV : restV
            toV = value
            p = 0; sT = 0; rolling = true
            roll.restart()
        }

        Text {
            anchors.centerIn: parent
            visible: !rd.rolling
            text: rd.restV; color: rd.col; opacity: rd.alpha
            font.family: Theme.font; font.pixelSize: rd.fs; font.weight: Font.Light
        }
        Text {
            id: outg
            width: rd.width; height: rd.glyphH
            y: (rd.height - height) / 2 + rd.springY
            visible: rd.rolling
            text: rd.fromV; color: rd.col
            opacity: rd.alpha * (1 - rd.cl((rd.p - 0.55) / 0.40))
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            font.family: Theme.font; font.pixelSize: rd.fs; font.weight: Font.Light
            transform: Scale { origin.x: outg.width / 2; origin.y: outg.height; xScale: rd.outS; yScale: rd.outS }
            layer.enabled: rd.motionBlur && rd.rolling
            layer.smooth: true
            layer.effect: MultiEffect {
                blurEnabled: true; blurMax: 10
                blur: rd.cl(Math.pow(rd.p, 0.45) * 0.64 + rd.speed * 0.40)
            }
        }
        Text {
            id: inc
            width: rd.width; height: rd.glyphH
            y: (rd.height - height) / 2 + rd.springY
            visible: rd.rolling
            text: rd.toV; color: rd.col
            opacity: rd.alpha * rd.cl(rd.p / 0.30)
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            font.family: Theme.font; font.pixelSize: rd.fs; font.weight: Font.Light
            transform: Scale { origin.x: inc.width / 2; origin.y: 0; xScale: rd.inS; yScale: rd.inS }
            layer.enabled: rd.motionBlur && rd.rolling
            layer.smooth: true
            layer.effect: MultiEffect {
                blurEnabled: true; blurMax: 10
                blur: rd.cl(Math.pow(1 - rd.p, 0.45) * 0.78 + rd.speed * 0.34)
            }
        }
        SequentialAnimation {
            id: roll
            ParallelAnimation {
                NumberAnimation { target: rd; property: "p";    from: 0; to: 1; duration: Theme.dur(520); easing.type: Easing.OutCubic }
                NumberAnimation { target: rd; property: "sT";   from: 0; to: 1; duration: Theme.dur(650); easing.type: Easing.Linear }
                NumberAnimation { target: rd; property: "inS";  from: 0; to: 1; duration: Theme.dur(520); easing.type: Easing.OutQuint }
                NumberAnimation { target: rd; property: "outS"; from: 1; to: 0; duration: Theme.dur(520); easing.type: Easing.OutQuint }
            }
            onFinished: { rd.restV = rd.toV; rd.p = 1; rd.sT = 0; rd.inS = 1; rd.outS = 1; rd.rolling = false }
        }
    }

    component Countdown: Item {
        id: cd
        property int minutes: 0
        property int seconds: 0
        property real fs: 40
        property color col: "white"
        property bool flashing: false
        implicitWidth: row.implicitWidth
        implicitHeight: fs * 1.7

        SequentialAnimation on opacity {
            running: cd.flashing; loops: Animation.Infinite
            NumberAnimation { to: 0.3; duration: 500; easing.type: Easing.InOutQuad }
            NumberAnimation { to: 1.0; duration: 500; easing.type: Easing.InOutQuad }
            onRunningChanged: if (!running) cd.opacity = 1.0
        }
        Row {
            id: row
            anchors.centerIn: parent
            spacing: cd.fs * 0.02
            RollDigit { value: String(Math.floor(cd.minutes / 10)); fs: cd.fs; col: cd.col }
            RollDigit { value: String(cd.minutes % 10);             fs: cd.fs; col: cd.col }
            Item {
                width: cd.fs * 0.28; height: cd.fs * 1.7
                readonly property real dot: cd.fs * 0.09
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height / 2 - parent.dot * 0.8 - height
                    width: parent.dot; height: parent.dot; radius: parent.dot / 2
                    color: cd.col; opacity: 0.8
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height / 2 + parent.dot * 0.8
                    width: parent.dot; height: parent.dot; radius: parent.dot / 2
                    color: cd.col; opacity: 0.8
                }
            }
            RollDigit { value: String(Math.floor(cd.seconds / 10)); fs: cd.fs; col: cd.col }
            RollDigit { value: String(cd.seconds % 10);             fs: cd.fs; col: cd.col }
        }
    }

    component Ring: Canvas {
        id: rg
        property real p: 0
        property color col: "white"
        property bool hand: true
        antialiasing: true
        onPChanged: requestPaint()
        onHandChanged: requestPaint()
        onColChanged: requestPaint()
        Component.onCompleted: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const cx = width / 2, cy = height / 2
            const sw = Math.max(2, width * 0.09)
            const r  = cx - sw / 2 - 1
            const top = -Math.PI / 2
            const end = top - p * 2 * Math.PI
            if (p > 0) {
                ctx.beginPath(); ctx.arc(cx, cy, r, end, top)
                ctx.strokeStyle = Qt.rgba(col.r, col.g, col.b, 0.25); ctx.lineWidth = sw; ctx.stroke()
            }
            if (p < 1) {
                ctx.beginPath(); ctx.arc(cx, cy, r, top - 2 * Math.PI, end)
                ctx.strokeStyle = col; ctx.lineWidth = sw; ctx.lineCap = "round"; ctx.stroke()
            }
            if (hand) {
                const a = end, len = r - sw * 2
                ctx.beginPath(); ctx.moveTo(cx, cy); ctx.lineTo(cx + Math.cos(a) * len, cy + Math.sin(a) * len)
                ctx.strokeStyle = col; ctx.lineWidth = sw; ctx.lineCap = "round"; ctx.stroke()
            }
        }
    }

    component RoundBtn: Item {
        id: rb
        property string icon
        property color bg: Qt.rgba(1, 1, 1, 0.18)
        property color fg: "white"
        property real d: 30
        signal clicked()
        width: d; height: d
        Rectangle {
            anchors.fill: parent; radius: rb.d / 2; color: rb.bg
            opacity: rbm.pressed ? 0.55 : 1
            Behavior on opacity { NumberAnimation { duration: 80 } }
        }
        Icon { anchors.centerIn: parent; name: rb.icon; size: rb.d * 0.42; color: rb.fg; reactive: false }
        MouseArea { id: rbm; anchors.fill: parent; onClicked: rb.clicked() }
    }

    component Preset: Item {
        id: pr
        property int minutes: 1
        signal clicked()
        implicitHeight: 26
        Rectangle {
            anchors.fill: parent; radius: height / 2
            color: Qt.rgba(1, 1, 1, prm.pressed ? 0.24 : (prm.containsMouse ? 0.17 : 0.10))
            Behavior on color { ColorAnimation { duration: 100 } }
        }
        Text {
            anchors.centerIn: parent
            text: pr.minutes + " " + Tr.t("min")
            color: "white"
            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
        }
        MouseArea { id: prm; anchors.fill: parent; hoverEnabled: true; onClicked: pr.clicked() }
    }

    Item {
        anchors.fill: parent
        visible: tw.state0 === 0

        Column {
            anchors.centerIn: parent
            spacing: 14
            Text {
                text: Tr.t("Timer"); color: "white"
                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                opacity: 0.85
            }
            Grid {
                columns: tw.wide ? 4 : 2
                spacing: 8
                Repeater {
                    model: [1, 3, 5, 10]
                    delegate: Preset {
                        required property var modelData
                        width: tw.wide ? 70 : 62
                        minutes: modelData
                        onClicked: TimerState.start(modelData)
                    }
                }
            }
        }
    }

    Item {
        anchors.fill: parent
        visible: tw.state0 !== 0

        Item {
            anchors.fill: parent
            visible: !tw.wide
            Ring {
                id: ringS
                width: tw.side * 0.62; height: width
                x: (parent.width - width) / 2; y: 12
                p: tw.progress; col: tw.accent; hand: false
            }
            Text {
                anchors.centerIn: ringS
                text: String(tw.mm).padStart(2, "0") + ":" + String(tw.ss).padStart(2, "0")
                color: "white"
                font.family: Theme.font; font.pixelSize: Math.round(tw.side * 0.15); font.weight: Font.Light
                opacity: tw.state0 === 3 ? flashS.v : 1
                SequentialAnimation on opacity {
                    id: flashS
                    property real v: 1
                    running: tw.state0 === 3; loops: Animation.Infinite
                    NumberAnimation { to: 0.3; duration: 500; easing.type: Easing.InOutQuad }
                    NumberAnimation { to: 1.0; duration: 500; easing.type: Easing.InOutQuad }
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom; anchors.bottomMargin: 12
                spacing: 12
                RoundBtn {
                    icon: tw.state0 === 1 ? "pauseFill" : "playFill"
                    visible: tw.state0 !== 3
                    bg: Qt.rgba(tw.accent.r, tw.accent.g, tw.accent.b, 0.85)
                    onClicked: tw.state0 === 1 ? TimerState.pause() : TimerState.resume()
                }
                RoundBtn { icon: "close"; onClicked: TimerState.cancel() }
            }
        }

        Item {
            anchors.fill: parent
            visible: tw.wide
            Ring {
                id: ringW
                width: 104; height: 104
                x: 20; anchors.verticalCenter: parent.verticalCenter
                p: tw.progress; col: tw.accent
            }
            Countdown {
                anchors.verticalCenter: parent.verticalCenter
                x: ringW.x + ringW.width + 12
                            + Math.max(0, (btnCol.x - 12 - (ringW.x + ringW.width + 12) - implicitWidth) / 2)
                minutes: tw.mm; seconds: tw.ss
                fs: 38; col: "white"
                flashing: tw.state0 === 3
            }
            Column {
                id: btnCol
                anchors.right: parent.right; anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                RoundBtn {
                    icon: tw.state0 === 1 ? "pauseFill" : "playFill"
                    visible: tw.state0 !== 3
                    d: 34
                    bg: Qt.rgba(tw.accent.r, tw.accent.g, tw.accent.b, 0.85)
                    onClicked: tw.state0 === 1 ? TimerState.pause() : TimerState.resume()
                }
                RoundBtn { icon: "close"; d: 34; onClicked: TimerState.cancel() }
            }
        }
    }
}
