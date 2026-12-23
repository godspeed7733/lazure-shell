import QtQuick
import QtQuick.Effects

Item {
    id: g
    property real radius: 28
    property bool pressed: false
    property bool hovered: false
    property real rim: ctx && ctx.glassRim !== undefined ? ctx.glassRim : 1.0
    property real grain: 0
    property real shadow: -1
    property bool lensFull: Theme.refractFull
    readonly property bool isGlass: true
    property bool nested: false
    property bool legible: true
    property color fill: ctx && ctx.glassFill !== undefined ? ctx.glassFill : Theme.glass
    property real blur: ctx && ctx.glassBlur !== undefined ? ctx.glassBlur : 1.6
    property real lensAmp: 65
    property real veil: ctx && ctx.glassVeil !== undefined ? ctx.glassVeil : Theme.glassVeil
    property var lensSource: null
    property real lensX: 0
    property real lensY: 0
    property var ctx: null
    Component.onCompleted: {
        nestCheck()
        roomT.restart()
        if (lensSource !== null) return
        let it = g.parent
        while (it) { if (it.lensCtx === true) { ctx = it; break } it = it.parent }
    }
    onParentChanged: nestCheck()
    function nestCheck() {
        let it = g.parent, n = false
        while (it) { if (it.isGlass === true) { n = true; break } it = it.parent }
        nested = n
    }
    property bool room: false
    function roomCheck() {
        const w = g.Window.window
        if (!w || g.width <= 0 || g.height <= 0) { room = false; return }
        const m = 16, mb = 22
        const p = g.mapToItem(null, 0, 0)
        if (p.x < m || p.y < m * 0.5 || p.x + g.width > w.width - m || p.y + g.height > w.height - mb) { room = false; return }
        let it = g.parent
        while (it) {
            if (it.clip === true) {
                const q = g.mapToItem(it, 0, 0)
                if (q.x < m || q.y < m * 0.5 || q.x + g.width > it.width - m || q.y + g.height > it.height - mb) { room = false; return }
            }
            it = it.parent
        }
        room = true
    }
    onWidthChanged: roomT.restart()
    onHeightChanged: roomT.restart()
    Timer { id: roomT; interval: 250; onTriggered: g.roomCheck() }
    Connections {
        target: g.Window.window
        ignoreUnknownSignals: true
        function onWidthChanged() { roomT.restart() }
        function onHeightChanged() { roomT.restart() }
    }
    readonly property real effShadow: shadow >= 0 ? shadow
                                    : (effSource !== null && effSource !== undefined && !nested && room && !Theme.lowPower ? Theme.glassShadow : 0)
    readonly property real pad: effShadow > 0 ? 26 : 0
    function offsIn() {
        let x = 0, y = 0, it = g
        while (it && it !== ctx) { x += it.x; y += it.y; it = it.parent }
        return Qt.point(x, y)
    }
    readonly property var effSource: lensSource !== null ? lensSource : (ctx ? ctx.lensSrc : null)
    readonly property real effX: lensSource !== null ? lensX : (ctx ? ctx.lensBaseX + offsIn().x : 0)
    readonly property real effY: lensSource !== null ? lensY : (ctx ? ctx.lensBaseY + offsIn().y : 0)
    readonly property real effStrength: ctx && ctx.lensStrength !== undefined ? ctx.lensStrength : 1.0
    readonly property bool lensOn: effSource !== null && effSource !== undefined && Theme.refraction
                                   && !Theme.lowPower && !Theme.reduceTransparency
    default property alias content: holder.data

    scale: g.pressed ? 0.97 : 1
    Behavior on scale { SpringAnimation { spring: Theme.springFastK; damping: Theme.springFastDamp; epsilon: 0.0005 } }

    ShaderEffect {
        id: bodyFx
        anchors.fill: parent
        visible: status !== ShaderEffect.Error
        property vector2d itemSize: Qt.vector2d(g.width, g.height)
        property real radius: g.radius
        property color fill: g.fill
        property real hover: g.lensOn && g.lensFull ? 0 : g.hoverAmt
        fragmentShader: Qt.resolvedUrl("glassfill.frag.qsb")
    }
    Rectangle {
        anchors.fill: parent
        radius: g.radius
        color: g.fill
        visible: bodyFx.status === ShaderEffect.Error
    }

    Loader {
        anchors.fill: parent
        active: g.lensOn && g.effSource.status === Image.Ready
        sourceComponent: ShaderEffect {
            property vector2d itemSize: Qt.vector2d(width, height)
            property real radius: g.radius
            property vector2d origin: Qt.vector2d(g.effX, g.effY)
            property vector2d screenSize: Qt.vector2d(g.effSource.screenW, g.effSource.screenH)
            property real srcScale: g.effSource.shrink
            property real strength: g.effStrength
            property real amp: g.lensAmp
            property real blur: g.blur
            property vector4d tint: Qt.vector4d(g.fill.r, g.fill.g, g.fill.b, g.fill.a)
            property real hover: g.hoverAmt
            property real full: g.lensFull ? 1 : 0
            property real legible: g.legible ? 1 : 0
            property real contrast: g.veil
            property real dither: Theme.glassDither
            property variant src: g.effSource
            fragmentShader: Qt.resolvedUrl("glasslens.frag.qsb")
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: g.radius
        antialiasing: true
        visible: g.legible && !g.lensOn && !Theme.reduceTransparency
        color: Qt.rgba(0, 0, 0, Math.min(0.5, 0.20 * g.veil))
    }

    ShaderEffect {
        id: edge
        anchors.fill: parent
        anchors.margins: -g.pad
        visible: status !== ShaderEffect.Error
        property vector2d itemSize: Qt.vector2d(g.width, g.height)
        property real radius: g.radius
        property real rim: g.rim
        property real grain: g.grain
        property real pad: g.pad
        property real shadow: g.effShadow
        fragmentShader: Qt.resolvedUrl("glassedge.frag.qsb")
    }

    property real hoverAmt: g.hovered ? 1 : 0
    Behavior on hoverAmt { NumberAnimation { duration: Theme.dur(260); easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.fill: parent
        radius: g.radius
        visible: edge.status === ShaderEffect.Error
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.glassHi }
            GradientStop { position: 0.55; color: Theme.glassHi0 }
        }
    }
    Rectangle {
        anchors.fill: parent
        radius: g.radius
        visible: edge.status === ShaderEffect.Error
        color: "transparent"
        border.width: 1
        border.color: Theme.stroke
    }

    readonly property real introT: ctx && ctx.intro !== undefined ? ctx.intro : 1
    transform: Scale {
        origin.x: g.width / 2; origin.y: g.height / 2
        xScale: g.nested ? 1 : 0.95 + 0.05 * g.introT
        yScale: g.nested ? 1 : 0.95 + 0.05 * g.introT
    }
    Item {
        id: holder
        anchors.fill: parent
        layer.enabled: !g.nested && g.introT < 0.999
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 32
            blur: Math.pow(1 - g.introT, 0.8)
            autoPaddingEnabled: false
        }
    }
}
