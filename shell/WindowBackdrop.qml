import QtQuick
import Quickshell
import Quickshell.Hyprland

ShaderEffectSource {
    id: wb
    property real screenW: 1920
    property real screenH: 1080
    property real screenX: 0
    property real screenY: 0
    property bool active: true
    readonly property int status: Image.Ready
    readonly property real shrink: 0.5
    readonly property bool enabledWin: Theme.refraction && Theme.refractWin

    x: -4; y: -4; width: 1; height: 1
    readonly property bool fast: fastT.running && !WinCap.quiet
    live: false
    hideSource: true
    mipmap: true
    textureSize: Qt.size(Math.max(2, Math.round(screenW * shrink)), Math.max(2, Math.round(screenH * shrink)))
    sourceItem: scene

    property rect roi: Qt.rect(0, 0, screenW, screenH)
    readonly property real roiMargin: 48

    property var wins: []
    property var pos: ({})
    property string lastKey: ""
    property string lastPosKey: ""
    function rebuild() {
        const out = []
        const wsId = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : -1
        if (LocalIpc.openPanel !== "mission") for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject
            if (!o || !t.wayland || o.mapped === false || o.hidden || !o.at || !o.size) continue
            if (!o.workspace || o.workspace.id !== wsId) continue
            if (((o.workspace.name || "") + "").indexOf("special") === 0) continue
            if (WinCap.own && o.pid === WinCap.ownPid) continue
            if (WinCap.dropped(t.address)) continue
            const x = o.at[0] - screenX, y = o.at[1] - screenY, w = o.size[0], h = o.size[1]
            const m = roiMargin
            if (x + w < roi.x - m || x > roi.x + roi.width + m || y + h < roi.y - m || y > roi.y + roi.height + m) continue
            out.push({ tl: t.wayland, addr: t.address, x: x, y: y, w: w, h: h, z: o.focusHistoryID })
        }
        out.sort((a, b) => b.z - a.z)
        const posKey = out.map(o => o.addr + ":" + o.x + "," + o.y + "," + o.w + "," + o.h).join("|")
        if (posKey !== wb.lastPosKey) {
            const moved = wb.lastPosKey !== ""
            wb.lastPosKey = posKey
            const p = {}
            for (const o of out) p[o.addr] = o
            pos = p
            if (moved) kick()
        }
        const key = out.map(o => o.addr).join("|")
        if (key !== wb.lastKey) { wb.lastKey = key; wins = out }
    }
    function refresh() { Hyprland.refreshToplevels(); rebuildT.restart() }
    Timer { id: rebuildT; interval: 16; onTriggered: wb.rebuild() }

    property real fastUntil: 0
    function kick() { if (WinCap.quiet) return; fastUntil = Date.now() + 1500; if (!fastT.running && active && enabledWin) fastT.start() }
    Timer {
        id: paintT
        interval: 33; repeat: true
        running: wb.active && wb.enabledWin && wb.fast
        onTriggered: wb.scheduleUpdate()
    }
    onFastChanged: if (!fast && active && enabledWin) scheduleUpdate()
    Timer {
        id: fastT; interval: 33; repeat: true
        onTriggered: {
            if (Date.now() > wb.fastUntil || !wb.active || !wb.enabledWin) { stop(); return }
            Hyprland.refreshToplevels()
            wb.rebuild()
        }
    }

    readonly property var geoEvents: ["openwindow", "movewindow", "movewindowv2", "resizeactive",
                                      "changefloatingmode", "fullscreen", "workspace", "workspacev2", "moveworkspace",
                                      "moveworkspacev2", "monitoradded", "monitorremoved", "activespecial",
                                      "togglespecialworkspace", "openlayer", "closelayer"]
    Connections {
        target: Hyprland
        enabled: wb.enabledWin
        function onRawEvent(ev) {
            const n = (ev.name || "") + ""
            if (n === "closewindow") {
                WinCap.closeWin(((ev.data || "") + "").trim())
                wb.rebuild()
                evT.restart()
                return
            }
            if (wb.geoEvents.indexOf(n) >= 0) wb.kick()
            evT.restart()
        }
    }
    Timer { id: evT; interval: 40; onTriggered: wb.refresh() }
    Connections { target: LocalIpc; enabled: wb.enabledWin; function onOpenPanelChanged() { wb.rebuild(); wb.kick() } }
    Connections {
        target: WinCap
        enabled: wb.enabledWin
        function onOwnChanged() { wb.rebuild() }
        function onAddrChanged() { wb.rebuild() }
        function onQuietChanged() { if (!WinCap.quiet && wb.active && wb.enabledWin) { wb.refresh(); wb.kick() } }
    }
    onEnabledWinChanged: if (enabledWin) { refresh(); kick() } else { wins = []; pos = ({}); lastKey = ""; lastPosKey = "" }
    onRoiChanged: if (active && enabledWin) rebuildT.restart()
    onActiveChanged: if (active && enabledWin) { refresh(); kick() }
    Timer { interval: 400; repeat: true; running: wb.active && wb.enabledWin && !fastT.running; onTriggered: wb.refresh() }
    Timer { interval: 100; repeat: true; running: wb.active && wb.enabledWin && !wb.fast; onTriggered: wb.scheduleUpdate() }
    Component.onCompleted: if (enabledWin) { refresh(); kick() }

    Item {
        id: scene
        width: wb.textureSize.width
        height: wb.textureSize.height

        Image {
            anchors.fill: parent
            source: wb.enabledWin && Theme.wallpaperPath !== "" ? "file://" + Theme.wallpaperPath : ""
            sourceSize: Qt.size(parent.width, parent.height)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
        }
        DesktopIconsMirror {
            visible: wb.enabledWin
            width: wb.screenW; height: wb.screenH
            transformOrigin: Item.TopLeft
            scale: wb.shrink
        }
        Repeater {
            model: ScriptModel { values: wb.enabledWin ? wb.wins : []; objectProp: "addr" }
            delegate: Loader {
                required property var modelData
                readonly property var p: wb.pos[modelData.addr] || modelData
                source: "WindowCapture.qml"
                x: p.x * wb.shrink
                y: p.y * wb.shrink
                width: p.w * wb.shrink
                height: p.h * wb.shrink
                onLoaded: { item.tl = modelData.tl; item.liveOn = Qt.binding(() => wb.active) }
            }
        }
    }
}
