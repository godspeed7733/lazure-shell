import QtQuick

ShaderEffect {
    id: fx
    property variant source
    property variant back
    property bool dark: false
    property real body: 0.5
    property vector2d origin: Qt.vector2d(0, 0)
    property vector2d screenSize: Qt.vector2d(1920, 1080)
    property real bevel: 9
    property real amp: 26
    property real blur: 2.5
    property real rim: 1
    readonly property bool failed: status === ShaderEffect.Error

    property vector2d itemSize: Qt.vector2d(width, height)
    property real c: dark ? 0.10 : 1.0
    Behavior on c { NumberAnimation { duration: Theme.dur(500) } }
    property vector4d tintTop: Qt.vector4d(c, c, c, Math.min(1, body * 1.12))
    property vector4d tintBot: Qt.vector4d(c, c, c, body * 0.80)
    fragmentShader: Qt.resolvedUrl("textglass.frag.qsb")
}
