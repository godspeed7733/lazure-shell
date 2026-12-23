import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: bp
    property bool asking: false
    property string devName: ""
    property string kind: ""
    property int passkey: -1

    Process {
        id: agent
        running: true
        command: ["lazure-bt-agent"]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => { try { bp.handle(JSON.parse(line)) } catch (e) {} } }
        onExited: code => { bp.asking = false; if (code !== 0) retry.restart() }
    }
    Timer { id: retry; interval: 20000; onTriggered: if (!agent.running) agent.running = true }
    function tell(o) { if (agent.running) agent.write(JSON.stringify(o) + "\n") }

    function handle(e) {
        switch (e.t) {
        case "confirm":
        case "authorize":
            kind = e.t
            devName = e.name || "?"
            passkey = (e.passkey === undefined || e.passkey === null) ? -1 : e.passkey
            asking = true
            Theme.sound("pop")
            break
        case "display":
            kind = "display"
            devName = e.name || "?"
            passkey = e.passkey !== undefined ? e.passkey : -1
            asking = true
            break
        case "cancel":
            asking = false
            break
        }
    }
    function answer(ok) { tell({ c: ok ? "accept" : "reject" }); asking = false }

    PanelWindow {
        visible: bp.asking
        anchors { top: true; left: true; right: true; bottom: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-btpair"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.18)
            MouseArea { anchors.fill: parent }
        }

        Glass {
            id: card
            width: 360
            height: col.implicitHeight + 44
            radius: 20
            anchors.centerIn: parent

            Column {
                id: col
                x: 24; y: 22
                width: parent.width - 48
                spacing: 10

                Icon { name: "bluetooth"; size: 30; color: Theme.accent; anchors.horizontalCenter: parent.horizontalCenter }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: Tr.t("Pair with “") + bp.devName + "”?"
                    color: Theme.fg
                    font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.DemiBold
                }
                Text {
                    visible: bp.passkey >= 0
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: bp.kind === "display" ? Tr.t("Enter this code on the other device:")
                                                : Tr.t("Make sure this code is shown on the other device:")
                    color: Theme.fg2
                    font.family: Theme.font; font.pixelSize: Theme.tCallout
                }
                Text {
                    visible: bp.passkey >= 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: String(bp.passkey).padStart(6, "0")
                    color: Theme.fg
                    font.family: Theme.font; font.pixelSize: 30; font.weight: Font.Bold
                    font.letterSpacing: 4
                }
                Item { width: 1; height: 4 }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    MacBtn {
                        text: Tr.t("Cancel")
                        onClicked: bp.answer(false)
                    }
                    MacBtn {
                        text: bp.kind === "display" ? Tr.t("Done") : Tr.t("Connect")
                        tintOn: true
                        onClicked: bp.answer(bp.kind !== "display")
                    }
                }
            }
        }
    }
}
