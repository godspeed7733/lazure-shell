import QtQuick
import Quickshell

FloatingWindow {
    id: w
    property bool open: false
    property color tint: Theme.dark ? Qt.rgba(0.12, 0.12, 0.14, 0.82) : Qt.rgba(0.97, 0.97, 0.98, 0.86)
    default property alias body: bg.data
    property alias keysItem: bg
    signal opened()
    signal closeRequested()
    property bool closing: false
    visible: open || closing
    color: "transparent"
    onOpenChanged: {
        if (!open) { WinCap.closeOwn(); closing = true; closeT.restart() }
        else if (closing) { closing = false; closeT.stop(); opened() }
    }
    Timer { id: closeT; interval: WinCap.holdMs; onTriggered: w.closing = false }
    onVisibleChanged: { if (!visible) closeRequested(); else opened() }

    Rectangle {
        id: bg
        anchors.fill: parent
        color: w.tint
        focus: true
        Keys.onEscapePressed: w.closeRequested()
    }
}
