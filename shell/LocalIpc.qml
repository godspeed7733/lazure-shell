pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: li
    property var handlers: ({})
    property string openPanel: ""
    function setOpen(t, on) { if (on) openPanel = t; else if (openPanel === t) openPanel = "" }
    function reg(t, h) { handlers[t] = h }
    function unreg(t, h) { if (handlers[t] === h) delete handlers[t] }
    function run(args) {
        const h = handlers[args[0]]
        const fn = String(args[1])
        if (h && typeof h[fn] === "function") {
            const rest = args.slice(2).map(a => String(a))
            Qt.callLater(() => {
                try { h[fn](...rest) }
                catch (e) { Quickshell.execDetached(["lazure-ipc"].concat(args)) }
            })
            return
        }
        Quickshell.execDetached(["lazure-ipc"].concat(args))
    }
}
