import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: wl
    property bool shown: false
    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/lazure-settings"

    FileView {
        path: wl.stateDir + "/welcomed"
        printErrors: false
        onLoadFailed: firstT.start()
    }
    Timer { id: firstT; interval: 1200; onTriggered: wl.shown = true }

    IpcHandler {
        target: "welcome"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function open(): void { wl.shown = true }
        function close(): void { wl.finish() }
    }

    function finish() {
        shown = false
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1"; : > "$1/welcomed"', "_", stateDir])
    }
    function setLang(code) { Tr.lang = code; Quickshell.execDetached(["lazure-language", code]) }

    readonly property var langs: [{ k: "en", t: "English" }, { k: "de", t: "Deutsch" }, { k: "fr", t: "Français" }, { k: "hu", t: "Magyar" }]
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

            Backdrop { id: backdrop; active: !Theme.refractWin; screenW: win.screen ? win.screen.width : 1920; screenH: win.screen ? win.screen.height : 1080 }
            WindowBackdrop {
                id: wbd
                active: true
                screenW: win.screen ? win.screen.width : 1920; screenH: win.screen ? win.screen.height : 1080
                screenX: win.screen ? win.screen.x : 0; screenY: win.screen ? win.screen.y : 0
            }
            Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.28); opacity: card.inn ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.dur(300) } } }
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

            Glass {
                id: card
                lensSource: Theme.refractWin ? wbd : backdrop
                lensX: x; lensY: y
                width: 520
                height: col.implicitHeight + 64
                x: (win.width - width) / 2
                y: (win.height - height) / 2
                radius: 34
                property bool inn: false
                Component.onCompleted: { inn = true; keys.forceActiveFocus() }
                opacity: inn ? 1 : 0
                scale: inn ? 1 : 0.92
                Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on scale { SpringAnimation { spring: Theme.springK; damping: Theme.springDamp; epsilon: 0.0005 } }

                Rectangle { anchors.fill: parent; radius: 34; color: Theme.dark ? Qt.rgba(0.10, 0.10, 0.12, 0.50) : Qt.rgba(1, 1, 1, 0.48) }

                Item {
                    id: keys
                    anchors.fill: parent
                    focus: true
                    Keys.onReturnPressed: wl.finish()
                    Keys.onEnterPressed: wl.finish()
                    Keys.onEscapePressed: wl.finish()
                }

                component Chip: Rectangle {
                    id: chip
                    property string label: ""
                    property bool sel: false
                    signal clicked
                    width: Math.max(86, ct.implicitWidth + 30); height: 34; radius: 17
                    color: sel ? Theme.accent : (Theme.dark ? Qt.rgba(1, 1, 1, cma.containsMouse ? 0.18 : 0.12) : Qt.rgba(0, 0, 0, cma.containsMouse ? 0.10 : 0.06))
                    scale: cma.pressed ? 0.95 : 1
                    Behavior on scale { SpringAnimation { spring: Theme.springFastK; damping: Theme.springFastDamp; epsilon: 0.0005 } }
                    Behavior on color { ColorAnimation { duration: 140 } }
                    Text {
                        id: ct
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

                Column {
                    id: col
                    x: 36; y: 34
                    width: parent.width - 72
                    spacing: 12

                    Text {
                        text: Tr.t("Welcome")
                        color: Theme.fg
                        font.family: Theme.font; font.pixelSize: 34; font.letterSpacing: Theme.tracking(34); font.weight: Font.Bold
                    }
                    Text {
                        width: parent.width; wrapMode: Text.Wrap
                        text: Tr.t("Pick a few basics to get started. You can change everything later in System Settings.")
                        color: Theme.fg2
                        font.family: Theme.font; font.pixelSize: 14
                    }
                    Item { width: 1; height: 6 }

                    Label { text: Tr.t("Language") }
                    Flow {
                        width: parent.width; spacing: 8
                        Repeater {
                            model: wl.langs
                            delegate: Chip {
                                required property var modelData
                                label: modelData.t
                                sel: (Tr.lang || "en").indexOf(modelData.k) === 0
                                onClicked: wl.setLang(modelData.k)
                            }
                        }
                    }
                    Item { width: 1; height: 2 }

                    Label { text: Tr.t("Appearance") }
                    Flow {
                        width: parent.width; spacing: 8
                        Repeater {
                            model: wl.modes
                            delegate: Chip {
                                required property var modelData
                                label: modelData.t
                                sel: Theme.mode === modelData.k
                                onClicked: Quickshell.execDetached(["lazure-appearance", modelData.k])
                            }
                        }
                    }
                    Item { width: 1; height: 2 }

                    Label { text: Tr.t("Accent Color") }
                    Row {
                        spacing: 12
                        Repeater {
                            model: wl.accentKeys
                            delegate: Rectangle {
                                id: dot
                                required property string modelData
                                readonly property bool sel: Theme.accentKey === modelData
                                width: 26; height: 26; radius: 13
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
                    Item { width: 1; height: 14 }

                    Rectangle {
                        anchors.right: parent.right
                        width: Math.max(150, gt.implicitWidth + 44); height: 38; radius: 19
                        color: Theme.accent
                        opacity: gma.pressed ? 0.8 : 1
                        Text {
                            id: gt
                            anchors.centerIn: parent
                            text: Tr.t("Get Started")
                            color: "white"; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold
                        }
                        MouseArea { id: gma; anchors.fill: parent; onClicked: wl.finish() }
                    }
                }
            }
        }
    }
}
