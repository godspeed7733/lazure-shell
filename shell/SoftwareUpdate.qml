import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: su
    property bool shown: false
    property string current: ""
    property var latest: null
    property string phase: ""
    property string error: ""
    property bool checking: false
    property bool offline: false
    property bool manual: false
    property bool automatic: true
    property real laterUntil: 0
    property bool waiting: false

    readonly property bool newer: latest !== null && compare(latest.version, current) > 0
    readonly property bool working: phase === "download" || phase === "build" || phase === "install"
    readonly property string autoPath: Quickshell.env("HOME") + "/.local/state/lazure-settings/update-check"
    readonly property string statusPath: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lazure-update"
    property string flake: "/etc/nixos"
    readonly property string command: "sudo nix flake update lazure-shell --flake " + flake.split("#")[0] + "\nsudo nixos-rebuild switch --flake " + flake

    function compare(a, b) {
        const x = String(a).split("."), y = String(b).split(".")
        for (let i = 0; i < 3; i++) {
            const d = (parseInt(x[i]) || 0) - (parseInt(y[i]) || 0)
            if (d !== 0) return d
        }
        return 0
    }
    function check(byUser) {
        if (working || current === "") return
        manual = byUser
        if (byUser) { shown = true; error = ""; if (phase === "done") phase = "" }
        if (!checker.running) { offline = false; checking = true; checker.running = true }
    }
    function present() {
        if (!newer || working || Date.now() < laterUntil) return
        if (Theme.fsFocus) waiting = true
        else shown = true
    }
    function install() {
        error = ""; phase = "download"
        Quickshell.execDetached(["lazure-update", "start"])
    }
    function later() { laterUntil = Date.now() + 24 * 3600 * 1000; close() }
    function close() {
        shown = false
        if (phase === "done") { phase = ""; Quickshell.execDetached(["rm", "-f", statusPath]) }
    }
    function readStatus() {
        const t = statusFile.text().trim().split(" ")
        if (t[0] === "error") { phase = ""; error = t[1] || "stopped"; if (t.length > 2) flake = t.slice(2).join(" ") }
        else { phase = t[0]; if (t[0] !== "") error = "" }
    }

    readonly property string heading: phase === "done" ? Tr.t("Lazure Shell was updated")
        : error !== "" ? Tr.t("The update could not be installed")
        : newer ? "Lazure Shell " + latest.version
        : checking ? Tr.t("Checking for updates…")
        : offline ? Tr.t("Could not check for updates")
        : Tr.t("Lazure Shell is up to date")
    readonly property string detail: phase === "done" ? Tr.t("Version") + " " + current
        : error !== "" ? reason(error)
        : phase === "download" ? Tr.t("Downloading…")
        : phase === "build" ? Tr.t("Preparing… This can take several minutes.")
        : phase === "install" ? Tr.t("Installing… Enter your password if asked.")
        : newer ? Tr.t("An update is available. You have version %1.").replace("%1", current)
        : checking ? ""
        : offline ? Tr.t("Check your internet connection and try again.")
        : Tr.t("Version") + " " + current
    function reason(e) {
        switch (e) {
        case "standalone": return Tr.t("Home Manager is installed separately on this computer. Update the lazure-shell input, then run home-manager switch.")
        case "noflake": return Tr.t("The system configuration was not found. Set programs.lazure-shell.updates.flake, or run these commands:")
        case "noinput": return Tr.t("The configuration has no lazure-shell input. Update it the way you installed it.")
        case "pinned": return Tr.t("Your configuration did not receive a newer version. The input may be pinned to a fixed revision.")
        case "download": return Tr.t("The download failed. Check your internet connection and try again.")
        case "build": return Tr.t("The new system could not be built. Nothing was changed on your computer.")
        case "install": return Tr.t("The installation was cancelled or failed.")
        }
        return Tr.t("The update stopped unexpectedly.")
    }

    FileView {
        path: Qt.resolvedUrl("update.json").toString().replace("file://", "")
        printErrors: false
        onLoaded: { try { su.current = JSON.parse(text()).version || "" } catch (e) {} }
    }
    FileView {
        id: autoFile
        path: su.autoPath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: su.automatic = text().trim() !== "off"
    }
    FileView {
        id: statusFile
        property bool first: true
        path: su.statusPath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            su.readStatus()
            if (first && su.phase === "done") su.shown = true
            first = false
        }
        onLoadFailed: first = false
    }
    Timer { interval: 1000; repeat: true; running: su.working; onTriggered: statusFile.reload() }

    Process {
        id: checker
        command: ["lazure-update", "check"]
        stdout: StdioCollector { id: answer }
        onExited: code => {
            su.checking = false
            let j = null
            try { j = JSON.parse(answer.text) } catch (e) {}
            if (code !== 0 || !j || !/^\d+\.\d+\.\d+$/.test(j.version)) { su.offline = true; return }
            su.latest = { version: j.version, notes: Array.isArray(j.notes) ? j.notes.map(n => String(n)) : [] }
            su.present()
        }
    }
    Timer { interval: 60000; running: true; onTriggered: if (su.automatic) su.check(false) }
    Timer { interval: 6 * 3600 * 1000; repeat: true; running: su.automatic; onTriggered: su.check(false) }
    Connections {
        target: Theme
        function onFsFocusChanged() { if (!Theme.fsFocus && su.waiting) { su.waiting = false; su.present() } }
    }

    IpcHandler {
        target: "update"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function open(): void { if (su.working) su.shown = true; else su.check(true) }
        function close(): void { su.close() }
    }

    AppWin {
        id: win
        open: su.shown
        title: "Software Update"
        implicitWidth: 460
        implicitHeight: 340
        onCloseRequested: su.close()

        TrafficLights { x: 16; y: 14; zoom: false; onClose: su.close() }

        Item {
            id: col
            x: 28; y: 52
            width: parent.width - 56
            height: parent.height - y - 24

            Row {
                id: head
                spacing: 16
                Rectangle {
                    width: 64; height: 64; radius: 15
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#5fb4ff" }
                        GradientStop { position: 0.55; color: "#2a7fff" }
                        GradientStop { position: 1.0; color: "#1557d6" }
                    }
                    Icon { anchors.centerIn: parent; name: "lazure"; size: 38; color: "white"; reactive: false }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: col.width - 80
                    spacing: 4
                    Text {
                        width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText
                        text: su.heading
                        color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
                    }
                    Text {
                        visible: text !== ""
                        width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText
                        text: su.detail
                        color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody
                    }
                }
            }

            Rectangle {
                visible: su.working
                y: foot.y - 20
                width: col.width; height: 6; radius: 3
                color: Theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.10)
                clip: true
                Rectangle {
                    id: runner
                    width: parent.width * 0.3; height: 6; radius: 3
                    color: Theme.accent
                    SequentialAnimation on x {
                        running: su.working && su.shown
                        loops: Animation.Infinite
                        NumberAnimation { from: 0; to: col.width * 0.7; duration: 1100; easing.type: Easing.InOutSine }
                        NumberAnimation { from: col.width * 0.7; to: 0; duration: 1100; easing.type: Easing.InOutSine }
                    }
                }
            }

            Flickable {
                visible: su.newer && su.error === "" && su.phase !== "done"
                y: 84; width: col.width; height: foot.y - 28 - y
                contentHeight: list.implicitHeight
                clip: true
                boundsBehavior: Theme.bounce
                Column {
                    id: list
                    width: col.width
                    spacing: 7
                    Repeater {
                        model: su.latest ? su.latest.notes : []
                        delegate: Item {
                            id: note
                            required property string modelData
                            width: col.width; height: line.implicitHeight
                            Text { text: "•"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody }
                            Text {
                                id: line
                                x: 14; width: parent.width - 14; wrapMode: Text.Wrap; textFormat: Text.PlainText
                                text: note.modelData
                                color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: ["noflake", "download", "build", "install", "stopped"].indexOf(su.error) >= 0
                y: 90
                width: col.width; height: cmd.implicitHeight + 20; radius: 10
                color: Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)
                TextEdit {
                    id: cmd
                    x: 12; y: 10; width: parent.width - 24
                    readOnly: true; selectByMouse: true; wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText
                    text: su.command
                    color: Theme.fg; selectionColor: Theme.accent
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
                }
            }

            Item {
                id: foot
                anchors.bottom: parent.bottom
                width: col.width; height: 32
                SettingsToggle {
                    id: sw
                    anchors.verticalCenter: parent.verticalCenter
                    checked: su.automatic
                    onToggled: {
                        su.automatic = !su.automatic
                        Quickshell.execDetached(["sh", "-c", 'mkdir -p "${1%/*}" && printf "%s\\n" "$2" > "$1"', "_", su.autoPath, su.automatic ? "on" : "off"])
                    }
                }
                Text {
                    x: 46; anchors.verticalCenter: parent.verticalCenter
                    text: Tr.t("Check automatically")
                    color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody
                }
                Row {
                    anchors.right: parent.right
                    spacing: 10
                    MacBtn {
                        visible: su.newer && !su.working && su.phase !== "done"
                        text: Tr.t("Later")
                        onClicked: su.later()
                    }
                    MacBtn {
                        visible: su.newer && !su.working && su.phase !== "done"
                        text: su.error !== "" ? Tr.t("Try Again") : Tr.t("Update Now"); tintOn: true
                        onClicked: su.install()
                    }
                    MacBtn {
                        visible: su.working || su.phase === "done" || !su.newer
                        text: su.working ? Tr.t("Hide") : Tr.t("Done"); tintOn: !su.working
                        onClicked: su.close()
                    }
                }
            }
        }
    }
}
