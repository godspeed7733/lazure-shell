import QtQuick
import QtQuick.Effects

Glass {
    id: pl
    property var player: null
    radius: 28

    Item {
        x: 14; y: 12; width: 44; height: 44
        Rectangle { id: artMask; anchors.fill: parent; radius: 11; visible: false; layer.enabled: true }
        Rectangle {
            anchors.fill: parent; radius: 11; color: Theme.glassOff
            Icon {
                anchors.centerIn: parent
                visible: art.status !== Image.Ready
                name: "music"; size: 22; color: Theme.glassFg2
            }
        }
        Image {
            id: art
            anchors.fill: parent
            source: pl.player ? pl.player.trackArtUrl : ""
            fillMode: Image.PreserveAspectCrop
            layer.enabled: true
            layer.effect: MultiEffect { maskEnabled: true; maskSource: artMask }
        }
    }

    Column {
        x: 14; y: 61
        width: parent.width - 28
        spacing: 1
        Text {
            width: parent.width; elide: Text.ElideRight
            text: pl.player ? (pl.player.trackTitle || "Unknown") : "Not Playing"
            color: Theme.glassFg
            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
        }
        Text {
            width: parent.width; elide: Text.ElideRight
            text: pl.player ? pl.player.trackArtist : ""
            color: Theme.glassFg2
            font.family: Theme.font; font.pixelSize: Theme.tSubhead
        }
    }

    Row {
        id: ctl
        x: 14; width: parent.width - 28
        y: parent.height - 11 - 30; height: 30
        Repeater {
            model: ["prev", "toggle", "next"]
            delegate: Item {
                required property string modelData
                width: ctl.width / 3; height: 30
                Icon {
                    anchors.centerIn: parent
                    name: modelData === "toggle" ? (pl.player && pl.player.isPlaying ? "pause" : "play") : modelData
                    size: modelData === "toggle" ? 20 : 16
                    color: Theme.glassFg
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (!pl.player) return
                        if (modelData === "prev") pl.player.previous()
                        else if (modelData === "next") pl.player.next()
                        else pl.player.togglePlaying()
                    }
                }
            }
        }
    }
}
