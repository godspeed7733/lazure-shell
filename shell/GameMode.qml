import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Scope {
    id: gm
    property bool active: false
    property string extra: ""
    readonly property string builtin: "minecraft|net-minecraft|vinegarhq|sober|steam_app_|gamescope|lutris|\\.exe$|^cs2$|^dota2$|^factorio$|^terraria$|^hl2_linux$"

    FileView {
        id: ef
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/game-classes"
        watchChanges: true
        printErrors: false
        onFileChanged: ef.reload()
        onLoaded: { gm.extra = ef.text().split("\n").map(s => s.trim()).filter(s => s !== "" && !s.startsWith("#")).join("|"); chk.restart() }
    }

    function isGame(c) {
        let re
        try { re = new RegExp(gm.builtin + (gm.extra !== "" ? "|" + gm.extra : ""), "i") } catch (e) { re = new RegExp(gm.builtin, "i") }
        return re.test(c["class"] || "") || re.test(c["initialClass"] || "")
    }

    Process {
        id: clients
        command: ["hyprctl", "activewindow", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let on = false, fs = false
                try {
                    const w = JSON.parse(text)
                    on = !!w && (w["class"] !== undefined) && (gm.isGame(w) || w["contentType"] === "game")
                    fs = !!w && !!w["fullscreen"]
                } catch (e) { return }
                gm.active = on
                Theme.fsFocus = fs
            }
        }
    }
    Timer { id: chk; interval: 250; onTriggered: if (!clients.running) clients.running = true }
    Component.onCompleted: chk.restart()

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (ev.name === "activewindowv2" || ev.name === "activewindow" || ev.name === "openwindow" || ev.name === "closewindow" || ev.name === "fullscreen") chk.restart()
            if (ev.name === "openwindow") {
                const a = (ev.data || "").split(",")[0]
                if (a !== "") Quickshell.execDetached(["lazure-layout", "fit", a])
            }
        }
    }

    onActiveChanged: {
        Theme.lowPower = active
        Quickshell.execDetached(["lazure-game-profile", active ? "on" : "off"])
    }

    IpcHandler {
        target: "gamemode"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function status(): string { return gm.active ? "on" : "off" }
        function refresh(): void { chk.restart() }
    }
}
