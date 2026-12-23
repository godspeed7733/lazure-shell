import QtQuick

Rectangle {
    id: b
    property string text
    property bool primary: false
    signal clicked

    width: lbl.implicitWidth + 22; height: 24; radius: 7
    color: primary ? (ma.containsMouse ? Qt.lighter(Theme.accent, 1.1) : Theme.accent)
                   : (ma.containsMouse ? Theme.track : Theme.off)
    scale: ma.pressed ? 0.96 : 1
    Behavior on color { ColorAnimation { duration: 100 } }
    Behavior on scale { NumberAnimation { duration: 100 } }

    Text {
        id: lbl
        anchors.centerIn: parent
        text: b.text
        color: b.primary ? "white" : Theme.fg
        font.family: Theme.font; font.pixelSize: Theme.tBody
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        onClicked: b.clicked()
    }
}
