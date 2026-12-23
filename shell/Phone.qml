pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: ph
    property bool installed: true
    property var devices: []
    property bool fast: false
    readonly property var main: {
        for (const d of devices) if (d.reachable) return d
        return devices.length > 0 ? devices[0] : null
    }
    readonly property bool connected: !!main && main.reachable
    readonly property string sendLabel: !main ? "" : (main.backend === "tether" ? Tr.t("Send via Tether to ") + main.name : Tr.t("Send to ") + main.name)

    function refresh() { if (!poll.running) poll.running = true }
    function run(args) { Quickshell.execDetached(["lazure-phone"].concat(args)) }
    function ring() { if (main) run(["ring", main.id]) }
    function ping() { if (main) run(["ping", main.id]) }
    function sendClipboard() { if (main) run(["clip", main.id]) }
    function browse() { if (main) run(["browse", main.id]) }
    function share(paths) { if (main && paths.length > 0) run(["share", main.id].concat(paths)) }
    function pair() { run(["pair"]) }
    function pickAndSend() {
        Picker.open({ title: Tr.t("Send to Phone"), key: "phone" }, p => ph.share([p]))
    }

    Process {
        id: poll
        command: ["lazure-phone", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "missing") { ph.installed = false; ph.devices = []; return }
                ph.installed = true
                const out = []
                for (const l of text.split("\n")) {
                    const a = l.split("\t")
                    if (a.length < 8) continue
                    out.push({ id: a[0], name: a[1], reachable: a[2] === "1", charge: parseInt(a[3]), charging: a[4] === "1",
                               net: a[5], signal: parseInt(a[6]), type: a[7], backend: a[8] || "kdeconnect" })
                }
                if (JSON.stringify(out) !== JSON.stringify(ph.devices)) ph.devices = out
            }
        }
    }
    Timer { interval: ph.fast ? 5000 : 60000; repeat: true; running: true; triggeredOnStart: true; onTriggered: ph.refresh() }
}
