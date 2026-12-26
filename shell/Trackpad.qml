pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: tp
    property var prefs: ({})
    function on(k) { return prefs[k] !== "off" }
    readonly property bool drag3: prefs.drag3 === "on"
    readonly property int fingers: drag3 || prefs.fingers === "4" ? 4 : 3

    signal swipeBegin(bool up)
    signal swipeMove(real mm)
    signal swipeEnd(real v)
    signal edgeBegin(bool open)
    signal edgeMove(real mm)
    signal edgeEnd(real v)

    property bool panelOpen: false
    property bool launchpadOpen: false
    onPanelOpenChanged: send()
    onFingersChanged: send()
    function send() { if (daemon.running) daemon.write("n " + fingers + "\np " + (panelOpen ? 1 : 0) + "\n") }

    function set(k, v) {
        const o = Object.assign({}, prefs); o[k] = v; prefs = o
        Quickshell.execDetached(["lazure-trackpad", "set", k, v])
    }
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/trackpad"
        watchChanges: true
        printErrors: false
        onFileChanged: file.reload()
        onLoaded: {
            const o = {}
            for (const l of file.text().split("\n")) { const i = l.indexOf("="); if (i > 0) o[l.slice(0, i)] = l.slice(i + 1).trim() }
            tp.prefs = o
        }
    }

    Process {
        id: daemon
        running: true
        stdinEnabled: true
        command: ["lazure-trackpad-daemon"]
        onStarted: tp.send()
        onExited: { tp.swipeEnd(0); tp.edgeEnd(0); retry.restart() }
        stdout: SplitParser {
            onRead: line => {
                const f = line.split(" ")
                if (ScreenTime.locked && /^(sb|eb|pi|po)$/.test(f[0])) return
                switch (f[0]) {
                case "sb": tp.swipeBegin(f[1] === "u"); break
                case "s": tp.swipeMove(+f[1]); break
                case "se": tp.swipeEnd(+f[1]); break
                case "eb": tp.edgeBegin(f[1] === "o"); break
                case "e": tp.edgeMove(+f[1]); break
                case "ee": tp.edgeEnd(+f[1]); break
                case "pi": if (Reveal.on) Reveal.toggle(); else if (tp.on("launchpad")) LocalIpc.run(["launchpad", "open"]); break
                case "po": if (tp.launchpadOpen) LocalIpc.run(["launchpad", "close"]); else if (tp.on("desktop") && !Reveal.on) Reveal.toggle(); break
                }
            }
        }
    }
    Timer { id: retry; interval: 3000; onTriggered: if (!daemon.running) daemon.running = true }
}
