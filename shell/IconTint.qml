import QtQuick

ShaderEffect {
    property variant source
    property real mode: Theme.iconStyle === "clear" ? 3 : Theme.iconStyle === "tinted" ? 2 : (Theme.iconStyle === "dark" ? 1 : 0)
    property real strength: Theme.iconStrength
    property color tint: Theme.iconTint
    property real bright: Theme.iconBright
    property real dark: Theme.dark ? 1 : 0
    fragmentShader: Qt.resolvedUrl("icontint.frag.qsb")
}
