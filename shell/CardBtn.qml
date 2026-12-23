import QtQuick

Rectangle {
    id: cb
    property string label
    property bool primary: false
    signal clicked
    width: Math.max(64, t.implicitWidth + 20); height: 26; radius: 13
    color: primary ? (bma.pressed ? Qt.darker(Theme.accent, 1.15) : Theme.accent)
                   : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, bma.pressed ? 0.22 : (bma.containsMouse ? 0.16 : 0.1))
    Text {
        id: t
        anchors.centerIn: parent
        text: cb.label
        color: cb.primary ? "white" : Theme.fg
        font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
    }
    MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; onClicked: cb.clicked() }
}
