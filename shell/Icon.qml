import QtQuick
import QtQuick.Effects

Item {
    id: ic
    property string name
    property color color: Theme.fg
    property real size: 18

    width: size; height: size

    readonly property var glyphs: ({
        wifi: "\uf1eb", bluetooth: "\udb80\udcaf", moon: "\uf186", record: "\uf111",
        nightshift: "\uf042", gamepad: "\uf11b", tiling: "\uf009", airplay: "\uf26c", share: "\uf1e0",
        volLow: "\uf027", volHigh: "\uf028", volMute: "\uf026", headphones: "\uf025",
        sunLow: "\uf185", sunHigh: "\uf185", play: "\uf04b", pause: "\uf04c",
        prev: "\uf048", next: "\uf051", music: "\uf001", settings: "\uf013",
        chevron: "\uf054", search: "\uf002", web: "\uf0ac", calc: "\uf1ec", terminal: "\uf120",
        back: "\uf053", check: "\uf00c", lock: "\uf023", spinner: "\uf110",
        keyboard: "\uf11c", phone: "\uf10b", computer: "\uf108", mouse: "\udb80\udf7d",
        info: "\uf05a", image: "\uf03e", dock: "\uf2d0", plus: "\uf067",
        bell: "\uf0f3", battery: "\uf240", bolt: "\uf0e7", clock: "\uf017",
        apple: "\uf179", nixos: "\uf313", ethernet: "\udb80\ude00", controlcenter: "\uf1de",
        wifi1: "\udb82\udd1f", wifi2: "\udb82\udd22", wifi3: "\udb82\udd25", wifi4: "\udb82\udd28",
        smiley: "\uf118", paw: "\uf1b0", food: "\uf0f5", ball: "\uf1e3",
        car: "\uf1b9", bulb: "\uf0eb", flag: "\uf024"
    })

    property bool reactive: size >= 18
    property real sc: 1
    property real rot: 0
    property bool ready: false
    Timer { interval: 400; running: true; onTriggered: ic.ready = true }
    onColorChanged: if (reactive && ready && visible) play()
    function play() { bounce.restart(); if (wiggleNames.indexOf(name) >= 0) wig.restart() }
    readonly property var wiggleNames: ["bell", "gamepad", "bluetooth", "airplay", "record", "moon", "nightshift", "sunLow", "sunHigh", "wifi", "tiling"]
    readonly property real wigAmp: name === "bell" ? 20 : (name === "sunHigh" || name === "sunLow" ? 90 : (name === "moon" || name === "nightshift" ? -28 : 12))
    SequentialAnimation {
        id: bounce
        NumberAnimation { target: ic; property: "sc"; to: 0.78; duration: 90; easing.type: Easing.OutQuad }
        NumberAnimation { target: ic; property: "sc"; to: 1.2; duration: 150; easing.type: Easing.OutCubic }
        NumberAnimation { target: ic; property: "sc"; to: 1.0; duration: 260; easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 2 }
    }
    SequentialAnimation {
        id: wig
        NumberAnimation { target: ic; property: "rot"; to: ic.wigAmp; duration: 110; easing.type: Easing.OutQuad }
        NumberAnimation { target: ic; property: "rot"; to: -ic.wigAmp * 0.7; duration: 140; easing.type: Easing.InOutQuad }
        NumberAnimation { target: ic; property: "rot"; to: ic.wigAmp * 0.35; duration: 120; easing.type: Easing.InOutQuad }
        NumberAnimation { target: ic; property: "rot"; to: 0; duration: 140; easing.type: Easing.OutQuad }
    }
    transform: [ Scale { origin.x: ic.width / 2; origin.y: ic.height / 2; xScale: ic.sc; yScale: ic.sc },
                 Rotation { origin.x: ic.width / 2; origin.y: ic.height / 2; angle: ic.rot } ]

    property string ext: "svg"
    onNameChanged: ext = "svg"

    Image {
        id: img
        anchors.centerIn: parent
        width: ic.size * Theme.iconScale; height: ic.size * Theme.iconScale
        source: Theme.svgIcons && ic.name !== "" && ic.ext !== "" ? Qt.resolvedUrl("icons/" + ic.name + "." + ic.ext) : ""
        onStatusChanged: if (status === Image.Error) ic.ext = (ic.ext === "svg" ? "png" : "")
        sourceSize: Qt.size(ic.size * Theme.iconScale * 2, ic.size * Theme.iconScale * 2)
        fillMode: Image.PreserveAspectFit
        visible: status === Image.Ready
        layer.enabled: visible
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: ic.color
        }
    }
    Text {
        anchors.centerIn: parent
        visible: img.status !== Image.Ready
        text: ic.glyphs[ic.name] !== undefined ? ic.glyphs[ic.name] : ""
        color: ic.color
        font.family: Theme.iconFont
        font.pixelSize: ic.size * 0.9
    }
}
