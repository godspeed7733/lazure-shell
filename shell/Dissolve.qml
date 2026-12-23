import QtQuick

Item {
    id: dz
    property Item source: null
    property real pad: 46
    property real durationMs: 650
    property real progress: 0
    signal finished()

    x: source ? source.x : 0
    y: source ? source.y - pad : 0
    width: source ? source.width + pad : 0
    height: source ? source.height + pad : 0
    visible: shader.visible

    function dissolve() {
        if (progress > 0) return
        seedPick.restart()
        anim.restart()
    }
    Timer { id: seedPick; interval: 1; onTriggered: shader.seed = Math.random() }
    NumberAnimation {
        id: anim
        target: dz; property: "progress"; from: 0.0001; to: 1
        duration: dz.durationMs; easing.type: Easing.InCubic
        onFinished: dz.finished()
    }

    ShaderEffectSource {
        id: cap
        sourceItem: dz.source
        hideSource: shader.visible
        live: false
        visible: false
    }
    ShaderEffect {
        id: shader
        anchors.fill: parent
        visible: dz.progress > 0 && status !== ShaderEffect.Error
        property real seed: 0
        property variant source: cap
        property real progress: dz.progress
        property vector2d itemSize: Qt.vector2d(width, height)
        property vector2d cardSize: dz.source ? Qt.vector2d(dz.source.width, dz.source.height) : Qt.vector2d(0, 0)
        property real pad: dz.pad
        fragmentShader: Qt.resolvedUrl("dust.frag.qsb")
    }
}
