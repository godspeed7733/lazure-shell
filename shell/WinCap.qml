pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
    id: wc

    readonly property int ownPid: Quickshell.processId
    property bool own: false
    property string addr: ""

    readonly property int holdMs: 64
    function closeOwn() { own = true; ownT.restart(); hush() }
    function closeWin(a) { addr = norm(a); addrT.restart(); hush() }

    property bool quiet: false
    function hush() { quiet = true; quietT.restart() }
    Timer { id: quietT; interval: 250; onTriggered: wc.quiet = false }
    function norm(a) { return String(a || "").replace(/^0x/, "").toLowerCase() }
    function dropped(a) { return addr !== "" && norm(a) === addr }

    Timer { id: ownT; interval: 400; onTriggered: wc.own = false }
    Timer { id: addrT; interval: 600; onTriggered: wc.addr = "" }

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (((ev.name || "") + "") === "closewindow") wc.closeWin(((ev.data || "") + "").trim())
        }
    }
}
