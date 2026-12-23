import QtQuick
import "lockfonts.js" as LockFonts

Item {
    id: lc
    property string style: "classic"
    property var date: new Date()
    property bool h24: true
    property bool dark: false
    property real size: 150
    property var back: null
    property bool ready: false
    property real originX: 0
    property real originY: 0
    property real backW: 1920
    property real backH: 1080
    property bool showDate: true

    readonly property var face: LockFonts.get(style)
    readonly property string family: face.f !== "" ? face.f : Theme.font
    readonly property bool glass: ready && back !== null && !bad
    property bool bad: false
    readonly property color plain: dark ? Qt.rgba(0.07, 0.07, 0.09, 0.70) : Qt.rgba(1, 1, 1, 0.80)

    readonly property real dateH: showDate ? size * 0.27 : 0
    width: Math.max(dt.width, tm.width); height: dateH + size * 0.86
    TextMetrics { id: cap; text: "0"; font.family: lc.family; font.pixelSize: tm.pixelSize; font.weight: lc.face.w }
    FontMetrics { id: fm; font: cap.font }

    component Fx: GlassText {
        required property Item on
        back: lc.back
        dark: lc.dark
        origin: Qt.vector2d(lc.originX + on.x, lc.originY + on.y)
        screenSize: Qt.vector2d(lc.backW, lc.backH)
        onFailedChanged: if (failed) lc.bad = true
    }

    Text {
        id: dt
        visible: lc.showDate
        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        text: Tr.loc.toString(lc.date, Tr.col === 2 ? "MMMM d., dddd" : "dddd, MMMM d")
        color: lc.glass ? "white" : lc.plain
        font.family: lc.family; font.weight: lc.face.dw
        font.pixelSize: Math.round(lc.size * 0.165 * (lc.face.k === "tall" ? 1.25 : 1))
        layer.enabled: lc.glass
        layer.smooth: true; layer.mipmap: true
        layer.effect: Fx { on: dt; bevel: 2; amp: 4; blur: 5; rim: 0.4; body: 0.80 }
    }
    RollClock {
        id: tm
        anchors.horizontalCenter: parent.horizontalCenter
        y: lc.dateH + lc.size * 0.06 - (fm.ascent + cap.tightBoundingRect.y)
        text: Tr.loc.toString(lc.date, lc.h24 ? "HH:mm" : "h:mm")
        color: lc.glass ? "white" : lc.plain
        family: lc.family
        pixelSize: Math.round(lc.size * lc.face.s); weight: lc.face.w
        layer.enabled: lc.glass
        layer.smooth: true; layer.mipmap: true
        layer.effect: Fx {
            on: tm
            bevel: Math.max(1.5, tm.pixelSize * lc.face.b)
            amp: bevel * 3.0
            blur: Math.max(1, lc.size * 0.016)
            body: lc.face.body
            rim: lc.face.k === "clear" ? 1.5 : 1
        }
    }
}
