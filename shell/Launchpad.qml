import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: lp
    property bool shown: false
    property string query: ""
    property var allApps: []
    property var results: []
    property int sel: 0
    property int page: 0

    property real viewW: 1920
    property real viewH: 1080

    readonly property string terminal: "kitty"
    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/lazure-settings"

    property bool panelMode: true
    property string cat: "all"
    property var usage: ({})
    property var chips: [{ k: "all", t: Tr.t("All") }]

    readonly property real panelW: Math.min(viewW - 80, Math.max(640, viewW * 0.46))
    readonly property real panelH: Math.min(viewH - 80, Math.max(480, viewH * 0.68))
    readonly property real panelX: (viewW - panelW) / 2
    readonly property real panelY: (viewH - panelH) / 2 - 20
    readonly property real headH: 64
    readonly property real chipH: 44
    readonly property var featured: {
        const out = []
        const ids = Object.keys(usage).filter(k => usage[k] > 0).sort((a, b) => usage[b] - usage[a])
        for (const id of ids) {
            const e = allApps.find(x => x.id === id)
            if (e) out.push(e)
            if (out.length >= 5) break
        }
        return out
    }
    readonly property bool showFeat: panelMode && query === "" && cat === "all" && featured.length > 0
    readonly property real featH: showFeat ? 124 : 0

    readonly property real gridW: panelMode ? panelW - 48 : Math.min(viewW - 160, 1500)
    readonly property real gridH: panelMode ? Math.max(200, panelH - headH - chipH - featH - 54) : Math.max(300, viewH - 300)
    readonly property int cols: panelMode ? 5 : Math.max(3, Math.min(8, Math.floor(gridW / 170)))
    readonly property int rows: panelMode ? Math.max(2, Math.min(4, Math.floor(gridH / 124))) : Math.max(2, Math.min(5, Math.floor(gridH / 160)))
    readonly property int perPage: cols * rows
    readonly property real cellW: gridW / cols
    readonly property real cellH: gridH / rows
    readonly property int pageCount: Math.max(1, Math.ceil(results.length / perPage))

    IpcHandler {
        target: "launchpad"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { lp.shown = !lp.shown }
        function open(): void { lp.shown = true }
        function close(): void { lp.shown = false }
        function style(s: string): void { lp.setStyle(s !== "full") }
    }
    function setStyle(panel) {
        panelMode = panel
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf %s "$2" > "$1"', "_", stateDir + "/launchpad-style", panel ? "panel" : "full"])
    }
    FileView {
        path: lp.stateDir + "/launchpad-style"
        printErrors: false
        onLoaded: lp.panelMode = text().trim() !== "full"
    }
    FileView {
        id: usageFile
        path: lp.stateDir + "/launchpad-usage.json"
        printErrors: false
        onLoaded: { try { lp.usage = JSON.parse(text()) } catch (e) { lp.usage = {} } }
    }

    onShownChanged: {
        Trackpad.launchpadOpen = shown
        if (shown) {
            input.text = ""
            cat = "all"
            usageFile.reload()
            loadApps()
            query = ""
            rebuild()
            sel = 0
            page = 0
            focusTimer.restart()
        }
    }
    onPerPageChanged: clampPage()
    Timer { id: focusTimer; interval: 40; onTriggered: input.forceActiveFocus() }

    function norm(s) { return (s || "").toString().toLowerCase() }

    function subseq(n, q) {
        let i = 0
        for (let j = 0; j < n.length && i < q.length; j++) if (n[j] === q[i]) i++
        return i === q.length
    }

    function score(e, q) {
        const n = norm(e.name)
        if (n === q) return 100
        if (n.startsWith(q)) return 90
        if (n.split(/[\s\-_.]+/).some(w => w.startsWith(q))) return 75
        if (n.includes(q)) return 60
        if (norm(e.genericName).includes(q)) return 40
        let kw = ""
        try { kw = norm(Array.from(e.keywords).join(" ")) } catch (err) {}
        if (kw.includes(q)) return 30
        if (norm(e.comment).includes(q)) return 20
        if (q.length >= 3 && subseq(n, q)) return 10
        return 0
    }

    readonly property var groups: ({
        prod:   ["Office", "Finance", "ProjectManagement", "Calendar", "WordProcessor", "Spreadsheet", "Presentation", "Dictionary", "ContactManagement"],
        util:   ["Utility", "System", Tr.t("Settings"), "Monitor", "FileManager", "TerminalEmulator", "Archiving", "Accessibility", "PackageManager", "Security"],
        social: ["InstantMessaging", "Chat", "Email", "IRCClient", "VideoConference", "Telephony", "Network"],
        web:    ["WebBrowser", "FileTransfer"],
        ent:    ["AudioVideo", "Audio", "Video", "Player", Tr.t("Music"), "TV", "Game"],
        create: ["Graphics", "Photography", "2DGraphics", "3DGraphics", "VectorGraphics", "RasterGraphics", "AudioVideoEditing", "Recorder"],
        dev:    ["Development", "IDE", "Debugger", "Building", "TextEditor"]
    })
    readonly property var groupNames: ({ prod: Tr.t("Productivity"), util: Tr.t("Utilities"), social: Tr.t("Social"), web: Tr.t("Internet"), ent: Tr.t("Entertainment"), create: Tr.t("Creativity"), dev: Tr.t("Developer") })

    function catsOf(e) {
        let c = []
        try { c = Array.from(e.categories) } catch (err) { return [] }
        const out = []
        for (const g in groups) if (c.some(x => groups[g].indexOf(x) >= 0)) out.push(g)
        return out
    }

    function loadApps() {
        const out = []
        const seen = {}
        for (const e of DesktopEntries.applications.values) {
            if (e.noDisplay) continue
            const key = norm(e.name)
            if (seen[key]) continue
            seen[key] = true
            out.push(e)
        }
        out.sort((a, b) => a.name.localeCompare(b.name))
        allApps = out
        const count = {}
        for (const e of out) for (const g of catsOf(e)) count[g] = (count[g] || 0) + 1
        const ch = [{ k: "all", t: Tr.t("All") }]
        for (const g of ["prod", "util", "social", "web", "ent", "create", "dev"]) if (count[g]) ch.push({ k: g, t: groupNames[g] })
        chips = ch
    }

    function rebuild() {
        const q = query.trim().toLowerCase()
        const pool = cat === "all" ? allApps : allApps.filter(e => catsOf(e).indexOf(cat) >= 0)
        if (q === "") { results = pool; return }
        const scored = []
        for (const e of pool) {
            const s = score(e, q)
            if (s > 0) scored.push({ e: e, s: s })
        }
        scored.sort((a, b) => b.s - a.s || a.e.name.localeCompare(b.e.name))
        results = scored.map(x => x.e)
    }

    function iconSrc(name) {
        return Theme.appIcon(name)
    }

    function launch(e) {
        if (!e) return
        shown = false
        if (e.id) {
            const u = Object.assign({}, usage)
            u[e.id] = (u[e.id] || 0) + 1
            usage = u
            Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf %s "$2" > "$1"', "_", stateDir + "/launchpad-usage.json", JSON.stringify(u)])
        }
        if (e.runInTerminal) Quickshell.execDetached([terminal, "-e"].concat(Array.from(e.command)))
        else e.execute()
    }

    function clampPage() { page = Math.max(0, Math.min(pageCount - 1, page)) }

    function goPage(p) {
        page = Math.max(0, Math.min(pageCount - 1, p))
        if (Math.floor(sel / perPage) !== page)
            sel = Math.min(results.length - 1, page * perPage)
        if (sel < 0) sel = 0
    }

    function moveSel(d) {
        if (results.length === 0) return
        sel = Math.max(0, Math.min(results.length - 1, sel + d))
        page = Math.floor(sel / perPage)
    }

    function moveRow(dir) {
        const t = sel + dir * cols
        if (t >= 0 && t < results.length) { sel = t; page = Math.floor(sel / perPage) }
    }

    PanelWindow {
        id: win
        visible: lp.shown || root.opacity > 0.01
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-launchpad"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: lp.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Binding { target: lp; property: "viewW"; value: win.width }
        Binding { target: lp; property: "viewH"; value: win.height }

        Item {
            id: root
            anchors.fill: parent
            opacity: lp.shown ? 1 : 0
            scale: lp.shown ? 1 : 1.06
            transformOrigin: Item.Center
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

            Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, lp.panelMode ? 0.18 : 0.30) }

            MouseArea { anchors.fill: parent; onClicked: lp.shown = false }

            Glass {
                id: panel
                visible: lp.panelMode
                x: lp.panelX; y: lp.panelY
                width: lp.panelW; height: lp.panelH
                radius: 34
                MouseArea { anchors.fill: parent }
            }

            Glass {
                id: bar
                visible: !lp.panelMode
                width: 300; height: 38; radius: 19
                x: (parent.width - width) / 2
                y: 56
                MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }
            }

            Item {
                id: head
                visible: lp.panelMode
                x: lp.panelX + 24; y: lp.panelY + 14
                width: lp.panelW - 48; height: 40
                Icon { id: hico; anchors.verticalCenter: parent.verticalCenter; name: "dock"; size: 20; color: Theme.fg2 }
                Rectangle {
                    id: more
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    width: 34; height: 34; radius: 17
                    color: moreMa.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.12)
                    Text { anchors.centerIn: parent; text: "⋯"; color: Theme.fg; font.family: Theme.font; font.pixelSize: 18 }
                    MouseArea { id: moreMa; anchors.fill: parent; hoverEnabled: true; onClicked: moreMenu.opened = !moreMenu.opened }
                }
            }

            Glass {
                id: moreMenu
                property bool opened: false
                visible: lp.panelMode && opened
                x: lp.panelX + lp.panelW - 24 - width; y: lp.panelY + 54
                width: 190; height: 44; radius: 16
                z: 5
                Text { anchors.centerIn: parent; text: "Full Screen Style"; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody }
                MouseArea { anchors.fill: parent; onClicked: { moreMenu.opened = false; lp.setStyle(false) } }
            }

            Text {
                visible: input.text === ""
                x: input.x; y: input.y + (input.height - height) / 2
                text: lp.panelMode ? Tr.t("Applications") : Tr.t("Search")
                color: Theme.fg2
                font.family: Theme.font; font.pixelSize: lp.panelMode ? 22 : 15
            }
            Icon {
                id: mag
                visible: !lp.panelMode
                x: bar.x + 14; y: bar.y + (bar.height - height) / 2
                name: "search"; size: 16; color: Theme.fg2
            }
            TextInput {
                id: input
                x: lp.panelMode ? lp.panelX + 24 + 34 : bar.x + 40
                y: lp.panelMode ? lp.panelY + 14 : bar.y + 5
                width: lp.panelMode ? lp.panelW - 48 - 34 - 44 : bar.width - 54
                height: lp.panelMode ? 40 : 28
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.fg
                selectionColor: Theme.highlight
                selectedTextColor: "white"
                font.family: Theme.font; font.pixelSize: lp.panelMode ? 22 : 15
                clip: true
                focus: true

                onTextChanged: {
                    lp.query = text
                    lp.rebuild()
                    lp.sel = 0
                    lp.page = 0
                }

                Keys.onPressed: event => {
                    const k = event.key
                    if (k === Qt.Key_Escape) { lp.shown = false; event.accepted = true }
                    else if (k === Qt.Key_Right || k === Qt.Key_Tab) { lp.moveSel(1); event.accepted = true }
                    else if (k === Qt.Key_Left || k === Qt.Key_Backtab) { lp.moveSel(-1); event.accepted = true }
                    else if (k === Qt.Key_Down) { lp.moveRow(1); event.accepted = true }
                    else if (k === Qt.Key_Up) { lp.moveRow(-1); event.accepted = true }
                    else if (k === Qt.Key_PageDown) { lp.goPage(lp.page + 1); event.accepted = true }
                    else if (k === Qt.Key_PageUp) { lp.goPage(lp.page - 1); event.accepted = true }
                    else if (k === Qt.Key_Return || k === Qt.Key_Enter) { lp.launch(lp.results[lp.sel]); event.accepted = true }
                }
            }

            Flickable {
                id: chipFlick
                visible: lp.panelMode
                x: lp.panelX + 24; y: lp.panelY + lp.headH
                width: lp.panelW - 48; height: 34
                contentWidth: chipRow.width
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Row {
                    id: chipRow
                    spacing: 8
                    Repeater {
                        model: lp.chips
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool on: lp.cat === modelData.k
                            height: 34; radius: 17
                            width: ct.implicitWidth + 28
                            color: on ? Qt.rgba(1, 1, 1, 0.30) : (cma.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.09))
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Text {
                                id: ct
                                anchors.centerIn: parent
                                text: parent.modelData.t
                                color: parent.on ? Theme.fg : Theme.fg2
                                font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                            }
                            MouseArea {
                                id: cma
                                anchors.fill: parent; hoverEnabled: true
                                onClicked: { lp.cat = parent.modelData.k; lp.rebuild(); lp.sel = 0; lp.page = 0 }
                            }
                        }
                    }
                }
            }

            Item {
                id: featRow
                visible: lp.showFeat
                x: lp.panelX + 24; y: lp.panelY + lp.headH + lp.chipH
                width: lp.gridW; height: lp.featH - 8
                Repeater {
                    model: lp.featured
                    delegate: Item {
                        id: fcell
                        required property var modelData
                        required property int index
                        readonly property real cw: lp.gridW / 5
                        x: index * cw; width: cw; height: parent.height
                        Rectangle {
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 12, 112); height: parent.height - 6
                            radius: 20
                            color: Qt.rgba(1, 1, 1, 0.16)
                            opacity: fma.containsMouse ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 120 } }
                        }
                        Column {
                            anchors.centerIn: parent
                            spacing: 8
                            scale: fma.pressed ? 0.92 : 1
                            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                            Image {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 64; height: 64
                                source: lp.iconSrc(fcell.modelData.icon)
                                sourceSize: Qt.size(128, 128)
                                fillMode: Image.PreserveAspectFit
                                smooth: true; mipmap: true; asynchronous: true
                                layer.enabled: Theme.iconTinted
                                layer.smooth: true
                                layer.effect: IconTint {}
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: fcell.cw - 16
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: fcell.modelData.name
                                color: Theme.fg
                                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                            }
                        }
                        MouseArea { id: fma; anchors.fill: parent; hoverEnabled: true; onClicked: lp.launch(fcell.modelData) }
                    }
                }
            }
            Rectangle {
                visible: lp.showFeat
                x: lp.panelX + 24; y: lp.panelY + lp.headH + lp.chipH + lp.featH - 6
                width: lp.gridW; height: 1
                color: Qt.rgba(1, 1, 1, 0.16)
            }

            Item {
                id: pager
                width: lp.gridW; height: lp.gridH
                x: (parent.width - width) / 2
                y: lp.panelMode ? lp.panelY + lp.headH + lp.chipH + lp.featH : 130
                clip: true

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    onWheel: wheel => {
                        if (wheelLock.running) return
                        const d = Math.abs(wheel.angleDelta.x) > Math.abs(wheel.angleDelta.y)
                            ? wheel.angleDelta.x : wheel.angleDelta.y
                        if (Math.abs(d) < 20) return
                        lp.goPage(lp.page + (d < 0 ? 1 : -1))
                        wheelLock.restart()
                    }
                    Timer { id: wheelLock; interval: 350 }
                }

                Row {
                    id: strip
                    x: -lp.page * pager.width
                    Behavior on x { NumberAnimation { duration: Theme.dur(320); easing.type: Easing.OutCubic } }

                    Repeater {
                        model: lp.pageCount

                        Item {
                            id: pg
                            required property int index
                            width: pager.width; height: pager.height

                            Repeater {
                                model: lp.results.slice(pg.index * lp.perPage, (pg.index + 1) * lp.perPage)

                                Item {
                                    id: cell
                                    required property var modelData
                                    required property int index
                                    readonly property int gi: pg.index * lp.perPage + index
                                    readonly property bool cur: lp.sel === gi
                                    readonly property real isz: lp.panelMode ? Math.min(lp.cellW * 0.5, lp.cellH * 0.52, 72)
                                                                             : Math.min(lp.cellW * 0.52, lp.cellH * 0.50, 96)

                                    x: (index % lp.cols) * lp.cellW
                                    y: Math.floor(index / lp.cols) * lp.cellH
                                    width: lp.cellW; height: lp.cellH

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: Math.min(parent.width - 12, cell.isz + 48)
                                        height: parent.height - 10
                                        radius: lp.panelMode ? 20 : 22
                                        color: Qt.rgba(1, 1, 1, 0.16)
                                        opacity: cell.cur ? 1 : 0
                                        Behavior on opacity { NumberAnimation { duration: 120 } }
                                    }

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: lp.panelMode ? 8 : 10
                                        scale: ma.pressed ? 0.9 : 1
                                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                                        Image {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: cell.isz; height: cell.isz
                                            source: lp.iconSrc(cell.modelData.icon)
                                            sourceSize: Qt.size(192, 192)
                                            fillMode: Image.PreserveAspectFit
                                            smooth: true; mipmap: true
                                            asynchronous: true
                                            layer.enabled: Theme.iconTinted
                                            layer.smooth: true
                                            layer.effect: IconTint {}
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: Math.min(lp.cellW - 16, cell.isz + 44)
                                            horizontalAlignment: Text.AlignHCenter
                                            elide: Text.ElideRight
                                            text: cell.modelData.name
                                            color: lp.panelMode ? Theme.fg : "white"
                                            font.family: Theme.font; font.pixelSize: lp.panelMode ? 12 : 13; font.weight: Font.Medium
                                            style: lp.panelMode ? Text.Normal : Text.Raised
                                            styleColor: Qt.rgba(0, 0, 0, 0.45)
                                        }
                                    }

                                    MouseArea {
                                        id: ma
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onPositionChanged: lp.sel = cell.gi
                                        onClicked: lp.launch(cell.modelData)
                                    }
                                }
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: lp.results.length === 0
                    text: Tr.t("No Results")
                    color: lp.panelMode ? Theme.fg2 : Qt.rgba(1, 1, 1, 0.7)
                    font.family: Theme.font; font.pixelSize: Theme.tTitle1
                }
            }

            Row {
                visible: lp.pageCount > 1
                spacing: 12
                anchors.horizontalCenter: parent.horizontalCenter
                y: lp.panelMode ? lp.panelY + lp.panelH - 26 : pager.y + pager.height + 22

                Repeater {
                    model: lp.pageCount
                    Rectangle {
                        required property int index
                        width: 8; height: 8; radius: 4
                        color: index === lp.page ? (lp.panelMode ? Theme.fg : "white") : (lp.panelMode ? Theme.off : Qt.rgba(1, 1, 1, 0.35))
                        Behavior on color { ColorAnimation { duration: 120 } }
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            onClicked: lp.goPage(index)
                        }
                    }
                }
            }
        }
    }
}
