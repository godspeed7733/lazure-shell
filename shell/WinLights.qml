import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root

    readonly property var classes: ["kitty"]
    readonly property real inset: 13

    property bool show: false
    property string addr: ""
    property real wx: 0
    property real wy: 0
    property var scr: null

    function screenAt(x, y) {
        const ss = Quickshell.screens
        for (const s of ss)
            if (x >= s.x && y >= s.y && x < s.x + s.width && y < s.y + s.height) return s
        return ss.length > 0 ? ss[0] : null
    }

    function recompute() {
        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject
            if (!o || !o.at || !o.size) continue
            if (o.mapped === false || o.hidden === true) continue
            if (o.focusHistoryID !== 0) continue
            const ws = o.workspace || {}
            if (String(ws.name || "").indexOf("special") === 0) break
            const fw = Hyprland.focusedWorkspace
            if (fw && ws.id !== undefined && fw.id !== ws.id) break
            if (o.fullscreen) break
            if (root.classes.indexOf((o.class || "").toLowerCase()) < 0) break
            const s = root.screenAt(o.at[0], o.at[1])
            if (!s) break
            root.addr = o.address || ""
            root.wx = o.at[0]; root.wy = o.at[1]
            root.scr = s
            root.show = true
            return
        }
        root.show = false
    }

    function refresh() { Hyprland.refreshToplevels(); soon.restart() }
    Timer { id: soon; interval: 60; onTriggered: root.recompute() }
    Connections {
        target: Hyprland
        function onRawEvent(ev) { evT.restart() }
    }
    Timer { id: evT; interval: 50; onTriggered: root.refresh() }
    Timer { interval: 400; repeat: true; running: root.show; onTriggered: root.refresh() }
    Component.onCompleted: root.refresh()

    PanelWindow {
        id: w
        visible: root.show && root.scr !== null && !Theme.lowPower
        screen: root.scr
        anchors { top: true; left: true }
        margins.left: Math.max(0, root.wx - (root.scr ? root.scr.x : 0))
        margins.top: Math.max(0, root.wy - (root.scr ? root.scr.y : 0))
        implicitWidth: Math.round(root.inset * 2 + lights.width)
        implicitHeight: Math.round(root.inset * 2 + lights.height)
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-winlights"
        WlrLayershell.layer: WlrLayer.Top
        mask: Region { item: lights }

        TrafficLights {
            id: lights
            x: root.inset; y: root.inset
            onClose: Quickshell.execDetached(["hyprctl", "dispatch", "closewindow", "address:" + root.addr])
        }
    }
}
