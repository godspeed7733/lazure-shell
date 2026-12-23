import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: ms
    property bool shown: false
    property bool connected: false
    property string phoneName: ""
    property var threads: []
    property string curId: ""
    property string curName: ""
    property string curAddr: ""
    property var items: []
    property bool loading: false
    property string lastError: ""

    property string callState: "idle"
    property string callNumber: ""
    property string callName: ""
    readonly property bool inCall: callState !== "idle" && callState !== "disconnected"

    IpcHandler {
        target: "messages"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { ms.shown = !ms.shown }
        function open(): void { ms.shown = true }
        function close(): void { ms.shown = false }
    }

    property int fails: 0
    Process {
        id: daemon
        running: !Theme.lowPower && ms.fails < 5
        command: ["lazure-messages"]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => { ms.fails = 0; try { ms.handle(JSON.parse(line)) } catch (e) {} } }
        onExited: code => { ms.fails++; ms.connected = false; retry.restart() }
    }
    Timer {
        id: retry
        interval: 15000
        onTriggered: if (!daemon.running && !Theme.lowPower && ms.fails < 5) daemon.running = true
    }

    function tell(o) { if (daemon.running) daemon.write(JSON.stringify(o) + "\n") }

    function handle(e) {
        switch (e.t) {
        case "phone":
            connected = !!e.connected
            phoneName = e.name || ""
            break
        case "ancs":
            if (e.ok) lastError = ""
            break
        case "history":
            items = []
            threads = []
            for (const it of (e.items || [])) addNotif(it, false)
            rebuildThreads()
            loading = false
            break
        case "notif":
            addNotif(e, true)
            rebuildThreads()
            break
        case "call":
            callState = e.state === "missed" ? "idle" : (e.state || "idle")
            callNumber = e.number || ""
            callName = e.name || e.number || ""
            if (e.state === "missed")
                Quickshell.execDetached(["notify-send", "-a", "Phone", Tr.t("Missed call"), e.name || ""])
            break
        case "denied":
        case "error":
            if (!connected) lastError = e.msg || ""
            break
        }
    }

    property var store: ({})
    readonly property var msgApps: ["com.apple.MobileSMS", "net.whatsapp.WhatsApp", "com.facebook.Messenger",
                                    "ph.telegra.Telegraph", "com.hammerandchisel.discord", "com.burbn.instagram",
                                    "com.viber", "org.signal.signal"]

    function isMessage(n) {
        return msgApps.indexOf(n.app || "") >= 0 || (n.category || "") === "social"
    }

    function addNotif(n, live) {
        if (!isMessage(n)) {
            if (live) Quickshell.execDetached(["notify-send", "-a", "iPhone", n.title || "iPhone", n.text || ""])
            return
        }
        const who = n.title || Tr.t("Unknown")
        const st = store
        if (!st[who]) st[who] = []
        st[who].push({ text: n.text || "", sub: n.sub || "", date: n.date || "", at: n.at || 0, out: false })
        store = st
        if (live) {
            if (curId === who) items = st[who].slice()
            Quickshell.execDetached(["notify-send", "-a", "Messages", who, n.text || ""])
            Theme.sound("pop")
        }
    }

    function rebuildThreads() {
        const out = []
        for (const who in store) {
            const list = store[who]
            const last = list[list.length - 1]
            out.push({ id: who, name: who, addr: last.sub || "", unread: 0,
                       last: last.text, time: last.date })
        }
        out.sort((a, b) => (store[b.id][store[b.id].length - 1].at || 0)
                         - (store[a.id][store[a.id].length - 1].at || 0))
        threads = out
    }

    function openThread(id) {
        curId = id
        curName = id
        const list = store[id] || []
        curAddr = list.length > 0 ? (list[list.length - 1].sub || "") : ""
        items = list.slice()
        loading = false
    }
    onShownChanged: if (shown) { fails = 0; tell({ c: "refresh" }) }

    PanelWindow {
        id: callWin
        visible: ms.inCall
        anchors { top: true; right: true }
        margins { top: 44; right: 12 }
        implicitWidth: 320
        implicitHeight: 92
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-call"
        WlrLayershell.layer: WlrLayer.Overlay

        Glass {
            anchors.fill: parent
            radius: 20
            Item {
                anchors.fill: parent
                anchors.margins: 14
                Icon {
                    id: callIcon
                    name: "phone"
                    size: 22
                    color: ms.callState === "incoming" ? Theme.green : Theme.fg
                    anchors.verticalCenter: parent.verticalCenter
                }
                Column {
                    x: 36; width: parent.width - 36 - 86
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Text {
                        text: ms.callName || Tr.t("Unknown")
                        color: Theme.fg; elide: Text.ElideRight; width: parent.width
                        font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold
                    }
                    Text {
                        text: ms.callState === "incoming" ? Tr.t("Incoming call")
                            : ms.callState === "active" ? Tr.t("On call") : ms.callNumber
                        color: Theme.fg2; elide: Text.ElideRight; width: parent.width
                        font.family: Theme.font; font.pixelSize: Theme.tCallout
                    }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Rectangle {
                        visible: ms.callState === "incoming"
                        width: 34; height: 34; radius: 17
                        color: Theme.green
                        Icon { anchors.centerIn: parent; name: "phone"; size: 16; color: "white" }
                        TapHandler { onTapped: ms.tell({ c: "answer" }) }
                    }
                    Rectangle {
                        width: 34; height: 34; radius: 17
                        color: Theme.red
                        Icon { anchors.centerIn: parent; name: "phone"; size: 16; color: "white"; rotation: 135 }
                        TapHandler { onTapped: ms.tell({ c: "hangup" }) }
                    }
                }
            }
        }
    }

    AppWin {
        open: ms.shown
        title: Tr.t("Messages")
        implicitWidth: 860
        implicitHeight: 560
        onCloseRequested: ms.shown = false

        Item {
            anchors.fill: parent

            TrafficLights { x: 18; y: 16; z: 5; onClose: ms.shown = false }

            Rectangle {
                id: side
                width: 260
                height: parent.height
                color: Theme.dark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0, 0, 0, 0.03)

                Text {
                    x: 18; y: 46
                    text: Tr.t("Messages")
                    color: Theme.fg
                    font.family: Theme.font; font.pixelSize: 20; font.weight: Font.Bold
                }
                Text {
                    x: 18; y: 74
                    width: side.width - 36
                    elide: Text.ElideRight
                    text: ms.connected ? ms.phoneName : Tr.t("No phone connected")
                    color: Theme.fg2
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead
                }

                ListView {
                    id: list
                    x: 8; y: 96
                    width: side.width - 16
                    height: side.height - 108
                    clip: true
                    boundsBehavior: Theme.bounce
                    model: ms.threads
                    delegate: Item {
                        required property var modelData
                        width: list.width; height: 58
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 2
                            radius: 10
                            color: modelData.id === ms.curId ? Theme.accent
                                 : (tma.containsMouse ? Theme.hover : "transparent")
                        }
                        Column {
                            x: 12; width: parent.width - 24
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Text {
                                text: modelData.name
                                color: modelData.id === ms.curId ? "white" : Theme.fg
                                elide: Text.ElideRight; width: parent.width
                                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                            }
                            Text {
                                text: modelData.last
                                color: modelData.id === ms.curId ? Qt.rgba(1, 1, 1, 0.8) : Theme.fg2
                                elide: Text.ElideRight; width: parent.width
                                font.family: Theme.font; font.pixelSize: Theme.tSubhead
                            }
                        }
                        Rectangle {
                            visible: modelData.unread > 0
                            anchors.right: parent.right; anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18; height: 18; radius: 9
                            color: Theme.accent
                            Text {
                                anchors.centerIn: parent
                                text: modelData.unread
                                color: "white"
                                font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.Bold
                            }
                        }
                        MouseArea {
                            id: tma
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: ms.openThread(modelData.id)
                        }
                    }
                }
            }

            Item {
                x: side.width
                width: parent.width - side.width
                height: parent.height

                Text {
                    x: 20; y: 20
                    text: ms.curName
                    color: Theme.fg
                    font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.DemiBold
                }
                Rectangle { y: 52; width: parent.width; height: 1; color: Theme.stroke }

                Text {
                    anchors.centerIn: parent
                    visible: ms.curId === "" || (ms.items.length === 0 && !ms.loading)
                    width: parent.width - 80
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: !ms.connected ? Tr.t("Connect your phone over Bluetooth and allow notifications for this device")
                        : ms.threads.length === 0 ? Tr.t("New messages from the phone show up here")
                        : ms.curId === "" ? Tr.t("Choose a conversation")
                        : Tr.t("No messages")
                    color: Theme.fg2
                    font.family: Theme.font; font.pixelSize: Theme.tBody
                }

                ListView {
                    id: chat
                    x: 16; y: 62
                    width: parent.width - 32
                    height: parent.height - 62 - 64
                    clip: true
                    spacing: 6
                    boundsBehavior: Theme.bounce
                    model: ms.items
                    onCountChanged: positionViewAtEnd()
                    delegate: Item {
                        required property var modelData
                        width: chat.width
                        height: bubble.height + 4
                        Rectangle {
                            id: bubble
                            x: modelData.out ? chat.width - width - 4 : 4
                            width: Math.min(chat.width * 0.72, txt.implicitWidth + 24)
                            height: txt.implicitHeight + 18
                            radius: 16
                            color: modelData.out ? Theme.accent
                                 : (Theme.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.07))
                            Text {
                                id: txt
                                x: 12; y: 9
                                width: bubble.width - 24
                                wrapMode: Text.WordWrap
                                text: modelData.text
                                color: modelData.out ? "white" : Theme.fg
                                font.family: Theme.font; font.pixelSize: Theme.tBody
                            }
                        }
                    }
                }

                Item {
                    y: parent.height - 56
                    width: parent.width
                    height: 56
                    Rectangle { width: parent.width; height: 1; color: Theme.stroke }
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 48
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: Tr.t("Reply from the phone – iOS only shares notifications over Bluetooth")
                        color: Theme.fg2
                        font.family: Theme.font; font.pixelSize: Theme.tSubhead
                    }
                }

                Text {
                    visible: ms.lastError !== ""
                    x: 20
                    y: parent.height - 56 - height - 6
                    width: parent.width - 40
                    wrapMode: Text.WordWrap
                    maximumLineCount: 3
                    text: ms.lastError
                    color: Theme.danger
                    font.family: Theme.font; font.pixelSize: Theme.tSubhead
                }
            }
        }
    }
}
