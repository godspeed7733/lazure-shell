import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland

Item {
    id: bb
    property real screenW: 1920
    property real screenH: 1080
    property color fg: "#f5f5f7"
    property color fg2: fg
    property var monitor: null
    property real amount: 1

    function lum(c) { return c.r * 0.299 + c.g * 0.587 + c.b * 0.114 }
    readonly property bool lightText: lum(fg) > 0.5
    readonly property bool mixed: (lum(fg) > 0.5) !== (lum(fg2) > 0.5)
    readonly property real dim: mixed ? 0 : 0.22
    readonly property bool fullscreen: !!monitor && !!monitor.activeWorkspace && monitor.activeWorkspace.hasFullscreen
    property real on: fullscreen ? 0 : amount
    Behavior on on { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    clip: true
    visible: on > 0.01 && Theme.wallpaperPath !== ""
    opacity: on

    readonly property string wall: Theme.wallpaperPath !== "" ? "file://" + Theme.wallpaperPath : ""
    readonly property size srcSize: Qt.size(Math.max(2, Math.round(screenW / 2)), Math.max(2, Math.round(screenH / 2)))
    readonly property size sharpSize: Qt.size(Math.max(2, Math.round(screenW)), Math.max(2, Math.round(screenH)))
    readonly property real stripH: Math.max(24, height * 3)

    Image {
        id: wallImg
        visible: false
        width: bb.screenW; height: bb.screenH
        source: bb.visible ? bb.wall : ""
        sourceSize: bb.srcSize
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        autoTransform: true
    }
    ShaderEffectSource {
        id: strip
        visible: false
        width: bb.width; height: bb.stripH
        sourceItem: wallImg
        sourceRect: Qt.rect(0, 0, bb.width, bb.stripH)
        hideSource: true
        textureSize: Qt.size(Math.max(2, Math.round(bb.width / 2)), Math.max(2, Math.round(bb.stripH)))
    }

    MultiEffect {
        anchors.left: parent.left; anchors.right: parent.right
        y: 0; height: bb.stripH
        source: strip
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 48
        blur: 1.0
    }

    readonly property int slices: Math.max(8, Math.round(height))
    Repeater {
        model: bb.slices
        delegate: Item {
            id: sl
            required property int index
            readonly property real t: (index + 0.5) / bb.slices
            readonly property real k: Math.max(0, Math.min(1, (sl.t - 0.5) / 0.45))
            x: 0; width: bb.width
            y: index * bb.height / bb.slices
            height: bb.height / bb.slices + 0.6
            clip: true
            opacity: sl.k * sl.k * (3 - 2 * sl.k)
            Image {
                x: 0; y: -sl.y
                width: bb.screenW; height: bb.screenH
                source: bb.visible ? bb.wall : ""
                sourceSize: bb.sharpSize
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                autoTransform: true
            }
        }
    }

    Rectangle {
        id: tint
        width: parent.width; height: bb.height
        readonly property real c: bb.lightText ? 0 : 1
        readonly property real a: bb.dim
        gradient: Gradient {
            GradientStop { position: 0.00; color: Qt.rgba(tint.c, tint.c, tint.c, tint.a) }
            GradientStop { position: 0.55; color: Qt.rgba(tint.c, tint.c, tint.c, tint.a * 0.55) }
            GradientStop { position: 0.85; color: Qt.rgba(tint.c, tint.c, tint.c, tint.a * 0.14) }
            GradientStop { position: 1.00; color: Qt.rgba(tint.c, tint.c, tint.c, 0) }
        }
    }
}
