import QtQuick
import Quickshell.Wayland

Item {
    id: wc
    property var tl: null
    property bool liveOn: true
    ScreencopyView {
        anchors.fill: parent
        captureSource: wc.tl
        live: wc.liveOn
        visible: hasContent
    }
}
