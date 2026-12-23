import QtQuick
import QtQuick.Effects

Item {
    id: bg
    property var p: null
    property bool open: false
    readonly property string art: p && p.trackArtUrl ? ("" + p.trackArtUrl) : ""

    anchors.fill: parent
    opacity: open && art !== "" ? 1 : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Theme.dur(650); easing.type: Easing.InOutCubic } }

    Rectangle { anchors.fill: parent; color: "#101014" }

    readonly property real big: Math.max(width, height) / 256 * 1.7

    Repeater {
        model: 3
        delegate: Item {
            id: blob
            required property int index
            width: 256; height: 256
            x: bg.width / 2 - 128 + (index === 1 ? -bg.width * 0.18 : index === 2 ? bg.width * 0.2 : 0)
            y: bg.height / 2 - 128 + (index === 1 ? bg.height * 0.12 : index === 2 ? -bg.height * 0.15 : 0)
            scale: bg.big * (index === 0 ? 1 : 0.8)
            opacity: index === 0 ? 1 : 0.55
            rotation: 0
            layer.enabled: bg.visible && img.status === Image.Ready
            layer.effect: MultiEffect {
                blurEnabled: true; blur: 1.0; blurMax: 48
                saturation: 0.45; brightness: -0.05
            }
            Image {
                id: img
                anchors.fill: parent
                source: bg.art
                sourceSize: Qt.size(160, 160)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
            }
            NumberAnimation on rotation {
                running: bg.visible
                from: index === 1 ? 360 : 0; to: index === 1 ? 0 : 360
                duration: Theme.dur(70000) + index * 25000; loops: Animation.Infinite
            }
            SequentialAnimation on scale {
                running: bg.visible; loops: Animation.Infinite
                NumberAnimation { to: bg.big * (index === 0 ? 1.12 : 0.95); duration: Theme.dur(9000) + index * 2500; easing.type: Easing.InOutSine }
                NumberAnimation { to: bg.big * (index === 0 ? 1 : 0.8); duration: Theme.dur(9000) + index * 2500; easing.type: Easing.InOutSine }
            }
        }
    }
    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.38) }
}
