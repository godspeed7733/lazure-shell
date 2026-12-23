import QtQuick

Item {
    id: pr
    property real frac: 0
    property bool spinning: false
    signal clicked
    width: 32; height: 32
    property real shown: frac
    Behavior on shown { NumberAnimation { duration: 160 } }
    onShownChanged: ring.requestPaint()
    Canvas {
        id: ring
        anchors.fill: parent
        rotation: 0
        RotationAnimation on rotation { running: pr.spinning; from: 0; to: 360; duration: Theme.dur(1000); loops: Animation.Infinite }
        onPaint: {
            const c = getContext("2d"), r = width / 2 - 2
            c.reset()
            c.lineWidth = 2.6
            c.lineCap = "round"
            c.strokeStyle = Qt.rgba(0.04, 0.52, 1, 0.3)
            c.beginPath(); c.arc(width / 2, height / 2, r, 0, Math.PI * 2); c.stroke()
            const f = pr.spinning ? 0.22 : pr.shown
            if (f > 0.001) {
                c.strokeStyle = Theme.blue
                c.beginPath(); c.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + f * Math.PI * 2); c.stroke()
            }
        }
        Connections { target: pr; function onSpinningChanged() { ring.rotation = 0; ring.requestPaint() } }
    }
    Rectangle {
        anchors.centerIn: parent
        width: pma.pressed ? 9 : 10; height: width; radius: 2.5
        color: Theme.blue
    }
    MouseArea { id: pma; anchors.fill: parent; anchors.margins: -4; onClicked: pr.clicked() }
}
