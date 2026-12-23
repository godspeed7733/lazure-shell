import QtQuick

Glass {
    id: k
    property bool active: false
    property real baseW: 36
    property real stretch: 10
    property bool plainIdle: false
    property real gl: (plainIdle && !active) ? 0 : 1
    Behavior on gl { NumberAnimation { duration: 160 } }
    readonly property real extra: width - baseW
    radius: height / 2
    rim: 1.4
    width: baseW + (active ? stretch : 0)
    hovered: false
    Behavior on width { NumberAnimation { duration: 170; easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.4 } }

    Rectangle {
        anchors.fill: parent; radius: k.radius
        color: Qt.rgba(1, 1, 1, Theme.dark ? 0.26 : 0.52)
    }
    Rectangle {
        x: k.radius * 0.7; y: 2
        width: parent.width - k.radius * 1.4; height: parent.height * 0.34
        radius: height / 2
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.55) }
            GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.0) }
        }
    }

    Rectangle {
        anchors.fill: parent; radius: k.radius
        color: "white"
        opacity: 1 - k.gl
        visible: opacity > 0.01
        border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.10)
    }
}
