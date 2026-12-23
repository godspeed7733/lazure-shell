import QtQuick
import Quickshell

Item {
    id: pg
    property bool active: false
    property real radius: 24
    signal back
    signal openSettings
    property string expanded: ""

    onActiveChanged: if (!active) expanded = ""
    height: col.implicitHeight + 20

    Rectangle {
        anchors.fill: parent
        radius: pg.radius
        color: Theme.glassDark ? Qt.rgba(0.17, 0.17, 0.18, 0.58) : Qt.rgba(0.96, 0.96, 0.97, 0.66)
        border.width: 1
        border.color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
    }

    component Sep: Rectangle { width: parent ? parent.width : 0; height: 1; color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08) }
    component MenuRow: Item {
        id: mr
        property string text
        property bool checked: false
        property real indent: 10
        signal clicked()
        width: parent ? parent.width : 300
        height: 30
        Rectangle { anchors.fill: parent; radius: 10; color: mma.containsMouse ? Theme.glassHover : "transparent" }
        Icon { visible: mr.checked; x: mr.indent - 2; anchors.verticalCenter: parent.verticalCenter; name: "check"; size: 11; color: Theme.glassFg; reactive: false }
        Text { x: mr.indent + 16; anchors.verticalCenter: parent.verticalCenter; text: mr.text; color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody }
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
                anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 28
                opacity: bma.containsMouse ? 1 : 0.55
                Icon { anchors.centerIn: parent; name: "back"; size: 12; color: Theme.glassFg; reactive: false }
                MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; onClicked: pg.back() }
            }
            Text {
                anchors.left: backB.right; anchors.leftMargin: 2; anchors.verticalCenter: parent.verticalCenter
                text: Tr.t("Focus")
                color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
            }
        }

        Repeater {
            model: Focus.modes
            delegate: Column {
                id: mrow
                required property var modelData
                readonly property bool on: Focus.mode === modelData.id
                readonly property bool open: pg.expanded === modelData.id
                width: col.width

                Item {
                    width: parent.width; height: 48
                    Rectangle { anchors.fill: parent; radius: 12; color: rma.containsMouse ? Theme.glassHover : "transparent" }
                    MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true; onClicked: Focus.toggleMode(mrow.modelData.id) }
                    Rectangle {
                        id: dot
                        x: 6; anchors.verticalCenter: parent.verticalCenter
                        width: 32; height: 32; radius: 16
                        color: mrow.on ? mrow.modelData.color : (Theme.glassDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08))
                        Behavior on color { ColorAnimation { duration: 160 } }
                        Icon { anchors.centerIn: parent; name: mrow.modelData.icon; size: 15; color: mrow.on ? "white" : Theme.glassFg }
                    }
                    Column {
                        anchors.left: dot.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        Text { text: Focus.label(mrow.modelData); color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium }
                        Text {
                            visible: mrow.on
                            text: Focus.untilText() + (Focus.by === "schedule" ? " · " + Tr.t("Scheduled") : "")
                            color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                        }
                    }
                    Rectangle {
                        anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                        width: 26; height: 26; radius: 13
                        color: mrow.open || ema.containsMouse ? (Theme.glassDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.08)) : "transparent"
                        Icon { anchors.centerIn: parent; name: "ellipsis"; size: 14; color: Theme.glassFg2; reactive: false }
                        MouseArea { id: ema; anchors.fill: parent; hoverEnabled: true; onClicked: pg.expanded = mrow.open ? "" : mrow.modelData.id }
                    }
                }
                Column {
                    width: parent.width
                    visible: mrow.open
                    bottomPadding: 4
                    MenuRow { indent: 52; text: Tr.t("For 1 hour"); checked: mrow.on && Focus.until > 0 && Focus.until !== Focus.eveningTs(); onClicked: { Focus.forHour(mrow.modelData.id); pg.expanded = "" } }
                    MenuRow { indent: 52; text: Focus.beforeEvening ? Tr.t("Until this evening") : Tr.t("Until tomorrow morning"); checked: mrow.on && Focus.until > 0 && Math.abs(Focus.until - Focus.eveningTs()) < 60000; onClicked: { Focus.set(mrow.modelData.id, Focus.eveningTs()); pg.expanded = "" } }
                    MenuRow { indent: 52; text: Tr.t("Until I turn it off"); checked: mrow.on && Focus.until <= 0; onClicked: { Focus.set(mrow.modelData.id, 0); pg.expanded = "" } }
                    MenuRow { indent: 52; visible: mrow.on; text: Tr.t("Turn Off"); onClicked: { Focus.off(); pg.expanded = "" } }
                }
            }
        }

        Item { width: 1; height: 4 }
        Sep { x: 10; width: parent.width - 20 }
        Item { width: 1; height: 4 }
        Item {
            width: parent.width; height: 32
            Rectangle { anchors.fill: parent; radius: 10; color: sma.containsMouse ? Theme.glassHover : "transparent" }
            Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: Tr.t("Focus Settings…"); color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium }
            MouseArea { id: sma; anchors.fill: parent; hoverEnabled: true; onClicked: pg.openSettings() }
        }
    }
}
