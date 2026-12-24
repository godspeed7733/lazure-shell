import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: wl
    property bool shown: false
    property bool closing: false
    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/lazure-settings"

    FileView {
        path: wl.stateDir + "/welcomed"
        printErrors: false
        onLoadFailed: firstT.start()
    }
    Timer { id: firstT; interval: 400; onTriggered: wl.open() }
    Timer { id: closeT; interval: Theme.dur(480) + 40; onTriggered: { wl.shown = false; wl.closing = false } }

    IpcHandler {
        target: "welcome"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function open(): void { wl.open() }
        function next(): void { wl.nextRequested() }
        function close(): void { wl.finish() }
    }
    signal nextRequested

    function open() { closeT.stop(); closing = false; shown = true }
    function finish() {
        if (!shown || closing) return
        closing = true
        closeT.restart()
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1"; : > "$1/welcomed"', "_", stateDir])
    }
    function setLang(code) { Tr.lang = code; Quickshell.execDetached(["lazure-language", code]) }

    readonly property var langs: [{ k: "en", code: "en_GB", t: "English" }, { k: "de", code: "de_DE", t: "Deutsch" }, { k: "fr", code: "fr_FR", t: "Français" }, { k: "hu", code: "hu_HU", t: "Magyar" }]
    readonly property string curLang: { const c = (Tr.lang || "en").slice(0, 2); return langs.some(l => l.k === c) ? c : "en" }
    readonly property var modes: [{ k: "light", t: Tr.t("Light") }, { k: "dark", t: Tr.t("Dark") }, { k: "auto", t: Tr.t("Auto") }]
    readonly property var accentKeys: ["multicolor", "blue", "purple", "pink", "red", "orange", "yellow", "green", "graphite"]

    LazyLoader {
        active: wl.shown
        PanelWindow {
            id: win
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-welcome"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            property bool inn: false
            property bool setup: false
            readonly property real sw: screen ? screen.width : 1920
            readonly property real sh: screen ? screen.height : 1080
            Component.onCompleted: { inn = true; keys.forceActiveFocus() }
            function next() { if (setup) wl.finish(); else setup = true }
            Connections { target: wl; function onNextRequested() { win.next() } }

            Backdrop { id: backdrop; screenW: win.sw; screenH: win.sh }

            Item {
                id: stage
                anchors.fill: parent
                opacity: win.inn && !wl.closing ? 1 : 0
                scale: wl.closing && !Theme.reduceMotion ? 1.04 : 1
                Behavior on opacity { NumberAnimation { duration: Theme.dur(480); easing.type: Easing.InOutQuad } }
                Behavior on scale { NumberAnimation { duration: Theme.dur(480); easing.type: Easing.InCubic } }

                Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: "#24406e" } GradientStop { position: 1; color: "#0d1526" } } }
                Image {
                    id: wall
                    anchors.fill: parent
                    source: Theme.wallpaperPath !== "" ? "file://" + Theme.wallpaperPath : ""
                    sourceSize: Qt.size(Math.round(win.sw / 4), Math.round(win.sh / 4))
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    autoTransform: true
                    visible: false
                }
                MultiEffect {
                    anchors.fill: parent
                    source: wall
                    visible: wall.status === Image.Ready
                    autoPaddingEnabled: false
                    blurEnabled: true; blur: 1; blurMax: 40
                    saturation: 0.12
                }
                Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, win.setup ? 0.36 : 0.30); Behavior on color { ColorAnimation { duration: Theme.dur(400) } } }

                MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: if (!win.setup) win.next() }
                Item {
                    id: keys
                    anchors.fill: parent
                    focus: true
                    Keys.onReturnPressed: win.next()
                    Keys.onEnterPressed: win.next()
                    Keys.onSpacePressed: win.next()
                    Keys.onEscapePressed: wl.finish()
                }

                Item {
                    id: greet
                    anchors.fill: parent
                    opacity: win.setup ? 0 : 1
                    visible: opacity > 0.01
                    scale: win.setup && !Theme.reduceMotion ? 0.94 : 1
                    Behavior on opacity { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }

                    readonly property var order: [wl.curLang].concat(wl.langs.map(l => l.k).filter(k => k !== wl.curLang))
                    property var run: []
                    property int idx: 0
                    property bool ready: false
                    Component.onCompleted: { run = order; writer.start() }

                    Hello {
                        id: word
                        lang: greet.run.length > 0 ? greet.run[greet.idx % greet.run.length] : "en"
                        progress: 0
                        size: Math.min(1.7, win.sw * 0.62 / 1139)
                        x: Math.round((win.sw - implicitWidth) / 2)
                        y: Math.round(win.sh * 0.46 - (ink.base - over) * size + 50 * size)
                        back: backdrop
                        origin: Qt.vector2d(x, y)
                    }
                    SequentialAnimation {
                        id: writer
                        PauseAnimation { duration: Theme.dur(500) }
                        ScriptAction { script: { word.progress = Theme.reduceMotion ? 1 : 0; word.opacity = 1 } }
                        NumberAnimation { target: word; property: "progress"; to: 1; duration: Theme.reduceMotion ? 1 : word.writeMs; easing.type: Easing.InOutSine }
                        ScriptAction { script: greet.ready = true }
                        PauseAnimation { duration: 1700 }
                        NumberAnimation { target: word; property: "opacity"; to: 0; duration: Theme.dur(420); easing.type: Easing.InOutQuad }
                        ScriptAction { script: { word.progress = 0; greet.idx++ } }
                        onStopped: if (!win.setup && !wl.closing) Qt.callLater(writer.start)
                    }

                    Glass {
                        id: startB
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: win.sh * 0.76 + (greet.ready ? 0 : 14)
                        width: Math.max(170, st.implicitWidth + 60); height: 46
                        radius: 23
                        lensSource: backdrop; lensX: x; lensY: y
                        opacity: greet.ready ? 1 : 0
                        scale: sma.pressed ? 0.96 : 1
                        Behavior on opacity { NumberAnimation { duration: Theme.dur(500) } }
                        Behavior on y { NumberAnimation { duration: Theme.dur(500); easing.type: Easing.OutCubic } }
                        Behavior on scale { SpringAnimation { spring: Theme.springFastK; damping: Theme.springFastDamp; epsilon: 0.0005 } }
                        Text {
                            id: st
                            anchors.centerIn: parent
                            text: Tr.t("Get Started")
                            color: "white"
                            font.family: Theme.font; font.pixelSize: 16; font.weight: Font.DemiBold
                        }
                        MouseArea { id: sma; anchors.fill: parent; enabled: greet.ready; onClicked: win.next() }
                    }
                }

                Glass {
                    id: card
                    lensSource: backdrop
                    lensX: x; lensY: y
                    width: 580
                    height: col.implicitHeight + 68
                    x: Math.round((win.sw - width) / 2)
                    y: Math.round((win.sh - height) / 2)
                    radius: 36
                    opacity: win.setup ? 1 : 0
                    visible: opacity > 0.01
                    scale: win.setup ? 1 : 0.92
                    Behavior on opacity { NumberAnimation { duration: Theme.dur(260); easing.type: Easing.OutCubic } }
                    Behavior on scale { SpringAnimation { spring: Theme.springK; damping: Theme.springDamp; epsilon: 0.0005 } }

                    Rectangle { anchors.fill: parent; radius: 36; color: Theme.dark ? Qt.rgba(0.10, 0.10, 0.12, 0.66) : Qt.rgba(1, 1, 1, 0.80) }
                    MouseArea { anchors.fill: parent }

                    component Chip: Rectangle {
                        id: chip
                        property string label: ""
                        property bool sel: false
                        signal clicked
                        height: 36; radius: 18
                        color: sel ? Theme.accent : (Theme.dark ? Qt.rgba(1, 1, 1, cma.containsMouse ? 0.18 : 0.12) : Qt.rgba(0, 0, 0, cma.containsMouse ? 0.10 : 0.06))
                        scale: cma.pressed ? 0.95 : 1
                        Behavior on scale { SpringAnimation { spring: Theme.springFastK; damping: Theme.springFastDamp; epsilon: 0.0005 } }
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Text {
                            anchors.centerIn: parent
                            text: chip.label
                            color: chip.sel ? "white" : Theme.fg
                            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                        }
                        MouseArea { id: cma; anchors.fill: parent; hoverEnabled: true; onClicked: chip.clicked() }
                    }
                    component Label: Text {
                        color: Theme.fg2
                        font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                    }
                    component Mini: Item {
                        id: mini
                        property bool night: false
                        clip: true
                        Rectangle { anchors.fill: parent; color: mini.night ? "#1d2c4d" : "#7fb2ea" }
                        Image { anchors.fill: parent; source: wall.source; sourceSize: wall.sourceSize; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                        Rectangle { anchors.fill: parent; color: mini.night ? Qt.rgba(0, 0, 0, 0.38) : Qt.rgba(1, 1, 1, 0.10) }
                        Rectangle { width: parent.width; height: 7; color: mini.night ? Qt.rgba(0, 0, 0, 0.45) : Qt.rgba(1, 1, 1, 0.55) }
                        Rectangle {
                            x: 28; y: 20; width: 104; height: 52; radius: 7
                            color: mini.night ? "#2a2a2d" : "#fbfbfd"
                            Row { x: 7; y: 7; spacing: 3; Repeater { model: ["#ff5f57", "#febc2e", "#28c840"]; delegate: Rectangle { required property string modelData; width: 5; height: 5; radius: 2.5; color: modelData } } }
                            Rectangle { x: 7; y: 19; width: 24; height: 26; radius: 3; color: mini.night ? "#3a3a3e" : "#e9e9ee" }
                            Rectangle { x: 38; y: 20; width: 58; height: 5; radius: 2.5; color: Theme.accent }
                            Rectangle { x: 38; y: 30; width: 50; height: 4; radius: 2; color: mini.night ? "#5a5a60" : "#d2d2d8" }
                            Rectangle { x: 38; y: 38; width: 40; height: 4; radius: 2; color: mini.night ? "#5a5a60" : "#d2d2d8" }
                        }
                        Rectangle { x: 46; y: 82; width: 68; height: 10; radius: 5; color: mini.night ? Qt.rgba(0.1, 0.1, 0.1, 0.6) : Qt.rgba(1, 1, 1, 0.65) }
                    }

                    Column {
                        id: col
                        x: 38; y: 34
                        width: card.width - 76
                        spacing: 12

                        Item {
                            width: col.width; height: 90
                            Hello {
                                id: small
                                lang: wl.curLang
                                size: 0.27
                                stroke: 24
                                color: Theme.fg
                                x: Math.round((col.width - implicitWidth) / 2)
                                y: Math.round((78 - implicitHeight) / 2)
                                NumberAnimation on progress { id: rewrite; running: false; from: 0; to: 1; duration: Theme.reduceMotion ? 1 : small.writeMs * 0.6; easing.type: Easing.InOutSine }
                                onLangChanged: if (win.setup) rewrite.restart()
                                Connections { target: win; function onSetupChanged() { if (win.setup) rewrite.restart() } }
                            }
                        }
                        Text {
                            x: 50; width: col.width - 100; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
                            text: Tr.t("Pick a few basics to get started. You can change everything later in System Settings.")
                            color: Theme.fg2
                            font.family: Theme.font; font.pixelSize: 14
                        }
                        Item { width: 1; height: 4 }

                        Label { text: Tr.t("Language") }
                        Row {
                            spacing: 8
                            Repeater {
                                model: wl.langs
                                delegate: Chip {
                                    required property var modelData
                                    width: (col.width - 24) / 4
                                    label: modelData.t
                                    sel: wl.curLang === modelData.k
                                    onClicked: wl.setLang(modelData.code)
                                }
                            }
                        }
                        Item { width: 1; height: 2 }

                        Label { text: Tr.t("Appearance") }
                        Row {
                            spacing: 12
                            Repeater {
                                model: wl.modes
                                delegate: Item {
                                    id: tile
                                    required property var modelData
                                    readonly property bool sel: Theme.mode === modelData.k
                                    width: 160; height: 128
                                    scale: tma.pressed ? 0.97 : 1
                                    Behavior on scale { SpringAnimation { spring: Theme.springFastK; damping: Theme.springFastDamp; epsilon: 0.0005 } }
                                    Item {
                                        width: 160; height: 100
                                        layer.enabled: true
                                        layer.smooth: true
                                        layer.effect: MultiEffect { maskEnabled: true; maskSource: tileMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
                                        Mini { width: 160; height: 100; night: tile.modelData.k === "dark" }
                                        Item {
                                            visible: tile.modelData.k === "auto"
                                            x: 80; width: 80; height: 100; clip: true
                                            Mini { x: -80; width: 160; height: 100; night: true }
                                        }
                                    }
                                    Item { id: tileMask; width: 160; height: 100; visible: false; layer.enabled: true; Rectangle { anchors.fill: parent; radius: 14 } }
                                    Rectangle {
                                        x: -3; y: -3; width: 166; height: 106; radius: 17
                                        color: "transparent"
                                        border.width: 2.5; border.color: Theme.accent
                                        opacity: tile.sel ? 1 : 0
                                        Behavior on opacity { NumberAnimation { duration: Theme.dur(160) } }
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: 108
                                        text: tile.modelData.t
                                        color: tile.sel ? Theme.fg : Theme.fg2
                                        font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: tile.sel ? Font.DemiBold : Font.Medium
                                    }
                                    MouseArea { id: tma; anchors.fill: parent; onClicked: Quickshell.execDetached(["lazure-appearance", tile.modelData.k]) }
                                }
                            }
                        }
                        Item { width: 1; height: 2 }

                        Label { text: Tr.t("Accent Color") }
                        Item {
                            width: col.width; height: 32
                            Row {
                                y: 2
                                spacing: 16
                                Repeater {
                                    model: wl.accentKeys
                                    delegate: Rectangle {
                                        id: dot
                                        required property string modelData
                                        readonly property bool sel: Theme.accentKey === modelData
                                        width: 28; height: 28; radius: 14
                                        color: Theme.accents[modelData][Theme.dark ? 0 : 1]
                                        border.width: sel ? 3 : 0
                                        border.color: Theme.fg
                                        scale: dma.pressed ? 0.88 : (dma.containsMouse ? 1.12 : 1)
                                        Behavior on scale { SpringAnimation { spring: Theme.springFastK; damping: Theme.springFastDamp; epsilon: 0.0005 } }
                                        Rectangle {
                                            visible: dot.modelData === "multicolor"
                                            anchors.fill: parent; anchors.margins: dot.sel ? 3 : 0; radius: width / 2
                                            gradient: Gradient {
                                                orientation: Gradient.Horizontal
                                                GradientStop { position: 0.0; color: Theme.red }
                                                GradientStop { position: 0.35; color: Theme.yellow }
                                                GradientStop { position: 0.65; color: Theme.green }
                                                GradientStop { position: 1.0; color: Theme.blue }
                                            }
                                        }
                                        MouseArea { id: dma; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true
                                            onClicked: Quickshell.execDetached(["lazure-appearance", "accent", dot.modelData]) }
                                    }
                                }
                            }
                        }
                        Item { width: 1; height: 8 }

                        Rectangle {
                            width: col.width; height: 44; radius: 22
                            color: Theme.accent
                            opacity: gma.pressed ? 0.8 : 1
                            scale: gma.pressed ? 0.98 : 1
                            Behavior on scale { SpringAnimation { spring: Theme.springFastK; damping: Theme.springFastDamp; epsilon: 0.0005 } }
                            Text {
                                anchors.centerIn: parent
                                text: Tr.t("Done")
                                color: "white"; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold
                            }
                            MouseArea { id: gma; anchors.fill: parent; onClicked: wl.finish() }
                        }
                    }
                }
            }
        }
    }
}
