import QtQuick
import QtQuick.Shapes
import Quickshell

Item {
    id: c
    required property var modelData
    required property int index

    property real iconSize: 40
    property real fill: 0.88
    property real norm: 0
    readonly property real k: norm > 0.05 ? Math.max(0.7, Math.min(1.35, fill / norm)) : 1
    property real ka: k
    Behavior on ka { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    property real gap: 6
    property real sepW: 17
    property real padV: 10
    property real magMax: 1.55
    property bool showDot: true
    property real sigma: 60
    property bool magOn: false
    property bool dragging: false
    property real mouseU: -1000

    signal dragStarted(real sceneY)
    signal dragMoved(real sceneY)
    signal dragEnded
    signal reorderStarted
    signal reorderEnded(real sceneX, real sceneY)
    signal reorderCanceled
    signal reorderMoved(real sceneX, real sceneY)
    property real shiftX: 0
    property bool hot: false
    property bool animShift: false
    Behavior on shiftX { enabled: c.animShift; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    transform: Translate { x: c.shiftX }
    signal contextRequested(real centerU)
    property var genie: null
    signal launched
    signal activated
    signal folderRequested(real centerU)
    signal filesDropped(var urls)

    property real bounceOffset: 0
    property int badge: 0

    readonly property bool dropOk: !isSep && (modelData.kind === "app" || modelData.key === "trash")

    Component.onDestruction: if (reordering) reorderCanceled()

    property bool reordering: false
    property real dragDX: 0
    property real dragDY: 0

    readonly property bool isSep: modelData.kind === "sep"
    readonly property bool isDiv: modelData.kind === "div"
    readonly property bool isLine: isSep || isDiv
    readonly property bool isMin: modelData.kind === "min"
    readonly property bool running: modelData.wins !== undefined && modelData.wins.length > 0

    property real slotShift: 0
    readonly property real x0: index * (iconSize + gap) - (modelData.sepsBefore || 0) * (iconSize - sepW) - slotShift
    readonly property real center0: x0 + (isLine ? sepW : iconSize) / 2
    readonly property real f: (!isLine && magOn)
        ? 1 + (magMax - 1) * Math.exp(-Math.pow(mouseU - center0, 2) / (2 * sigma * sigma))
        : 1
    property real fa: f
    Behavior on fa { NumberAnimation { duration: 70; easing.type: Easing.OutQuad } }

    readonly property bool inFlight: isMin && genie !== null && genie.flying === modelData.addr
    width: isLine ? sepW : inFlight ? ((iconSize * fa + gap) * genie.slotK - gap || 0.01) : iconSize * fa
    height: iconSize
    z: reordering ? 100 : 0

    function iconSrc(name) {
        return Theme.appIcon(name)
    }

    function launch() {
        if (modelData.entry) modelData.entry.execute()
        else if (modelData.appId) Quickshell.execDetached([modelData.appId])
    }

    function focusApp() {
        const w = modelData.wins
        if (w.length === 1) { Reveal.activate(w[0]); return }
        let cur = -1
        for (let i = 0; i < w.length; i++) if (w[i].activated) cur = i
        Reveal.activate(w[(cur + 1) % w.length])
    }

    Item {
        id: img
        visible: !c.isLine && !(c.isMin && (c.inFlight || !thumb.failed))
        width: c.iconSize * c.fa * c.ka; height: width
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -c.dragDY + c.bounceOffset - c.iconSize * c.fa * (c.ka - 1) / 2
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: c.dragDX
        layer.enabled: Theme.iconTinted
        layer.smooth: true
        layer.textureSize: Qt.size(Math.ceil(width) * 2, Math.ceil(height) * 2)
        layer.effect: IconTint {
            lensSrc: img.glassy ? img.lensCtx.iconLensSrc : null
            origin: img.glassy ? Qt.vector2d(img.lensCtx.iconLensBaseX + img.offsIn().x, img.lensCtx.iconLensBaseY + img.offsIn().y)
                               : Qt.vector2d(0, 0)
        }
        opacity: c.reordering ? 0.85 : 1
        transformOrigin: Item.Bottom
        scale: c.reordering ? 1.08 : ((dropMa.containsDrag || c.hot) ? 1.22 : (iconMa.pressed ? 0.88 : 1))
        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

        readonly property bool isCal: !c.isLine && (c.modelData.icon || "") === "lazure-calendar"

        readonly property var lensCtx: {
            let it = img.parent
            while (it) { if (it.iconLensCtx === true) return it; it = it.parent }
            return null
        }
        readonly property bool glassy: Theme.refraction
                                       && !Theme.lowPower && !Theme.reduceTransparency
                                       && (Theme.iconStyle === "clear" || Theme.iconStyle === "tinted")
                                       && lensCtx !== null && lensCtx.iconLensSrc !== null
                                       && lensCtx.iconLensSrc.status === Image.Ready
        function offsIn() {
            let x = 0, y = 0, it = img
            while (it && it !== img.lensCtx) { x += it.x; y += it.y; it = it.parent }
            return Qt.point(x, y)
        }

        Image {
            anchors.fill: parent
            visible: !img.isCal
            source: (c.isLine || img.isCal) ? "" : c.iconSrc(c.modelData.icon)
            sourceSize: Qt.size(192, 192)
            fillMode: Image.PreserveAspectFit
            smooth: true; mipmap: true
            asynchronous: true
        }
        Loader {
            anchors.fill: parent
            active: img.isCal
            sourceComponent: CalendarIcon {}
        }
    }

    Rectangle {
        id: badgeDot
        visible: !c.isLine && c.badge > 0 && !c.reordering
        readonly property real d: Math.max(18, c.iconSize * 0.38)
        width: Math.max(d, bt.implicitWidth + 10); height: d; radius: d / 2
        color: Theme.danger
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.35)
        anchors.right: img.right; anchors.rightMargin: -d * 0.25
        anchors.top: img.top; anchors.topMargin: -d * 0.25
        z: 5
        Text {
            id: bt
            anchors.centerIn: parent
            text: c.badge > 99 ? "99+" : c.badge
            color: "white"
            font.family: Theme.font
            font.pixelSize: Math.max(10, badgeDot.d * 0.58)
            font.weight: Font.Bold
        }
    }

    DropArea {
        id: dropMa
        enabled: c.dropOk
        anchors.fill: parent
        onEntered: drag => { drag.accepted = drag.hasUrls }
        onDropped: drop => {
            if (!drop.hasUrls) return
            const u = []
            for (const x of drop.urls) u.push(x.toString())
            drop.accept()
            c.filesDropped(u)
        }
    }

    Rectangle {
        visible: c.running && !c.reordering && c.showDot
        width: Math.max(3, Math.round(c.iconSize * 0.088)); height: width; radius: width / 2
        color: Theme.fg2
        anchors.horizontalCenter: parent.horizontalCenter
        y: c.height + c.iconSize * 0.21 - height / 2
    }

    Item {
        id: tip
        readonly property bool want: !c.isLine && iconMa.containsMouse && !c.dragging && !c.reordering && !c.inFlight
        readonly property real bodyH: 30
        readonly property real tailH: 8
        readonly property real bw: lbl.implicitWidth + 32
        z: 100
        width: bw; height: bodyH + tailH
        x: (c.width - width) / 2
        y: (c.iconSize - c.iconSize * c.fa) - height - 6
        visible: opacity > 0.01
        opacity: want ? 1 : 0
        scale: want ? 1 : 0.9
        transformOrigin: Item.Bottom
        Behavior on opacity { NumberAnimation { duration: 140 } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                id: sp
                readonly property real w: tip.bw
                readonly property real h: tip.bodyH
                readonly property real r: 15
                readonly property real cx: w / 2
                fillColor: Theme.dark ? Qt.rgba(0.16, 0.16, 0.17, 0.97) : Qt.rgba(0.98, 0.98, 0.99, 0.97)
                strokeColor: Theme.dark ? Qt.rgba(1, 1, 1, 0.26) : Qt.rgba(0, 0, 0, 0.14)
                strokeWidth: 1.5
                startX: sp.r + 1; startY: 1
                PathLine { x: sp.w - sp.r - 1; y: 1 }
                PathArc { x: sp.w - 1; y: sp.r + 1; radiusX: sp.r; radiusY: sp.r }
                PathLine { x: sp.w - 1; y: sp.h - sp.r - 1 }
                PathArc { x: sp.w - sp.r - 1; y: sp.h - 1; radiusX: sp.r; radiusY: sp.r }
                PathLine { x: sp.cx + 9; y: sp.h - 1 }
                PathQuad { x: sp.cx + 2; y: sp.h + 6; controlX: sp.cx + 5.5; controlY: sp.h + 1.5 }
                PathQuad { x: sp.cx - 2; y: sp.h + 6; controlX: sp.cx; controlY: sp.h + 8 }
                PathQuad { x: sp.cx - 9; y: sp.h - 1; controlX: sp.cx - 5.5; controlY: sp.h + 1.5 }
                PathLine { x: sp.r + 1; y: sp.h - 1 }
                PathArc { x: 1; y: sp.h - sp.r - 1; radiusX: sp.r; radiusY: sp.r }
                PathLine { x: 1; y: sp.r + 1 }
                PathArc { x: sp.r + 1; y: 1; radiusX: sp.r; radiusY: sp.r }
            }
        }
        Text {
            id: lbl
            x: (parent.width - width) / 2
            y: (tip.bodyH - height) / 2
            text: c.modelData.name || ""
            color: Theme.fg
            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
        }
    }

    readonly property real thumbSize: iconSize * fa * 1.05
    Item {
        visible: c.isMin && !c.inFlight && thumb.status === Image.Ready
        width: c.thumbSize; height: width
        anchors.bottom: parent.bottom
        anchors.bottomMargin: (c.iconSize * c.fa - height) / 2
        anchors.horizontalCenter: parent.horizontalCenter
        scale: iconMa.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
        Image {
            id: thumb
            anchors.fill: parent
            readonly property var mem: {
                if (!c.isMin || !c.genie) return null
                const _r = c.genie.thumbsRev, t = c.genie.thumbs[c.modelData.addr]
                return t && t.small ? t.small : null
            }
            property int tries: 0
            source: !c.isMin ? "" : mem ? mem.url : c.inFlight ? "" : "file://" + c.modelData.thumb + "?" + c.modelData.seq + "." + tries
            property bool failed: false
            onStatusChanged: {
                if (status === Image.Ready) failed = false
                else if (status === Image.Error) { failed = true; if (tries < 6) thumbRetry.restart() }
            }
            fillMode: Image.PreserveAspectFit
            cache: !!mem
            asynchronous: true; smooth: true; mipmap: true
        }
    }

    Timer { id: thumbRetry; interval: 500; onTriggered: thumb.tries++ }

    MouseArea {
        id: iconMa
        visible: !c.isLine
        anchors.fill: parent
        anchors.topMargin: -c.iconSize * (c.magMax - 1) - 4
        anchors.bottomMargin: -c.padV
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton

        property real px: 0
        property real py: 0
        property bool wasDrag: false
        function scenePos(mouse) { return mapToItem(null, mouse.x, mouse.y) }

        onPressed: mouse => {
            const p = scenePos(mouse)
            px = p.x; py = p.y
            wasDrag = false
        }
        onPositionChanged: mouse => {
            if (!(pressedButtons & Qt.LeftButton) || c.modelData.kind !== "app") return
            const p = scenePos(mouse)
            if (!wasDrag && Math.abs(p.x - px) + Math.abs(p.y - py) > 10) {
                wasDrag = true
                c.reordering = true
                c.reorderStarted()
            }
            if (wasDrag) { c.dragDX = p.x - px; c.dragDY = p.y - py; c.reorderMoved(p.x, p.y) }
        }
        onReleased: mouse => {
            if (!wasDrag) return
            const p = scenePos(mouse)
            c.reordering = false
            c.dragDX = 0; c.dragDY = 0
            c.reorderEnded(p.x, p.y)
        }
        onCanceled: {
            if (!wasDrag) return
            c.reordering = false
            c.dragDX = 0; c.dragDY = 0
            c.reorderCanceled()
        }
        onClicked: mouse => {
            if (wasDrag) return
            if (c.isMin) {
                if (mouse.button === Qt.LeftButton && c.genie) c.genie.restore(c.modelData.addr)
            } else if (mouse.button === Qt.RightButton) {
                if (c.modelData.kind === "app") c.contextRequested(c.center0)
            } else if (c.modelData.kind === "folder") {
                c.folderRequested(c.center0)
            } else if (mouse.button === Qt.MiddleButton || !c.running) {
                c.launched()
                c.launch()
            } else if (c.genie && c.genie.tryRestore(c.modelData.wins)) {
                c.activated()
            } else {
                c.activated()
                c.focusApp()
            }
        }
    }

    Rectangle {
        visible: c.isDiv
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        width: 1
        height: c.iconSize * 1.12
        radius: 0.5
        color: Theme.strokeHi
    }

    Rectangle {
        visible: c.isSep
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        width: sepMa.containsMouse || sepMa.pressed ? 3 : 1
        height: c.iconSize * 1.12
        radius: width / 2
        color: sepMa.containsMouse || sepMa.pressed ? Theme.fg2 : Theme.strokeHi
        Behavior on width { NumberAnimation { duration: 100 } }
    }
    MouseArea {
        id: sepMa
        visible: c.isSep
        anchors.fill: parent
        anchors.topMargin: -c.padV
        anchors.bottomMargin: -c.padV
        hoverEnabled: true
        cursorShape: Qt.SizeVerCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property bool sizing: false
        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) { sizing = false; c.contextRequested(c.center0); return }
            sizing = true
            c.dragStarted(mapToItem(null, mouse.x, mouse.y).y)
        }
        onPositionChanged: mouse => { if (pressed && sizing) c.dragMoved(mapToItem(null, mouse.x, mouse.y).y) }
        onReleased: { if (sizing) c.dragEnded(); sizing = false }
        onCanceled: { if (sizing) c.dragEnded(); sizing = false }
    }
}
