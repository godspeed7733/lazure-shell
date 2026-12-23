import QtQuick

Glass {
    id: s
    property string label
    property string iconLow
    property string iconHigh
    property string endIcon: ""
    property real value: 0
    signal moved(real v)
    signal lowClicked
    signal endClicked

    radius: Math.round(height * 0.34)
    hovered: hoverMa.containsMouse

    MouseArea { id: hoverMa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }

    Text {
        x: 17; y: 12
        text: s.label; color: Theme.glassFg
        font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
    }

    Item {
        id: row
        y: 26; height: 34
        anchors.left: parent.left; anchors.leftMargin: 17
        anchors.right: endBtn.visible ? endBtn.left : parent.right
        anchors.rightMargin: endBtn.visible ? 10 : 17

        Item {
            id: lo
            anchors.left: parent.left
            width: 18; height: parent.height
            Icon { anchors.centerIn: parent; name: s.iconLow; size: 11; color: Theme.glassFg2 }
            MouseArea { anchors.fill: parent; onClicked: s.lowClicked() }
        }
        Icon {
            id: hi
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            name: s.iconHigh; size: 15; color: Theme.glassFg2
        }
        Item {
            id: area
            anchors.left: lo.right; anchors.leftMargin: 7
            anchors.right: hi.left; anchors.rightMargin: 9
            height: parent.height

            Rectangle {
                id: track
                width: parent.width; height: 6; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.glassTrack
            }
            Rectangle {
                height: 6; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                width: knob.x + knob.width / 2
                color: "#f2f2f7"
            }
            GlassKnob {
                id: knob
                visible: ma.pressed
                baseW: 26; height: 21
                stretch: 8
                plainIdle: true
                active: ma.pressed
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(1, s.value)) * (area.width - baseW) - extra / 2
                Behavior on x { enabled: !ma.pressed; NumberAnimation { duration: 100 } }
            }
            MouseArea {
                id: ma
                anchors.fill: parent
                function setFrom(mx) {
                    s.moved(Math.max(0, Math.min(1, (mx - knob.baseW / 2) / (area.width - knob.baseW))))
                }
                onPressed: mouse => setFrom(mouse.x)
                onPositionChanged: mouse => { if (pressed) setFrom(mouse.x) }
            }
        }
    }

    Rectangle {
        id: endBtn
        visible: s.endIcon !== ""
        anchors.right: parent.right; anchors.rightMargin: 14
        y: row.y + (row.height - height) / 2
        width: 32; height: 32; radius: 16
        color: Theme.glassOff
        Icon { anchors.centerIn: parent; name: s.endIcon; size: 14; color: Theme.glassFg }
        MouseArea { anchors.fill: parent; onClicked: s.endClicked() }
    }
}
