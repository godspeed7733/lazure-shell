import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    LazyLoader {
        active: ScreenTime.limitHit !== ""
        PanelWindow {
            id: w
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-screentime"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            readonly property string k: ScreenTime.limitHit

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.45)
                opacity: card.opacity
            }
            MouseArea { anchors.fill: parent }

            Rectangle {
                id: card
                anchors.centerIn: parent
                width: 340; height: col.implicitHeight + 40; radius: 24
                color: Theme.dark ? Qt.rgba(0.16, 0.16, 0.17, 0.97) : Qt.rgba(0.98, 0.98, 0.99, 0.98)
                border.width: 1; border.color: Theme.stroke
                opacity: 0; scale: 0.94
                Component.onCompleted: { opacity = 1; scale = 1 }
                Behavior on opacity { NumberAnimation { duration: 180 } }
                Behavior on scale { NumberAnimation { duration: 220; easing.type: Theme.ease(Easing.OutBack) } }
                focus: true
                Keys.onEscapePressed: ScreenTime.ignoreLimit(w.k, 15)

                Column {
                    id: col
                    anchors.centerIn: parent
                    width: parent.width - 40
                    spacing: 10
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 64; height: 64
                        Image { anchors.fill: parent; sourceSize: Qt.size(128, 128); source: ScreenTime.iconOf(w.k) }
                        Rectangle {
                            anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: -4
                            width: 26; height: 26; radius: 13; color: Theme.indigo
                            border.width: 2; border.color: card.color
                            Icon { anchors.centerIn: parent; name: "hourglass"; size: 13; color: "white"; reactive: false }
                        }
                    }
                    Text {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter
                        text: Tr.t("Time Limit")
                        color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tTitle2; font.weight: Font.Bold
                    }
                    Text {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                        text: Tr.t("You've reached your limit on ") + ScreenTime.nameOf(w.k) + " (" + ScreenTime.fmt((ScreenTime.limits[w.k] || 0) * 60) + ")."
                        color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody
                    }
                    Item { width: 1; height: 4 }
                    MacBtn {
                        width: parent.width; text: Tr.t("OK"); tintOn: true; fg: "white"
                        onClicked: ScreenTime.closeLimited()
                    }
                    MacBtn { width: parent.width; text: Tr.t("One More Minute"); onClicked: ScreenTime.ignoreLimit(w.k, 1) }
                    MacBtn { width: parent.width; text: Tr.t("Remind Me in 15 Minutes"); onClicked: ScreenTime.ignoreLimit(w.k, 15) }
                    MacBtn { width: parent.width; text: Tr.t("Ignore Limit for Today"); onClicked: ScreenTime.ignoreLimit(w.k, 0) }
                }
            }
        }
    }
}
