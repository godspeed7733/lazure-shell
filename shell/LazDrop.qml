import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: ad

    property bool enabled: true
    property bool ready: false
    property var devices: []
    property bool scanning: false
    property bool sheetOpen: false
    property var sharePaths: []
    property string lastError: ""

    readonly property string stateFile: Quickshell.env("HOME") + "/.local/state/lazure-settings/lazdrop"
    FileView {
        path: ad.stateFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: ad.enabled = text().trim() !== "off"
        onLoadFailed: ad.enabled = true
    }
    function setEnabled(on) {
        enabled = on
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s" "$2" > "$1"', "_", stateFile, on ? "on" : "off"])
    }
    onEnabledChanged: tell({ cmd: "receive", on: enabled })

    Process {
        id: daemon
        running: ad.enabled || ad.sheetOpen || cards.count > 0
        command: ["lazure-lazdrop"]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => { try { ad.handle(JSON.parse(line)) } catch (e) {} } }
        onRunningChanged: {
            if (running) ad.tell({ cmd: "receive", on: ad.enabled })
            else { ad.ready = false; ad.devices = [] }
        }
        onExited: code => { if (code === 2 && ad.enabled) retry.restart() }
    }
    Timer { id: retry; interval: 10000; onTriggered: if (ad.enabled && !daemon.running) daemon.running = true }
    function tell(o) { if (daemon.running) daemon.write(JSON.stringify(o) + "\n") }

    function handle(e) {
        switch (e.ev) {
        case "ready": ready = true; lastError = ""; if (sheetOpen) scan(); break
        case "error":
            lastError = e.reason
            if (e.reason === "port") Quickshell.execDetached(["notify-send", "-a", "LazDrop", "LazDrop",
                Tr.t("Port 53317 is in use. Quit the LocalSend app to use LazDrop.")])
            break
        case "devices": devices = e.list; break
        case "scanned": devices = e.list; scanning = false; break
        case "incoming":
            Theme.sound("pop")
            upsert(e.sid, { dir: "in", phase: "ask", peer: e.peer, files: fileText(e.files), count: e.files.length,
                            total: e.total, done: 0, paths: "", text: "", reason: "" })
            break
        case "text":
            Theme.sound("pop")
            upsert(e.sid, { dir: "in", phase: "text", peer: e.peer, files: "", count: 0, total: 0, done: 0, paths: "", text: e.text, reason: "" })
            break
        case "sending":
            upsert(e.sid, { dir: "out", phase: "wait", peer: e.peer, files: fileText(e.files), count: e.files.length,
                            total: e.total, done: 0, paths: "", text: "", reason: "" })
            break
        case "accepted": upsert(e.sid, { phase: "run" }); break
        case "progress": upsert(e.sid, { phase: "run", done: e.done, total: e.total }); break
        case "done":
            upsert(e.sid, { phase: "done", done: e.total || 0, paths: (e.paths || []).join("\n") })
            break
        case "failed": upsert(e.sid, { phase: "failed", reason: e.reason }); break
        }
    }
    function fileText(fs) {
        if (!fs || fs.length === 0) return ""
        return fs.length === 1 ? "“" + fs[0].name.split("/").pop() + "”" : fs.length + " " + Tr.t("items")
    }

    ListModel { id: cards }
    function indexOf(sid) { for (let i = 0; i < cards.count; i++) if (cards.get(i).sid === sid) return i; return -1 }
    function upsert(sid, o) {
        const i = indexOf(sid)
        if (i < 0) { if (o.peer !== undefined) cards.insert(0, Object.assign({ sid: sid }, o)); return }
        for (const k in o) cards.setProperty(i, k, o[k])
    }
    function drop(sid) { const i = indexOf(sid); if (i >= 0) cards.remove(i) }
    function fmt(n) {
        if (n < 1024) return n + " B"
        if (n < 1048576) return (n / 1024).toFixed(0) + " KB"
        if (n < 1073741824) return (n / 1048576).toFixed(1) + " MB"
        return (n / 1073741824).toFixed(2) + " GB"
    }
    function showInFiles(paths) {
        const p = paths.split("\n")[0]
        if (p) LocalIpc.run(["files", "openPath", p.substring(0, p.lastIndexOf("/"))])
    }

    function share(paths) {
        sharePaths = paths.filter(p => p !== "")
        if (sharePaths.length === 0) return
        sheetOpen = true
        if (ready) scan()
    }
    function scan() { scanning = true; tell({ cmd: "scan" }) }
    function sendTo(id) {
        tell({ cmd: "send", to: id, paths: sharePaths, sid: "out-" + Date.now() })
        sheetOpen = false
    }

    IpcHandler {
        target: "lazdrop"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { ad.setEnabled(!ad.enabled) }
        function on(): void { ad.setEnabled(true) }
        function off(): void { ad.setEnabled(false) }
        function status(): string { return ad.enabled ? "on" : "off" }
        function share(paths: string): void { ad.share(paths.split("\n")) }
    }

    PanelWindow {
        id: cwin
        visible: cards.count > 0
        anchors { top: true; right: true }
        margins { top: 44; right: 12 }
        implicitWidth: 380
        implicitHeight: Math.max(1, ccol.implicitHeight)
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-banner"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Backdrop { id: cbd; active: cwin.visible; screenW: cwin.screen ? cwin.screen.width : 1920; screenH: cwin.screen ? cwin.screen.height : 1080 }

        Column {
            id: ccol
            width: parent.width
            spacing: 8
            property bool lensCtx: true
            property var lensSrc: cbd
            property real lensBaseX: (cwin.screen ? cwin.screen.width : 1920) - 12 - cwin.width
            property real lensBaseY: 44

            Repeater {
                model: cards
                delegate: LazDropCard { owner: ad; width: ccol.width }
            }
        }
    }

    LazyLoader {
        active: ad.sheetOpen

        PanelWindow {
            id: swin
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "quickshell-banner"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            Backdrop { id: sbd; screenW: swin.width; screenH: swin.height }

            MouseArea { anchors.fill: parent; onClicked: ad.sheetOpen = false }

            Item {
                id: sroot
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: ad.sheetOpen = false
                property bool lensCtx: true
                property var lensSrc: sbd
                property real lensBaseX: 0
                property real lensBaseY: 0

                Glass {
                    id: sheet
                    anchors.centerIn: parent
                    width: 420
                    height: 250
                    radius: 26
                    property bool vis: false
                    Component.onCompleted: vis = true
                    scale: vis ? 1 : 0.92
                    opacity: vis ? 1 : 0
                    Behavior on scale { SpringAnimation { spring: Theme.springK; damping: Theme.springDamp; epsilon: 0.001 } }
                    Behavior on opacity { NumberAnimation { duration: 160 } }
                    MouseArea { anchors.fill: parent }

                    Column {
                        x: 22; y: 18
                        width: parent.width - 44
                        spacing: 2
                        Text {
                            text: "LazDrop"
                            color: Theme.fg
                            font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
                        }
                        Text {
                            width: parent.width; elide: Text.ElideMiddle
                            text: ad.sharePaths.length === 1 ? ad.sharePaths[0].split("/").pop() : ad.sharePaths.length + " " + Tr.t("items")
                            color: Theme.fg2
                            font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                    }

                    Flickable {
                        id: dl
                        x: 14; y: 64
                        width: parent.width - 28; height: 130
                        contentWidth: drow.width; contentHeight: height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        Row {
                            id: drow
                            height: parent.height
                            spacing: 4
                            Repeater {
                                model: ad.devices
                                delegate: Item {
                                    id: dv
                                    required property var modelData
                                    width: 96; height: 124
                                    Glass {
                                        id: av
                                        width: 64; height: 64; radius: 32
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: 8
                                        hovered: dma.containsMouse
                                        pressed: dma.pressed
                                        Icon {
                                            anchors.centerIn: parent
                                            name: dv.modelData.type === "mobile" ? "phone" : "computer"
                                            size: 28; color: Theme.fg; reactive: false
                                        }
                                    }
                                    Text {
                                        anchors.top: av.bottom; anchors.topMargin: 8
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                                        text: dv.modelData.name
                                        color: Theme.fg
                                        font.family: Theme.font; font.pixelSize: Theme.tCallout
                                    }
                                    MouseArea {
                                        id: dma
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: ad.sendTo(dv.modelData.id)
                                    }
                                }
                            }
                        }
                    }

                    Column {
                        visible: ad.devices.length === 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 82
                        spacing: 10
                        Icon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            name: "lazdrop"; size: 34; color: Theme.accent; reactive: false
                            SequentialAnimation on opacity {
                                running: ad.scanning || !ad.ready; loops: Animation.Infinite
                                NumberAnimation { from: 1; to: 0.35; duration: Theme.dur(700); easing.type: Easing.InOutSine }
                                NumberAnimation { from: 0.35; to: 1; duration: Theme.dur(700); easing.type: Easing.InOutSine }
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 340
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: ad.lastError === "port" ? Tr.t("Quit the LocalSend app to use LazDrop.")
                                 : (ad.scanning || !ad.ready) ? Tr.t("Looking for devices…")
                                 : Tr.t("No devices found. Open LocalSend on the other device and join the same network.")
                            color: Theme.fg2
                            font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                    }

                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 16
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 14
                        spacing: 8
                        CardBtn { label: Tr.t("Refresh"); onClicked: ad.scan() }
                        CardBtn { label: Tr.t("Cancel"); onClicked: ad.sheetOpen = false }
                    }
                }
            }
        }
    }
}
