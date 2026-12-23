import QtQuick
import Quickshell

ShaderEffectSource {
    id: bd
    property real screenW: 1920
    property real screenH: 1080
    property string path: Theme.wallpaperPath
    property bool always: false
    property bool active: true
    readonly property real shrink: Theme.refractFull ? 1.0 : 0.5
    readonly property int status: img.status

    x: -4; y: -4; width: 1; height: 1
    hideSource: true
    live: false
    mipmap: true
    textureSize: Qt.size(Math.max(2, Math.round(screenW * shrink)), Math.max(2, Math.round(screenH * shrink)))
    sourceItem: scene

    onTextureSizeChanged: scheduleUpdate()
    Component.onCompleted: scheduleUpdate()

    Item {
        id: scene
        width: bd.textureSize.width
        height: bd.textureSize.height

        Image {
            id: img
            anchors.fill: parent
            source: bd.active && (Theme.refraction || bd.always) && bd.path !== "" ? "file://" + bd.path : ""
            sourceSize: Qt.size(parent.width, parent.height)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            autoTransform: true
            onStatusChanged: if (status === Image.Ready) bd.scheduleUpdate()
        }
    }
}
