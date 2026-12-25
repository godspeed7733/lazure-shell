import QtQuick
import Quickshell
import Quickshell.Bluetooth

Column {
    id: bs
    property bool active: false
    spacing: 10

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool on: !!adapter && adapter.enabled
    readonly property bool adapterBusy: !!adapter && (adapter.state === BluetoothAdapterState.Enabling
                                                   || adapter.state === BluetoothAdapterState.Disabling)

    function dname(d) { return (d && (d.name || d.deviceName || d.address)) || "" }
    function addrOf(d) { return (d && d.address) || "" }
    function isMacName(s) { return /^([0-9A-F]{2}[-:]){5}[0-9A-F]{2}$/i.test(s) }

    readonly property var allDevs: (Bluetooth.devices && Bluetooth.devices.values) ? Bluetooth.devices.values : []
    readonly property var mine: allDevs.filter(d => !!d && d.paired)
                                       .sort((a, b) => (b.connected - a.connected) || dname(a).localeCompare(dname(b)))
    readonly property var nearby: allDevs.filter(d => !!d && !d.paired && !!dname(d) && !isMacName(dname(d))
                                                   && dname(d).replace(/-/g, ":").toUpperCase() !== addrOf(d).toUpperCase())
                                         .sort((a, b) => dname(a).localeCompare(dname(b)))

    property string infoFor: ""
    property string forgetFor: ""

    property bool weScan: false
    property bool weDisc: false

    function sync() {
        if (!adapter) return
        LocalIpc.run(["airpods", (active && on) ? "pause" : "resume"])
        if (active && on) {
            scanT.restart()
            if (!adapter.discoverable) { adapter.discoverable = true; weDisc = true }
        } else {
            scanT.stop()
            if (weScan && adapter.discovering) adapter.discovering = false
            if (weDisc && adapter.discoverable) adapter.discoverable = false
            weScan = false
            weDisc = false
        }
    }
    Timer {
        id: scanT
        interval: 1200
        onTriggered: {
            if (!bs.active || !bs.on || !bs.adapter || bs.pairAddr !== "") return
            if (!bs.adapter.discovering) { bs.adapter.discovering = true; bs.weScan = true }
        }
    }
    onActiveChanged: { sync(); if (!active) { infoFor = ""; forgetFor = ""; cancelPair() } }
    onOnChanged: sync()
    Component.onDestruction: { active = false; sync() }

    property string pairAddr: ""
    property string failedAddr: ""
    property string failedMsg: ""
    readonly property var pairTarget: pairAddr === "" ? null
        : (allDevs.find(d => addrOf(d).toUpperCase() === pairAddr.toUpperCase()) || null)

    function isGhost(d) { return !!d && !d.paired && !!d.trusted }

    function startPair(d) {
        if (pairAddr !== "" || !d) return
        failedAddr = ""; failedMsg = ""
        pairAddr = addrOf(d)
        scanT.stop()
        if (adapter) adapter.pairable = true
        if (isGhost(d)) { try { d.forget() } catch (e) {} ; reacquireT.restart() }
        else pairStart()
    }
    function pairStart() {
        if (adapter && adapter.discovering) adapter.discovering = false
        pairStartT.restart()
    }
    Timer {
        id: reacquireT
        interval: 400; repeat: true
        property int ticks: 0
        onRunningChanged: if (running) ticks = 0
        onTriggered: {
            if (bs.pairAddr === "") { stop(); return }
            if (bs.adapter && !bs.adapter.discovering) { bs.adapter.discovering = true; bs.weScan = true }
            if (bs.pairTarget) { stop(); bs.pairStart() }
            else if (++ticks > 25) { stop(); bs.pairFailed(Tr.t("Device is no longer available")) }
        }
    }
    Timer {
        id: pairStartT
        interval: 500
        onTriggered: {
            if (!bs.pairTarget) { bs.pairFailed(Tr.t("Device is no longer available")); return }
            bs.pairTarget.pair()
            pairTimeoutT.restart()
        }
    }
    Timer { id: pairTimeoutT; interval: 45000; onTriggered: bs.pairFailed(Tr.t("Pairing timed out")) }

    Connections {
        target: bs.pairTarget
        ignoreUnknownSignals: true
        function onPairedChanged() { if (bs.pairTarget && bs.pairTarget.paired) bs.pairDone() }
        function onPairingChanged() {
            if (bs.pairAddr !== "" && bs.pairTarget && !bs.pairTarget.pairing && !bs.pairTarget.paired && pairTimeoutT.running)
                bs.pairFailed(Tr.t("Pairing failed"))
        }
    }

    function pairDone() {
        const d = pairTarget
        pairTimeoutT.stop(); pairStartT.stop(); reacquireT.stop()
        pairAddr = ""
        if (d) {
            try { d.trusted = true } catch (e) {}
            d.connect()
        }
        sync()
    }
    function pairFailed(msg) {
        const d = pairTarget
        pairTimeoutT.stop(); pairStartT.stop(); reacquireT.stop()
        if (d) {
            if (d.pairing) { try { d.cancelPair() } catch (e) {} }
            if (!d.paired) { try { d.forget() } catch (e) {} }
        }
        failedAddr = pairAddr
        failedMsg = msg || Tr.t("Pairing failed")
        pairAddr = ""
        failClearT.restart()
        sync()
    }
    function cancelPair() {
        if (pairAddr === "") return
        const d = pairTarget
        pairTimeoutT.stop(); pairStartT.stop(); reacquireT.stop()
        if (d && d.pairing) { try { d.cancelPair() } catch (e) {} }
        pairAddr = ""
        sync()
    }
    Timer { id: failClearT; interval: 8000; onTriggered: { bs.failedAddr = ""; bs.failedMsg = "" } }

    function iconFor(d) {
        const i = (d && d.icon) || ""
        if (i !== "")
            return /audio|headset|headphone/.test(i) ? "headphones"
                 : /phone/.test(i) ? "phone"
                 : /computer/.test(i) ? "computer"
                 : /input-keyboard/.test(i) ? "keyboard"
                 : /input-mouse|input-tablet/.test(i) ? "mouse"
                 : "bluetooth"
        const n = dname(d)
        return /airpod|beats|buds|headphone|headset|\bwh-|\bwf-|jbl|soundcore|edifier/i.test(n) ? "headphones"
             : /watch|\bband\b|\bfit\b|miband|tracker/i.test(n) ? "clock"
             : /iphone|ipad|pixel|galaxy [as]\d|redmi|xiaomi|oneplus|\bnokia\b|huawei (p|mate|nova)/i.test(n) ? "phone"
             : /macbook|imac|\bmac\b|thinkpad|laptop|desktop|\bpc\b/i.test(n) ? "computer"
             : /keyboard/i.test(n) ? "keyboard"
             : /mouse|trackpad/i.test(n) ? "mouse"
             : "bluetooth"
    }

    component DevIcon: Rectangle {
        id: dvi
        property string name
        property bool lit: false
        width: 26; height: 26; radius: 13
        color: lit ? Theme.accent : (Theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.07))
        Icon { anchors.centerIn: parent; name: dvi.name; size: 14; color: dvi.lit ? "white" : Theme.fg; reactive: false }
    }
    component LinkBtn: Rectangle {
        id: lb
        property string text
        property bool primary: false
        property bool danger: false
        signal clicked()
        width: lbT.implicitWidth + 22; height: 22; radius: 7
        readonly property color baseCol: danger ? Theme.danger : Theme.accent
        color: primary ? (lbm.pressed ? Qt.darker(baseCol, 1.15) : baseCol)
                       : (lbm.containsMouse ? Theme.hover : (Theme.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06)))
        Text {
            id: lbT; anchors.centerIn: parent; text: lb.text
            color: lb.primary ? "white" : (lb.danger ? Theme.danger : Theme.fg)
            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
        }
        MouseArea { id: lbm; anchors.fill: parent; hoverEnabled: true; onClicked: lb.clicked() }
    }
    component Spinner: Item {
        id: sp
        width: 12; height: 12
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.width: 1.6; border.color: Theme.fg2
            Rectangle { width: 4; height: 4; radius: 2; color: Theme.fg; x: 4; y: -1 }
            RotationAnimator on rotation {
                running: sp.visible
                from: 0; to: 360; duration: Theme.dur(900); loops: Animation.Infinite
            }
        }
    }

    SettingsGroup {
        SettingsHero {
            icon: "set/bluetooth"; iconColor: "#3b86f7"; title: "Bluetooth"
            text: Tr.t("Connect to accessories you can use for activities such as streaming music, typing and gaming.")
            SettingsToggle {
                checked: bs.on
                opacity: bs.adapterBusy ? 0.5 : 1
                onToggled: if (bs.adapter && !bs.adapterBusy) bs.adapter.enabled = !bs.adapter.enabled
            }
        }
    }

    Text {
        visible: !bs.adapter
        width: parent.width; leftPadding: 10; wrapMode: Text.WordWrap
        text: Tr.t("No Bluetooth adapter found.")
        color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
    }
    Text {
        visible: !!bs.adapter && bs.on
        width: parent.width; leftPadding: 10; wrapMode: Text.WordWrap
        text: Tr.t("This computer is discoverable as %1 while Bluetooth Settings is open.")
                .replace("%1", "“" + (bs.adapter ? bs.adapter.name : "") + "”")
        color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
    }

    SettingsGroup {
        visible: bs.on
        title: Tr.t("My Devices")
        Text {
            visible: bs.mine.length === 0
            width: parent.width; height: 44; leftPadding: 10
            verticalAlignment: Text.AlignVCenter
            text: Tr.t("No paired devices"); color: Theme.fg2
            font.family: Theme.font; font.pixelSize: Theme.tBody
        }
        Repeater {
            model: bs.mine
            delegate: Column {
                id: mr
                required property var modelData
                required property int index
                readonly property var d: modelData
                readonly property string addr: bs.addrOf(d)
                readonly property bool busy: BtConnect.addr === d.address || d.state === BluetoothDeviceState.Connecting
                                          || d.state === BluetoothDeviceState.Disconnecting
                width: parent.width

                Item {
                    width: parent.width; height: 50
                    DevIcon {
                        id: di
                        x: 10; anchors.verticalCenter: parent.verticalCenter
                        name: bs.iconFor(mr.d); lit: mr.d.connected
                    }
                    Row {
                        id: mAct
                        anchors.right: parent.right; anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        Spinner { visible: mr.busy; anchors.verticalCenter: parent.verticalCenter }
                        LinkBtn {
                            visible: !mr.busy
                            anchors.verticalCenter: parent.verticalCenter
                            text: mr.d.connected ? Tr.t("Disconnect") : Tr.t("Connect")
                            onClicked: {
                                if (mr.d.connected) {
                                    Quickshell.execDetached(["lazure-audio-reclaim", "off"])
                                    mr.d.disconnect()
                                } else {
                                    BtConnect.connect(mr.d)
                                }
                            }
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22; height: 22; radius: 11
                            readonly property bool lit: iMa.containsMouse || bs.infoFor === mr.addr
                            color: "transparent"
                            border.width: 1.4; border.color: lit ? Theme.accent : Theme.fg2
                            Text {
                                anchors.centerIn: parent; text: "i"
                                color: parent.lit ? Theme.accent : Theme.fg2
                                font.family: Theme.font; font.pixelSize: Theme.tCallout
                                font.weight: Font.Bold; font.italic: true
                            }
                            MouseArea {
                                id: iMa
                                anchors.fill: parent; hoverEnabled: true
                                onClicked: {
                                    bs.forgetFor = ""
                                    bs.infoFor = (bs.infoFor === mr.addr) ? "" : mr.addr
                                }
                            }
                        }
                    }
                    Column {
                        anchors.left: di.right; anchors.leftMargin: 12
                        anchors.right: mAct.left; anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: bs.dname(mr.d); color: Theme.fg
                            font.family: Theme.font; font.pixelSize: Theme.tBody
                        }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: mr.busy ? (mr.d.connected ? Tr.t("Disconnecting…") : Tr.t("Connecting…"))
                                          : (mr.d.connected ? Tr.t("Connected") : BtConnect.failed === mr.d.address ? Tr.t("Couldn’t connect") : Tr.t("Not Connected"))
                                            + (mr.d.connected && mr.d.batteryAvailable
                                               ? " · " + Math.round(mr.d.battery * 100) + "%" : "")
                            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                        }
                    }
                }

                Item {
                    visible: bs.infoFor === mr.addr
                    width: parent.width; height: 42
                    Text {
                        id: addrT
                        x: 48; anchors.verticalCenter: parent.verticalCenter
                        text: mr.addr + (mr.d.trusted ? "" : " · " + Tr.t("not trusted"))
                        color: Theme.fg2; font.family: "monospace"; font.pixelSize: Theme.tSubhead
                    }
                    Row {
                        anchors.right: parent.right; anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Text {
                            visible: bs.forgetFor === mr.addr
                            anchors.verticalCenter: parent.verticalCenter
                            text: Tr.t("Forget this device?")
                            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                        LinkBtn {
                            visible: bs.forgetFor === mr.addr
                            anchors.verticalCenter: parent.verticalCenter
                            text: Tr.t("Cancel")
                            onClicked: bs.forgetFor = ""
                        }
                        LinkBtn {
                            anchors.verticalCenter: parent.verticalCenter
                            danger: bs.forgetFor === mr.addr
                            primary: bs.forgetFor === mr.addr
                            text: bs.forgetFor === mr.addr ? Tr.t("Forget") : Tr.t("Forget This Device…")
                            onClicked: {
                                if (bs.forgetFor === mr.addr) {
                                    const dev = mr.d
                                    bs.forgetFor = ""; bs.infoFor = ""
                                    if (dev.connected) dev.disconnect()
                                    dev.forget()
                                } else {
                                    bs.forgetFor = mr.addr
                                }
                            }
                        }
                    }
                }
                Rectangle {
                    visible: mr.index < bs.mine.length - 1
                    x: 48; width: parent.width - 58; height: 1; color: Theme.sep
                }
            }
        }
    }

    Item {
        visible: bs.on
        width: parent.width; height: 36
        Text {
            x: 10; anchors.verticalCenterOffset: 9; anchors.verticalCenter: parent.verticalCenter
            text: Tr.t("Nearby Devices"); color: Theme.fg
            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
        }
        Spinner {
            visible: !!bs.adapter && bs.adapter.discovering
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 9; anchors.right: parent.right; anchors.rightMargin: 10
        }
    }
    SettingsGroup {
        visible: bs.on
        Text {
            visible: bs.nearby.length === 0
            width: parent.width; height: 44; leftPadding: 10
            verticalAlignment: Text.AlignVCenter
            text: (!!bs.adapter && bs.adapter.discovering) ? Tr.t("Searching…") : Tr.t("No devices found")
            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody
        }
        Repeater {
            model: bs.nearby
            delegate: Column {
                id: nr
                required property var modelData
                required property int index
                readonly property var d: modelData
                readonly property string addr: bs.addrOf(d)
                readonly property bool busy: bs.pairAddr === addr
                width: parent.width

                Item {
                    width: parent.width; height: 46
                    DevIcon {
                        id: ni; x: 10; anchors.verticalCenter: parent.verticalCenter
                        name: bs.iconFor(nr.d)
                    }
                    Row {
                        id: nAct
                        anchors.right: parent.right; anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Spinner { visible: nr.busy; anchors.verticalCenter: parent.verticalCenter }
                        LinkBtn {
                            visible: nr.busy
                            anchors.verticalCenter: parent.verticalCenter
                            text: Tr.t("Cancel")
                            onClicked: bs.cancelPair()
                        }
                        LinkBtn {
                            visible: !nr.busy
                            opacity: bs.pairAddr === "" ? 1 : 0.4
                            anchors.verticalCenter: parent.verticalCenter
                            text: Tr.t("Connect")
                            onClicked: if (bs.pairAddr === "") bs.startPair(nr.d)
                        }
                    }
                    Column {
                        anchors.left: ni.right; anchors.leftMargin: 12
                        anchors.right: nAct.left; anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: bs.dname(nr.d); color: Theme.fg
                            font.family: Theme.font; font.pixelSize: Theme.tBody
                        }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            visible: nr.busy || bs.failedAddr === nr.addr
                            text: nr.busy ? Tr.t("Pairing…") : bs.failedMsg
                            color: nr.busy ? Theme.fg2 : Theme.danger
                            font.family: Theme.font; font.pixelSize: Theme.tSubhead
                        }
                    }
                }
                Rectangle {
                    visible: nr.index < bs.nearby.length - 1
                    x: 48; width: parent.width - 58; height: 1; color: Theme.sep
                }
            }
        }
    }
}
