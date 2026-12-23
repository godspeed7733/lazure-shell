import QtQuick
import Quickshell
import Quickshell.Bluetooth

Item {
    id: pg
    property bool active: false
    property bool powered: true
    property real radius: 24
    signal back
    signal togglePower
    signal openSettings
    signal deviceChanged

    readonly property var devices: !powered ? [] : Bluetooth.devices.values.filter(d => d.paired)
        .sort((a, b) => (b.connected - a.connected)
                      || String(a.deviceName || a.name || "").localeCompare(String(b.deviceName || b.name || "")))
    property string failed: ""
    property string tryAddr: ""

    height: col.implicitHeight + 20
    onActiveChanged: if (!active) { failed = ""; tryAddr = "" }

    Rectangle {
        anchors.fill: parent
        radius: pg.radius
        color: Theme.glassDark ? Qt.rgba(0.17, 0.17, 0.18, 0.58) : Qt.rgba(0.96, 0.96, 0.97, 0.66)
        border.width: 1
        border.color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
    }

    function toggleDev(d) {
        failed = ""
        if (d.connected) {
            Quickshell.execDetached(["lazure-audio-reclaim", "off"])
            d.disconnect()
        } else {
            tryAddr = d.address
            failT.restart()
            d.connect()
        }
        deviceChanged()
    }
    Timer {
        id: failT
        interval: 15000
        onTriggered: {
            const d = Bluetooth.devices.values.find(x => x.address === pg.tryAddr)
            if (d && !d.connected) pg.failed = pg.tryAddr
            pg.tryAddr = ""
        }
    }
    function forget(d) { d.forget(); deviceChanged() }

    function iconOf(d) {
        const i = (d && d.icon) || ""
        if (/audio-head|headphone|headset|earbud/.test(i)) return "headphones"
        if (/audio|speaker|card/.test(i)) return "volHigh"
        if (/mouse|pointing|tablet/.test(i)) return "mouse"
        if (/keyboard/.test(i)) return "keyboard"
        if (/phone/.test(i)) return "phone"
        if (/computer|laptop/.test(i)) return "computer"
        if (/gaming|joystick/.test(i)) return "gamepad"
        if (i !== "") return "bluetooth"
        const n = (d && (d.name || d.deviceName)) || ""
        if (/airpod|beats|buds|headphone|headset|\bwh-|\bwf-|jbl|soundcore|edifier/i.test(n)) return "headphones"
        if (/watch|\bband\b|\bfit\b|miband|tracker/i.test(n)) return "clock"
        if (/iphone|ipad|pixel|galaxy [as]\d|redmi|xiaomi|oneplus|\bnokia\b|huawei (p|mate|nova)/i.test(n)) return "phone"
        if (/macbook|imac|\bmac\b|thinkpad|laptop|desktop|\bpc\b/i.test(n)) return "computer"
        if (/keyboard/i.test(n)) return "keyboard"
        if (/mouse|trackpad/i.test(n)) return "mouse"
        return "bluetooth"
    }

    component Sep: Rectangle { width: parent ? parent.width : 0; height: 1; color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08) }

    component DevRow: Item {
        id: dr
        property var d: null
        width: parent ? parent.width : 300
        height: 36
        readonly property bool on: !!d && d.connected
        readonly property bool isBusy: !!d && (d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting)
        readonly property bool bad: !!d && pg.failed === d.address && !d.connected
        readonly property int bat: !!d && d.connected && d.batteryAvailable ? Math.round(d.battery * 100) : -1
        Rectangle { anchors.fill: parent; radius: 10; color: dma.containsMouse ? Theme.glassHover : "transparent" }
        Rectangle {
            id: dot
            x: 6; anchors.verticalCenter: parent.verticalCenter
            width: 26; height: 26; radius: 13
            color: dr.on ? Theme.accent : (Theme.glassDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08))
            Icon { anchors.centerIn: parent; name: pg.iconOf(dr.d); size: 13; reactive: false; color: dr.on ? "white" : Theme.glassFg; visible: !dr.isBusy }
            Rectangle {
                visible: dr.isBusy
                anchors.centerIn: parent; width: 12; height: 12; radius: 6
                color: "transparent"; border.width: 2; border.color: dr.on ? "white" : Theme.glassFg2
                Rectangle { width: 4; height: 4; radius: 2; color: dr.on ? "white" : Theme.glassFg; x: 4; y: -1 }
                RotationAnimator on rotation { running: dr.isBusy; from: 0; to: 360; duration: Theme.dur(900); loops: Animation.Infinite }
            }
        }
        Column {
            anchors.left: dot.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 76
            Text {
                width: parent.width; elide: Text.ElideRight
                text: !!dr.d ? (dr.d.deviceName || dr.d.name || "") : ""
                color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
            }
            Text {
                visible: text !== ""
                text: dr.isBusy ? (dr.on ? Tr.t("Disconnecting…") : Tr.t("Connecting…")) : dr.bad ? Tr.t("Couldn’t connect") : ""
                color: dr.bad ? Theme.danger : Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
            }
        }
        Row {
            visible: dr.bat >= 0
            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
            spacing: 5
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: dr.bat + "%"
                color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium; font.features: { "tnum": 1 }
            }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 11
                Rectangle {
                    width: 20; height: 11; radius: 3; color: "transparent"
                    border.width: 1; border.color: Qt.rgba(Theme.glassFg.r, Theme.glassFg.g, Theme.glassFg.b, 0.45)
                    Rectangle {
                        x: 1.5; y: 1.5; height: parent.height - 3; radius: 1.5
                        width: Math.max(1.5, (parent.width - 3) * Math.max(0, dr.bat) / 100)
                        color: dr.bat <= 20 ? Theme.danger : Theme.glassFg
                    }
                }
                Rectangle { x: 20.5; y: 3.5; width: 1.5; height: 4; radius: 0.75; color: Qt.rgba(Theme.glassFg.r, Theme.glassFg.g, Theme.glassFg.b, 0.45) }
            }
        }
        MouseArea {
            id: dma
            anchors.fill: parent; hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: m => { if (!dr.d) return; else if (m.button === Qt.RightButton) pg.forget(dr.d); else pg.toggleDev(dr.d) }
        }
    }

    component MenuRow: Item {
        id: mr
        property string text
        signal clicked()
        width: parent ? parent.width : 300
        height: 32
        Rectangle { anchors.fill: parent; radius: 10; color: mma.containsMouse ? Theme.glassHover : "transparent" }
        Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: mr.text; color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium }
        MouseArea { id: mma; anchors.fill: parent; hoverEnabled: true; onClicked: mr.clicked() }
    }

    Column {
        id: col
        x: 10; y: 10
        width: parent.width - 20
        spacing: 2

        Item {
            width: parent.width; height: 40
            Item {
                id: backB
                x: 0; anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 28
                opacity: bma.containsMouse ? 1 : 0.55
                Icon { anchors.centerIn: parent; name: "back"; size: 12; color: Theme.glassFg; reactive: false }
                MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; onClicked: pg.back() }
            }
            Text {
                anchors.left: backB.right; anchors.leftMargin: 2; anchors.verticalCenter: parent.verticalCenter
                text: "Bluetooth"
                color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
            }
            Toggle {
                anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                scale: 0.82; transformOrigin: Item.Right
                onColor: Theme.accent
                checked: pg.powered
                onToggled: pg.togglePower()
            }
        }

        Item {
            visible: !pg.powered || pg.devices.length === 0
            width: parent.width; height: 44
            Text {
                x: 10; anchors.verticalCenter: parent.verticalCenter
                text: !pg.powered ? Tr.t("Bluetooth is turned off") : Tr.t("No paired devices")
                color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
            }
        }

        Column {
            visible: pg.powered && pg.devices.length > 0
            width: parent.width
            Item { width: 1; height: 4 }
            Sep { x: 10; width: parent.width - 20 }
            Text {
                width: parent.width
                topPadding: 8; bottomPadding: 3; leftPadding: 10
                text: Tr.t("Devices")
                color: Theme.glassFg2
                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
            }
            Flickable {
                width: parent.width
                height: Math.min(devCol.implicitHeight, 360)
                contentHeight: devCol.implicitHeight
                clip: true
                boundsBehavior: Theme.bounce
                interactive: contentHeight > height
                Column {
                    id: devCol
                    width: parent.width
                    Repeater {
                        model: pg.devices
                        delegate: DevRow {
                            required property var modelData
                            d: modelData
                        }
                    }
                }
            }
        }

        Item { width: 1; height: 4 }
        Sep { x: 10; width: parent.width - 20 }
        Item { width: 1; height: 4 }
        MenuRow { text: Tr.t("Bluetooth Settings…"); onClicked: pg.openSettings() }
    }
}
