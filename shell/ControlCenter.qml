import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris

Scope {
    id: root
    property bool shown: false
    property string page: "main"
    property var st: ({})
    property real brightness: 0.5
    property double closedAt: 0

    readonly property var player: Mpris.players.values.length > 0 ? Mpris.players.values[0] : null
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: sink ? sink.audio : null
    PwObjectTracker { objects: root.sink ? [root.sink] : [] }

    function flag(k) { return st[k] === "yes" }
    function run(cmd) {
        if (/^lazure-ipc [A-Za-z0-9 _.-]+$/.test(cmd)) LocalIpc.run(cmd.split(" ").slice(1))
        else Quickshell.execDetached(["sh", "-c", cmd])
        repoll.restart()
    }
    function setFlag(k, v) { const o = Object.assign({}, st); o[k] = v ? "yes" : "no"; st = o }
    property string subPage: ""
    property rect morphRect: Qt.rect(0, 0, panelW, rowH)
    property bool morphAnim: false
    property real morph: 0
    Behavior on morph {
        enabled: root.morphAnim
        NumberAnimation { duration: root.page !== "main" ? 300 : 240; easing.type: root.page !== "main" ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 0.6 }
    }
    onPageChanged: {
        morphAnim = shown && panel.intro > 0.9
        if (page !== "main") { morphRect = pageOrigin(page); subPage = page }
        morph = page !== "main" ? 1 : 0
        if (morphAnim) { morphing = true; morphT.restart() } else morphing = false
        pagesBox.phFix = Math.max(1, pageH(subPage))
    }
    property bool morphing: false
    Timer { id: morphT; interval: 420; onTriggered: root.morphing = false }
    function pageOn(p) { return shown && (page === p || (subPage === p && morph > 0.01)) }
    function pageH(p) {
        return p === "wifi" ? wifiPage.height : p === "bt" ? btPage.height : p === "mixer" ? mixerPage.height
             : p === "rec" ? recPage.height : p === "battery" ? batPage.height : p === "sound" ? soundPage.height
             : p === "focus" ? focusPage.height : p === "phone" ? phonePage.height : 0
    }
    function pageOrigin(p) {
        const id = ({ wifi: "wifi", bt: "bluetooth", focus: "focus", phone: "phone", rec: "record" })[p]
        const pos = id ? posMap[id] : undefined
        if (pos) return Qt.rect(pos.c * (cellW + gap), pos.r * (rowH + gap), pos.w * cellW + (pos.w - 1) * gap, pos.h * rowH + (pos.h - 1) * gap)
        if ((p === "sound" || p === "mixer") && hasSlider("sound")) return Qt.rect(0, soundRow.y, panelW, Math.max(40, soundRow.height))
        return Qt.rect(gap, 0, panelW - 2 * gap, rowH)
    }
    function openPage(p) {
        if (shown && page === p) { shown = false; return }
        if (!shown && Date.now() - closedAt < 300) return
        page = p
        shown = true
    }

    function btState(o) {
        const a = Bluetooth.defaultAdapter
        o.bt = a && a.enabled ? "yes" : "no"
        let n = ""
        const ds = Bluetooth.devices.values
        for (let i = 0; i < ds.length; i++) if (ds[i].connected) { n = ds[i].deviceName || ds[i].name || ""; break }
        o.btdev = n
        return o
    }
    function parse(t) {
        const o = {}
        for (const l of t.split("\n")) {
            const i = l.indexOf("=")
            if (i > 0) o[l.slice(0, i)] = l.slice(i + 1).trim()
        }
        st = btState(o)
        if (!bTimer.running && o.bright) brightness = parseInt(o.bright) / 100
    }

    onShownChanged: {
        LocalIpc.setOpen("controlcenter", shown)
        if (!shown) { closedAt = Date.now(); resetPage.restart(); editing = false; newOpen = false }
    }
    Timer { id: resetPage; interval: 260; onTriggered: if (!root.shown) root.page = "main" }

    IpcHandler {
        target: "controlcenter"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void {
            if (root.shown) root.shown = false
            else if (Date.now() - root.closedAt > 300) { root.page = "main"; root.shown = true }
        }
        function open(): void { root.page = "main"; root.shown = true }
        function close(): void { root.shown = false }
        function openWifi(): void { root.openPage("wifi") }
        function openBluetooth(): void { root.openPage("bt") }
        function openMixer(): void { root.openPage("mixer") }
        function openRecord(): void { root.openPage("rec") }
        function openBattery(): void { root.openPage("battery") }
        function openSound(): void { root.openPage("sound") }
        function openFocus(): void { root.openPage("focus") }
        function openPhone(): void { root.openPage("phone") }
        function activate(id: string): void { root.activatePin(id) }
    }

    Process {
        id: poll
        command: ["sh", "-c", `
echo "wifi=$(nmcli radio wifi | grep -q enabled && echo yes || echo no)"
S=$(nmcli -t -f ACTIVE,SSID dev wifi list --rescan no 2>/dev/null | sed -n 's/^yes://p' | head -n1)
[ -n "$S" ] || S=$(nmcli -t -f TYPE,STATE,CONNECTION dev 2>/dev/null | sed -n 's/^wifi:connected://p' | head -n1)
echo "ssid=$S"
echo "eth=$(nmcli -t -f TYPE,STATE dev 2>/dev/null | grep -q '^ethernet:connected' && echo yes || echo no)"
echo "night=$(pidof wlsunset >/dev/null && echo yes || echo no)"
echo "focus=$([ -f $HOME/.local/state/lazure-settings/dnd ] && echo yes || echo no)"
echo "rec=$(pgrep -x wf-recorder >/dev/null && echo yes || echo no)"
echo "ls=$(grep -qx off $HOME/.local/state/lazure-settings/lazdrop 2>/dev/null && echo no || echo yes)"
echo "side=$(pgrep -x wayvnc >/dev/null && echo yes || echo no)"
echo "mirror=$(pgrep -f '[u]xplay -n ' >/dev/null && echo yes || echo no)"
echo "game=$([ -f $HOME/.local/state/lazure-settings/gaming ] && echo yes || echo no)"
echo "tiling=$(grep -q tiling $HOME/.local/state/lazure-settings/layout 2>/dev/null && echo yes || echo no)"
echo "bright=$(brightnessctl -c backlight -m 2>/dev/null | cut -d, -f4 | tr -d %)"
`]
        stdout: StdioCollector { onStreamFinished: root.parse(text) }
    }
    Timer {
        interval: root.shown ? 2000 : 5000; repeat: true; running: root.shown || MenuPins.extra.length > 0; triggeredOnStart: true
        onTriggered: if (!poll.running) poll.running = true
    }
    Timer { id: repoll; interval: 500; onTriggered: if (!poll.running) poll.running = true }
    Timer {
        id: bTimer; interval: 60
        onTriggered: Quickshell.execDetached(["brightnessctl", "-c", "backlight", "-q", "set", Math.round(root.brightness * 100) + "%"])
    }

    readonly property real gap: 12
    readonly property real panelW: 292
    readonly property real rowH: 64
    readonly property real cellW: (panelW - 3 * gap) / 4

    readonly property var defaultTiles: ["wifi", "player", "bluetooth", "focus", "night", "game",
                                         "record", "tiling", "airplay", "localsend", "appearance", "autoappearance"]
    readonly property var defaultSliders: ["sound", "display"]
    property var tiles: defaultTiles
    property var sliders: defaultSliders
    property bool editing: false
    readonly property string layoutPath: Quickshell.env("HOME") + "/.local/state/lazure-settings/controlcenter.json"

    property string layoutText: ""
    FileView {
        id: layoutFile
        path: root.layoutPath
        printErrors: false
        onLoaded: { root.layoutText = layoutFile.text(); root.applyLayout(root.layoutText) }
    }

    property var custom: []
    readonly property string customPath: Quickshell.env("HOME") + "/.local/state/lazure-settings/controlcenter-custom.json"
    FileView {
        id: customFile
        path: root.customPath
        printErrors: false
        onLoaded: root.applyCustom(customFile.text())
    }
    function applyCustom(txt) {
        try {
            const a = JSON.parse(txt)
            if (Array.isArray(a)) custom = a.filter(c => c && c.id && c.cmd)
        } catch (e) {}
        applyLayout(layoutText)
    }
    function saveCustom() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s" "$2" > "$1"',
                                 "_", customPath, JSON.stringify(custom)])
    }
    function addCustom(name, icon, cmd) {
        name = (name || "").trim(); cmd = (cmd || "").trim()
        if (name === "" || cmd === "") return false
        const id = "c_" + Date.now().toString(36)
        custom = custom.concat([{ id: id, name: name, icon: icon || "terminal", cmd: cmd }])
        saveCustom()
        setTiles(tiles.concat([id]))
        return true
    }
    function removeCustom(id) {
        custom = custom.filter(c => c.id !== id)
        saveCustom()
        if (tiles.indexOf(id) >= 0) setTiles(tiles.filter(x => x !== id))
    }
    property bool newOpen: false
    property string newIcon: "terminal"

    function applyLayout(txt) {
        try {
            const o = JSON.parse(txt)
            if (Array.isArray(o.tiles)) {
                const seen = {}
                const ok = []
                for (const id of o.tiles) if (defs[id] !== undefined && !seen[id]) { seen[id] = true; ok.push(id) }
                tiles = ok
            }
            if (Array.isArray(o.sliders)) sliders = o.sliders.filter(s => s === "sound" || s === "display")
        } catch (e) {}
    }
    function saveLayout() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s" "$2" > "$1"',
                                 "_", layoutPath, JSON.stringify({ tiles: tiles, sliders: sliders })])
    }
    function setTiles(a) { tiles = a; saveLayout() }
    function removeTile(id) { setTiles(tiles.filter(x => x !== id)) }
    function addTile(id) { if (tiles.indexOf(id) < 0) setTiles(tiles.concat([id])) }
    function removeSlider(id) { sliders = sliders.filter(x => x !== id); saveLayout() }
    function addSlider(id) { if (sliders.indexOf(id) < 0) { const o = defaultSliders.filter(x => x === id || sliders.indexOf(x) >= 0); sliders = o; saveLayout() } }
    function resetLayout() { tiles = defaultTiles; sliders = defaultSliders; saveLayout() }
    function hasSlider(id) { return sliders.indexOf(id) >= 0 }

    function pack(ids) {
        const cols = 4
        const grid = []
        const out = []
        let rows = 0
        for (const id of ids) {
            const d = defs[id]
            if (!d) continue
            let placed = false
            for (let r = 0; !placed; r++) {
                for (let c = 0; c + d.w <= cols && !placed; c++) {
                    let free = true
                    for (let rr = r; rr < r + d.h && free; rr++)
                        for (let cc = c; cc < c + d.w; cc++)
                            if (grid[rr] && grid[rr][cc]) { free = false; break }
                    if (!free) continue
                    for (let rr = r; rr < r + d.h; rr++) {
                        if (!grid[rr]) grid[rr] = []
                        for (let cc = c; cc < c + d.w; cc++) grid[rr][cc] = true
                    }
                    out.push({ id: id, c: c, r: r, w: d.w, h: d.h })
                    rows = Math.max(rows, r + d.h)
                    placed = true
                }
            }
        }
        return { items: out, rows: rows }
    }
    property var dragPreview: null
    property string dragLastTarget: ""
    readonly property var packed: pack(dragPreview || tiles)
    readonly property var posMap: {
        const m = {}
        for (const it of packed.items) m[it.id] = it
        return m
    }
    readonly property real gridH: packed.rows > 0 ? packed.rows * rowH + (packed.rows - 1) * gap : 0

    function dragTileMove(id, cx, cy) {
        let target = ""
        for (const it of packed.items) {
            if (it.id === id) continue
            const x = it.c * (cellW + gap), y = it.r * (rowH + gap)
            const w = it.w * cellW + (it.w - 1) * gap, h = it.h * rowH + (it.h - 1) * gap
            if (cx >= x && cx <= x + w && cy >= y && cy <= y + h) { target = it.id; break }
        }
        if (target === dragLastTarget) return
        dragLastTarget = target
        if (target === "") return
        const arr = (dragPreview || tiles).slice()
        const iFrom = arr.indexOf(id), iT = arr.indexOf(target)
        if (iFrom < 0 || iT < 0) return
        arr.splice(iFrom, 1)
        arr.splice(arr.indexOf(target) + (iFrom <= iT ? 1 : 0), 0, id)
        dragPreview = arr
    }
    function dropTile(id, cx, cy) {
        const p = dragPreview
        dragPreview = null; dragLastTarget = ""
        if (p && JSON.stringify(p) !== JSON.stringify(tiles)) setTiles(p)
    }
    function cancelDrag() { dragPreview = null; dragLastTarget = "" }

    readonly property var pinPages: ({ wifi: "wifi", bluetooth: "bt", focus: "focus", phone: "phone", record: "rec", sound: "sound" })
    function activatePin(id) {
        if (pinPages[id]) { openPage(pinPages[id]); return }
        const d = defs[id]
        if (d && d.click && d.kind !== "player") d.click()
        else { page = "main"; shown = true }
    }
    function pinnable(id) { return id === "display" || (defs[id] !== undefined && defs[id].kind !== "player") }
    function pinIcon(id) {
        if (id === "display") return "sunHigh"
        if (id === "sound") return "volHigh"
        const d = defs[id]
        return d ? (d.iconFn ? d.iconFn() : d.icon) : "controlcenter"
    }
    Binding { target: MenuPins; property: "editing"; value: root.editing && root.shown }
    Binding {
        target: MenuPins; property: "icons"
        value: { const o = {}; for (const id of MenuPins.pinned) o[id] = root.pinIcon(id); return o }
    }
    Binding {
        target: MenuPins; property: "active"
        value: { const o = {}; for (const id of MenuPins.pinned) { const d = root.defs[id]; if (d && d.active) o[id] = d.active() } return o }
    }
    function pinDragMove(id, item, mx, my, rightMargin, winW) {
        if (!pinnable(id)) return false
        const w = item.mapToItem(null, mx, my)
        const sw = win.screen ? win.screen.width : 1920
        MenuPins.dragScreen = win.screen
        MenuPins.dragId = id
        MenuPins.dragIcon = pinIcon(id)
        MenuPins.dragX = sw - (rightMargin === undefined ? 12 : rightMargin) - (winW === undefined ? win.width : winW) + w.x
        MenuPins.overBar = 38 + w.y < 30 + 6
        MenuPins.dragging = true
        return MenuPins.overBar
    }
    function pinDragEnd(id) {
        const hit = MenuPins.dragging && MenuPins.overBar && MenuPins.dragId === id
        MenuPins.dragging = false; MenuPins.overBar = false; MenuPins.dragId = ""
        if (hit) { MenuPins.pin(id === "soundmenu" ? "sound" : id); Theme.sound("pop") }
        return hit
    }

    readonly property var baseDefs: ({
        wifi: { kind: "pill", color: Theme.blue, w: 2, h: 1, name: "Wi-Fi", icon: "wifi", title: "Wi-Fi", expandable: true,
            sub: () => root.flag("wifi") ? (root.st.ssid || (root.flag("eth") ? Tr.t("Using Ethernet") : Tr.t("Not Connected"))) : Tr.t("Off"),
            active: () => root.flag("wifi"),
            click: () => { const on = !root.flag("wifi"); root.setFlag("wifi", on); root.run(on ? "nmcli radio wifi on" : "nmcli radio wifi off") },
            right: () => { root.page = "wifi" } },
        bluetooth: { kind: "pill", color: Theme.blue, w: 2, h: 1, name: "Bluetooth", icon: "bluetooth", title: "Bluetooth", expandable: true,
            sub: () => root.flag("bt") ? (root.st.btdev || "On") : Tr.t("Off"),
            active: () => root.flag("bt"),
            click: () => { const on = !root.flag("bt"); root.setFlag("bt", on); root.run(on ? "bluetoothctl power on" : "bluetoothctl power off") },
            right: () => { root.page = "bt" } },
        player: { kind: "player", w: 2, h: 2, name: Tr.t("Now Playing"), icon: "music" },
        focus: { kind: "pill", color: Theme.indigo, w: 2, h: 1, name: Tr.t("Focus"), icon: "moon", title: Tr.t("Focus"), expandable: true,
            iconFn: () => Focus.active ? Focus.icon : "moon",
            colorFn: () => Focus.active ? Focus.color : Theme.indigo,
            sub: () => Focus.active ? Focus.name : Tr.t("Off"),
            active: () => Focus.active,
            click: () => Focus.toggle(),
            right: () => { root.page = "focus" } },
        phone: { kind: "pill", color: Theme.green, w: 2, h: 1, name: Tr.t("Phone"), icon: "phone", title: Tr.t("Phone"), expandable: true,
            titleFn: () => Phone.main ? Phone.main.name : Tr.t("Phone"),
            sub: () => !Phone.main ? Tr.t("Not Paired") : !Phone.main.reachable ? Tr.t("Not Connected")
                       : (Phone.main.charge >= 0 ? Phone.main.charge + "%" + (Phone.main.charging ? " ⚡" : "") : Tr.t("Connected")),
            active: () => Phone.connected,
            click: () => { root.page = "phone" },
            right: () => { root.page = "phone" } },
        night: { kind: "small", color: Theme.orange, w: 1, h: 1, name: "Night Shift", icon: "nightshift", title: "Night Shift",
            active: () => root.flag("night"), click: () => root.run("lazure-night-toggle") },
        game: { kind: "small", color: Theme.green, w: 1, h: 1, name: Tr.t("Game Mode"), icon: "gamepad", title: Tr.t("Game Mode"),
            active: () => root.flag("game"), click: () => root.run("lazure-gaming-toggle") },
        record: { kind: "pill", color: Theme.red, w: 2, h: 1, name: Tr.t("Record"), icon: "record", title: Tr.t("Record"), expandable: true,
            sub: () => root.flag("rec") ? Tr.t("Recording") : Tr.t("Screen"),
            active: () => root.flag("rec"),
            click: () => root.run("lazure-record-toggle"),
            right: () => { root.page = "rec" } },
        stage: { kind: "small", color: Theme.blue, w: 1, h: 1, name: "Stage Manager", icon: "stage", title: "Stage Manager",
            active: () => Stage.on, click: () => Stage.setOn(!Stage.on) },
        tiling: { kind: "small", color: Theme.blue, w: 1, h: 1, name: "Tiling", icon: "tiling", title: "Tiling",
            active: () => root.flag("tiling"), click: () => root.run("lazure-layout-toggle") },
        airplay: { kind: "small", color: Theme.blue, w: 1, h: 1, name: "Sidecar", icon: "airplay", title: "Sidecar",
            active: () => root.flag("side"),
            click: () => { root.setFlag("side", !root.flag("side")); root.run("lazure-sidecar toggle") } },
        mirror: { kind: "small", color: Theme.blue, w: 1, h: 1, name: Tr.t("iPhone Mirroring"), icon: "mirror", title: Tr.t("iPhone Mirroring"),
            active: () => root.flag("mirror"),
            click: () => { root.setFlag("mirror", !root.flag("mirror")); root.run("lazure-iphone-mirror " + (root.flag("mirror") ? "on" : "off")) } },
        localsend: { kind: "small", color: Theme.blue, w: 1, h: 1, name: "LazDrop", icon: "lazdrop", title: "LazDrop",
            active: () => root.flag("ls"),
            click: () => { root.setFlag("ls", !root.flag("ls")); root.run("lazure-ipc lazdrop " + (root.flag("ls") ? "on" : "off")) } },
        appearance: { kind: "pill", color: Theme.indigo, w: 2, h: 1, name: Tr.t("Appearance"), icon: "moon", title: Tr.t("Appearance"),
            iconFn: () => Theme.dark ? "moon" : "sunHigh",
            sub: () => Theme.mode === "auto" ? Tr.t("Auto") : (Theme.dark ? Tr.t("Dark") : Tr.t("Light")),
            active: () => Theme.dark,
            click: () => root.run("lazure-appearance toggle") },
        autoappearance: { kind: "small", color: Theme.gray, w: 1, h: 1, name: Tr.t("Auto Appearance"), icon: "settings", title: Tr.t("Auto"),
            active: () => Theme.mode === "auto",
            click: () => root.run("lazure-appearance " + (Theme.mode === "auto" ? (Theme.dark ? "dark" : "light") : "auto")) },

        screenshot: { kind: "small", w: 1, h: 1, name: Tr.t("Screenshot"), icon: "image", title: Tr.t("Screenshot"),
            click: () => { root.shown = false; root.run("lazure-ipc screenshot toolbar") } },
        widgetsTile: { kind: "small", w: 1, h: 1, name: Tr.t("Widgets"), icon: "tiling", title: Tr.t("Widgets"),
            click: () => { root.shown = false; root.run("lazure-ipc widgets edit") } },
        lock: { kind: "small", w: 1, h: 1, name: Tr.t("Lock Screen"), icon: "lock", title: Tr.t("Lock"),
            click: () => { root.shown = false; root.run("lazure-lock") } },
        notifications: { kind: "small", color: Theme.pink, w: 1, h: 1, name: Tr.t("Notifications"), icon: "bell", title: Tr.t("Notifications"),
            click: () => { root.shown = false; root.run("lazure-ipc notifcenter toggle") } },
        search: { kind: "small", w: 1, h: 1, name: "Spotlight", icon: "search", title: "Spotlight",
            click: () => { root.shown = false; root.run("lazure-ipc spotlight open") } },
        settingsTile: { kind: "small", w: 1, h: 1, name: "System Settings", icon: "settings", title: Tr.t("Settings"),
            click: () => { root.shown = false; root.run("lazure-settings") } },
        terminal: { kind: "small", w: 1, h: 1, name: "Terminal", icon: "terminal", title: "Terminal",
            click: () => { root.shown = false; root.run("kitty") } },
        files: { kind: "small", w: 1, h: 1, name: "Files", icon: "computer", title: "Files",
            click: () => { root.shown = false; root.run("lazure-files") } },
        soundmenu: { kind: "small", color: Theme.orange, w: 1, h: 1, name: Tr.t("Sound Menu"), icon: "volHigh", title: Tr.t("Sound Menu"),
            click: () => root.openPage("sound") },
        mute: { kind: "small", color: Theme.red, w: 1, h: 1, name: Tr.t("Mute"), icon: "volMute", title: Tr.t("Mute"),
            active: () => root.audio ? root.audio.muted : false,
            click: () => { if (root.audio) root.audio.muted = !root.audio.muted } }
    })

    readonly property var defs: {
        const o = Object.assign({}, baseDefs)
        for (const c of custom) {
            o[c.id] = { kind: "small", w: 1, h: 1, custom: true, name: c.name || c.id, icon: c.icon || "terminal",
                        title: c.name || c.id,
                        click: () => { root.shown = false; root.run(c.cmd) } }
        }
        return o
    }

    readonly property var addables: {
        const out = []
        for (const id of Object.keys(defs))
            if (tiles.indexOf(id) < 0) out.push({ kind: "tile", id: id, name: defs[id].name, icon: defs[id].icon, custom: defs[id].custom === true })
        if (!hasSlider("sound"))   out.push({ kind: "slider", id: "sound",   name: Tr.t("Sound"),   icon: "volHigh" })
        if (!hasSlider("display")) out.push({ kind: "slider", id: "display", name: Tr.t("Display"), icon: "sunHigh" })
        return out
    }

    readonly property real mainTargetH: {
        let h = 0, n = 0
        if (gridH > 0) { h += gridH; n++ }
        if (hasSlider("sound")) { h += 74; n++ }
        if (hasSlider("display")) { h += 74; n++ }
        if (editing) { h += palCol.targetH; n++ }
        h += 38; n++
        return h + (n - 1) * gap
    }
    property real winH: 300
    onMainTargetHChanged: { if (mainTargetH >= winH - 0.5) winH = mainTargetH; else shrinkT.restart() }
    Timer { id: shrinkT; interval: 300; onTriggered: root.winH = root.mainTargetH }
    Component.onCompleted: winH = mainTargetH

    property bool editSettled: false
    onEditingChanged: { if (editing) settleT.restart(); else { settleT.stop(); editSettled = false } }
    Timer { id: settleT; interval: 380; onTriggered: root.editSettled = root.editing }

    ControlGallery { id: galWin; cc: root; screen: win.screen }

    PanelWindow {
        id: win
        visible: root.shown || panel.opacity > 0.01
        anchors { top: true; right: true }
        margins { top: 38; right: 12 }
        implicitWidth: root.panelW
        implicitHeight: root.morphing ? Math.max(root.winH, root.pageH(root.subPage))
                      : root.page !== "main" ? root.pageH(root.page)
                      : root.winH
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-controlcenter"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Connections {
            target: Hyprland
            enabled: root.shown
            function onActiveToplevelChanged() { if (root.shown) closeOnFocus.restart() }
        }
        Timer { id: closeOnFocus; interval: 60; onTriggered: if (root.shown && panel.intro > 0.9) root.shown = false }

        Item { anchors.fill: parent; focus: true; Keys.onEscapePressed: { if (root.editing) root.editing = false; else if (root.page !== "main") root.page = "main"; else root.shown = false } }

        Backdrop { id: backdrop; active: !Theme.refractWin; screenW: win.screen ? win.screen.width : 1920; screenH: win.screen ? win.screen.height : 1080 }
        WindowBackdrop {
            id: wbd
            active: win.visible
            screenW: win.screen ? win.screen.width : 1920; screenH: win.screen ? win.screen.height : 1080
            screenX: win.screen ? win.screen.x : 0; screenY: win.screen ? win.screen.y : 0
        }

        Item {
            id: panel
            anchors.fill: parent
            property bool lensCtx: true
            property real glassVeil: Theme.glassCCVeilEff
            property color glassFill: Theme.glassCC
            property real glassBlur: 3.5
            property real glassRim: 2.0
            property var lensSrc: Theme.refractWin ? wbd : backdrop
            property real lensBaseX: (win.screen ? win.screen.width : 1920) - 12 - win.width
            property real lensBaseY: 38
            property real intro: root.shown ? 1 : 0
            Behavior on intro { NumberAnimation { duration: root.shown ? 260 : 160; easing.type: root.shown ? Easing.OutQuart : Easing.InCubic } }
            opacity: Math.min(1, intro * 2.2)
            scale: 1
            transformOrigin: Item.Top

            Item {
                id: pagesBox
                readonly property real t: root.morph
                readonly property rect o: root.morphRect
                property real phFix: 1
                readonly property real ph: Math.max(1, root.morphing ? phFix : root.pageH(root.subPage))
                width: parent.width
                height: ph
                x: o.x * (1 - t)
                y: o.y * (1 - t)
                visible: t > 0.01
                opacity: Math.min(1, t * 1.8)
                transform: Scale {
                    xScale: pagesBox.o.width / pagesBox.width + (1 - pagesBox.o.width / pagesBox.width) * pagesBox.t
                    yScale: pagesBox.o.height / pagesBox.ph + (1 - pagesBox.o.height / pagesBox.ph) * pagesBox.t
                }

                WifiPage {
                    id: wifiPage
                    width: parent.width
                    active: root.pageOn("wifi")
                    prefetch: root.shown
                    powered: root.flag("wifi")
                    opacity: root.subPage === "wifi" ? 1 : 0
                    visible: opacity > 0.01
                    onBack: root.page = "main"
                    onTogglePower: {
                        const on = !root.flag("wifi")
                        root.setFlag("wifi", on)
                        root.run(on ? "nmcli radio wifi on" : "nmcli radio wifi off")
                    }
                    onOpenSettings: { root.shown = false; root.run("nm-connection-editor") }
                    onNetworkChanged: repoll.restart()
                }

                BluetoothPage {
                    id: btPage
                    width: parent.width
                    active: root.pageOn("bt")
                    powered: root.flag("bt")
                    opacity: root.subPage === "bt" ? 1 : 0
                    visible: opacity > 0.01
                    onBack: root.page = "main"
                    onTogglePower: {
                        const on = !root.flag("bt")
                        root.setFlag("bt", on)
                        root.run(on ? "bluetoothctl power on" : "bluetoothctl power off")
                    }
                    onOpenSettings: { root.shown = false; root.run("lazure-ipc settings openPage bluetooth") }
                    onDeviceChanged: repoll.restart()
                }

                MixerPage {
                    id: mixerPage
                    width: parent.width
                    active: root.pageOn("mixer")
                    opacity: root.subPage === "mixer" ? 1 : 0
                    visible: opacity > 0.01
                    onBack: root.page = "main"
                }

                BatteryPage {
                    id: batPage
                    width: parent.width
                    active: root.pageOn("battery")
                    opacity: root.subPage === "battery" ? 1 : 0
                    visible: opacity > 0.01
                    onBack: root.page = "main"
                    onOpenSettings: { root.shown = false; root.run("lazure-settings battery") }
                }

                SoundPage {
                    id: soundPage
                    width: parent.width
                    active: root.pageOn("sound")
                    opacity: root.subPage === "sound" ? 1 : 0
                    visible: opacity > 0.01
                    onBack: root.page = "main"
                    onOpenMixer: root.page = "mixer"
                    onOpenSettings: { root.shown = false; root.run("pavucontrol") }
                }

                PhonePage {
                    id: phonePage
                    width: parent.width
                    active: root.pageOn("phone")
                    opacity: root.subPage === "phone" ? 1 : 0
                    visible: opacity > 0.01
                    onBack: root.page = "main"
                    onClose: root.shown = false
                }

                FocusPage {
                    id: focusPage
                    width: parent.width
                    active: root.pageOn("focus")
                    opacity: root.subPage === "focus" ? 1 : 0
                    visible: opacity > 0.01
                    onBack: root.page = "main"
                    onOpenSettings: { root.shown = false; root.run("lazure-settings focus") }
                }

                RecordPage {
                    id: recPage
                    width: parent.width
                    active: root.pageOn("rec")
                    recording: root.flag("rec")
                    opacity: root.subPage === "rec" ? 1 : 0
                    visible: opacity > 0.01
                    onBack: root.page = "main"
                    onToggleRec: { root.setFlag("rec", !root.flag("rec")); root.shown = false; root.run("lazure-record-toggle") }
                }
            }

            component Badge: Rectangle {
                id: bdg
                signal clicked
                width: 22; height: 22; radius: 11
                color: Theme.danger
                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.5)
                Rectangle { anchors.centerIn: parent; width: 10; height: 2; radius: 1; color: "white" }
                MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: bdg.clicked() }
            }
            component PinDrag: MouseArea {
                id: pdg
                required property string pinId
                required property Item row
                anchors.fill: parent
                enabled: root.editing
                visible: enabled
                property real sx: 0
                property real sy: 0
                onPressed: m => { const g = mapToItem(null, m.x, m.y); sx = g.x; sy = g.y; row.dragging = true }
                onPositionChanged: m => {
                    if (!pressed) return
                    const g = mapToItem(null, m.x, m.y)
                    row.ddx = g.x - sx; row.ddy = g.y - sy
                    root.pinDragMove(pinId, pdg, m.x, m.y)
                }
                onReleased: { root.pinDragEnd(pinId); row.dragging = false; row.ddx = 0; row.ddy = 0 }
                onCanceled: { root.pinDragEnd(""); row.dragging = false; row.ddx = 0; row.ddy = 0 }
            }

            Column {
                id: content
                width: parent.width
                spacing: root.gap
                opacity: Math.max(0, 1 - root.morph * 1.6)
                visible: opacity > 0.01
                scale: 1 - 0.05 * Math.min(1, root.morph)
                transformOrigin: Item.Top

                Item {
                    id: grid
                    width: parent.width
                    height: root.gridH
                    Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                    Repeater {
                        model: Object.keys(root.defs)
                        delegate: Item {
                            id: cell
                            required property string modelData
                            readonly property var d: root.defs[modelData]
                            readonly property var pos: root.posMap[modelData]
                            readonly property bool present: pos !== undefined
                            property bool dragging: false
                            property real dx: 0
                            property real dy: 0
                            property real lastX: 0
                            property real lastY: 0
                            property real lastW: root.cellW
                            property real lastH: root.rowH

                            readonly property real tx: pos ? pos.c * (root.cellW + root.gap) : lastX
                            readonly property real ty: pos ? pos.r * (root.rowH + root.gap) : lastY
                            readonly property real tw: pos ? pos.w * root.cellW + (pos.w - 1) * root.gap : lastW
                            readonly property real th: pos ? pos.h * root.rowH + (pos.h - 1) * root.gap : lastH
                            onPosChanged: if (pos) { lastX = tx; lastY = ty; lastW = tw; lastH = th }

                            property real ax: 0
                            property real ay: 0
                            x: dragging ? ax : tx + dx
                            y: dragging ? ay : ty + dy
                            width: tw
                            height: th
                            visible: opacity > 0.01
                            opacity: present ? 1 : 0
                            property real jig: 0
                            rotation: (root.editSettled && present && !dragging) ? jig : 0
                            SequentialAnimation on jig {
                                running: root.editSettled && cell.present && !cell.dragging
                                loops: Animation.Infinite
                                NumberAnimation { from: -0.7; to: 0.7; duration: 110 + (cell.modelData.length % 5) * 12; easing.type: Easing.InOutSine }
                                NumberAnimation { from: 0.7; to: -0.7; duration: 110 + (cell.modelData.length % 5) * 12; easing.type: Easing.InOutSine }
                            }
                            scale: !present ? 0.8 : (dragging ? 1.05 : (root.editing ? 0.95 : 1))
                            z: dragging ? 50 : 0
                            Behavior on x { enabled: !cell.dragging; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                            Behavior on y { enabled: !cell.dragging; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                            Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                            Behavior on height { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 200 } }
                            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                            Loader {
                                anchors.fill: parent
                                active: cell.present || cell.opacity > 0.01
                                enabled: !root.editing
                                sourceComponent: cell.d.kind === "pill" ? pillC : (cell.d.kind === "small" ? smallC : playerC)
                            }
                            Component {
                                id: pillC
                                Pill {
                                    icon: cell.d.iconFn ? cell.d.iconFn() : cell.d.icon
                                    title: cell.d.titleFn ? cell.d.titleFn() : cell.d.title
                                    subtitle: cell.d.sub ? cell.d.sub() : ""
                                    expandable: cell.d.expandable === true
                                    tint: cell.d.colorFn ? cell.d.colorFn() : (cell.d.color ? cell.d.color : Theme.accent)
                                    active: cell.d.active ? cell.d.active() : false
                                    onClicked: cell.d.click()
                                    onRightClicked: { if (cell.d.right) cell.d.right() }
                                }
                            }
                            Component {
                                id: smallC
                                SmallTile {
                                    icon: cell.d.icon
                                    label: cell.d.title
                                    tint: cell.d.color ? cell.d.color : Theme.accent
                                    active: cell.d.active ? cell.d.active() : false
                                    onClicked: cell.d.click()
                                }
                            }
                            Component {
                                id: playerC
                                Player { player: root.player }
                            }

                            MouseArea {
                                id: dragMa
                                anchors.fill: parent
                                enabled: root.editing && cell.present
                                visible: enabled
                                property real offX: 0
                                property real offY: 0
                                function gpos(m) { return mapToItem(grid, m.x, m.y) }
                                onPressed: m => {
                                    const g = gpos(m)
                                    offX = g.x - cell.x; offY = g.y - cell.y
                                    cell.ax = cell.x; cell.ay = cell.y
                                    cell.dragging = true
                                }
                                onPositionChanged: m => {
                                    if (!pressed) return
                                    const g = gpos(m)
                                    cell.ax = g.x - offX
                                    cell.ay = g.y - offY
                                    if (!root.pinDragMove(cell.modelData, dragMa, m.x, m.y))
                                        root.dragTileMove(cell.modelData, cell.ax + cell.width / 2, cell.ay + cell.height / 2)
                                }
                                onReleased: m => {
                                    cell.dragging = false
                                    if (root.pinDragEnd(cell.modelData)) root.cancelDrag()
                                    else root.dropTile(cell.modelData, 0, 0)
                                }
                                onCanceled: { cell.dragging = false; root.pinDragEnd(""); root.cancelDrag() }
                            }
                            Badge {
                                visible: root.editing && cell.present && !cell.dragging
                                x: -7; y: -7
                                onClicked: root.removeTile(cell.modelData)
                            }
                        }
                    }
                }

                Item {
                    id: soundRow
                    width: parent.width
                    height: root.hasSlider("sound") ? 65 : 0
                    visible: height > 0.5
                    clip: false
                    opacity: root.hasSlider("sound") ? 1 : 0
                    Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    Slide {
                        anchors.fill: parent
                        enabled: !root.editing
                        label: Tr.t("Sound")
                        iconLow: root.audio && root.audio.muted ? "volMute" : "volLow"
                        iconHigh: "volHigh"
                        endIcon: "headphones"
                        value: root.audio ? root.audio.volume : 0
                        onMoved: v => { if (root.audio) { root.audio.muted = false; root.audio.volume = v } }
                        onLowClicked: { if (root.audio) root.audio.muted = !root.audio.muted }
                        onEndClicked: root.page = "mixer"
                    }
                    property bool dragging: false
                    property real ddx: 0
                    property real ddy: 0
                    z: dragging ? 50 : 0
                    transform: Translate {
                        x: soundRow.ddx; y: soundRow.ddy
                        Behavior on x { enabled: !soundRow.dragging; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                        Behavior on y { enabled: !soundRow.dragging; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    }
                    PinDrag { pinId: "sound"; row: soundRow }
                    Badge { visible: root.editing && !soundRow.dragging; x: -7; y: -7; onClicked: root.removeSlider("sound") }
                }
                Item {
                    id: displayRow
                    width: parent.width
                    height: root.hasSlider("display") ? 65 : 0
                    visible: height > 0.5
                    opacity: root.hasSlider("display") ? 1 : 0
                    Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    Slide {
                        anchors.fill: parent
                        enabled: !root.editing
                        label: Tr.t("Display")
                        iconLow: "sunLow"; iconHigh: "sunHigh"
                        value: root.brightness
                        onMoved: v => { root.brightness = Math.max(0.03, v); bTimer.restart() }
                    }
                    property bool dragging: false
                    property real ddx: 0
                    property real ddy: 0
                    z: dragging ? 50 : 0
                    transform: Translate {
                        x: displayRow.ddx; y: displayRow.ddy
                        Behavior on x { enabled: !displayRow.dragging; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                        Behavior on y { enabled: !displayRow.dragging; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    }
                    PinDrag { pinId: "display"; row: displayRow }
                    Badge { visible: root.editing && !displayRow.dragging; x: -7; y: -7; onClicked: root.removeSlider("display") }
                }

                Item {
                    id: palette
                    width: parent.width
                    readonly property bool want: root.editing
                    height: want ? palCol.targetH : 0
                    visible: height > 0.5
                    opacity: want ? 1 : 0
                    clip: true
                    Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    Column {
                        id: palCol
                        width: parent.width
                        spacing: 8
                        readonly property real targetH: palHdr.implicitHeight + 8 + palFlow.implicitHeight
                                                        + (root.newOpen ? 8 + formCol.implicitHeight + 24 : 0)
                        Text {
                            id: palHdr
                            text: Tr.t("Custom Button")
                            color: Theme.glassFg2
                            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                            leftPadding: 4
                        }
                        Flow {
                            id: palFlow
                            width: parent.width
                            spacing: 8
                            Repeater {
                                model: []
                                delegate: Glass {
                                    id: chip
                                    required property var modelData
                                    width: chipRow.implicitWidth + 24; height: 34; radius: 17
                                    pressed: chipMa.pressed; hovered: chipMa.containsMouse
                                    Row {
                                        id: chipRow
                                        anchors.centerIn: parent
                                        spacing: 7
                                        Icon { anchors.verticalCenter: parent.verticalCenter; name: "plus"; size: 11; color: Theme.accent }
                                        Icon { anchors.verticalCenter: parent.verticalCenter; name: chip.modelData.icon; size: 14; color: Theme.glassFg }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: chip.modelData.name; color: Theme.glassFg
                                            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                                        }
                                        Icon {
                                            visible: chip.modelData.custom === true
                                            anchors.verticalCenter: parent.verticalCenter
                                            name: "close"; size: 13; reactive: false; color: Theme.glassFg2
                                            MouseArea {
                                                anchors.fill: parent; anchors.margins: -6
                                                onClicked: root.removeCustom(chip.modelData.id)
                                            }
                                        }
                                    }
                                    MouseArea {
                                        id: chipMa
                                        anchors.fill: parent; hoverEnabled: true
                                        z: -1
                                        onClicked: chip.modelData.kind === "slider" ? root.addSlider(chip.modelData.id) : root.addTile(chip.modelData.id)
                                    }
                                }
                            }
                            Glass {
                                id: newChip
                                width: newRow.implicitWidth + 24; height: 34; radius: 17
                                pressed: newMa.pressed; hovered: newMa.containsMouse
                                Row {
                                    id: newRow
                                    anchors.centerIn: parent
                                    spacing: 7
                                    Icon { anchors.verticalCenter: parent.verticalCenter; name: "plus"; size: 11; color: Theme.accent }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: Tr.t("New Button…"); color: Theme.accent
                                        font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                                    }
                                }
                                MouseArea { id: newMa; anchors.fill: parent; hoverEnabled: true; onClicked: root.newOpen = !root.newOpen }
                            }
                        }

                        Glass {
                            id: newForm
                            width: parent.width
                            radius: 18
                            height: root.newOpen ? formCol.implicitHeight + 24 : 0
                            visible: height > 0.5
                            opacity: root.newOpen ? 1 : 0
                            clip: true
                            Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            Behavior on opacity { NumberAnimation { duration: 160 } }

                            Column {
                                id: formCol
                                x: 12; y: 12
                                width: newForm.width - 24
                                spacing: 8

                                Rectangle {
                                    width: parent.width; height: 32; radius: 10
                                    color: Theme.glassHover
                                    border.width: 1; border.color: nameIn.activeFocus ? Theme.accent : Theme.stroke
                                    Text {
                                        x: 10; anchors.verticalCenter: parent.verticalCenter
                                        visible: nameIn.text === ""
                                        text: Tr.t("Name (e.g. Calculator)"); color: Theme.glassFg2
                                        font.family: Theme.font; font.pixelSize: Theme.tCallout
                                    }
                                    TextInput {
                                        id: nameIn
                                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.glassFg; selectionColor: Theme.highlight
                                        font.family: Theme.font; font.pixelSize: Theme.tCallout
                                        clip: true
                                        Keys.onEscapePressed: root.newOpen = false
                                    }
                                }
                                Rectangle {
                                    width: parent.width; height: 32; radius: 10
                                    color: Theme.glassHover
                                    border.width: 1; border.color: cmdIn.activeFocus ? Theme.accent : Theme.stroke
                                    Text {
                                        x: 10; anchors.verticalCenter: parent.verticalCenter
                                        visible: cmdIn.text === ""
                                        text: Tr.t("Command (e.g. gnome-calculator)"); color: Theme.glassFg2
                                        font.family: Theme.font; font.pixelSize: Theme.tCallout
                                    }
                                    TextInput {
                                        id: cmdIn
                                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.glassFg; selectionColor: Theme.highlight
                                        font.family: Theme.font; font.pixelSize: Theme.tCallout
                                        clip: true
                                        Keys.onEscapePressed: root.newOpen = false
                                        Keys.onReturnPressed: formAdd.go()
                                    }
                                }
                                Flow {
                                    width: parent.width
                                    spacing: 6
                                    Repeater {
                                        model: ["terminal", "web", "music", "image", "computer", "calc", "bell", "bolt", "gamepad", "phone", "keyboard", "clock"]
                                        delegate: Rectangle {
                                            required property string modelData
                                            width: 32; height: 32; radius: 10
                                            color: root.newIcon === modelData ? Theme.accent : Theme.glassHover
                                            Icon { anchors.centerIn: parent; name: modelData; size: 15; color: root.newIcon === modelData ? "white" : Theme.glassFg }
                                            MouseArea { anchors.fill: parent; onClicked: root.newIcon = modelData }
                                        }
                                    }
                                }
                                Rectangle {
                                    id: formAdd
                                    width: parent.width; height: 32; radius: 16
                                    color: Theme.accent
                                    opacity: (nameIn.text.trim() !== "" && cmdIn.text.trim() !== "") ? 1 : 0.45
                                    function go() {
                                        if (root.addCustom(nameIn.text, root.newIcon, cmdIn.text)) {
                                            nameIn.text = ""; cmdIn.text = ""; root.newOpen = false
                                        }
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        text: Tr.t("Add to Control Center"); color: "white"
                                        font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                                    }
                                    MouseArea { anchors.fill: parent; onClicked: formAdd.go() }
                                }
                            }
                        }
                    }
                }

                Item {
                    width: parent.width; height: 38
                    Row {
                        anchors.centerIn: parent
                        spacing: 10
                        Glass {
                            width: 130; height: 38; radius: 19
                            pressed: editBtn.pressed; hovered: editBtn.containsMouse
                            Text {
                                anchors.centerIn: parent
                                text: root.editing ? Tr.t("Done") : Tr.t("Edit Controls"); color: root.editing ? Theme.accent : Theme.glassFg
                                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                            }
                            MouseArea {
                                id: editBtn
                                anchors.fill: parent; hoverEnabled: true
                                onClicked: root.editing = !root.editing
                            }
                        }
                        Glass {
                            width: 130; height: 38; radius: 19
                            pressed: setBtn.pressed; hovered: setBtn.containsMouse
                            Text {
                                anchors.centerIn: parent
                                text: root.editing ? Tr.t("Reset") : "System Settings"; color: Theme.glassFg
                                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                            }
                            MouseArea {
                                id: setBtn
                                anchors.fill: parent; hoverEnabled: true
                                onClicked: {
                                    if (root.editing) root.resetLayout()
                                    else { root.shown = false; root.run("lazure-settings") }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
