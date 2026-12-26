import QtQuick
import Quickshell
import Quickshell.Wayland

Variants {
    model: Reveal.enabled || Reveal.on ? Quickshell.screens : []
    PanelWindow {
        required property var modelData
        screen: modelData
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "reveal"
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.keyboardFocus: !Reveal.on ? WlrKeyboardFocus.None : Reveal.grab ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
        MouseArea {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: if (Reveal.on) Reveal.toggle()
            onClicked: Reveal.toggle()
        }
    }
}
