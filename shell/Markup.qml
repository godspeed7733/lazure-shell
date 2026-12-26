import QtQuick
import Quickshell
import Quickshell.Io
import "fmt.js" as Fmt

Scope {
    id: mk
    property bool shown: false
    property string path: ""
    property string next: ""
    property bool ask: false
    property var view: null

    IpcHandler {
        target: "markup"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function open(p: string): void { mk.open(p) }
    }

    function open(p) {
        if (shown && p !== path) { next = p; tryClose() }
        else { path = p; shown = true }
    }
    function tryClose() { if (view && view.busy) return; if (view && view.dirty) ask = true; else close() }
    function close() {
        ask = false
        if (next !== "") { path = next; next = "" } else shown = false
    }
    function done() { if (view && !view.busy) view.save(mk.close) }
    function share() { const p = path; view.save(() => { mk.close(); LocalIpc.run(["lazdrop", "share", p]) }) }
    function trash() { Theme.sound("trash"); Quickshell.execDetached(["gio", "trash", path]); close() }

    LazyLoader {
        active: mk.shown
        AppWin {
            id: win
            open: mk.shown
            title: "Markup"
            implicitWidth: 1040
            implicitHeight: 760
            tint: Theme.dark ? Qt.rgba(0.11, 0.11, 0.12, 0.94) : Qt.rgba(0.95, 0.95, 0.96, 0.96)
            onCloseRequested: {
                if (!mk.shown || back) return
                if (mk.view && mk.view.dirty) { mk.ask = !mk.view.busy; backT.start() } else { mk.next = ""; mk.close() }
            }

            property bool back: false
            Timer { id: backT; interval: 30; onTriggered: { win.back = true; win.visible = false; win.visible = true; win.back = false } }

            Item {
                id: keys
                anchors.fill: parent
                focus: true
                Component.onCompleted: forceActiveFocus()
                Keys.onPressed: e => {
                    const cmd = e.modifiers & (Qt.ControlModifier | Qt.MetaModifier)
                    if (mk.ask) { if (e.key === Qt.Key_Escape) { mk.ask = false; mk.next = "" } else if (e.key === Qt.Key_Return) mk.done() }
                    else if (mk.view && mk.view.key(e, cmd)) {}
                    else if (e.key === Qt.Key_Escape || (cmd && e.key === Qt.Key_W)) mk.tryClose()
                    else if (e.key === Qt.Key_Return || (cmd && e.key === Qt.Key_S)) mk.done()
                    else return
                    e.accepted = true
                }

                Item {
                    id: bar
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 12; rightMargin: 12; topMargin: 10 }
                    height: 40
                    TrafficLights { id: lights; x: 6; anchors.verticalCenter: parent.verticalCenter; onClose: mk.tryClose() }
                    Text {
                        anchors { left: lights.right; leftMargin: 16; right: tools.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        elide: Text.ElideMiddle
                        text: Fmt.base(mk.path)
                        color: Theme.fg; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold
                    }
                    Row {
                        id: tools
                        enabled: !(mk.view && mk.view.busy)
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        spacing: 10
                        Capsule {
                            anchors.verticalCenter: parent.verticalCenter
                            IconBtn { icon: "trash"; onClicked: mk.trash() }
                            IconBtn { icon: "lazdrop"; onClicked: mk.share() }
                        }
                        MacBtn { anchors.verticalCenter: parent.verticalCenter; text: Tr.t("Revert"); opacity: mk.view && mk.view.dirty ? 1 : 0.4; onClicked: if (mk.view) mk.view.revert() }
                        MacBtn { anchors.verticalCenter: parent.verticalCenter; text: mk.view && mk.view.busy ? mk.view.busyText : Tr.t("Done"); tintOn: true; onClicked: mk.done() }
                    }
                }

                Loader {
                    id: ld
                    anchors { left: parent.left; right: parent.right; top: bar.bottom; bottom: parent.bottom; topMargin: 8 }
                    enabled: !mk.ask && !(item && item.busy)
                    function reload() { setSource(Fmt.isVideo(mk.path) ? "MarkupTrim.qml" : "MarkupImage.qml", { path: mk.path }) }
                    Component.onCompleted: reload()
                    Connections { target: mk; function onPathChanged() { ld.reload() } }
                    onItemChanged: { mk.view = item; keys.forceActiveFocus() }
                    Connections { target: ld.item; ignoreUnknownSignals: true; function onFocusBack() { keys.forceActiveFocus() } }
                    Component.onDestruction: mk.view = null
                }

                Rectangle {
                    anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.35); visible: mk.ask
                    MouseArea { anchors.fill: parent; hoverEnabled: true }
                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.max(300, askRow.width + 48); height: 120; radius: 20
                        color: Theme.dark ? "#2a2a2d" : "#f6f6f8"
                        border.width: 1; border.color: Theme.stroke
                        Text { x: 24; y: 24; text: Tr.t("Save changes?"); color: Theme.fg; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Bold }
                        Row {
                            id: askRow
                            anchors { right: parent.right; bottom: parent.bottom; margins: 20 }
                            spacing: 8
                            CardBtn { label: Tr.t("Cancel"); onClicked: { mk.ask = false; mk.next = "" } }
                            CardBtn { label: Tr.t("Don’t Save"); onClicked: mk.close() }
                            CardBtn { label: Tr.t("Save"); primary: true; onClicked: mk.done() }
                        }
                    }
                }
            }
        }
    }
}
