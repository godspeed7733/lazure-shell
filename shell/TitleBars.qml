import QtQuick
import Quickshell
import Quickshell.Hyprland

Scope {
    id: root
    function paint() {
        Quickshell.execDetached(["hyprctl", "--batch",
            "keyword plugin:hyprbars:bar_color " + (Theme.dark ? "rgb(2b2b2d)" : "rgb(ececee)")
            + " ; keyword plugin:hyprbars:col.text " + (Theme.dark ? "rgb(dcdcdf)" : "rgb(3c3c40)")])
    }
    Connections { target: Theme; function onDarkChanged() { root.paint() } }
    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (ev.name === "openwindow") Quickshell.execDetached(["lazure-titlebars", "0x" + ev.data.split(",")[0]])
            else if (ev.name === "configreloaded") root.paint()
        }
    }
    Component.onCompleted: { paint(); Quickshell.execDetached(["lazure-titlebars"]) }
    Timer { interval: 3000; running: true; onTriggered: Quickshell.execDetached(["lazure-titlebars"]) }
}
