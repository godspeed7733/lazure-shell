import QtQuick
import QtQuick.Shapes

Item {
    id: gh
    required property var wg
    required property string kind
    property var backdrop: null
    property real tx: 0
    property real ty: 0
    property real tw: 160
    property real th: 160
    property var variants: []
    property int cur: 0
    property bool dim: false

    signal grabbed()
    signal moved(real x, real y)
    signal dropped(real x, real y)
    signal canceled()
    signal sized(int s)
    signal removed()

    property bool dragging: false
    property bool resizing: false
    property bool leaving: false
    property bool lift: false
    property bool springy: false
    property real dx: 0
    property real dy: 0
    property real lw: 160
    property real lh: 160
    property int live: 0
    function variant(s) {
        for (const v of variants) if (v.s === s) return v
        return variants.length > 0 ? variants[0] : { s: 0, w: tw, h: th, fw: tw, fh: th }
    }
    readonly property var face: variant(resizing ? live : cur)

    x: dragging ? dx : tx
    y: dragging ? dy : ty
    width: resizing ? lw : tw
    height: resizing ? lh : th
    Behavior on x { enabled: gh.springy; SpringAnimation { spring: Theme.springK; damping: 0.5; epsilon: 0.1 } }
    Behavior on y { enabled: gh.springy; SpringAnimation { spring: Theme.springK; damping: 0.5; epsilon: 0.1 } }
    Behavior on width { enabled: gh.springy; SpringAnimation { spring: Theme.springK; damping: 0.5; epsilon: 0.1 } }
    Behavior on height { enabled: gh.springy; SpringAnimation { spring: Theme.springK; damping: 0.5; epsilon: 0.1 } }
    z: lift ? 10 : settleT.running ? 9 : 1
    Timer { id: settleT; interval: 500 }

    scale: leaving ? 0.7 : lift && dragging ? 1.04 : 1
    opacity: leaving ? 0 : dim ? 0.35 : 1
    Behavior on scale { SpringAnimation { spring: Theme.springK; damping: 0.5; epsilon: 0.0005 } }
    Behavior on opacity { NumberAnimation { duration: Theme.dur(180); easing.type: Easing.OutCubic } }

    Component.onCompleted: {
        const b = wg.bornAt
        if (b && b.id === kind) { dx = b.x; dy = b.y; dragging = true; wg.bornAt = null; settleT.restart() }
        bornT.start()
    }
    Timer { id: bornT; interval: 16; onTriggered: { gh.springy = true; if (!gh.lift) gh.dragging = false } }

    function settle() { springy = true; settleT.restart(); lift = false }
    function rubber(v, lo, hi) {
        const k = 50, f = o => k * (1 - 1 / (o * 0.55 / k + 1))
        return v < lo ? lo - f(lo - v) : v > hi ? hi + f(v - hi) : v
    }

    WidgetCard {
        anchors.fill: parent
        w: gh.wg; kind: gh.kind
        faceW: gh.face.fw; faceH: gh.face.fh
        lensSource: gh.backdrop
        lensX: gh.x; lensY: gh.y
        shadow: gh.shade
    }
    property real shade: lift ? 0.30 : 0
    Behavior on shade { NumberAnimation { duration: Theme.dur(180); easing.type: Easing.OutCubic } }

    MouseArea {
        anchors.fill: parent
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        preventStealing: true
        property real ox: 0
        property real oy: 0
        property real px: 0
        property real py: 0
        property bool did: false
        onPressed: m => {
            const p = mapToItem(gh.parent, m.x, m.y)
            px = p.x; py = p.y; ox = p.x - gh.x; oy = p.y - gh.y
            did = false
            gh.dx = gh.x; gh.dy = gh.y
            gh.springy = false
            gh.lift = true; gh.dragging = true
            gh.grabbed()
        }
        onPositionChanged: m => {
            if (!pressed) return
            const p = mapToItem(gh.parent, m.x, m.y)
            if (!did && Math.abs(p.x - px) + Math.abs(p.y - py) < 4) return
            did = true
            gh.dx = p.x - ox; gh.dy = p.y - oy
            gh.moved(gh.dx, gh.dy)
        }
        onReleased: {
            gh.settle()
            if (did) gh.dropped(gh.dx, gh.dy); else gh.canceled()
            gh.dragging = false
        }
        onCanceled: { gh.settle(); gh.canceled(); gh.dragging = false }
    }

    Item {
        id: grip
        visible: gh.variants.length > 1
        x: gh.width - 34; y: gh.height - 34
        width: 42; height: 42
        opacity: gma.containsMouse || gma.pressed ? 1 : 0.85
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.rgba(0, 0, 0, 0.28); strokeWidth: 8; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 34 - Theme.widgetRadius; centerY: centerX; radiusX: Theme.widgetRadius; radiusY: radiusX; startAngle: 14; sweepAngle: 62 }
            }
            ShapePath {
                strokeColor: "white"; strokeWidth: 5.5; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                PathAngleArc { centerX: 34 - Theme.widgetRadius; centerY: centerX; radiusX: Theme.widgetRadius; radiusY: radiusX; startAngle: 14; sweepAngle: 62 }
            }
        }
        MouseArea {
            id: gma
            anchors.fill: parent; anchors.margins: -4
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SizeFDiagCursor
            property real sx: 0
            property real sy: 0
            property real w0: 0
            property real h0: 0
            onPressed: m => {
                const p = mapToItem(gh.parent, m.x, m.y)
                sx = p.x; sy = p.y; w0 = gh.width; h0 = gh.height
                gh.lw = w0; gh.lh = h0; gh.live = gh.cur
                gh.springy = false
                gh.lift = true; gh.resizing = true
                gh.grabbed()
            }
            onPositionChanged: m => {
                if (!pressed) return
                const p = mapToItem(gh.parent, m.x, m.y), V = gh.variants
                const rw = w0 + p.x - sx, rh = h0 + p.y - sy
                const ws = V.map(v => v.w), hs = V.map(v => v.h)
                gh.lw = gh.rubber(rw, Math.min.apply(null, ws), Math.max.apply(null, ws))
                gh.lh = gh.rubber(rh, Math.min.apply(null, hs), Math.max.apply(null, hs))
                const dist = v => Math.hypot(v.w - gh.lw, v.h - gh.lh)
                let best = gh.variant(gh.live)
                for (const v of V) if (dist(v) + 16 < dist(best)) best = v
                gh.live = best.s
            }
            onReleased: { gh.settle(); gh.sized(gh.live); gh.resizing = false }
            onCanceled: { gh.settle(); gh.resizing = false }
        }
    }

    Rectangle {
        x: -8; y: -8; width: 24; height: 24; radius: 12
        opacity: gh.lift ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 120 } }
        color: rma.containsMouse ? "#ffffff" : "#ececf0"
        border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.18)
        Rectangle { anchors.centerIn: parent; width: 11; height: 2; radius: 1; color: "#3a3a3c" }
        MouseArea {
            id: rma
            anchors.fill: parent; anchors.margins: -6
            hoverEnabled: true
            enabled: !gh.leaving
            onClicked: { gh.leaving = true; goneT.start() }
        }
    }
    Timer { id: goneT; interval: 190; onTriggered: gh.removed() }
}
