import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: pg
    property bool active: false
    property real radius: 24
    signal back
    signal openSettings

    property int cap: -1
    property string stat: ""
    property bool ac: false
    property real eNow: 0
    property real eFull: 0
    property real pow: 0
    property string profile: ""
    property var hogs: []

    height: col.implicitHeight + 20

    Rectangle {
        anchors.fill: parent
        radius: pg.radius
        color: Theme.glassDark ? Qt.rgba(0.17, 0.17, 0.18, 0.58) : Qt.rgba(0.96, 0.96, 0.97, 0.66)
        border.width: 1
        border.color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
    }

    Process {
        id: poll
        command: ["sh", "-c", `
b=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -n1)
if [ -n "$b" ]; then
  echo "cap=$(cat $b/capacity 2>/dev/null)"; echo "stat=$(cat $b/status 2>/dev/null)"
  echo "now=$(cat $b/energy_now 2>/dev/null || cat $b/charge_now 2>/dev/null)"
  echo "full=$(cat $b/energy_full 2>/dev/null || cat $b/charge_full 2>/dev/null)"
  echo "pow=$(cat $b/power_now 2>/dev/null || cat $b/current_now 2>/dev/null)"
fi
echo "ac=$(cat /sys/class/power_supply/A*/online 2>/dev/null | head -n1)"
echo "profile=$(powerprofilesctl get 2>/dev/null)"
ps -eo pcpu=,comm= --sort=-pcpu 2>/dev/null | head -n 12 | sed 's/^ */hog=/'
`]
        stdout: StdioCollector {
            onStreamFinished: {
                const h = []
                for (const l of text.split("\n")) {
                    const i = l.indexOf("=")
                    if (i < 0) continue
                    const k = l.slice(0, i), v = l.slice(i + 1).trim()
                    if (k === "cap") pg.cap = v === "" ? -1 : parseInt(v)
                    else if (k === "stat") pg.stat = v
                    else if (k === "now") pg.eNow = parseFloat(v) || 0
                    else if (k === "full") pg.eFull = parseFloat(v) || 0
                    else if (k === "pow") pg.pow = Math.abs(parseFloat(v) || 0)
                    else if (k === "ac") pg.ac = v === "1"
                    else if (k === "profile") pg.profile = v
                    else if (k === "hog") {
                        const m = v.match(/^([\d.]+)\s+(.+)$/)
                        if (!m) continue
                        const cpu = parseFloat(m[1]), name = m[2].trim()
                        if (cpu < 8 || /^(ps|sh|bash|kworker|ksoftirqd|rcu_|migration|irq\/|quickshell|qs|\.quickshell)/.test(name)) continue
                        if (!h.some(x => x.name === name)) h.push({ name: name, cpu: cpu })
                    }
                }
                pg.hogs = h.slice(0, 3)
            }
        }
    }
    Timer { interval: 5000; repeat: true; triggeredOnStart: true; running: pg.active; onTriggered: if (!poll.running) poll.running = true }
    onActiveChanged: if (active) Phone.refresh()

    readonly property bool charging: stat === "Charging"
    readonly property string timeLeft: {
        if (pow <= 0) return ""
        const h = charging ? (eFull - eNow) / pow : stat === "Discharging" ? eNow / pow : -1
        if (!(h > 0) || h > 48) return ""
        const hh = Math.floor(h), mm = Math.round((h - hh) * 60)
        return hh + ":" + (mm < 10 ? "0" : "") + mm + (charging ? Tr.t(" until full") : Tr.t(" remaining"))
    }
    function prettyName(n) {
        const map = { firefox: "Firefox", "firefox-bin": "Firefox", chromium: "Chromium", chrome: "Chrome", code: "VS Code", electron: "Electron",
                      discord: "Discord", Discord: "Discord", spotify: "Spotify", steam: "Steam", java: "Minecraft", kitty: "Terminal",
                      soundcloud: "SoundCloud", "Web Content": "Firefox", "Isolated Web Co": "Firefox", Hyprland: "Hyprland" }
        return map[n] || (n.charAt(0).toUpperCase() + n.slice(1))
    }

    component Sep: Rectangle { width: parent ? parent.width : 0; height: 1; color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08) }
    component MenuRow: Item {
        id: mr
        property string text
        signal clicked()
        width: parent ? parent.width : 300
        height: 32
        Rectangle { anchors.fill: parent; radius: 10; color: mma.containsMouse ? Theme.glassHover : "transparent" }
        Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: mr.text; color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium }
        MouseArea { id: mma; anchors.fill: parent; hoverEnabled: true; onClicked: mr.clicked() }
    }
    component Head: Text {
        width: parent ? parent.width : 0
        topPadding: 8; bottomPadding: 3; leftPadding: 10
        color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
    }

    Column {
        id: col
        x: 10; y: 10
        width: parent.width - 20
        spacing: 2

        Item {
            width: parent.width; height: 40
            Item {
                id: backB
                anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 28
                opacity: bma.containsMouse ? 1 : 0.55
                Icon { anchors.centerIn: parent; name: "back"; size: 12; color: Theme.glassFg; reactive: false }
                MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; onClicked: pg.back() }
            }
            Text {
                anchors.left: backB.right; anchors.leftMargin: 2; anchors.verticalCenter: parent.verticalCenter
                text: Tr.t("Battery")
                color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                text: pg.cap >= 0 ? pg.cap + "%" : ""
                color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.DemiBold
            }
        }
        Column {
            width: parent.width
            leftPadding: 10; bottomPadding: 4
            Text {
                text: pg.cap < 0 ? Tr.t("No battery") : (pg.ac || pg.charging || pg.stat === "Full" || pg.stat === "Not charging" ? Tr.t("Power Source: Power Adapter") : Tr.t("Power Source: Battery"))
                color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tCallout
            }
            Text {
                visible: text !== ""
                text: pg.charging ? (pg.timeLeft !== "" ? pg.timeLeft : Tr.t("Charging")) : pg.stat === "Full" ? Tr.t("Fully Charged") : pg.timeLeft
                color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
            }
        }

        Item { width: 1; height: 2 }
        Sep { x: 10; width: parent.width - 20 }
        Head { text: Tr.t("Energy Mode") }
        Item {
            width: parent.width; height: 40
            Segmented {
                x: 10; anchors.verticalCenter: parent.verticalCenter
                model: [Tr.t("Low Power"), Tr.t("Automatic"), Tr.t("High Power")]
                currentIndex: pg.profile === "power-saver" ? 0 : pg.profile === "performance" ? 2 : 1
                onActivated: i => {
                    const p = ["power-saver", "balanced", "performance"][i]
                    pg.profile = p
                    Quickshell.execDetached(["powerprofilesctl", "set", p])
                }
            }
        }

        Sep { x: 10; width: parent.width - 20 }
        Head { text: Tr.t("Using Significant Energy") }
        Text {
            visible: pg.hogs.length === 0
            leftPadding: 10; bottomPadding: 6
            text: Tr.t("No Apps Using Significant Energy")
            color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
        }
        Repeater {
            model: pg.hogs
            delegate: Item {
                required property var modelData
                width: col.width; height: 30
                Rectangle {
                    x: 10; anchors.verticalCenter: parent.verticalCenter
                    width: 22; height: 22; radius: 6
                    color: Qt.hsla((modelData.name.charCodeAt(0) * 37 % 360) / 360, 0.45, Theme.glassDark ? 0.4 : 0.55, 1)
                    Text { anchors.centerIn: parent; text: modelData.name.charAt(0).toUpperCase(); color: "white"; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Bold }
                }
                Text { x: 42; anchors.verticalCenter: parent.verticalCenter; text: pg.prettyName(modelData.name); color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody }
                Text { anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; text: Math.round(modelData.cpu) + "% CPU"; color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead }
            }
        }

        Sep { visible: Phone.devices.some(d => d.reachable && d.charge >= 0); x: 10; width: parent.width - 20 }
        Head { visible: Phone.devices.some(d => d.reachable && d.charge >= 0); text: Tr.t("Devices") }
        Repeater {
            model: Phone.devices.filter(d => d.reachable && d.charge >= 0)
            delegate: Item {
                required property var modelData
                width: col.width; height: 30
                Icon { x: 13; anchors.verticalCenter: parent.verticalCenter; name: "phone"; size: 15; color: Theme.glassFg; reactive: false }
                Text { x: 42; anchors.verticalCenter: parent.verticalCenter; text: modelData.name; color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody }
                Text {
                    anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                    text: modelData.charge + "%" + (modelData.charging ? " ⚡" : "")
                    color: modelData.charge <= 15 && !modelData.charging ? Theme.danger : Theme.glassFg2
                    font.family: Theme.font; font.pixelSize: Theme.tCallout
                }
            }
        }

        Item { width: 1; height: 4 }
        Sep { x: 10; width: parent.width - 20 }
        Item { width: 1; height: 4 }
        MenuRow { text: Tr.t("Battery Settings…"); onClicked: pg.openSettings() }
    }
}
