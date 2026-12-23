import QtQuick
import Quickshell

Item {
    id: pg
    property bool active: false
    property real radius: 24
    signal back
    signal close
    onActiveChanged: { Phone.fast = active; if (active) Phone.refresh() }
    height: col.implicitHeight + 20

    Rectangle {
        anchors.fill: parent
        radius: pg.radius
        color: Theme.glassDark ? Qt.rgba(0.17, 0.17, 0.18, 0.58) : Qt.rgba(0.96, 0.96, 0.97, 0.66)
        border.width: 1
        border.color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
    }

    readonly property var d: Phone.main
    readonly property bool iphone: !!d && d.backend === "tether"
    component Sep: Rectangle { width: parent ? parent.width : 0; height: 1; color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08) }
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
    component Act: Item {
        id: ab
        property string icon
        property string label
        property bool enabledA: true
        signal clicked()
        width: 76; height: 74
        opacity: enabledA ? 1 : 0.4
        Rectangle {
            id: circ
            anchors.horizontalCenter: parent.horizontalCenter
            width: 44; height: 44; radius: 22
            color: ama.pressed ? Theme.accent : (Theme.glassDark ? Qt.rgba(1, 1, 1, ama.containsMouse ? 0.22 : 0.14) : Qt.rgba(0, 0, 0, ama.containsMouse ? 0.12 : 0.07))
            Behavior on color { ColorAnimation { duration: 100 } }
            Icon { anchors.centerIn: parent; name: ab.icon; size: 17; color: ama.pressed ? "white" : Theme.glassFg; reactive: false }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter; anchors.top: circ.bottom; anchors.topMargin: 6
            width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; maximumLineCount: 2
            text: ab.label; color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tSubhead
        }
        MouseArea { id: ama; anchors.fill: parent; hoverEnabled: true; enabled: ab.enabledA; onClicked: ab.clicked() }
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
                anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 28
                opacity: bma.containsMouse ? 1 : 0.55
                Icon { anchors.centerIn: parent; name: "back"; size: 12; color: Theme.glassFg; reactive: false }
                MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; onClicked: pg.back() }
            }
            Text {
                anchors.left: backB.right; anchors.leftMargin: 2; anchors.verticalCenter: parent.verticalCenter
                text: Tr.t("Phone")
                color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                text: pg.d && pg.d.backend === "tether" ? "Tether" : "KDE Connect"
                color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
            }
        }

        Column {
            visible: !pg.d
            width: parent.width
            topPadding: 6; bottomPadding: 10; spacing: 10
            Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "phone"; size: 34; color: Theme.glassFg2; reactive: false }
            Text {
                width: parent.width - 20; x: 10
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                text: !Phone.installed ? Tr.t("No phone connection is set up. Use Tether for an iPhone or KDE Connect for Android (see the README).")
                                       : Tr.t("No paired phone. iPhone: install the Tether app. Android: install KDE Connect. Then pair it on the same Wi-Fi.")
                color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
            }
        }

        Item {
            visible: !!pg.d
            width: parent.width; height: 74
            Rectangle {
                id: pic
                x: 8; anchors.verticalCenter: parent.verticalCenter
                width: 34; height: 56; radius: 9
                color: "transparent"
                border.width: 2.5; border.color: Theme.glassFg
                opacity: pg.d && pg.d.reachable ? 1 : 0.45
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 4; width: 10; height: 3; radius: 1.5; color: Theme.glassFg }
                Rectangle {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 4 }
                    height: pg.d && pg.d.charge >= 0 ? (parent.height - 14) * pg.d.charge / 100 : 0
                    radius: 4
                    color: !pg.d ? "transparent" : pg.d.charging ? Theme.green : pg.d.charge <= 15 ? Theme.red : Theme.accent
                    opacity: 0.85
                }
            }
            Column {
                anchors.left: pic.right; anchors.leftMargin: 14; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 10
                spacing: 3
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: pg.d ? pg.d.name : ""
                    color: Theme.glassFg; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold
                }
                Text {
                    text: !pg.d ? "" : !pg.d.reachable ? Tr.t("Not Connected")
                        : (pg.d.charge >= 0 ? pg.d.charge + "%" + (pg.d.charging ? " · " + Tr.t("Charging") : "") : Tr.t("Connected"))
                    color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                }
                Row {
                    visible: !!pg.d && pg.d.reachable && pg.d.signal >= 0
                    spacing: 2
                    height: 12
                    Repeater {
                        model: 4
                        delegate: Rectangle {
                            required property int index
                            anchors.bottom: parent.bottom
                            width: 3; height: 4 + index * 2.6; radius: 1
                            color: pg.d && index < pg.d.signal ? Theme.glassFg : Theme.glassTrack
                        }
                    }
                    Text { leftPadding: 4; anchors.bottom: parent.bottom; text: pg.d ? pg.d.net : ""; color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.DemiBold }
                }
            }
        }

        Row {
            visible: !!pg.d
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 2
            readonly property bool on: !!pg.d && pg.d.reachable
            readonly property bool kde: !!pg.d && pg.d.backend !== "tether"
            Act { visible: parent.kde; icon: "bell"; label: Tr.t("Ring"); enabledA: parent.on; onClicked: Phone.ring() }
            Act { icon: "sendfile"; label: Tr.t("Send File…"); enabledA: parent.on; onClicked: { pg.close(); Phone.pickAndSend() } }
            Act { icon: "pages"; label: Tr.t("Send Clipboard"); enabledA: parent.on; onClicked: Phone.sendClipboard() }
            Act { visible: parent.kde; icon: "folder"; label: Tr.t("Browse Files"); enabledA: parent.on; onClicked: { pg.close(); Phone.browse() } }
        }

        Item { width: 1; height: 4 }
        Sep { x: 10; width: parent.width - 20 }
        Item { width: 1; height: 4 }
        MenuRow { visible: pg.iphone; text: Tr.t("iPhone Mirroring"); onClicked: { pg.close(); Quickshell.execDetached(["lazure-iphone-mirror", "toggle"]) } }
        MenuRow { text: !pg.d ? Tr.t("Pair a Phone…") : (pg.d.backend === "tether" ? Tr.t("Tether Settings…") : Tr.t("KDE Connect Settings…")); onClicked: { pg.close(); Phone.pair() } }
    }
}
