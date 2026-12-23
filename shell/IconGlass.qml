import QtQuick

ShaderEffect {
    property variant source
    property variant bg
    property real mode: Theme.iconStyle === "clear" ? 3 : 2
    property real strength: Theme.iconStrength
    property color tint: Theme.iconTint
    property real dark: Theme.dark ? 1 : 0
    property vector2d itemSize: Qt.vector2d(width, height)
    property vector2d origin: Qt.vector2d(0, 0)
    property vector2d screenSize: bg ? Qt.vector2d(bg.screenW, bg.screenH) : Qt.vector2d(1920, 1080)
    property real amount: Theme.iconGlassAmt
    fragmentShader: Qt.resolvedUrl("iconglass.frag.qsb")
}
