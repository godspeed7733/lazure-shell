import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Scope {
    id: fq
    property var dock: null
    property bool shown: false
    property var apps: []
    property string sel: ""
    property bool ask: false
    readonly property var cur: apps.find(a => a.key === sel) || null

    IpcHandler {
        target: "forcequit"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { if (fq.shown) fq.shown = false; else fq.open() }
        function open(): void { fq.open() }
    }

    function open() {
        const a = Hyprland.activeToplevel
        sel = a && a.wayland ? dock.winKey(a.wayland) : ""
        ask = false
        Hyprland.refreshToplevels()
        rebuild()
        shown = true
    }
    function rebuild() {
        const m = {}
        for (const t of Hyprland.toplevels.values) {
            const w = t.wayland
            if (!w || w.title === "Force Quit Applications") continue
            const k = dock.winKey(w)
            if (!k) continue
            const e = dock.lookup(k), f = dock.fallbackApps[k], pid = t.lastIpcObject ? t.lastIpcObject.pid || 0 : 0
            const x = m[k] || (m[k] = { key: k, name: e ? e.name : f ? f.name : k, icon: e ? e.icon : f ? f.icon : k, wins: [], pids: [] })
            x.wins.push(w)
            if (pid > 1 && pid !== Quickshell.processId && x.pids.indexOf(pid) < 0) x.pids.push(pid)
        }
        apps = Object.values(m).sort((a, b) => a.name.localeCompare(b.name))
            .concat([{ key: "shell", name: Tr.t("Desktop and Dock"), icon: "lazure-files", wins: [], pids: [] }])
        if (!cur) sel = apps[0].key
    }
    Timer { interval: 1000; repeat: true; running: fq.shown && !fq.ask; onTriggered: { Hyprland.refreshToplevels(); fq.rebuild() } }

    function quit() {
        const a = cur
        ask = false
        if (!a) return
        if (a.key === "shell") { Quickshell.execDetached(["systemctl", "--user", "restart", "lazure-shell"]); return }
        if (a.pids.length > 0) Quickshell.execDetached(["kill", "-KILL"].concat(a.pids.map(String)))
        else for (const w of a.wins) w.close()
    }
    function move(d) {
        const i = apps.findIndex(a => a.key === sel)
        sel = apps[Math.max(0, Math.min(apps.length - 1, i + d))].key
        list.item.positionViewAtIndex(apps.findIndex(a => a.key === sel), ListView.Contain)
    }
    property var list: null

    LazyLoader {
        active: fq.shown
        AppWin {
            open: fq.shown
            title: "Force Quit Applications"
            implicitWidth: 380
            implicitHeight: 440
            tint: Theme.dark ? Qt.rgba(0.11, 0.11, 0.12, 0.94) : Qt.rgba(0.95, 0.95, 0.96, 0.96)
            onCloseRequested: fq.shown = false

            Item {
                anchors.fill: parent
                focus: true
                Component.onCompleted: forceActiveFocus()
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Escape) { if (fq.ask) fq.ask = false; else fq.shown = false }
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (fq.ask) fq.quit(); else fq.ask = true }
                    else if (e.key === Qt.Key_Down && !fq.ask) fq.move(1)
                    else if (e.key === Qt.Key_Up && !fq.ask) fq.move(-1)
                    else return
                    e.accepted = true
                }

                TrafficLights { id: lights; x: 18; y: 16; onClose: fq.shown = false }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 14
                    width: Math.min(implicitWidth, parent.width - 2 * (lights.width + 30)); elide: Text.ElideRight
                    text: Tr.t("Force Quit Applications")
                    color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
                }
                Text {
                    x: 20; y: 46; width: parent.width - 40; wrapMode: Text.Wrap
                    text: Tr.t("If an app doesn’t respond for a while, select its name and click Force Quit.")
                    color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                }
                Rectangle {
                    x: 20; y: 90; width: parent.width - 40; height: parent.height - 90 - 66
                    radius: 14; color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.05)
                    border.width: 1; border.color: Theme.stroke
                    ListView {
                        id: lv
                        anchors.fill: parent; anchors.margins: 6
                        clip: true; boundsBehavior: Flickable.StopAtBounds
                        model: fq.apps.length
                        Component.onCompleted: fq.list = { item: lv }
                        delegate: Rectangle {
                            id: r
                            required property int index
                            readonly property var a: fq.apps[index] || ({ key: "", name: "", icon: "" })
                            readonly property bool on: a.key === fq.sel
                            width: lv.width; height: 38; radius: 9
                            color: on ? Theme.accent : "transparent"
                            Image { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 26; height: 26; sourceSize: Qt.size(52, 52); source: r.a.icon ? Theme.appIcon(r.a.icon) : "" }
                            Text {
                                x: 44; width: parent.width - 54; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight
                                text: Tr.t(r.a.name); color: r.on ? "white" : Theme.fg
                                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                            }
                            MouseArea { anchors.fill: parent; onClicked: fq.sel = r.a.key; onDoubleClicked: fq.ask = true }
                        }
                    }
                }
                Text {
                    x: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: 26
                    width: parent.width - 40 - go.width - 12; elide: Text.ElideRight
                    text: Tr.t("Shortcut:") + " ⌥⌘⎋"
                    color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                }
                MacBtn {
                    id: go
                    anchors { right: parent.right; bottom: parent.bottom; rightMargin: 20; bottomMargin: 18 }
                    text: fq.sel === "shell" ? Tr.t("Relaunch") : Tr.t("Force Quit"); tintOn: true
                    onClicked: fq.ask = true
                }

                Rectangle {
                    anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.35); visible: fq.ask
                    MouseArea { anchors.fill: parent; hoverEnabled: true }
                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width - 48; height: askC.height + 40; radius: 20
                        color: Theme.dark ? "#2a2a2d" : "#f6f6f8"
                        border.width: 1; border.color: Theme.stroke
                        Column {
                            id: askC
                            x: 20; y: 20; width: parent.width - 40; spacing: 8
                            Text {
                                width: parent.width; wrapMode: Text.Wrap
                                text: Tr.t(fq.sel === "shell" ? "Do you want to relaunch “%1”?" : "Do you want to force “%1” to quit?").replace("%1", fq.cur ? Tr.t(fq.cur.name) : "")
                                color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
                            }
                            Text {
                                width: parent.width; wrapMode: Text.Wrap
                                text: fq.sel === "shell" ? Tr.t("The menu bar, the Dock and the built-in apps start again. Other apps keep running.") : Tr.t("You will lose any unsaved changes.")
                                color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                            }
                            Item {
                                width: parent.width; height: 34
                                Row {
                                    anchors.right: parent.right; anchors.bottom: parent.bottom; spacing: 8
                                    CardBtn { label: Tr.t("Cancel"); onClicked: fq.ask = false }
                                    CardBtn { label: go.text; primary: true; onClicked: fq.quit() }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
