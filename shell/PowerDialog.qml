import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: pd
    property string kind: ""
    property int left: 60
    readonly property bool shown: kind !== ""

    readonly property var defs: ({
        poweroff: { icon: "power", ok: Tr.t("Shut Down"),
            title: Tr.t("Are you sure you want to shut down your computer now?"),
            body: Tr.t("If you do nothing, the computer will shut down automatically in %1 seconds."),
            cmd: ["systemctl", "poweroff"] },
        reboot: { icon: "rotateR", ok: Tr.t("Restart"),
            title: Tr.t("Are you sure you want to restart your computer now?"),
            body: Tr.t("If you do nothing, the computer will restart automatically in %1 seconds."),
            cmd: ["systemctl", "reboot"] },
        logout: { icon: "person", ok: Tr.t("Log Out"),
            title: Tr.t("Are you sure you want to quit all applications and log out now?"),
            body: Tr.t("If you do nothing, you will be logged out automatically in %1 seconds."),
            cmd: ["hyprctl", "dispatch", "exit"] }
    })
    readonly property var d: defs[kind] || defs.poweroff

    function ask(k) { if (!defs[k]) return; left = 60; kind = k }
    function cancel() { kind = "" }
    function confirm() { const c = d.cmd; kind = ""; Quickshell.execDetached(c) }

    IpcHandler {
        target: "power"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function ask(kind: string): void { pd.ask(kind) }
        function cancel(): void { pd.cancel() }
    }

    Timer {
        interval: 1000; repeat: true; running: pd.shown
        onTriggered: { pd.left--; if (pd.left <= 0) pd.confirm() }
    }

    LazyLoader {
        active: pd.shown
        PanelWindow {
            id: win
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-power"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            Backdrop { id: backdrop; active: !Theme.refractWin; screenW: win.screen ? win.screen.width : 1920; screenH: win.screen ? win.screen.height : 1080 }
            WindowBackdrop {
                id: wbd
                active: true
                screenW: win.screen ? win.screen.width : 1920; screenH: win.screen ? win.screen.height : 1080
                screenX: win.screen ? win.screen.x : 0; screenY: win.screen ? win.screen.y : 0
            }

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

            Glass {
                id: card
                lensSource: Theme.refractWin ? wbd : backdrop
                lensX: x; lensY: y
                width: 300
                height: col.implicitHeight + 40
                x: (win.width - width) / 2
                y: Math.max(60, win.height * 0.26)
                radius: 30
                property bool inn: false
                Component.onCompleted: { inn = true; keys.forceActiveFocus() }
                opacity: inn ? 1 : 0
                scale: inn ? 1 : 0.92
                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on scale { SpringAnimation { spring: Theme.springK; damping: Theme.springDamp; epsilon: 0.0005 } }

                Rectangle { anchors.fill: parent; radius: 30; color: Theme.dark ? Qt.rgba(0.11, 0.11, 0.13, 0.50) : Qt.rgba(1, 1, 1, 0.45) }

                Item {
                    id: keys
                    anchors.fill: parent
                    focus: true
                    Keys.onEscapePressed: pd.cancel()
                    Keys.onReturnPressed: pd.confirm()
                    Keys.onEnterPressed: pd.confirm()
                }

                Column {
                    id: col
                    x: 20; y: 20
                    width: parent.width - 40
                    spacing: 10

                    Rectangle {
                        width: 60; height: 60; radius: 30
                        color: Theme.dark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(0, 0, 0, 0.12)
                        Icon { anchors.centerIn: parent; name: pd.d.icon; size: 32; color: Theme.fg; reactive: false }
                    }
                    Item { width: 1; height: 4 }
                    Text {
                        width: parent.width; wrapMode: Text.Wrap
                        text: pd.d.title
                        color: Theme.fg; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold
                    }
                    Text {
                        width: parent.width; wrapMode: Text.Wrap
                        text: pd.d.body.replace("%1", String(Math.max(0, pd.left)))
                        color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody
                    }
                    Item { width: 1; height: 6 }
                    Row {
                        width: parent.width
                        spacing: 10
                        Repeater {
                            model: [{ ok: false, text: Tr.t("Cancel") }, { ok: true, text: pd.d.ok }]
                            delegate: Rectangle {
                                id: btn
                                required property var modelData
                                width: (col.width - 10) / 2; height: 34; radius: 17
                                color: modelData.ok ? Theme.accent : (Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08))
                                opacity: bma.pressed ? 0.75 : (bma.containsMouse ? 0.92 : 1)
                                Text {
                                    anchors.centerIn: parent
                                    text: btn.modelData.text
                                    color: btn.modelData.ok ? "white" : Theme.fg
                                    font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                                }
                                MouseArea {
                                    id: bma
                                    anchors.fill: parent; hoverEnabled: true
                                    onClicked: btn.modelData.ok ? pd.confirm() : pd.cancel()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
