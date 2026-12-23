pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: mp

    readonly property var builtin: ["sound", "bluetooth", "wifi"]
    readonly property var defaults: ["sound", "bluetooth", "wifi"]
    property var pinned: defaults

    property var icons: ({})
    property var active: ({})
    property var names: ({})
    property bool editing: false

    property bool dragging: false
    property string dragId: ""
    property string dragIcon: ""
    property real dragX: 0
    property bool overBar: false
    property var dragScreen: null

    readonly property var extra: pinned.filter(k => builtin.indexOf(k) < 0)

    function has(id) { return pinned.indexOf(id) >= 0 }
    function pin(id) { if (!has(id)) { pinned = pinned.concat([id]); save() } }
    function unpin(id) { if (has(id)) { pinned = pinned.filter(k => k !== id); save() } }

    readonly property string path: Quickshell.env("HOME") + "/.local/state/lazure-settings/menubar-pins"
    function save() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s" "$2" > "$1"', "_", path, pinned.join(",")])
    }
    FileView {
        path: mp.path
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const t = text().trim()
            mp.pinned = t === "" ? [] : t.split(",").map(x => x.trim()).filter((x, i, a) => x !== "" && a.indexOf(x) === i)
        }
        onLoadFailed: mp.pinned = mp.defaults
    }
}
