import QtQuick
import Quickshell

Column {
    id: ws
    property bool active: false
    property bool powered: true
    signal togglePower
    signal changed
    spacing: 10

    WifiPage { id: w; visible: false; active: ws.active; powered: ws.powered; onNetworkChanged: ws.changed() }

    readonly property var nets: powered ? w.rows.filter(r => r.kind === "net") : []
    readonly property var cur: nets.filter(n => n.inUse)
    readonly property var known: nets.filter(n => !n.inUse && (n.known || n.hot))
    readonly property var other: nets.filter(n => !n.inUse && !n.known && !n.hot)

    component Net: Column {
        id: n
        required property var modelData
        required property int index
        property int count: 0
        readonly property bool asking: w.pwFor === modelData.ssid
        width: parent ? parent.width : 400
        onAskingChanged: if (asking) { pw.text = ""; pw.input.forceActiveFocus() }
        SettingsRow {
            title: n.modelData.ssid
            subtitle: n.modelData.inUse ? Tr.t("Connected") : w.connecting === n.modelData.ssid ? Tr.t("Connecting…")
                                        : w.failed === n.modelData.ssid ? Tr.t("Couldn’t connect") : ""
            last: n.index === n.count - 1 && !n.asking
            clickable: !n.modelData.inUse
            onClicked: w.activate(n.modelData)
            Icon { visible: w.secure(n.modelData); anchors.verticalCenter: parent.verticalCenter; name: "lock"; size: 11; color: Theme.fg2; reactive: false }
            Icon { anchors.verticalCenter: parent.verticalCenter; name: "set/wifi"; size: 14; color: Theme.fg; opacity: 0.35 + 0.65 * w.bars(n.modelData.signal || 0) / 4; reactive: false }
            SettingsButton { visible: n.modelData.known; text: Tr.t("Forget"); onClicked: w.forget(n.modelData) }
            SettingsButton { visible: n.modelData.inUse; text: Tr.t("Disconnect"); onClicked: w.activate(n.modelData) }
        }
        SettingsRow {
            visible: n.asking
            title: Tr.t("Password"); last: n.index === n.count - 1
            MacField {
                id: pw
                width: 170; implicitHeight: 24; radius: 7
                input.echoMode: TextInput.Password
                onAccepted: w.submit(text)
            }
            SettingsButton { text: Tr.t("Cancel"); onClicked: w.pwFor = "" }
            SettingsButton { text: Tr.t("Join"); primary: true; opacity: pw.text.length >= 8 ? 1 : 0.45; onClicked: w.submit(pw.text) }
        }
    }

    SettingsGroup {
        SettingsHero {
            icon: "set/wifi"; iconColor: "#3b86f7"; title: "Wi-Fi"
            text: Tr.t("Set up Wi-Fi to wirelessly connect your computer to the internet. Turn on Wi-Fi, then choose a network to join.")
            last: ws.cur.length === 0
            SettingsToggle { checked: ws.powered; onToggled: ws.togglePower() }
        }
        Repeater { model: ws.cur; delegate: Net { count: ws.cur.length } }
    }
    SettingsGroup {
        visible: ws.known.length > 0
        title: Tr.t("Known Networks")
        Repeater { model: ws.known; delegate: Net { count: ws.known.length } }
    }
    SettingsGroup {
        visible: ws.powered && (ws.other.length > 0 || ws.nets.length === 0)
        title: Tr.t("Other Networks")
        SettingsRow { visible: ws.other.length === 0; last: true; title: w.loaded ? Tr.t("No networks found") : Tr.t("Searching…") }
        Repeater { model: ws.other; delegate: Net { count: ws.other.length } }
    }
    Item {
        width: parent.width; height: 24
        SettingsButton { anchors.right: parent.right; text: Tr.t("Advanced…"); onClicked: Quickshell.execDetached(["nm-connection-editor"]) }
    }
}
