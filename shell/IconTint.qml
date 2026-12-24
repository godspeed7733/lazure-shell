import QtQuick

ShaderEffect {
    property variant source
    property real mode: Theme.iconStyle === "clear" ? 3 : Theme.iconStyle === "tinted" ? 2 : (Theme.iconStyle === "dark" ? 1 : 0)
    property real tinted: mode === 2 ? 1 : 0
    property real strength: Theme.iconStrength
    property color tint: Theme.iconTint
    property real dark: Theme.dark ? 1 : 0
    property vector2d itemSize: Qt.vector2d(width, height)
    property var lensSrc: null
    property variant bg: lensSrc ? lensSrc : source
    property real lens: lensSrc ? 1 : 0
    property vector2d origin: Qt.vector2d(0, 0)
    property vector2d screenSize: lensSrc ? Qt.vector2d(lensSrc.screenW, lensSrc.screenH) : Qt.vector2d(1, 1)
    fragmentShader: Qt.resolvedUrl(mode >= 2 ? "iconglass.frag.qsb" : "icontint.frag.qsb")
}
