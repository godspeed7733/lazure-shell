import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Bluetooth

Scope {
    id: ap

    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/lazure-settings"
    property bool autoConnect: false
    property bool watchEnabled: true
    property bool debug: false

    readonly property var devs: Bluetooth.devices.values
    property string override: ""
    FileView {
        path: ap.stateDir + "/airpods-device"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: ap.override = text().trim().toLowerCase()
    }
    readonly property var pods: devs.filter(d => d.paired && (/airpods|beats/i.test(d.deviceName || d.name || "")
                                  || (override !== "" && ((d.deviceName || d.name || "").toLowerCase() === override || (d.address || "").toLowerCase() === override))))
    readonly property var pod: pods.length > 0 ? pods[0] : null

    property string podModel: ""
    Process {
        id: modelP
        command: ["bluetoothctl", "info", ap.pod ? ap.pod.address : "00:00:00:00:00:00"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = /Modalias:\s*bluetooth:v004Cp([0-9A-Fa-f]{4})/.exec(text)
                ap.podModel = m ? (m[1].slice(2, 4) + m[1].slice(0, 2)).toLowerCase() : ""
            }
        }
    }
    onPodChanged: if (pod && !modelP.running) modelP.running = true
    readonly property bool confirmedMine: pod !== null && (podConnected || (lastMac !== "" && lastMac.toUpperCase() === (pod.address || "").toUpperCase()))
    readonly property bool foreign: pod === null || (podModel !== "" && adv.mid !== undefined && adv.mid !== "" && adv.mid !== podModel)
    property bool connFailed: false
    readonly property bool podConnected: pod !== null && pod.connected
    readonly property bool powered: Bluetooth.defaultAdapter !== null && Bluetooth.defaultAdapter.enabled
    property bool paused: false
    readonly property bool watching: watchEnabled && powered && !ScreenTime.locked && !paused

    property var adv: ({ left: -1, right: -1, caseB: -1, chgL: false, chgR: false, chgC: false, model: "", kind: "standard", modelName: "AirPods", lid: -1, mid: "" })
    readonly property var modelTable: ({
        "0220": { n: "AirPods", k: "standard" }, "0f20": { n: "AirPods (2nd gen)", k: "standard" },
        "1320": { n: "AirPods (3rd gen)", k: "standard" }, "1920": { n: "AirPods 4", k: "standard" }, "1b20": { n: "AirPods 4", k: "standard" },
        "0e20": { n: "AirPods Pro", k: "pro" }, "1420": { n: "AirPods Pro (2nd gen)", k: "pro" }, "2420": { n: "AirPods Pro (2nd gen)", k: "pro" },
        "0a20": { n: "AirPods Max", k: "max" }, "1f20": { n: "AirPods Max", k: "max" },
        "0b20": { n: "Powerbeats Pro", k: "pro" }, "0520": { n: "BeatsX", k: "standard" }, "0620": { n: "Powerbeats3", k: "standard" },
        "0920": { n: "Beats Solo3", k: "max" }, "1020": { n: "Beats Flex", k: "standard" }
    })
    property bool popup: false
    property bool busy: false
    property double lastShown: 0

    IpcHandler {
        target: "airpods"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function test(): void { ap.adv = { left: 82, right: 80, caseB: 64, chgL: false, chgR: false, chgC: true, model: "AirPods", kind: "pro", modelName: "AirPods Pro", lid: 0 }; ap.showPopup(true) }
        function testStd(): void { ap.adv = { left: 100, right: 96, caseB: 80, chgL: false, chgR: false, chgC: false, model: "AirPods", kind: "standard", modelName: "AirPods", lid: 0 }; ap.showPopup(true) }
        function testMax(): void { ap.adv = { left: 74, right: 74, caseB: -1, chgL: false, chgR: false, chgC: false, model: "AirPods Max", kind: "max", modelName: "AirPods Max", lid: -1 }; ap.showPopup(true) }
        function connect(): void { ap.doConnect() }
        function pause(): void { ap.paused = true }
        function resume(): void { ap.paused = false }
        function toggleWatch(): void { ap.watchEnabled = !ap.watchEnabled }
        function debugOn(): void { ap.debug = true }
        function status(): string {
            return "pod=" + (ap.pod ? ap.pod.address + " " + (ap.pod.deviceName || ap.pod.name) : "none") + " connected=" + ap.podConnected
                 + " powered=" + ap.powered + " watching=" + ap.watching + " watcherRunning=" + watcher.running
                 + " locked=" + ScreenTime.locked + " busy=" + ap.busy + " tries=" + ap.connTries + " pods=" + ap.pods.length + " devs=" + ap.devs.length + " present=" + ap.present + " popup=" + ap.popup + " lid=" + ap.lastLid + " rssiMin=" + ap.rssiMin + " lastAdv=" + JSON.stringify(ap.adv)
        }
        function setRssi(v: int): void { ap.rssiMin = v }
        function lost(mac: string): void { ap.lostMac = mac; lostT.restart() }
    }

    FileView {
        path: ap.stateDir + "/airpods-autoconnect"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: ap.autoConnect = text().trim() === "on"
    }

    property bool present: false
    property double lastSeen: 0
    property string lastMac: ""
    property int lastLid: -2
    property int absentMs: 10000
    property bool dismissed: false
    function dismiss() { dismissed = true; popup = false; hideT.stop() }
    Timer {
        interval: 500; repeat: true; running: ap.popup && ap.present
        onTriggered: {
            const quiet = Date.now() - ap.lastSeen
            if (quiet > (ap.podConnected ? 6000 : 2500)) {
                if (ap.debug) console.log("airpods: case closed -> hide popup")
                ap.popup = false; hideT.stop()
                if (!ap.podConnected) { ap.present = false; ap.lastLid = -2; ap.dismissed = false }
            }
        }
    }
    Timer {
        interval: 2000; repeat: true; running: ap.present
        onTriggered: if (!ap.podConnected && Date.now() - ap.lastSeen > ap.absentMs) {
            if (ap.debug) console.log("airpods: case closed (no adverts)")
            ap.present = false; ap.popup = false; ap.lastLid = -2; ap.dismissed = false; hideT.stop()
        }
    }
    function showPopup(test, fromConn) {
        if (!test && dismissed) return
        busy = false
        connFailed = false
        popup = true
        if (test) hideT.restart(); else hideT.stop()
        if (autoConnect && !fromConn && !podConnected && !foreign) doConnect()
    }
    property int lidCand: -2
    property int lidHits: 0
    function seen(lid) {
        lastSeen = Date.now()
        if (podConnected) { present = true; lastLid = lid; lidCand = lid; lidHits = 0; return }
        if (!present) {
            present = true
            lastLid = lid; lidCand = lid; lidHits = 0
            if (debug) console.log("airpods: case open -> popup (scan running for " + Math.round((Date.now() - scanStarted) / 1000) + " s)")
            showPopup(false, false)
            return
        }
        if (lid < 0 || lid === lastLid) { lidCand = lastLid; lidHits = 0; return }
        if (lid !== lidCand) { lidCand = lid; lidHits = 1; return }
        if (++lidHits < 3) return
        lastLid = lid; lidHits = 0
        if (debug) console.log("airpods: lid reopened -> popup")
        dismissed = false
        showPopup(false, false)
    }
    function doConnect() {
        if (pod === null || foreign) {
            popup = false
            LocalIpc.run(["settings", "openPage", "bluetooth"])
            return
        }
        busy = true
        connFailed = false
        connTries = 0
        try { if (!pod.trusted) pod.trusted = true } catch (e) {}
        pod.connect()
        connT.restart()
        hideT.interval = 22000
        hideT.restart()
    }
    property int connTries: 0
    Timer {
        id: connT; interval: 5000
        onTriggered: {
            if (!ap.pod || ap.pod.connected || !ap.busy) return
            if (ap.connTries >= 2) { ap.busy = false; ap.connFailed = true; console.log("airpods: connect failed"); return }
            ap.connTries++
            console.log("airpods: connect retry", ap.connTries)
            Quickshell.execDetached(["bluetoothctl", "connect", ap.pod.address])
            connT.restart()
        }
    }
    Timer { id: hideT; interval: 12000; onTriggered: { ap.popup = false; hideT.interval = 12000 } }
    onPodConnectedChanged: {
        console.log("airpods: connected =", podConnected)
        if (podConnected) {
            busy = false
            connFailed = false
            hideT.interval = 5000
            if (popup) hideT.restart()
            else if (!dismissed) { popup = true; hideT.restart() }
        } else if (popup) { popup = false; hideT.stop() }
    }
    readonly property bool advKnown: adv.left >= 0 || adv.right >= 0 || adv.caseB >= 0

    property double scanStarted: 0
    onWatchingChanged: syncWatcher()
    Component.onCompleted: syncWatcher()
    function syncWatcher() {
        if (watching && !watcher.running) watcher.running = true
        else if (!watching && watcher.running) { watcher.write("scan off\nquit\n"); stopT.restart() }
    }
    Timer { id: stopT; interval: 800; onTriggered: if (!ap.watching && watcher.running) watcher.running = false }
    Timer { id: restartT; interval: 2500; onTriggered: ap.syncWatcher() }
    Timer {
        interval: 60000; repeat: true; running: ap.watching
        onTriggered: if (watcher.running) watcher.write("scan le\n")
    }
    property string curMac: ""
    property bool collecting: false
    property var bytes: []
    function strip(s) { return s.replace(/\x1b\[[0-9;?]*[a-zA-Z]/g, "").replace(/\r/g, "") }
    property var rssi: ({})
    property string lastRaw: ""
    property double lastAdvAt: 0
    property string lostMac: ""
    Timer {
        id: lostT
        interval: 2200
        onTriggered: {
            if (ap.podConnected || Date.now() - ap.lastAdvAt > 4500) return
            const name = ap.pod ? (ap.pod.deviceName || ap.pod.name) : "AirPods"
            LocalIpc.run(["notch", "away", name, ap.lostMac])
        }
    }
    property int rssiMin: -62
    function finish() {
        if (collecting && bytes.length >= 10 && bytes[0] === 0x07) {
            const mine = pod !== null && curMac.toUpperCase() === (pod.address || "").toUpperCase()
            const r = rssi[curMac] !== undefined ? rssi[curMac] : -100
            if (debug) console.log("airpods adv07 mac=" + curMac + " mine=" + mine + " rssi=" + r + " data=" + bytes.map(x => x.toString(16)).join(" "))
            if (mine || r >= rssiMin) handle(bytes)
        }
        collecting = false; bytes = []
    }
    function handle(b) {
        if (debug) console.log("airpods adv:", b.map(x => x.toString(16)).join(" "))
        const flipped = (b[5] & 0x20) === 0
        const nib = n => n === 0xF ? -1 : Math.min(100, n * 10)
        let l = nib(b[6] >> 4), r = nib(b[6] & 0xF)
        if (!flipped) { const t = l; l = r; r = t }
        const chg = b[7] >> 4
        const c1 = (chg & 0x1) !== 0, c2 = (chg & 0x2) !== 0
        const hex2 = n => (n < 16 ? "0" : "") + n.toString(16)
        const mid = hex2(b[3]) + hex2(b[4])
        const mi = modelTable[mid] || { n: "AirPods", k: "standard" }
        adv = { left: l, right: r, caseB: nib(b[7] & 0xF),
                chgL: flipped ? c2 : c1, chgR: flipped ? c1 : c2, chgC: (chg & 0x4) !== 0,
                model: pod ? (pod.deviceName || pod.name) : mi.n, kind: mi.k, modelName: mi.n, lid: b.length > 8 ? (b[8] & 0x0F) : -1, mid: mid }
        const rawTxt = "model=" + mid + " (" + mi.n + ")  raw=" + b.map(hex2).join(" ")
        if (rawTxt !== ap.lastRaw) {
            ap.lastRaw = rawTxt
            Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s\n" "$2" > "$1"', "_", stateDir + "/airpods-last-adv.txt",
                                     rawTxt + "  decoded=" + JSON.stringify(adv)])
        }
        if (podModel === "" || mid === podModel) ap.lastAdvAt = Date.now()
        ap.lastMac = curMac
        seen(adv.lid)
    }
    Process {
        id: watcher
        stdinEnabled: true
        command: ["stdbuf", "-oL", "bluetoothctl"]
        onStarted: { ap.scanStarted = Date.now(); watcher.write("menu scan\ntransport le\nduplicate-data on\nback\nscan le\n") }
        onExited: (code) => { console.log("airpods: bluetoothctl exited", code); if (ap.watching) restartT.restart() }
        stdout: SplitParser {
            onRead: raw => {
                const line = ap.strip(raw)
                const rs = /Device\s+([0-9A-Fa-f:]{17})\s+RSSI:.*\((-?\d+)\)/.exec(line)
                if (rs) { ap.rssi[rs[1]] = parseInt(rs[2]); if (rs[1] === ap.lastMac && ap.present) ap.lastSeen = Date.now(); if (ap.collecting) ap.finish(); return }
                const m = /Device\s+([0-9A-Fa-f:]{17})\s+ManufacturerData\.Value:/.exec(line)
                if (m) { ap.finish(); ap.curMac = m[1]; ap.collecting = true; ap.bytes = []; return }
                if (ap.collecting) {
                    const h = /^(?:\[[^\]]*\][#>]?)?\s*((?:[0-9a-fA-F]{2}\s)+)/.exec(line)
                    if (h) { for (const t of h[1].trim().split(/\s+/)) ap.bytes.push(parseInt(t, 16)); return }
                    ap.finish()
                }
            }
        }
    }

    property bool leaving: false
    Timer { id: leaveT; interval: 320; onTriggered: ap.leaving = false }
    onPopupChanged: { if (!popup) { leaving = true; leaveT.restart() } else { leaving = false; leaveT.stop() } }

    component BatPill: Item {
        id: bp
        property string label: ""
        property real value: -1
        property bool charging: false
        property int delay: 0
        property bool go: false
        property real shown: 0
        width: 70; height: 38
        Timer { running: bp.go; interval: 300 + bp.delay; onTriggered: bp.shown = Math.max(0, bp.value) }
        onValueChanged: if (go) shown = Math.max(0, value)
        Behavior on shown { NumberAnimation { duration: Theme.dur(700); easing.type: Easing.OutCubic } }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            height: 20; spacing: 5
            Item {
                width: 27; height: 20
                Rectangle {
                    y: 4; width: 24; height: 12; radius: 4; color: "transparent"
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.55)
                    Rectangle {
                        x: 2; y: 2; height: 8; radius: 2.2
                        visible: bp.value >= 0
                        width: Math.max(3, 20 * bp.shown / 100)
                        color: bp.value <= 20 && !bp.charging ? Theme.red : Theme.green
                    }
                }
                Rectangle { x: 25; y: 8; width: 1.6; height: 4; radius: 0.8; color: Qt.rgba(1, 1, 1, 0.55) }
                Icon {
                    visible: bp.charging && bp.value >= 0
                    x: 12 - width / 2; y: 10 - height / 2
                    name: "bolt"; size: 11; reactive: false
                    color: "white"
                }
            }
            Text {
                height: 20; verticalAlignment: Text.AlignVCenter
                text: bp.value >= 0 ? Math.round(bp.shown) + "%" : "—"
                color: Theme.glassFg
                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter; y: 22
            text: bp.label; color: Theme.glassFg2
            font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
        }
    }

    component Bud: Item {
        id: bd
        property bool pro: false
        property bool mirror: false
        property real rise: 1
        width: 48; height: 96
        opacity: rise
        scale: 0.6 + 0.4 * rise
        transformOrigin: Item.Bottom
        transform: Translate { y: (1 - bd.rise) * 26 }
        Image {
            anchors.fill: parent
            source: Qt.resolvedUrl(bd.pro ? "icons/airpods/bud-pro.svg" : "icons/airpods/bud.svg")
            sourceSize: Qt.size(126, 252)
            smooth: true; mipmap: true
            mirror: bd.mirror
        }
    }

    component CaseLid: Image {
        id: ld
        required property Item tok
        property real k: 0
        width: tok.width; height: tok.width * (tok.pro ? 32 / 92 : 30 / 70)
        y: tok.rimY - height + 1.5
        sourceSize: Qt.size(width * 3, height * 3); smooth: true; mipmap: true
        visible: k > 0.01
        transform: Scale { origin.y: ld.height; yScale: ld.k }
    }
    component CaseArt: Item {
        id: cs
        property bool open: false
        property bool pro: false
        property color led: Theme.green
        property real lidT: open ? 1 : 0
        Behavior on lidT { SequentialAnimation {
            PauseAnimation { duration: 180 }
            NumberAnimation { duration: Theme.dur(560); easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.1 }
        } }
        width: pro ? 104 : 74; height: pro ? 86 : 97
        readonly property real rimY: height * (pro ? 30 / 76 : 28 / 92)
        readonly property string dir: "icons/airpods/case-" + (pro ? "pro-" : "")
        CaseLid { tok: cs; source: Qt.resolvedUrl(cs.dir + "lid-open.svg"); k: Math.max(0, cs.lidT * 2 - 1) }
        Image {
            anchors.fill: parent
            source: Qt.resolvedUrl(cs.dir + "body.svg")
            sourceSize: Qt.size(width * 3, height * 3); smooth: true; mipmap: true
        }
        CaseLid { tok: cs; source: Qt.resolvedUrl(cs.dir + "lid.svg"); k: Math.max(0, 1 - cs.lidT * 2) }
        Rectangle {
            x: cs.width / 2 - 2.5; y: cs.height * (cs.pro ? 44 / 76 : 46 / 92) - 2.5
            width: 5; height: 5; radius: 2.5; antialiasing: true; color: cs.led
            opacity: cs.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.dur(300) } }
        }
    }
    component Shade: Image {
        height: 14
        source: Qt.resolvedUrl("icons/airpods/shadow.svg"); sourceSize: Qt.size(300, 60); smooth: true
    }

    LazyLoader {
        active: ap.popup || ap.leaving
        PanelWindow {
            id: win
            anchors { bottom: true }
            margins { bottom: 130 }
            implicitWidth: 372
            implicitHeight: 324
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-airpods"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            readonly property real sw: win.screen ? win.screen.width : 1920
            readonly property real sh: win.screen ? win.screen.height : 1080
            Backdrop { id: apBack; active: !Theme.refractWin; screenW: win.sw; screenH: win.sh }
            WindowBackdrop {
                id: apWbd
                active: win.visible && Theme.refractWin
                screenW: win.sw; screenH: win.sh
                screenX: win.screen ? win.screen.x : 0; screenY: win.screen ? win.screen.y : 0
                roi: Qt.rect((win.sw - win.width) / 2, win.sh - 130 - win.height, win.width, win.height)
            }

            Item {
              anchors.fill: parent
              property bool lensCtx: true
              property color glassFill: Theme.glassCC
              property real glassBlur: 6
              property real glassRim: 2.0
              property var lensSrc: Theme.refractWin ? apWbd : apBack
              property real lensBaseX: (win.sw - win.width) / 2
              property real lensBaseY: win.sh - 130 - win.height

            Item {
                id: card
                x: 6; width: 360; height: 306
                property bool on: false
                Component.onCompleted: on = true
                readonly property bool vis: on && ap.popup
                opacity: vis ? 1 : 0
                scale: vis ? 1 : 0.9
                y: vis ? 0 : 40
                Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: Theme.dur(380); easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.1 } }
                Behavior on y { NumberAnimation { duration: Theme.dur(380); easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 0.9 } }

                readonly property bool even: ap.adv.left >= 0 && ap.adv.left === ap.adv.right && ap.adv.chgL === ap.adv.chgR
                readonly property bool max: ap.adv.kind === "max"

                Glass { anchors.fill: parent; radius: 34 }

                Rectangle {
                    x: 16; y: 16; width: 26; height: 26; radius: 13
                    color: Qt.rgba(1, 1, 1, closeMa.pressed ? 0.34 : closeMa.containsMouse ? 0.26 : 0.16)
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Icon { anchors.centerIn: parent; name: "close"; size: 10; color: Theme.glassFg; reactive: false }
                    MouseArea { id: closeMa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; onClicked: ap.dismiss() }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 18
                    text: ap.confirmedMine ? (ap.pod.deviceName || ap.pod.name) : ap.adv.modelName
                    color: Theme.glassFg
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 250)
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.font; font.pixelSize: 20; font.weight: Font.Bold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 44
                    text: ap.podConnected ? Tr.t("Connected") : ap.connFailed ? Tr.t("Connection Failed")
                        : ap.foreign ? Tr.t("Not Your AirPods") : (ap.confirmedMine ? ap.adv.modelName : Tr.t("Nearby"))
                    color: Theme.glassFg2
                    font.family: Theme.font; font.pixelSize: Theme.tBody
                }

                Item {
                    id: art
                    y: 74; width: parent.width; height: 106
                    property real riseV: card.vis ? 1 : 0
                    Behavior on riseV { SequentialAnimation {
                        PauseAnimation { duration: 320 }
                        NumberAnimation { duration: Theme.dur(560); easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 1.5 }
                    } }
                    property real bob: 0
                    SequentialAnimation on bob {
                        running: card.vis && !Theme.reduceMotion; loops: Animation.Infinite
                        NumberAnimation { to: 3; duration: 1700; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 0; duration: 1700; easing.type: Easing.InOutSine }
                    }
                    Item {
                        visible: card.max
                        x: 180 - 40; y: 12 - art.bob; width: 80; height: 80
                        opacity: art.riseV; scale: 0.8 + 0.4 * art.riseV
                        Item {
                            x: 6; y: 0; width: 68; height: 34; clip: true
                            Rectangle { width: 68; height: 68; radius: 34; color: "transparent"; border.width: 5; border.color: "#d8d8e0" }
                        }
                        Rectangle { x: 0; y: 30; width: 22; height: 40; radius: 11; color: "#f1f1f5"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.16) }
                        Rectangle { x: 58; y: 30; width: 22; height: 40; radius: 11; color: "#f1f1f5"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.16) }
                    }
                    Shade { visible: !card.max; x: 112 - width / 2; y: 94; width: 112 - art.bob * 3; opacity: art.riseV * 0.8 }
                    Shade { visible: !card.max; x: 256 - width / 2; y: 94; width: caseArt.width * 1.3 }
                    Row {
                        visible: !card.max
                        x: 112 - width / 2; y: 2 - art.bob
                        spacing: 10
                        Bud { pro: ap.adv.kind === "pro"; mirror: false; rise: art.riseV }
                        Bud { pro: ap.adv.kind === "pro"; mirror: true; rise: art.riseV }
                    }
                    CaseArt {
                        id: caseArt
                        visible: !card.max
                        pro: ap.adv.kind === "pro"
                        x: 256 - width / 2; y: 102 - height
                        open: card.vis
                        led: ap.adv.chgC && ap.adv.caseB < 100 ? Theme.orange : Theme.green
                    }
                }

                BatPill {
                    visible: ap.advKnown && (card.max || card.even)
                    x: (card.max ? 180 : 112) - width / 2; y: 190
                    label: card.max ? "" : Tr.t("Left") + " + " + Tr.t("Right")
                    value: Math.max(ap.adv.left, card.max ? ap.adv.right : -1); charging: ap.adv.chgL && value < 100; go: card.vis
                }
                BatPill {
                    visible: ap.advKnown && !card.max && !card.even
                    x: 75 - width / 2; y: 190
                    label: Tr.t("Left"); value: ap.adv.left; charging: ap.adv.chgL && value < 100; go: card.vis
                }
                BatPill {
                    visible: ap.advKnown && !card.max && !card.even
                    x: 149 - width / 2; y: 190
                    label: Tr.t("Right"); value: ap.adv.right; charging: ap.adv.chgR && value < 100; delay: 120; go: card.vis
                }
                BatPill {
                    visible: ap.advKnown && !card.max
                    x: 256 - width / 2; y: 190
                    label: Tr.t("Case"); value: ap.adv.caseB; charging: ap.adv.chgC && value < 100; delay: 240; go: card.vis
                }
                BatPill {
                    visible: !ap.advKnown && ap.podConnected && ap.pod !== null && ap.pod.batteryAvailable
                    x: 180 - width / 2; y: 190
                    label: Tr.t("Battery"); value: ap.pod ? Math.round(ap.pod.battery * 100) : -1; go: card.vis
                }

                Rectangle {
                    id: btn
                    readonly property bool primary: !ap.podConnected && !ap.busy
                    x: 18; y: 246; width: parent.width - 36; height: 42; radius: 21
                    color: primary ? (btnMa.pressed ? Qt.darker(Theme.accent, 1.15) : btnMa.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent)
                                   : Qt.rgba(1, 1, 1, btnMa.pressed ? 0.30 : btnMa.containsMouse && !ap.busy ? 0.24 : 0.16)
                    Behavior on color { ColorAnimation { duration: 200 } }
                    scale: btnMa.pressed && !ap.busy ? 0.97 : 1
                    Behavior on scale { SpringAnimation { spring: Theme.springFastK; damping: Theme.springFastDamp; epsilon: 0.0005 } }
                    Text {
                        anchors.centerIn: parent
                        text: ap.podConnected ? Tr.t("Done") : ap.busy ? Tr.t("Connecting") + "…"
                            : ap.foreign ? Tr.t("Set Up…") : ap.connFailed ? Tr.t("Try Again") : Tr.t("Connect")
                        color: "white"
                        font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold
                        SequentialAnimation on opacity {
                            running: ap.busy && !ap.podConnected && !Theme.reduceMotion; loops: Animation.Infinite; alwaysRunToEnd: true
                            NumberAnimation { to: 0.45; duration: 600; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutSine }
                        }
                    }
                    MouseArea { id: btnMa; anchors.fill: parent; hoverEnabled: true; enabled: !ap.busy; onClicked: ap.podConnected ? ap.dismiss() : ap.doConnect() }
                }
            }
            }
        }
    }
}
