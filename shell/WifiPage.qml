import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: pg
    property real radius: 24
    Rectangle {
        anchors.fill: parent
        radius: pg.radius
        color: Theme.glassDark ? Qt.rgba(0.17, 0.17, 0.18, 0.58) : Qt.rgba(0.96, 0.96, 0.97, 0.66)
        border.width: 1
        border.color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
    }
    property bool active: false
    property bool prefetch: false
    property bool powered: true
    signal back
    signal togglePower
    signal openSettings
    signal networkChanged

    property var rows: []
    property bool loaded: false
    property string connecting: ""
    property string failed: ""
    property string pwFor: ""

    height: col.implicitHeight + 20

    onPwForChanged: if (pwFor === "") soon.restart()
    onPrefetchChanged: if (prefetch && !loaded && powered) { if (!scan.running) scan.running = true; if (!ethP.running) ethP.running = true }
    onPoweredChanged: if (!powered) { rows = []; loaded = false; pwFor = "" }

    function unesc(s) { return s.replace(/\\(.)/g, "$1") }

    function parse(text) {
        const known = {}
        const found = {}
        let mode = ""
        for (const line of text.split("\n")) {
            if (line === "##known") { mode = "k"; continue }
            if (line === "##list") { mode = "l"; continue }
            if (line === "") continue
            if (mode === "k") {
                const i = line.lastIndexOf(":")
                if (i < 0) continue
                const type = line.slice(i + 1)
                if (type === "802-11-wireless" || type === "wifi")
                    known[unesc(line.slice(0, i))] = true
            } else if (mode === "l") {
                const m = line.match(/^([^:]*):(\d*):([^:]*):(.*)$/)
                if (!m) continue
                const ssid = unesc(m[4])
                if (ssid === "") continue
                const sig = parseInt(m[2]) || 0
                const inUse = m[1] === "*"
                const e = found[ssid]
                if (!e) found[ssid] = { ssid: ssid, signal: sig, security: m[3], inUse: inUse }
                else {
                    if (sig > e.signal) e.signal = sig
                    if (inUse) e.inUse = true
                }
            }
        }
        const nets = Object.keys(found).map(k => {
            const n = found[k]
            n.known = known[k] === true
            return n
        })
        nets.sort((a, b) => (b.inUse - a.inUse) || (b.signal - a.signal))

        const isHot = n => /iphone|ipad|android|galaxy|pixel|redmi|xiaomi|oneplus|huawei|hotspot|mobil/i.test(n.ssid)
        const hot = nets.filter(n => isHot(n) && !n.inUse)
        const mine = nets.filter(n => (n.inUse || n.known) && !(isHot(n) && !n.inUse))
        const other = nets.filter(n => !n.inUse && !n.known && !isHot(n))
        const out = []
        if (hot.length > 0) {
            out.push({ kind: "header", text: Tr.t("Personal Hotspots") })
            for (const n of hot) { n.kind = "net"; n.hot = true; out.push(n) }
        }
        if (mine.length > 0) {
            out.push({ kind: "header", text: mine.length === 1 ? Tr.t("Known Network") : Tr.t("Known Networks") })
            for (const n of mine) { n.kind = "net"; out.push(n) }
        }
        if (other.length > 0) {
            out.push({ kind: "others", n: other.length })
            for (const n of other) { n.kind = "net"; n.other = true; out.push(n) }
        }
        loaded = true
        if (pwFor !== "") return
        if (JSON.stringify(out) === JSON.stringify(rows)) return
        rows = out
    }

    function bars(sig) { return sig <= 25 ? 1 : sig <= 50 ? 2 : sig <= 75 ? 3 : 4 }
    function secure(n) { return n.security !== "" && n.security !== "--" }

    function join(ssid, pw, known) {
        if (conn.running) return
        failed = ""
        connecting = ssid
        conn.target = ssid
        if (pw !== "")
            conn.command = ["sh", "-c",
                'nmcli -w 25 device wifi connect "$1" password "$2" || { nmcli connection delete id "$1" >/dev/null 2>&1; exit 1; }',
                "_", ssid, pw]
        else if (known)
            conn.command = ["nmcli", "-w", "25", "connection", "up", "id", ssid]
        else
            conn.command = ["sh", "-c",
                'nmcli -w 25 device wifi connect "$1" || { nmcli connection delete id "$1" >/dev/null 2>&1; exit 1; }',
                "_", ssid]
        conn.running = true
    }

    function activate(n) {
        if (connecting !== "") return
        if (n.inUse) {
            Quickshell.execDetached(["nmcli", "connection", "down", "id", n.ssid])
            soon.restart(); networkChanged()
        } else if (n.known) {
            join(n.ssid, "", true)
        } else if (!secure(n)) {
            join(n.ssid, "", false)
        } else if (n.security.indexOf("802.1X") >= 0) {
            Quickshell.execDetached(["nm-connection-editor"])
            back()
        } else {
            failed = ""
            pwFor = n.ssid
        }
    }

    function submit(pw) {
        if (pw.length < 8) return
        const s = pwFor
        pwFor = ""
        join(s, pw, false)
    }

    function forget(n) {
        if (!n.known) return
        Quickshell.execDetached(["nmcli", "connection", "delete", "id", n.ssid])
        soon.restart(); networkChanged()
    }

    Process {
        id: scan
        command: ["sh", "-c", `
echo '##known'
nmcli -t -f NAME,TYPE connection show 2>/dev/null
echo '##list'
nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID device wifi list --rescan no 2>/dev/null
`]
        stdout: StdioCollector { onStreamFinished: pg.parse(text) }
    }
    Process { id: rescan; command: ["nmcli", "device", "wifi", "rescan"] }

    property var eth: []
    Process {
        id: ethP
        command: ["sh", "-c", 'nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device 2>/dev/null | while IFS=: read -r d t s c; do ' +
                  '[ "$t" = ethernet ] || continue; ip=$(nmcli -g IP4.ADDRESS device show "$d" 2>/dev/null | head -n1 | cut -d/ -f1); ' +
                  'printf "%s\\t%s\\t%s\\t%s\\n" "$d" "$c" "$s" "$ip"; done']
        stdout: StdioCollector {
            onStreamFinished: {
                const out = []
                for (const l of text.split("\n")) {
                    const a = l.split("\t")
                    if (a.length < 4 || a[0] === "") continue
                    out.push({ dev: a[0], name: a[1], state: a[2], ip: a[3] })
                }
                if (JSON.stringify(out) !== JSON.stringify(pg.eth)) pg.eth = out
            }
        }
    }
    Timer {
        interval: 3000; repeat: true
        running: pg.active
        triggeredOnStart: true
        onTriggered: if (!ethP.running) ethP.running = true
    }
    readonly property var ethShown: eth.filter(e => e.state.indexOf("connected") === 0 || e.state.indexOf("connecting") === 0 || e.state === "disconnected")
    Process {
        id: conn
        property string target: ""
        onExited: (code, status) => {
            pg.connecting = ""
            pg.failed = code === 0 ? "" : conn.target
            soon.restart()
            pg.networkChanged()
        }
    }

    Timer {
        interval: 3000; repeat: true
        running: pg.active && pg.powered && pg.pwFor === ""
        triggeredOnStart: true
        onTriggered: if (!scan.running) scan.running = true
    }
    Timer {
        interval: 12000; repeat: true
        running: pg.active && pg.powered && pg.pwFor === ""
        triggeredOnStart: true
        onTriggered: if (!rescan.running) rescan.running = true
    }
    Timer {
        id: soon
        interval: 700
        onTriggered: if (!scan.running) scan.running = true
    }

    property bool othersOpen: false
    onActiveChanged: if (!active) { pwFor = ""; failed = ""; othersOpen = false }

    component Bars: Row {
        id: br
        property int level: 4
        property color col: Theme.glassFg
        spacing: 1.5
        height: 10
        Repeater {
            model: 4
            delegate: Rectangle {
                required property int index
                anchors.bottom: parent.bottom
                width: 2.6; height: 3 + index * 2.3; radius: 1
                color: br.col
                opacity: index < br.level ? 0.95 : 0.28
            }
        }
    }
    component Sep: Rectangle { width: parent ? parent.width : 0; height: 1; color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08) }

    component NetRow: Item {
        id: nr
        property var n: ({})
        width: parent ? parent.width : 300
        height: 36
        readonly property bool on: n.inUse === true
        readonly property bool busy: pg.connecting === n.ssid
        readonly property bool bad: pg.failed === n.ssid
        Rectangle { anchors.fill: parent; radius: 10; color: nma.containsMouse ? Theme.glassHover : "transparent" }
        Rectangle {
            id: dot
            x: 6; anchors.verticalCenter: parent.verticalCenter
            width: 26; height: 26; radius: 13
            color: nr.on ? Theme.accent : (Theme.glassDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08))
            Icon {
                anchors.centerIn: parent
                name: nr.n.hot ? "hotspot" : "wifi"; size: 13; reactive: false
                color: nr.on ? "white" : Theme.glassFg
                visible: !nr.busy
            }
            RotationAnimator on rotation { running: nr.busy; from: 0; to: 360; duration: Theme.dur(900); loops: Animation.Infinite }
            Rectangle { visible: nr.busy; anchors.centerIn: parent; width: 12; height: 12; radius: 6; color: "transparent"; border.width: 2; border.color: Theme.glassFg2 }
        }
        Column {
            anchors.left: dot.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 70
            Text {
                width: parent.width; elide: Text.ElideRight
                text: nr.n.ssid || ""
                color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
            }
            Text {
                visible: text !== ""
                text: nr.busy ? Tr.t("Connecting…") : nr.bad ? Tr.t("Couldn’t connect") : ""
                color: nr.bad ? Theme.danger : Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
            }
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Bars { anchors.verticalCenter: parent.verticalCenter; level: pg.bars(nr.n.signal || 0); col: Theme.glassFg; visible: !nr.on || nr.n.hot === true }
            Icon { anchors.verticalCenter: parent.verticalCenter; visible: pg.secure(nr.n); name: "lock"; size: 11; color: Theme.glassFg2; reactive: false }
        }
        MouseArea {
            id: nma
            anchors.fill: parent; hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: m => { if (m.button === Qt.RightButton) pg.forget(nr.n); else pg.activate(nr.n) }
        }
    }

    component MenuRow: Item {
        id: mr
        property string text
        property string trailing: ""
        property real turn: 0
        signal clicked()
        width: parent ? parent.width : 300
        height: 32
        Rectangle { anchors.fill: parent; radius: 10; color: mma.containsMouse ? Theme.glassHover : "transparent" }
        Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: mr.text; color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium }
        Icon {
            visible: mr.trailing !== ""
            anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
            name: mr.trailing; size: 11; color: Theme.glassFg2; reactive: false
            rotation: mr.turn
            Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }
        MouseArea { id: mma; anchors.fill: parent; hoverEnabled: true; onClicked: mr.clicked() }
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
                x: 0; anchors.verticalCenter: parent.verticalCenter
                width: 22; height: 28
                opacity: bma.containsMouse ? 1 : 0.55
                Icon { anchors.centerIn: parent; name: "back"; size: 12; color: Theme.glassFg; reactive: false }
                MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; onClicked: pg.back() }
            }
            Text {
                anchors.left: backB.right; anchors.leftMargin: 2; anchors.verticalCenter: parent.verticalCenter
                text: "Wi-Fi"
                color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
            }
            Toggle {
                anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                scale: 0.82; transformOrigin: Item.Right
                onColor: Theme.accent
                checked: pg.powered
                onToggled: pg.togglePower()
            }
        }

        Item {
            visible: !pg.powered || pg.rows.length === 0
            width: parent.width; height: 44
            Text {
                x: 10; anchors.verticalCenter: parent.verticalCenter
                text: !pg.powered ? Tr.t("Wi-Fi is turned off") : pg.loaded ? Tr.t("No networks found") : Tr.t("Searching…")
                color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
            }
        }

        Flickable {
            visible: pg.ethShown.length > 0 || (pg.powered && pg.rows.length > 0)
            width: parent.width
            height: Math.min(list.implicitHeight, 380)
            contentHeight: list.implicitHeight
            clip: true
            boundsBehavior: Theme.bounce
            interactive: contentHeight > height

            Column {
                id: list
                width: parent.width

                Column {
                    visible: pg.ethShown.length > 0
                    width: parent.width
                    Item { width: 1; height: 4 }
                    Sep { x: 10; width: parent.width - 20 }
                    Text {
                        width: parent.width
                        topPadding: 8; bottomPadding: 3; leftPadding: 10
                        text: Tr.t("Ethernet")
                        color: Theme.glassFg2
                        font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                    }
                    Repeater {
                        model: pg.ethShown
                        delegate: Item {
                            id: er
                            required property var modelData
                            readonly property bool on: modelData.state === "connected"
                            width: list.width; height: 40
                            Rectangle { anchors.fill: parent; radius: 10; color: ema.containsMouse ? Theme.glassHover : "transparent" }
                            Rectangle {
                                id: edot
                                x: 6; anchors.verticalCenter: parent.verticalCenter
                                width: 26; height: 26; radius: 13
                                color: er.on ? Theme.accent : (Theme.glassDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08))
                                Icon { anchors.centerIn: parent; name: "ethernet"; size: 13; color: er.on ? "white" : Theme.glassFg; reactive: false }
                            }
                            Column {
                                anchors.left: edot.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - x - 20
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    text: er.modelData.name !== "" && er.modelData.name !== "--" ? er.modelData.name : Tr.t("Ethernet")
                                    color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                                }
                                Text {
                                    text: er.on ? Tr.t("Connected") + (er.modelData.ip !== "" ? " · " + er.modelData.ip : "")
                                        : er.modelData.state.indexOf("connecting") === 0 ? Tr.t("Connecting…") : Tr.t("Not Connected")
                                    color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                                }
                            }
                            MouseArea {
                                id: ema; anchors.fill: parent; hoverEnabled: true
                                onClicked: Quickshell.execDetached(["nmcli", "device", er.on ? "disconnect" : "connect", er.modelData.dev])
                            }
                        }
                    }
                }

                Repeater {
                    model: pg.rows
                    delegate: Column {
                        id: d
                        required property var modelData
                        required property int index
                        width: list.width
                        readonly property bool shownRow: d.modelData.kind !== "net" || !d.modelData.other || pg.othersOpen

                        Column {
                            visible: d.modelData.kind === "header"
                            width: parent.width
                            Item { width: 1; height: 4 }
                            Sep { x: 10; width: parent.width - 20 }
                            Text {
                                width: parent.width
                                topPadding: 8; bottomPadding: 3; leftPadding: 10
                                text: d.modelData.text || ""
                                color: Theme.glassFg2
                                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                            }
                        }
                        Column {
                            visible: d.modelData.kind === "others"
                            width: parent.width
                            Item { width: 1; height: 4 }
                            Sep { x: 10; width: parent.width - 20 }
                            Item { width: 1; height: 4 }
                            MenuRow {
                                text: Tr.t("Other Networks")
                                trailing: "chevron"
                                turn: pg.othersOpen ? 90 : 0
                                onClicked: pg.othersOpen = !pg.othersOpen
                            }
                        }
                        NetRow {
                            visible: d.modelData.kind === "net" && d.shownRow
                            n: d.modelData
                        }

                        Item {
                            id: pwRow
                            visible: d.modelData.kind === "net" && pg.pwFor === d.modelData.ssid
                            width: parent.width; height: 46

                            onVisibleChanged: if (visible) { pwIn.text = ""; pwIn.forceActiveFocus() }

                            Rectangle {
                                x: 6; width: parent.width - 12; height: 32
                                anchors.verticalCenter: parent.verticalCenter
                                radius: 16
                                color: Theme.glassOff
                                border.width: 1; border.color: Theme.stroke

                                Text {
                                    anchors.left: parent.left; anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: pwIn.text === ""
                                    text: Tr.t("Password"); color: Theme.glassFg2
                                    font.family: Theme.font; font.pixelSize: Theme.tCallout
                                }
                                TextInput {
                                    id: pwIn
                                    anchors.left: parent.left; anchors.leftMargin: 14
                                    anchors.right: joinBtn.left; anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    echoMode: TextInput.Password
                                    color: Theme.glassFg
                                    selectionColor: Theme.highlight
                                    selectedTextColor: "white"
                                    font.family: Theme.font; font.pixelSize: Theme.tCallout
                                    clip: true
                                    onAccepted: pg.submit(text)
                                    Keys.onEscapePressed: event => { pg.pwFor = ""; event.accepted = true }
                                }
                                Rectangle {
                                    id: joinBtn
                                    anchors.right: parent.right; anchors.rightMargin: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 56; height: 24; radius: 12
                                    color: pwIn.text.length >= 8 ? Theme.accent : Theme.glassOff
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    Text {
                                        anchors.centerIn: parent
                                        text: Tr.t("Join")
                                        color: pwIn.text.length >= 8 ? "white" : Theme.glassFg2
                                        font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold
                                    }
                                    MouseArea { anchors.fill: parent; onClicked: pg.submit(pwIn.text) }
                                }
                            }
                        }
                    }
                }
            }
        }

        Item { width: 1; height: 4 }
        Sep { x: 10; width: parent.width - 20 }
        Item { width: 1; height: 4 }
        MenuRow { text: Tr.t("Wi-Fi Settings…"); onClicked: pg.openSettings() }
    }
}
