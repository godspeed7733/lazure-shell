import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    IpcHandler {
        target: "picker"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function test(): void { Picker.open({ title: "Picker test" }, p => Quickshell.execDetached(["notify-send", "Picker", p])) }
        function cancel(): void { Picker.cancel() }
        function portal(mode: string, multiple: string, dir: string, name: string, out: string): void {
            const finish = list => Quickshell.execDetached(["sh", "-c", 'printf "%s" "$2" > "$1"; touch "$1.done"', "_", out, list.join("\n")])
            const kind = mode === "folder" ? "folder" : (mode === "save" ? "save" : "file")
            Picker.open({
                title: kind === "save" ? Tr.t("Save") : (kind === "folder" ? Tr.t("Choose Folder") : Tr.t("Open")),
                kind: kind, multiple: multiple === "1", dir: dir || Quickshell.env("HOME"), name: name,
                onCancel: () => finish([])
            }, r => finish(Array.isArray(r) ? r : [r]))
        }
    }
    LazyLoader {
        active: Picker.shown
        AppWin {
            open: Picker.shown
            title: Picker.title
            implicitWidth: 820
            implicitHeight: 520
            onCloseRequested: if (Picker.shown) Picker.cancel()
            PickerView { anchors.fill: parent; pk: Picker }
        }
    }
}
