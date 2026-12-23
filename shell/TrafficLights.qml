import QtQuick
import Quickshell

Row {
    id: tl
    signal close()
    property bool minimize: true
    property bool zoom: true
    spacing: 8
    readonly property bool hov: h1.containsMouse || h2.containsMouse || h3.containsMouse

    component Light: Rectangle {
        id: lt
        property color c
        property color edge
        property bool enabledL: true
        property string glyph: ""
        property alias ma: lma
        signal hit()
        width: 13; height: 13; radius: 6.5
        color: enabledL ? c : (Theme.dark ? "#55555a" : "#d5d5d8")
        border.width: 0.5; border.color: enabledL ? edge : Qt.rgba(0, 0, 0, 0.12)
        scale: lma.pressed && enabledL ? 0.86 : 1
        Behavior on scale { NumberAnimation { duration: 90 } }
        Item {
            anchors.fill: parent
            visible: tl.hov && lt.enabledL
            readonly property color ink: Qt.rgba(0, 0, 0, 0.55)
            Rectangle { visible: lt.glyph === "x"; anchors.centerIn: parent; width: 7.5; height: 1.4; radius: 0.7; color: parent.ink; rotation: 45 }
            Rectangle { visible: lt.glyph === "x"; anchors.centerIn: parent; width: 7.5; height: 1.4; radius: 0.7; color: parent.ink; rotation: -45 }
            Rectangle { visible: lt.glyph === "min"; anchors.centerIn: parent; width: 7.5; height: 1.5; radius: 0.75; color: parent.ink }
            Canvas {
                visible: lt.glyph === "zoom"
                anchors.fill: parent
                onPaint: {
                    const x = getContext("2d")
                    x.reset(); x.fillStyle = "rgba(0,0,0,0.55)"
                    x.beginPath(); x.moveTo(3.6, 3.6); x.lineTo(8.2, 3.6); x.lineTo(3.6, 8.2); x.closePath(); x.fill()
                    x.beginPath(); x.moveTo(9.4, 9.4); x.lineTo(4.8, 9.4); x.lineTo(9.4, 4.8); x.closePath(); x.fill()
                }
            }
        }
        MouseArea { id: lma; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: if (lt.enabledL) lt.hit() }
    }

    Light { id: l1; c: "#ff5f57"; edge: "#e0443e"; glyph: "x"; onHit: Qt.callLater(function () { tl.close() }) }
    Light {
        id: l2; c: "#febc2e"; edge: "#dea123"; glyph: "min"; enabledL: tl.minimize
        onHit: Qt.callLater(function () { LocalIpc.run(["genie", "minimize"]) })
    }
    Light {
        id: l3; c: "#28c840"; edge: "#1aab29"; glyph: "zoom"; enabledL: tl.zoom
        onHit: Quickshell.execDetached(["lazure-zoom"])
    }
    property alias h1: l1.ma
    property alias h2: l2.ma
    property alias h3: l3.ma
}
