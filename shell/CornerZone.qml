import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: z

    property string corner: "tl"
    property var action: []
    property int dwell: 120
    property bool armed: true

    readonly property bool enabledZone: action && action.length > 0

    visible: enabledZone && !Theme.lowPower && !Theme.fsFocus
    anchors {
        top: corner.charAt(0) === "t"
        bottom: corner.charAt(0) === "b"
        left: corner.charAt(1) === "l"
        right: corner.charAt(1) === "r"
    }
    implicitWidth: 6
    implicitHeight: 6
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "quickshell-hotcorner"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Timer {
        id: dwellTimer
        interval: z.dwell
        onTriggered: {
            if (!z.armed || !z.visible) return
            z.armed = false
            LocalIpc.run(z.action)
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: dwellTimer.restart()
        onExited: { dwellTimer.stop(); z.armed = true }
    }
}
