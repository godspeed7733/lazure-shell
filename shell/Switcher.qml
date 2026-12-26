import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root

    property bool active: false
    property bool revealed: false
    property int sel: 0
    property var apps: []

    property var mru: []
    property var lastAddr: ({})

    property real prog: revealed ? 1 : 0
    Behavior on prog { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    function addr(a) { return a.startsWith("0x") ? a : "0x" + a }
    function classOf(t) {
        if (!t) return ""
        const o = t.lastIpcObject
        if (o && o.class) return o.class
        return (t.wayland && t.wayland.appId) ? t.wayland.appId : ""
    }
    function isMapped(t) {
        const o = t.lastIpcObject
        return !o || o.mapped === undefined || o.mapped
    }
    function touch(t) {
        const c = classOf(t)
        if (c === "") return
        mru = [c].concat(mru.filter(x => x !== c))
        const m = lastAddr
        m[c] = t.address
        lastAddr = m
    }
    function rank(c) {
        const i = mru.indexOf(c)
        return i < 0 ? 1000 : i
    }

    function build() {
        if (Hyprland.activeToplevel) touch(Hyprland.activeToplevel)
        const by = {}
        for (const t of Hyprland.toplevels.values) {
            const c = classOf(t)
            if (c === "" || !isMapped(t)) continue
            if (!by[c]) by[c] = []
            by[c].push(t)
        }
        const classes = Object.keys(by)
        classes.sort((a, b) => rank(a) - rank(b))
        apps = classes.map(c => {
            const wins = by[c]
            let a = wins[0].address
            const last = lastAddr[c]
            if (last && wins.some(w => w.address === last)) a = last
            const e = DesktopEntries.heuristicLookup(c)
            return {
                cls: c,
                address: a,
                count: wins.length,
                name: (e && e.name) ? e.name : c,
                icon: Quickshell.iconPath((e && e.icon) ? e.icon : c.toLowerCase(), true) || ""
            }
        })
    }

    function begin(backwards) {
        build()
        if (apps.length < 2) return false
        const cur = classOf(Hyprland.activeToplevel)
        const first = (apps[0].cls === cur) ? 1 : 0
        sel = backwards ? apps.length - 1 : first
        active = true
        revealTimer.restart()
        return true
    }
    function next() {
        if (!active) { if (!begin(false)) return }
        else sel = (sel + 1) % apps.length
        idle.restart()
    }
    function prev() {
        if (!active) { if (!begin(true)) return }
        else sel = (sel - 1 + apps.length) % apps.length
        idle.restart()
    }
    function end() {
        active = false
        revealed = false
        revealTimer.stop()
        idle.stop()
    }
    function commit() {
        if (!active) return
        const a = apps[sel]
        end()
        if (a && Reveal.on) Reveal.restore(addr(a.address))
        else if (a) Hyprland.dispatch("focuswindow address:" + addr(a.address))
    }

    Timer { id: revealTimer; interval: 150; onTriggered: if (root.active) root.revealed = true }
    Timer { id: idle; interval: 5000; onTriggered: root.end() }

    Connections {
        target: Hyprland
        function onActiveToplevelChanged() { root.touch(Hyprland.activeToplevel) }
    }
    Component.onCompleted: if (Hyprland.activeToplevel) touch(Hyprland.activeToplevel)

    IpcHandler {
        target: "switcher"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function next(): void { root.next() }
        function prev(): void { root.prev() }
        function commit(): void { root.commit() }
        function release(): void {
            if (!root.active) return
            Quickshell.execDetached(["sh", "-c", "lazure-genie-unlock; lazure-ipc genie arm; lazure-ipc switcher commit"])
        }
        function cancel(): void { root.end() }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            readonly property var mon: Hyprland.monitorFor(modelData)
            readonly property bool mine: mon ? mon.focused : false
            property bool live: false

            Connections {
                target: root
                function onRevealedChanged() { if (root.revealed) win.live = win.mine }
            }

            readonly property real pad: 16
            readonly property int n: root.apps.length
            readonly property real cell: Math.max(52, Math.min(92, (modelData.width - 160 - 2 * pad) / Math.max(1, n)))

            visible: live && (root.revealed || root.prog > 0.01)
            implicitWidth: pill.width
            implicitHeight: pill.height
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-switcher"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Glass {
                id: pill
                width: win.n * win.cell + 2 * win.pad
                height: win.cell + 2 * win.pad + 24
                radius: 30
                opacity: root.prog
                scale: 0.94 + 0.06 * root.prog

                Rectangle {
                    x: win.pad + root.sel * win.cell
                    y: win.pad
                    width: win.cell
                    height: win.cell
                    radius: 20
                    color: Theme.dark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.55)
                    border.width: 1
                    border.color: Theme.stroke
                    Behavior on x { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                }

                Repeater {
                    model: root.apps

                    Item {
                        id: cellItem
                        required property var modelData
                        required property int index
                        x: win.pad + index * win.cell
                        y: win.pad
                        width: win.cell
                        height: win.cell

                        readonly property real isz: win.cell - 22

                        Image {
                            anchors.centerIn: parent
                            width: cellItem.isz; height: cellItem.isz
                            source: cellItem.modelData.icon
                            sourceSize: Qt.size(cellItem.isz * 2, cellItem.isz * 2)
                            smooth: true
                            visible: source != ""
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: cellItem.isz; height: cellItem.isz
                            radius: cellItem.isz * 0.23
                            color: Theme.off
                            visible: cellItem.modelData.icon === ""
                            Text {
                                anchors.centerIn: parent
                                text: cellItem.modelData.name.charAt(0).toUpperCase()
                                color: Theme.fg
                                font.family: Theme.font
                                font.pixelSize: cellItem.isz * 0.5
                                font.weight: Font.DemiBold
                            }
                        }
                        Rectangle {
                            visible: cellItem.modelData.count > 1
                            anchors.right: parent.right; anchors.rightMargin: 6
                            anchors.top: parent.top; anchors.topMargin: 6
                            width: Math.max(18, cnt.implicitWidth + 8); height: 18; radius: 9
                            color: Theme.accent
                            Text {
                                id: cnt
                                anchors.centerIn: parent
                                text: cellItem.modelData.count
                                color: "white"
                                font.family: Theme.font
                                font.pixelSize: Theme.tCaption
                                font.weight: Font.Bold
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: { root.sel = cellItem.index; root.commit() }
                        }
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 10
                    width: parent.width - 2 * win.pad
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: root.apps[root.sel] ? root.apps[root.sel].name : ""
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: Theme.tBody
                    font.weight: Font.Medium
                }
            }
        }
    }
}
