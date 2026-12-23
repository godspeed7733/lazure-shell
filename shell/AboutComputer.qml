import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: ab
    property bool shown: false
    property var info: ({})

    IpcHandler {
        target: "aboutmac"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { ab.shown = !ab.shown }
        function open(): void { ab.shown = true }
        function close(): void { ab.shown = false }
    }

    Process {
        id: proc
        command: ["sh", "-c", `
echo "host=$(hostname)"
echo "kind=$(ls /sys/class/power_supply/BAT* >/dev/null 2>&1 && echo Laptop || echo Desktop)"
V=$(cat /sys/devices/virtual/dmi/id/sys_vendor 2>/dev/null); P=$(cat /sys/devices/virtual/dmi/id/product_name 2>/dev/null)
echo "vendor=$V"
echo "product=$P"
echo "cpu=$(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/^ *//; s/([RTM]*)//g; s/  */ /g')"
echo "cores=$(lscpu -p=CORE,SOCKET 2>/dev/null | grep -v '^#' | sort -u | wc -l)"
echo "threads=$(nproc --all)"
echo "gpu=$(lspci 2>/dev/null | grep -iE 'vga|3d controller|display controller' | sed 's/^[^ ]* [^:]*: //; s/ (rev.*//; s/Advanced Micro Devices, Inc. //; s/\\[AMD\\/ATI\\] //; s/NVIDIA Corporation //; s/Intel Corporation //' | head -n1)"
echo "mem=$(awk '/MemTotal/{printf "%d GB", ($2/1048576)+0.5}' /proc/meminfo)"
echo "disk=$(df -B1 / | awk 'NR==2{printf "%d GB|%d GB", $2/1e9+0.5, $4/1e9}')"
echo "kernel=$(uname -r)"
echo "nixos=$(nixos-version 2>/dev/null | cut -d' ' -f1)"
`]
        stdout: StdioCollector {
            onStreamFinished: {
                const o = {}
                for (const l of text.split("\n")) {
                    const i = l.indexOf("=")
                    if (i > 0) o[l.slice(0, i)] = l.slice(i + 1).trim()
                }
                ab.info = o
            }
        }
    }
    onShownChanged: if (shown && !proc.running) proc.running = true

    readonly property var disk: (info.disk || "").split("|")
    readonly property string sub: (info.kind || "Computer") + (info.vendor ? " · " + info.vendor : "")

    component Spec: Item {
        id: sp
        property string label: ""
        property string value: ""
        property string note: ""
        width: parent ? parent.width : 300
        height: note !== "" ? 40 : 24
        Text {
            x: 0; width: parent.width * 0.38 - 8
            horizontalAlignment: Text.AlignRight
            text: sp.label; color: Theme.fg
            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
        }
        Column {
            x: parent.width * 0.38 + 4; width: parent.width * 0.62 - 4
            Text { width: parent.width; elide: Text.ElideRight; text: sp.value; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody }
            Text { visible: sp.note !== ""; width: parent.width; elide: Text.ElideRight; text: sp.note; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead }
        }
    }

    readonly property string gpuName: {
        const g = info.gpu || ""
        const m = g.match(/\[([^\]\/]+)/)
        return (m ? m[1] : g).trim()
    }

    AppWin {
        id: win
        open: ab.shown
        title: "About This Computer"
        implicitWidth: 360
        implicitHeight: col.implicitHeight + 72
        onCloseRequested: ab.shown = false

        TrafficLights { x: 16; y: 14; zoom: false; onClose: ab.shown = false }

        Column {
            id: col
            y: 48
            width: parent.width
            spacing: 0

            Item {
                width: parent.width; height: 150
                Rectangle {
                    id: tile
                    anchors.centerIn: parent
                    width: 128; height: 128; radius: 29
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#5fb4ff" }
                        GradientStop { position: 0.55; color: "#2a7fff" }
                        GradientStop { position: 1.0; color: "#1557d6" }
                    }
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                    Rectangle {
                        anchors.fill: parent; radius: parent.radius
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.22) }
                            GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0) }
                        }
                    }
                    Icon { anchors.centerIn: parent; name: "lazure"; size: 76; color: "white"; reactive: false }
                }
            }

            Item { width: 1; height: 14 }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: ab.info.host || "Lazure"
                color: Theme.fg; font.family: Theme.font; font.pixelSize: 30; font.letterSpacing: Theme.tracking(30); font.weight: Font.Bold
            }
            Item { width: 1; height: 2 }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: ab.sub; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody
            }
            Item { width: 1; height: 26 }

            Column {
                x: 24; width: parent.width - 48
                spacing: 10
                Spec { label: "Processor"; value: ab.info.cpu || "…"; note: (ab.info.cores || "?") + " cores, " + (ab.info.threads || "?") + " threads" }
                Spec { label: "Graphics"; value: ab.gpuName || "—"; visible: ab.gpuName !== "" }
                Spec { label: "Memory"; value: ab.info.mem || "…" }
            }

            Item { width: 1; height: 26 }
            MacBtn {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "More Info…"; implicitWidth: 120
                onClicked: { Quickshell.execDetached(["lazure-settings", "about"]); ab.shown = false }
            }
        }
    }
}
