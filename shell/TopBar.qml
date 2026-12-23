import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Services.Pipewire

Scope {
    id: mb

    readonly property int barH: 30
    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/lazure-settings"

    property color fgL: "#f5f5f7"
    property color fgR: "#f5f5f7"
    readonly property color fg: fgR
    property bool perSide: false
    FileView {
        id: sideFile
        path: mb.stateDir + "/menubar-colors"
        watchChanges: true
        printErrors: false
        onFileChanged: sideFile.reload()
        onLoaded: {
            const t = sideFile.text()
            const l = t.match(/^left=(#[0-9a-fA-F]{6})/m)
            const r = t.match(/^right=(#[0-9a-fA-F]{6})/m)
            if (l && r) { mb.fgL = l[1]; mb.fgR = r[1]; mb.perSide = true }
        }
    }
    FileView {
        id: colFile
        path: mb.stateDir + "/waybar-overrides.css"
        watchChanges: true
        printErrors: false
        onFileChanged: colFile.reload()
        onLoaded: {
            const m = colFile.text().match(/color:\s*(#[0-9a-fA-F]{6})/)
            if (m && !mb.perSide) { mb.fgL = m[1]; mb.fgR = m[1] }
        }
    }

    property bool clock24: true
    property bool clockSec: false
    FileView {
        id: c24
        path: mb.stateDir + "/clock24"
        watchChanges: true
        printErrors: false
        onFileChanged: c24.reload()
        onLoaded: mb.clock24 = c24.text().trim() !== "off"
    }
    FileView {
        id: csec
        path: mb.stateDir + "/clock-seconds"
        watchChanges: true
        printErrors: false
        onFileChanged: csec.reload()
        onLoaded: mb.clockSec = csec.text().trim() === "on"
    }
    SystemClock { id: clk; precision: mb.clockSec ? SystemClock.Seconds : SystemClock.Minutes }
    readonly property string clockText:
        Tr.loc.toString(clk.date, "ddd d MMM") + "  "
        + Tr.loc.toString(clk.date, (mb.clock24 ? "HH:mm" : "h:mm AP") + (mb.clockSec ? ":ss" : ""))

    property string link: "none"
    property bool wifiOn: true
    property int sig: 0
    property int bat: -1
    property string bstat: ""

    Process {
        id: poll
        command: ["sh", "-c", `
echo "wifi=$(nmcli radio wifi 2>/dev/null)"
echo "sig=$(nmcli -t -f IN-USE,SIGNAL dev wifi list --rescan no 2>/dev/null | sed -n 's/^[*]://p' | head -n1)"
L=none
D="$(nmcli -t -f TYPE,STATE dev 2>/dev/null)"
echo "$D" | grep -q '^wifi:connected' && L=wifi
echo "$D" | grep -q '^ethernet:connected' && L=eth
echo "link=$L"
echo "bat=$(cat /sys/class/power_supply/BAT*/capacity 2>/dev/null | head -n1)"
echo "bstat=$(cat /sys/class/power_supply/BAT*/status 2>/dev/null | head -n1)"
`]
        stdout: StdioCollector {
            onStreamFinished: {
                const o = {}
                for (const l of text.split("\n")) {
                    const i = l.indexOf("=")
                    if (i > 0) o[l.slice(0, i)] = l.slice(i + 1).trim()
                }
                mb.wifiOn = o.wifi !== "disabled"
                mb.sig = parseInt(o.sig) || 0
                mb.link = o.link || "none"
                mb.bat = o.bat !== undefined && o.bat !== "" ? parseInt(o.bat) : -1
                const nb = o.bstat || ""
                if (mb.bstat !== "" && nb === "Charging" && mb.bstat !== "Charging") Theme.sound("plug")
                mb.bstat = nb
            }
        }
    }
    Timer {
        interval: 15000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: if (!poll.running) poll.running = true
    }
    Timer { id: repoll; interval: 350; onTriggered: if (!poll.running) poll.running = true; else repoll.restart() }
    Process {
        id: nmMon
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser { onRead: repoll.restart() }
        onExited: nmMonRestart.start()
    }
    Timer { id: nmMonRestart; interval: 5000; onTriggered: nmMon.running = true }
    Process {
        id: psMon
        running: true
        command: ["sh", "-c", "command -v udevadm >/dev/null || exec sleep 2147483647; exec udevadm monitor --kernel --subsystem-match=power_supply"]
        stdout: SplitParser { onRead: data => { if (data.indexOf("change") >= 0) repoll.restart() } }
        onExited: psMonRestart.start()
    }
    Timer { id: psMonRestart; interval: 5000; onTriggered: psMon.running = true }

    readonly property bool btOn: Bluetooth.defaultAdapter !== null && Bluetooth.defaultAdapter.enabled

    property bool recording: false
    Process {
        id: recPoll
        command: ["sh", "-c", "pgrep -x 'wf-recorder|wl-screenrec|gpu-screen-reco' >/dev/null && echo yes || echo no"]
        stdout: StdioCollector { onStreamFinished: mb.recording = text.trim() === "yes" }
    }
    Timer {
        interval: 2000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: if (!recPoll.running) recPoll.running = true
    }
    property bool sharing: false
    property string sharers: ""
    Process {
        id: shPoll
        command: ["sh", "-c", "command -v pw-dump >/dev/null 2>&1 || { echo no; exit 0; }; pw-dump 2>/dev/null | jq -r '" + mb.shJq + "' 2>/dev/null || echo no"]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = text.trim()
                mb.sharing = s.indexOf("yes|") === 0
                mb.sharers = mb.sharing ? s.slice(4).split(", ").map(n => n.replace(/^\./, "").replace(/-wrapped$/, "").replace(/^./, c => c.toUpperCase())).join(", ") : ""
            }
        }
    }
    readonly property string shJq: `(map(select(.type=="PipeWire:Interface:Node") | {key: (.id|tostring), value: (.info.props // {})}) | from_entries) as $n
| [ .[] | select(.type=="PipeWire:Interface:Link") | select(.info.state=="active")
    | ($n[(.info["output-node-id"]|tostring)] // {}) as $o
    | ($n[(.info["input-node-id"]|tostring)] // {}) as $i
    | select(($o["media.class"] // "") | test("Video/Source|Stream/Output/Video"))
    | select(($o | keys | map(test("^api[.](v4l2|libcamera)|^device[.]api$")) | any) | not)
    | select(($o["media.role"] // "") | test("Camera") | not)
    | ($i["application.name"] // $i["node.name"] // "app") ]
| unique
| if length > 0 then "yes|" + join(", ") else "no" end`
    Timer {
        interval: 3000; repeat: true; running: !Theme.lowPower; triggeredOnStart: true
        onTriggered: if (!shPoll.running) shPoll.running = true
    }
    property bool caps: false
    Process {
        id: capsPoll
        command: ["sh", "-c", "c=$(hyprctl -j devices 2>/dev/null | jq -r '[.keyboards[] | select(.main == true)][0].capsLock // false' 2>/dev/null); if [ \"$c\" = true ] || grep -qs 1 /sys/class/leds/*capslock/brightness; then echo true; else echo false; fi"]
        stdout: StdioCollector { onStreamFinished: { mb.caps = text.trim() === "true"; console.log("TopBar: caps lock = " + mb.caps) } }
    }
    Timer { id: capsT; interval: 120; onTriggered: { if (!capsPoll.running) capsPoll.running = true; else capsT.restart(); capsT2.restart() } }
    Timer { id: capsT2; interval: 450; onTriggered: if (!capsPoll.running) capsPoll.running = true }
    Timer { interval: 1500; running: true; onTriggered: capsT.restart() }
    property string capsLed: ""
    Process {
        id: capsFind
        running: true
        command: ["sh", "-c", "ls -d /sys/class/leds/*capslock 2>/dev/null | head -n1"]
        stdout: StdioCollector { onStreamFinished: { mb.capsLed = text.trim(); console.log("TopBar: caps LED = '" + mb.capsLed + "'") } }
    }
    FileView {
        id: capsFile
        path: mb.capsLed !== "" ? mb.capsLed + "/brightness" : ""
        printErrors: false
        onLoaded: {
            const c = capsFile.text().trim() === "1"
            if (c !== mb.caps) { mb.caps = c; console.log("TopBar: caps lock (LED) = " + c) }
        }
    }
    Timer { interval: 500; repeat: true; running: mb.capsLed !== "" && !Theme.lowPower; onTriggered: capsFile.reload() }
    IpcHandler {
        target: "caps"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function refresh(): void { capsT.restart() }
    }
    readonly property int batStep: Math.max(0, Math.min(100, Math.round(bat / 4) * 4))

    readonly property string wifiIcon: !wifiOn || link !== "wifi" ? "wifi" : (sig > 75 ? "wifi4" : sig > 50 ? "wifi3" : sig > 25 ? "wifi2" : "wifi1")

    readonly property var pwSink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: mb.pwSink ? [mb.pwSink] : [] }
    readonly property bool sinkBt: pwSink !== null && (pwSink.name || "").indexOf("bluez_output") === 0
    readonly property string sndIcon: sinkBt ? "headphones"
        : !pwSink || !pwSink.audio ? "volHigh"
        : (pwSink.audio.muted || pwSink.audio.volume <= 0.001) ? "volMute" : pwSink.audio.volume < 0.5 ? "volLow" : "volHigh"
    readonly property var defaultOrder: ["rec", "tray", "search", "pins", "sound", "bluetooth", "wifi", "battery", "backups", "focus", "cc", "clock"]
    property var order: defaultOrder
    property bool dragBlock: false
    FileView {
        id: orderFile
        path: mb.stateDir + "/menubar-order"
        printErrors: false
        onLoaded: {
            const seen = {}
            const out = []
            for (const k of orderFile.text().trim().split(",").map(x => x.trim()))
                if (mb.defaultOrder.indexOf(k) >= 0 && !seen[k]) { seen[k] = true; out.push(k) }
            const D = mb.defaultOrder
            for (let i = 0; i < D.length; i++) {
                if (seen[D[i]]) continue
                let at = out.length
                for (let j = i + 1; j < D.length; j++) { const p = out.indexOf(D[j]); if (p >= 0) { at = p; break } }
                out.splice(at, 0, D[i]); seen[D[i]] = true
            }
            mb.order = out
        }
    }
    property string dragKey: ""
    property real dragSceneX: 0
    property real dragSceneY: 0
    readonly property bool dragOut: dragKey !== "" && removable(dragKey) && dragSceneY > barH + 14
    function removable(key) { return key.indexOf("pin:") === 0 || MenuPins.builtin.indexOf(key) >= 0 }
    property var dragSrc: null
    signal dragMoved()
    Timer { id: unblock; interval: 250; onTriggered: mb.dragBlock = false }
    function dragBegin(key, sceneX, src) { if (key === "cc") LocalIpc.run(["controlcenter", "close"]); dragSrc = src; dragSceneX = sceneX; dragSceneY = 0; dragKey = key; dragBlock = true; unblock.stop() }
    function dragUpdate(sceneX, sceneY) { dragSceneX = sceneX; if (sceneY !== undefined) dragSceneY = sceneY; dragMoved() }
    function dragEnd() {
        if (dragKey === "") return
        if (dragOut) { MenuPins.unpin(dragKey.indexOf("pin:") === 0 ? dragKey.slice(4) : dragKey); Theme.sound("pop") }
        dragKey = ""; dragSrc = null; dragSceneY = 0; saveOrder(); unblock.restart()
    }
    function moveKey(key, to) {
        const a = order.filter(k => k !== key)
        a.splice(to, 0, key)
        order = a
    }
    function saveOrder() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s" "$2" > "$1"', "_", orderFile.path, order.join(",")])
    }

    readonly property var activeTl: ToplevelManager.activeToplevel
    readonly property string appId: activeTl && activeTl.appId ? activeTl.appId : ""
    function prettyName(id) {
        if (!id) return "Files"
        const e = DesktopEntries.heuristicLookup(id)
        if (e && e.name) return e.name
        return id.charAt(0).toUpperCase() + id.slice(1)
    }
    readonly property var ownApps: [["System Settings", "settings"], ["Activity Monitor", "activity"], ["Backups", "backups"],
        ["Store", "store"], ["Files", "files"], ["Photos", "photos"], ["Weather", "weather"], ["Notes", "notes"], ["Reminders", "reminders"],
        ["Calendar", "calendar"], ["Calculator", "calculator"], ["Clock", "clock"], ["Preview", "preview"]]
    readonly property var ownHit: {
        if (!activeTl || (appId || "").toLowerCase().indexOf("quickshell") < 0) return null
        const ti = activeTl.title || ""
        for (const o of ownApps) if (ti.indexOf(o[0]) === 0) return o
        return null
    }
    readonly property string appName: ownHit ? (ownHit[1] === "files" ? "Files" : ownHit[0]) : prettyName(appId)
    readonly property string appKey: {
        if (ownHit) return "own:" + ownHit[1]
        const a = (appId || "").toLowerCase()
        if (a === "") return "own:files"
        if (a.indexOf("firefox") >= 0 || a.indexOf("librewolf") >= 0 || a.indexOf("zen") === 0) return "firefox"
        if (a === "kitty") return "kitty"
        if (a === "code" || a.indexOf("code-") === 0 || a.indexOf("codium") >= 0 || a.indexOf("visual-studio-code") >= 0) return "code"
        if (a.indexOf("discord") >= 0 || a.indexOf("vesktop") >= 0) return "discord"
        if (a.indexOf("spotify") >= 0) return "spotify"
        return ""
    }
    property string shownName: "Files"
    property string shownKey: "own:files"
    function syncShown() { if (menuKind === "" && !syncT.running) { shownName = appName; shownKey = appKey } }
    onAppNameChanged: syncShown()
    onAppKeyChanged: syncShown()
    Timer { id: syncT; interval: 350; onTriggered: mb.syncShown() }
    Component.onCompleted: { shownName = appName; shownKey = appKey }

    function k(text, key, hint) { return { id: "key", text: text, key: key, hint: hint } }
    function c(text, cmd) { return { id: "cmd", text: text, cmd: cmd } }
    readonly property var sepE: ({ id: "sep" })
    function hintOf(key) {
        const names = { equal: "+", minus: "−", comma: ",", period: ".", grave: "`", Delete: "⌦", BackSpace: "⌫", Return: "↩", Left: "←", Right: "→", Up: "↑", Down: "↓", Escape: "⎋" }
        const p = key.split(",")
        const mods = p[0].trim().toUpperCase().split(/\s+/)
        const kk = p[1].trim()
        let m = ""
        if (mods.indexOf("ALT") >= 0) m += "⌥"
        if (mods.indexOf("SHIFT") >= 0) m += "⇧"
        if (mods.indexOf("CTRL") >= 0 || mods.indexOf("SUPER") >= 0) m += "⌘"
        return m + (names[kk] || (kk.length === 1 ? kk.toUpperCase() : kk))
    }
    readonly property var menuTitles: {
        const F = { k: "file", t: Tr.t("File") }, E = { k: "edit", t: Tr.t("Edit") }, V = { k: "view", t: Tr.t("View") },
              W = { k: "window", t: Tr.t("Window") }, H = { k: "help", t: Tr.t("Help") }, G = { k: "go", t: Tr.t("Go") }
        switch (shownKey) {
        case "firefox": return [F, E, V, { k: "history", t: Tr.t("History") }, { k: "bookmarks", t: Tr.t("Bookmarks") }, { k: "tools", t: Tr.t("Tools") }, W, H]
        case "kitty":   return [{ k: "file", t: "Shell" }, E, V, W, H]
        case "code":    return [F, E, V, G, W, H]
        case "discord": return [E, V, { k: "voice", t: Tr.t("Voice") }, W, H]
        case "spotify": return [E, V, { k: "playback", t: Tr.t("Playback") }, W, H]
        case "own:files": return [F, E, V, G, W, H]
        }
        return shownKey.indexOf("own:") === 0 ? [F, E, V, W, H] : [F, E, V, W, H]
    }
    function menuItems(kind) {
        const app = shownKey, own = app.indexOf("own:") === 0
        const closeW = { id: "close", text: Tr.t("Close Window") }
        const editCommon = [k(Tr.t("Undo"), "CTRL, Z"), k(Tr.t("Redo"), "CTRL SHIFT, Z"), sepE, k(Tr.t("Cut"), "CTRL, X"), k(Tr.t("Copy"), "CTRL, C"),
                            k(Tr.t("Paste"), "CTRL, V"), k(Tr.t("Select All"), "CTRL, A"), sepE, k(Tr.t("Find…"), "CTRL, F")]
        const zoom = [k(Tr.t("Zoom In"), "CTRL, equal"), k(Tr.t("Zoom Out"), "CTRL, minus"), k(Tr.t("Actual Size"), "CTRL, 0")]
        const full = { id: "full", text: Tr.t("Enter Full Screen"), hint: "⌃⌘F" }
        const home = Quickshell.env("HOME")
        const go = p => ["lazure-ipc", "files", "openPath", p]
        if (kind === "window") {
            const out = [{ id: "minimize", text: Tr.t("Minimize"), hint: "⌘M" }, { id: "zoom", text: Tr.t("Zoom"), hint: "⌃⌘M" }, sepE,
                { id: "title", text: Tr.t("Move & Resize") },
                { id: "arr-fill", text: Tr.t("Fill") }, { id: "arr-center", text: Tr.t("Center") },
                { id: "arr-left", text: Tr.t("Left") }, { id: "arr-right", text: Tr.t("Right") },
                { id: "arr-top", text: Tr.t("Top") }, { id: "arr-bottom", text: Tr.t("Bottom") },
                { id: "arr-restore", text: Tr.t("Return to Previous Size") }]
            const all = ToplevelManager.toplevels.values, wins = []
            for (let i = 0; i < all.length; i++) if (menuAppId !== "" && all[i].appId === menuAppId) wins.push(all[i])
            if (wins.length > 0) {
                out.push(sepE)
                for (const w of wins) out.push({ id: "win", text: w.title || menuAppName, tl: w })
            }
            return out
        }
        if (kind === "help") return [k(menuAppName + " " + Tr.t("Help"), ", F1"), sepE, { id: "about", text: Tr.t("About This Computer") }]
        switch (app) {
        case "firefox":
            if (kind === "file") return [k(Tr.t("New Tab"), "CTRL, T"), k(Tr.t("New Window"), "CTRL, N"), k(Tr.t("New Private Window"), "CTRL SHIFT, P"), sepE,
                k(Tr.t("Open File…"), "CTRL, O"), k(Tr.t("Save Page As…"), "CTRL, S"), k(Tr.t("Print…"), "CTRL, P"), sepE, k(Tr.t("Close Tab"), "CTRL, W"), closeW]
            if (kind === "edit") return editCommon
            if (kind === "view") return [k(Tr.t("Reload"), "CTRL, R")].concat([sepE], zoom, [sepE, k(Tr.t("Reader View"), "CTRL ALT, R"), k(Tr.t("Bookmarks Toolbar"), "CTRL SHIFT, B"), full])
            if (kind === "history") return [k(Tr.t("Show All History"), "CTRL SHIFT, H"), k(Tr.t("History Sidebar"), "CTRL, H"), sepE,
                k(Tr.t("Reopen Closed Tab"), "CTRL SHIFT, T"), k(Tr.t("Back"), "ALT, Left", "⌘["), k(Tr.t("Forward"), "ALT, Right", "⌘]")]
            if (kind === "bookmarks") return [k(Tr.t("Bookmark This Tab"), "CTRL, D"), k(Tr.t("Manage Bookmarks"), "CTRL SHIFT, O"), k(Tr.t("Bookmarks Sidebar"), "CTRL, B")]
            if (kind === "tools") return [k(Tr.t("Downloads"), "CTRL SHIFT, Y"), k(Tr.t("Add-ons and Themes"), "CTRL SHIFT, A"), sepE,
                k(Tr.t("Web Developer Tools"), "CTRL SHIFT, I"), k(Tr.t("Page Source"), "CTRL, U")]
            break
        case "kitty":
            if (kind === "file") return [k(Tr.t("New Window"), "SUPER, N"), k(Tr.t("New Tab"), "SUPER, T"), sepE, k(Tr.t("Close Tab"), "SUPER, W"), closeW]
            if (kind === "edit") return [k(Tr.t("Copy"), "SUPER, C"), k(Tr.t("Paste"), "SUPER, V"), sepE, k(Tr.t("Clear"), "SUPER, K")]
            if (kind === "view") return [k(Tr.t("Bigger"), "SUPER, equal"), k(Tr.t("Smaller"), "SUPER, minus"), k(Tr.t("Actual Size"), "SUPER, 0"), sepE, full]
            break
        case "code":
            if (kind === "file") return [k(Tr.t("New File"), "CTRL, N"), k(Tr.t("New Window"), "CTRL SHIFT, N"), sepE, k(Tr.t("Open File…"), "CTRL, O"), sepE,
                k(Tr.t("Save"), "CTRL, S"), k(Tr.t("Save As…"), "CTRL SHIFT, S"), sepE, k(Tr.t("Close Tab"), "CTRL, W"), closeW]
            if (kind === "edit") return editCommon.concat([k(Tr.t("Find in Files"), "CTRL SHIFT, F")])
            if (kind === "view") return [k(Tr.t("Command Palette…"), "CTRL SHIFT, P"), sepE, k(Tr.t("Explorer"), "CTRL SHIFT, E"), k(Tr.t("Extensions"), "CTRL SHIFT, X"),
                k(Tr.t("Terminal"), "CTRL, grave"), k(Tr.t("Toggle Sidebar"), "CTRL, B"), sepE].concat(zoom, [full])
            if (kind === "go") return [k(Tr.t("Go to File…"), "CTRL, P"), k(Tr.t("Go to Line…"), "CTRL, G"), k(Tr.t("Go to Definition"), ", F12"), sepE,
                k(Tr.t("Back"), "CTRL ALT, minus"), k(Tr.t("Forward"), "CTRL SHIFT, minus")]
            break
        case "discord":
            if (kind === "edit") return editCommon
            if (kind === "view") return [k(Tr.t("Quick Switcher"), "CTRL, K"), k(Tr.t("Reload"), "CTRL, R"), sepE].concat(zoom, [full])
            if (kind === "voice") return [k(Tr.t("Mute"), "CTRL SHIFT, M"), k(Tr.t("Deafen"), "CTRL SHIFT, D")]
            break
        case "spotify":
            if (kind === "edit") return editCommon
            if (kind === "view") return [k(Tr.t("Search"), "CTRL, K")].concat([sepE], zoom, [full])
            if (kind === "playback") return [c(Tr.t("Play/Pause"), ["playerctl", "-p", "spotify", "play-pause"]), c(Tr.t("Next"), ["playerctl", "-p", "spotify", "next"]),
                c(Tr.t("Previous"), ["playerctl", "-p", "spotify", "previous"]), sepE, k(Tr.t("Shuffle"), "CTRL, S"), k(Tr.t("Repeat"), "CTRL, R")]
            break
        case "own:files":
            if (kind === "file") return [c(Tr.t("New Files Window"), ["lazure-files"]), c(Tr.t("New Folder"), ["lazure-ipc", "files", "newFolder"]), sepE, closeW]
            if (kind === "edit") return [k(Tr.t("Cut"), "CTRL, X"), k(Tr.t("Copy"), "CTRL, C"), k(Tr.t("Paste"), "CTRL, V"), k(Tr.t("Duplicate"), "CTRL, D"), k(Tr.t("Select All"), "CTRL, A"), sepE, k(Tr.t("Find…"), "CTRL, F")]
            if (kind === "view") return [k(Tr.t("as Icons"), "CTRL, 1"), k(Tr.t("as Columns"), "CTRL, 2"), sepE, k(Tr.t("Show Hidden Files"), "CTRL SHIFT, period")]
            if (kind === "go") return [c(Tr.t("Recents"), go("recents://")), c(Tr.t("Home"), go(home)), c(Tr.t("Desktop"), go(home + "/Desktop")),
                c(Tr.t("Documents"), go(home + "/Documents")), c(Tr.t("Downloads"), go(home + "/Downloads")), c(Tr.t("Applications"), go("apps://")),
                c(Tr.t("Computer"), go("/")), sepE, c(Tr.t("Trash"), go("trash:///"))]
            break
        }
        if (kind === "file") return own ? [closeW]
            : [k(Tr.t("New Window"), "CTRL, N"), k(Tr.t("New Tab"), "CTRL, T"), k(Tr.t("Open…"), "CTRL, O"), sepE, k(Tr.t("Save"), "CTRL, S"),
               k(Tr.t("Save As…"), "CTRL SHIFT, S"), sepE, k(Tr.t("Print…"), "CTRL, P"), sepE, closeW]
        if (kind === "edit") return editCommon
        if (kind === "view") return own ? [full] : zoom.concat([sepE, full])
        return []
    }

    property string menuKind: ""
    property real menuX: 0
    property var menuScreen: null
    readonly property int hiddenRev: Hyprland.toplevels.values.length + mb.menuTick
    readonly property bool anyHidden: {
        const _r = hiddenRev
        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject
            if (o && o.workspace && ((o.workspace.name || "") + "").indexOf("special:minimized") === 0) return true
        }
        return false
    }
    readonly property int otherWins: {
        const _r = hiddenRev
        let n = 0
        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject
            if (!o || !o.workspace || ((o.workspace.name || "") + "").indexOf("special") === 0) continue
            if (t.wayland && t.wayland.appId === mb.menuAppId) continue
            n++
        }
        return n
    }
    property int menuTick: 0

    property string menuAppId: ""
    property string menuAppName: ""
    property string menuAddr: ""
    property string confirm: ""
    property var trayItem: null
    property var menuTrayShown: null
    property double closedAt: 0
    property string lastKind: ""

    function openMenu(kind, x, screen) {
        if (menuKind === kind) { closeMenu(); return }
        if (menuKind === "" && Date.now() - closedAt < 300 && kind === lastKind && kind !== "tray") return
        confirm = ""
        if (menuKind === "" && Date.now() - closedAt >= 300) {
            menuAppId = appId
            menuAppName = appName
            const ht = Hyprland.activeToplevel
            menuAddr = ht && ht.address ? "0x" + String(ht.address).replace(/^0x/, "") : ""
        }
        lastKind = kind
        menuTrayShown = kind === "tray" ? trayItem : null
        menuX = x
        menuScreen = screen
        Hyprland.refreshToplevels()
        menuTick++
        menuKind = kind
    }
    QsMenuOpener {
        id: trayOpener
        menu: mb.menuKind === "tray" && mb.trayItem && mb.trayItem.hasMenu ? mb.trayItem.menu : null
    }

    function closeMenu() {
        if (menuKind === "") return
        menuKind = ""
        confirm = ""
        menuTrayShown = null
        closedAt = Date.now()
        syncT.restart()
    }

    readonly property var entries: {
        if (menuKind === "apple") return [
            { id: "about",    text: Tr.t("About This Computer") },
            { id: "sep" },
            { id: "settings", text: Tr.t("System Settings…"), hint: "⌃⌘," },
            { id: "sep" },
            { id: "lock",     text: Tr.t("Lock Screen"), hint: "⌃⌘Q" },
            { id: "sleep",    text: Tr.t("Sleep") },
            { id: "reboot",   text: Tr.t("Restart…"),   danger: true },
            { id: "poweroff", text: Tr.t("Shut Down…"), danger: true },
            { id: "sep" },
            { id: "logout",   text: Tr.t("Log Out…"),   danger: true }
        ]
        if (menuKind === "tray") {
            const it = mb.trayItem
            if (!it) return []
            const nm = it.tooltipTitle || it.title || ""
            const out = []
            const ch = trayOpener.children ? trayOpener.children.values : []
            for (const e of ch) {
                if (e.isSeparator) { out.push({ id: "sep" }); continue }
                out.push({ id: "trayentry", text: e.text || "", entry: e, disabled: !e.enabled || e.hasChildren })
            }
            if (out.length === 0 && !it.onlyMenu)
                out.push({ id: "trayshow", text: Tr.t("Open") + (nm !== "" ? " " + nm : "") })
            if (out.length > 0) out.push({ id: "sep" })
            out.push({ id: "trayquit", text: Tr.t("Force Quit") + (nm !== "" ? " " + nm : ""), danger: true })
            return out
        }
        if (menuKind === "app") {
            const out = []
            if (menuAppId === "") out.push({ id: "finder", text: Tr.t("New Files Window") })
            else {
                const own = shownKey.indexOf("own:") === 0
                out.push({ id: "aboutapp", text: Tr.t("About") + " " + menuAppName })
                out.push({ id: "sep" })
                const st = k(Tr.t("Settings…"), "CTRL, comma")
                st.disabled = own
                out.push(st)
                out.push({ id: "sep" })
                out.push({ id: "hide", text: Tr.t("Hide") + " " + menuAppName, hint: "⌘H" })
                out.push({ id: "hideothers", text: Tr.t("Hide Others"), hint: "⌥⌘H", disabled: mb.otherWins === 0 })
                out.push({ id: "showall",    text: Tr.t("Show All"),    disabled: !mb.anyHidden })
                out.push({ id: "sep" })
                out.push({ id: "quit",  text: Tr.t("Quit") + " " + menuAppName, danger: true, hint: "⌘Q" })
            }
            return out
        }
        return menuItems(menuKind)
    }

    function run(e) {
        if (e.danger && confirm !== e.id) { confirm = e.id; return }
        const id = e.id
        const tray = mb.trayItem
        closeMenu()
        if (id === "trayentry") { if (e.entry) e.entry.triggered(); return }
        if (id === "trayshow")  { if (tray) tray.activate(); return }
        if (id === "trayquit")  { if (tray) Quickshell.execDetached(["lazure-tray-quit", tray.id || ""]); return }
        if (id === "key") {
            if (menuAddr !== "") Quickshell.execDetached(["sh", "-c", 'sleep 0.12; hyprctl dispatch focuswindow "address:$1" >/dev/null; hyprctl dispatch sendshortcut "$2, address:$1" >/dev/null',
                                                          "_", menuAddr, e.key])
        }
        else if (id === "cmd") Quickshell.execDetached(e.cmd)
        else if (id === "win") { if (e.tl) e.tl.activate() }
        else if (id === "minimize") { if (menuAddr !== "") LocalIpc.run(["genie", "minimizeList", menuAddr]) }
        else if (id === "hide") {
            const hs = Hyprland.toplevels.values, as = []
            for (let i = 0; i < hs.length; i++) if (hs[i].wayland && hs[i].wayland.appId === menuAppId) as.push("0x" + String(hs[i].address).replace(/^0x/, ""))
            const own = shownKey.indexOf("own:") === 0
            const list = own || as.length === 0 ? menuAddr : as.join(",")
            if (list !== "") LocalIpc.run(["genie", "minimizeList", list])
        }
        else if (id === "hideothers") LocalIpc.run(["genie", "hideOthers"])
        else if (id === "showall")    LocalIpc.run(["genie", "restoreAll"])
        else if (id === "aboutapp")   LocalIpc.run(["aboutapp", "show", mb.menuAppId, mb.menuAppName])
        else if (id === "zoom") Quickshell.execDetached(["sh", "-c", 'sleep 0.15; hyprctl dispatch focuswindow "address:$1" >/dev/null; exec lazure-zoom', "_", menuAddr])
        else if (id === "full") Quickshell.execDetached(["sh", "-c", 'sleep 0.15; hyprctl dispatch focuswindow "address:$1" >/dev/null; hyprctl dispatch fullscreen 0', "_", menuAddr])
        else if (id.indexOf("arr-") === 0) Quickshell.execDetached(["sh", "-c", 'sleep 0.15; [ -n "$2" ] && hyprctl dispatch focuswindow "address:$2" >/dev/null; exec lazure-arrange "$1" $2', "_", id.slice(4), menuAddr])
        else if (id === "about")    LocalIpc.run(["aboutmac", "open"])
        else if (id === "settings") Quickshell.execDetached(["lazure-settings"])
        else if (id === "lock")     Quickshell.execDetached(["lazure-lock"])
        else if (id === "sleep")    Quickshell.execDetached(["systemctl", "suspend"])
        else if (id === "reboot" || id === "poweroff" || id === "logout") LocalIpc.run(["power", "ask", id])
        else if (id === "finder")   Quickshell.execDetached(["lazure-files"])
        else if (id === "close") {
            const t = ToplevelManager.activeToplevel
            if (t) t.close()
        } else if (id === "quit") {
            const all = ToplevelManager.toplevels.values
            for (let i = 0; i < all.length; i++) if (all[i].appId === menuAppId) all[i].close()
        }
    }

    function ipc(target, fn) { LocalIpc.run([target, fn]) }

    property var barWins: []
    property var menuBtns: []
    function regMenuBtn(b) { menuBtns = menuBtns.concat([b]) }
    function unregMenuBtn(b) { menuBtns = menuBtns.filter(x => x !== b) }
    function trackAt(sceneX, screen) {
        if (menuKind === "") return
        for (const b of menuBtns) {
            if (!b || b.menuScreen !== screen || b.menuKey === "") continue
            const bx = b.mapToItem(null, 0, 0).x
            if (sceneX >= bx && sceneX < bx + b.width) {
                if (b.menuKey !== menuKind) switchMenu(b.menuKey, bx, screen)
                return
            }
        }
    }
    function switchMenu(kind, x, screen) {
        if (menuKind === "" || menuKind === kind || menuKind === "tray") return
        confirm = ""
        lastKind = kind
        menuX = x
        menuScreen = screen
        menuKind = kind
    }

    component BarBtn: Item {
        id: b
        property bool active: false
        property color tint: mb.fg
        property real padX: 8
        signal clicked(real sceneX)
        default property alias content: row.data
        implicitWidth: row.implicitWidth + padX * 2
        height: parent ? parent.height : mb.barH

        readonly property real hiAmt: (active || ma.pressed) ? 0.22 : 0
        Rectangle {
            anchors.fill: parent
            anchors.topMargin: 3; anchors.bottomMargin: 3
            radius: height / 2
            color: Qt.rgba(b.tint.r, b.tint.g, b.tint.b, b.hiAmt)
            Behavior on color { ColorAnimation { duration: 110 } }
        }
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 5
        }
        property string dragKey: ""
        property string menuKey: ""
        property var menuScreen: null
        property bool pressOpen: false
        Component.onCompleted: if (menuKey !== "") mb.regMenuBtn(b)
        Component.onDestruction: mb.unregMenuBtn(b)
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            onContainsMouseChanged: if (containsMouse && !pressed && b.menuKey !== "") mb.trackAt(b.mapToItem(null, mouseX, 0).x, b.menuScreen)
            onPressed: m => {
                if (b.menuKey !== "") { b.clicked(b.mapToItem(null, 0, 0).x); return }
                mb.closeMenu()
                if (b.pressOpen && m.button === Qt.LeftButton) b.clicked(b.mapToItem(null, 0, 0).x)
            }
            pressAndHoldInterval: 400
            preventStealing: mb.dragKey !== "" && mb.dragKey === b.dragKey
            onPressAndHold: m => { if (b.dragKey !== "") mb.dragBegin(b.dragKey, mapToItem(null, m.x, m.y).x, b) }
            onPositionChanged: m => {
                if (b.menuKey !== "" && pressed) { mb.trackAt(mapToItem(null, m.x, 0).x, b.menuScreen); return }
                if (mb.dragKey !== "" && mb.dragKey === b.dragKey && pressed) { const g = mapToItem(null, m.x, m.y); mb.dragUpdate(g.x, g.y) }
            }
            onReleased: if (mb.dragKey === b.dragKey) mb.dragEnd()
            onCanceled: if (mb.dragKey === b.dragKey) mb.dragEnd()
            onClicked: if (!mb.dragBlock && b.menuKey === "" && !b.pressOpen) b.clicked(b.mapToItem(null, 0, 0).x)
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bar
            required property var modelData
            screen: modelData
            anchors { top: true; left: true; right: true }
            implicitHeight: mb.barH
            exclusiveZone: mb.barH
            color: "transparent"
            WlrLayershell.namespace: "quickshell-menubar"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            Component.onCompleted: mb.barWins = mb.barWins.concat([bar])
            Component.onDestruction: mb.barWins = mb.barWins.filter(w => w !== bar)

            BarBlur {
                anchors.fill: parent
                z: -2
                screenW: bar.screen ? bar.screen.width : 1920
                screenH: bar.screen ? bar.screen.height : 1080
                monitor: Hyprland.monitorFor(bar.screen)
                fg: mb.fgR; fg2: mb.fgL
            }
            MouseArea {
                anchors.fill: parent
                z: -1
                enabled: mb.menuKind !== ""
                onPressed: mb.closeMenu()
            }

            Item {
                z: 100
                readonly property bool on: MenuPins.dragging && MenuPins.overBar && MenuPins.dragScreen === bar.modelData
                visible: opacity > 0.01
                opacity: on ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
                x: MenuPins.dragX - 13; y: (mb.barH - 26) / 2
                width: 26; height: 26
                Rectangle { anchors.fill: parent; radius: 13; color: Qt.rgba(mb.fg.r, mb.fg.g, mb.fg.b, 0.18) }
                Icon { anchors.centerIn: parent; name: MenuPins.dragIcon || "controlcenter"; size: 15; color: mb.fg; reactive: false }
            }

            Row {
                anchors.left: parent.left; anchors.leftMargin: 6
                height: parent.height
                spacing: 0

                BarBtn {
                    tint: mb.fgL
                    active: mb.menuKind === "apple" && mb.menuScreen === bar.modelData
                    menuKey: "apple"; menuScreen: bar.modelData
                    padX: 10
                    onClicked: x => mb.openMenu("apple", x, bar.modelData)
                    Icon { name: "lazure"; size: 17; color: mb.fgL; reactive: false }
                }
                BarBtn {
                    tint: mb.fgL
                    active: mb.menuKind === "app" && mb.menuScreen === bar.modelData
                    menuKey: "app"; menuScreen: bar.modelData
                    onClicked: x => mb.openMenu("app", x, bar.modelData)
                    Text {
                        text: mb.shownName
                        color: mb.fgL
                        font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
                    }
                }
                Repeater {
                    model: mb.menuTitles
                    delegate: BarBtn {
                        required property var modelData
                        tint: mb.fgL
                        active: mb.menuKind === modelData.k && mb.menuScreen === bar.modelData
                        menuKey: modelData.k; menuScreen: bar.modelData
                        onClicked: x => mb.openMenu(modelData.k, x, bar.modelData)
                        Text {
                            text: modelData.t
                            color: mb.fgL
                            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                        }
                    }
                }
            }

            Item {
                id: rightRow
                anchors.right: parent.right; anchors.rightMargin: 6
                height: parent.height
                width: totalW
                property bool trayOpen: false
                readonly property int trayCount: {
                    let n = 0
                    for (const it of SystemTray.items.values) if (it.status !== Status.Passive) n++
                    return n
                }

                property var wmap: ({})
                function setW(k, w) { if (wmap[k] === w) return; const o = Object.assign({}, wmap); o[k] = w; wmap = o }
                function posOf(k) {
                    let x = 0
                    for (const o of mb.order) { if (o === k) return x; x += wmap[o] || 0 }
                    return x
                }
                readonly property real totalW: { let x = 0; for (const o of mb.order) x += wmap[o] || 0; return x }

                readonly property bool dragHere: mb.dragKey !== "" && mb.dragSrc !== null && mb.dragSrc.Window.window === rightRow.Window.window
                function reorder() {
                    if (!dragHere) return
                    const key = mb.dragKey
                    if (mb.order.indexOf(key) < 0) return
                    const dragX = rightRow.mapFromItem(null, mb.dragSceneX, 0).x
                    const i = mb.order.indexOf(key)
                    let t = i
                    for (let j = i - 1; j >= 0; j--) {
                        if (dragX < posOf(mb.order[j]) + (wmap[mb.order[j]] || 0) / 2) t = j; else break
                    }
                    if (t === i) for (let j = i + 1; j < mb.order.length; j++) {
                        if (dragX > posOf(mb.order[j]) + (wmap[mb.order[j]] || 0) / 2) t = j; else break
                    }
                    if (t !== i) mb.moveKey(key, t)
                }
                Connections { target: mb; function onDragMoved() { rightRow.reorder() } }

                readonly property var comps: ({ rec: cmpRec, tray: cmpTray, search: cmpSearch, pins: cmpPins, sound: cmpSound, bluetooth: cmpBt,
                                                wifi: cmpWifi, battery: cmpBat, focus: cmpFocus, backups: cmpTm, cc: cmpCc, clock: cmpClock })

                Repeater {
                    id: slotRep
                    model: mb.defaultOrder
                    delegate: Item {
                        id: slot
                        required property string modelData
                        readonly property bool dragging: rightRow.dragHere && mb.dragKey === modelData
                        height: rightRow.height
                        width: ld.item ? ld.item.width : 0
                        x: rightRow.posOf(modelData)
                        z: dragging ? 20 : ((ld.item && ld.item.boost) ? 10 : 0)
                        onWidthChanged: rightRow.setW(modelData, width)
                        Component.onCompleted: rightRow.setW(modelData, width)
                        Behavior on x { enabled: !slot.dragging; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                        Loader {
                            id: ld
                            sourceComponent: rightRow.comps[slot.modelData]
                            x: slot.dragging ? rightRow.mapFromItem(null, mb.dragSceneX, 0).x - slot.x - slot.width / 2 : 0
                            scale: slot.dragging ? (mb.dragOut ? 0.8 : 1.12) : 1
                            opacity: slot.dragging ? (mb.dragOut ? 0.3 : 0.8) : 1
                            Behavior on x { enabled: !slot.dragging; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 140 } }
                            Behavior on opacity { NumberAnimation { duration: 140 } }
                        }
                    }
                }

                Component {
                    id: cmpRec
                    Row {
                        height: mb.barH
                        readonly property bool boost: shMa.containsMouse
                BarBtn {
                    dragKey: "rec"
                    visible: mb.recording || recDot.opacity > 0.01
                    onClicked: Quickshell.execDetached(["lazure-record-toggle"])
                    Item {
                        id: recDot
                        width: 9; height: 9
                        anchors.verticalCenter: parent.verticalCenter
                        opacity: mb.recording ? 1 : 0
                        scale: mb.recording ? 1 : 0.2
                        Behavior on opacity { NumberAnimation { duration: 220 } }
                        Behavior on scale { NumberAnimation { duration: 260; easing.type: Theme.ease(Easing.OutBack) } }
                        Rectangle {
                            id: dotCore
                            anchors.fill: parent; radius: 4.5; color: Theme.red
                            SequentialAnimation on opacity {
                                running: mb.recording; loops: Animation.Infinite
                                NumberAnimation { to: 0.45; duration: Theme.dur(900); easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1.0; duration: Theme.dur(900); easing.type: Easing.InOutSine }
                            }
                        }
                    }
                }

                Item {
                    id: shBox
                    height: mb.barH
                    width: mb.sharing ? shPill.width + 6 : 0
                    visible: width > 0.5
                    clip: false
                    Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    Rectangle {
                        id: shPill
                        anchors.verticalCenter: parent.verticalCenter
                        x: 3
                        width: 30
                        height: Math.min(mb.barH - 6, 22); radius: 7
                        color: "#7b5cf0"
                        opacity: mb.sharing ? 1 : 0
                        scale: mb.sharing ? 1 : 0.5
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                        Behavior on scale { NumberAnimation { duration: 260; easing.type: Theme.ease(Easing.OutBack) } }
                        Icon {
                            x: (30 - width) / 2
                            anchors.verticalCenter: parent.verticalCenter
                            name: "screenshare"; size: 17; color: "white"; reactive: false
                        }
                        MouseArea {
                            id: shMa
                            anchors.fill: parent; hoverEnabled: true
                        }
                        Rectangle {
                            id: shBubble
                            anchors.right: parent.left; anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            height: parent.height; radius: 7
                            width: shTxt.implicitWidth + 16
                            color: "#7b5cf0"
                            opacity: shMa.containsMouse && mb.sharers !== "" ? 1 : 0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: 140 } }
                            Text {
                                id: shTxt
                                anchors.centerIn: parent
                                text: mb.sharers
                                color: "white"
                                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                            }
                        }
                    }
                }

                Item {
                    id: capsBox
                    height: mb.barH
                    width: mb.caps ? 36 : 0
                    visible: width > 0.5
                    Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 3
                        width: 30; height: Math.min(mb.barH - 6, 22); radius: height / 2
                        color: Theme.blue
                        opacity: mb.caps ? 1 : 0
                        scale: mb.caps ? 1 : 0.5
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                        Behavior on scale { NumberAnimation { duration: 260; easing.type: Theme.ease(Easing.OutBack) } }
                        Icon { anchors.centerIn: parent; name: "capslock"; size: 13; color: "white"; reactive: false }
                    }
                }

                    }
                }

                Component {
                    id: cmpTray
                    Row {
                        height: mb.barH
                Item {
                    id: trayBox
                    height: parent.height
                    clip: true
                    width: rightRow.trayOpen ? trayRow.implicitWidth : 0
                    opacity: rightRow.trayOpen ? 1 : 0
                    visible: rightRow.trayOpen || width > 0.5
                    Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    Row {
                        id: trayRow
                        height: parent.height
                        Repeater {
                            model: SystemTray.items
                            delegate: Item {
                                id: tr
                                required property var modelData
                                readonly property bool live: modelData.status !== Status.Passive
                                visible: live
                                width: live ? 30 : 0; height: mb.barH
                                Rectangle {
                                    anchors.fill: parent; anchors.topMargin: 3; anchors.bottomMargin: 3
                                    radius: height / 2
                                    color: Qt.rgba(mb.fg.r, mb.fg.g, mb.fg.b, tma.pressed ? 0.22 : 0)
                                    Behavior on color { ColorAnimation { duration: 110 } }
                                }
                                Image {
                                    anchors.centerIn: parent
                                    width: 16; height: 16
                                    source: tr.modelData.icon
                                    sourceSize: Qt.size(32, 32)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                }
                                MouseArea {
                                    id: tma
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                    pressAndHoldInterval: 400
                                    preventStealing: mb.dragKey === "tray"
                                    onPressAndHold: m => { if (m.button === Qt.LeftButton) mb.dragBegin("tray", mapToItem(null, m.x, m.y).x, tr) }
                                    onPositionChanged: m => { if (mb.dragKey === "tray" && pressed) mb.dragUpdate(mapToItem(null, m.x, m.y).x) }
                                    onReleased: if (mb.dragKey === "tray") mb.dragEnd()
                                    onCanceled: if (mb.dragKey === "tray") mb.dragEnd()
                                    onClicked: m => {
                                        if (mb.dragBlock) { mb.closeMenu(); return }
                                        if (m.button === Qt.LeftButton && !tr.modelData.onlyMenu) { mb.closeMenu(); tr.modelData.activate(); return }
                                        if (m.button === Qt.MiddleButton) { mb.closeMenu(); tr.modelData.secondaryActivate(); return }
                                        mb.trayItem = tr.modelData
                                        mb.openMenu("tray", tr.mapToItem(null, 0, 0).x, bar.screen)
                                    }
                                }
                            }
                        }
                    }
                }
                BarBtn {
                    dragKey: "tray"
                    visible: rightRow.trayCount > 0
                    onClicked: rightRow.trayOpen = !rightRow.trayOpen
                    Item {
                        width: 12; height: 12
                        anchors.verticalCenter: parent.verticalCenter
                        rotation: rightRow.trayOpen ? 0 : 180
                        Behavior on rotation { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                        Icon { anchors.centerIn: parent; name: "chevron"; size: 12; color: mb.fg; reactive: false }
                    }
                }

                    }
                }

                Component {
                    id: cmpPins
                    Row {
                        id: pinsRow
                        height: mb.barH
                        readonly property bool hot: MenuPins.dragging && MenuPins.overBar && MenuPins.dragScreen === bar.modelData
                        Repeater {
                            model: MenuPins.extra
                            delegate: BarBtn {
                                id: pb
                                required property string modelData
                                dragKey: "pin:" + modelData
                                readonly property bool lifted: mb.dragKey === dragKey
                                opacity: lifted ? (mb.dragOut ? 0.3 : 0.8) : 1
                                scale: lifted ? (mb.dragOut ? 0.8 : 1.12) : 1
                                Behavior on scale { NumberAnimation { duration: 140 } }
                                Behavior on opacity { NumberAnimation { duration: 140 } }
                                onClicked: LocalIpc.run(["controlcenter", "activate", pb.modelData])
                                Icon {
                                    name: MenuPins.icons[pb.modelData] || "controlcenter"
                                    size: 15; color: mb.fg
                                    opacity: MenuPins.active[pb.modelData] === false ? 0.55 : 1
                                }
                            }
                        }
                        Item {
                            id: plusSlot
                            readonly property bool want: MenuPins.editing
                            height: mb.barH
                            width: want ? 30 : 0
                            clip: true
                            Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Rectangle {
                                anchors.centerIn: parent
                                width: 20; height: 20; radius: 10
                                scale: pinsRow.hot ? 1.25 : (plusSlot.want ? 1 : 0.4)
                                opacity: plusSlot.want ? 1 : 0
                                color: pinsRow.hot ? Theme.accent : Qt.rgba(mb.fg.r, mb.fg.g, mb.fg.b, 0.16)
                                border.width: 1; border.color: Qt.rgba(mb.fg.r, mb.fg.g, mb.fg.b, pinsRow.hot ? 0 : 0.45)
                                Behavior on scale { SpringAnimation { spring: Theme.springFastK; damping: Theme.springFastDamp; epsilon: 0.001 } }
                                Behavior on opacity { NumberAnimation { duration: 160 } }
                                Behavior on color { ColorAnimation { duration: 140 } }
                                Icon { anchors.centerIn: parent; name: "plus"; size: 11; color: pinsRow.hot ? "white" : mb.fg; reactive: false }
                            }
                        }
                    }
                }

                Component {
                    id: cmpSearch
                    Row {
                        height: mb.barH
                BarBtn {
                    dragKey: "search"
                    onClicked: mb.ipc("spotlight", "toggle")
                    Icon { name: "search"; size: 14; color: mb.fg }
                }

                    }
                }

                Component {
                    id: cmpSound
                    Row {
                        height: mb.barH
                BarBtn {
                    dragKey: "sound"
                    visible: MenuPins.has("sound")
                    onClicked: mb.ipc("controlcenter", "openSound")
                    Icon { name: mb.sndIcon; size: 15; color: mb.fg }
                }

                    }
                }

                Component {
                    id: cmpTm
                    Row {
                        height: mb.barH
                BarBtn {
                    dragKey: "backups"
                    visible: Backups.featureOn && (Backups.showMenu || Backups.running)
                    onClicked: mb.ipc("backups", "toggle")
                    Icon {
                        id: tmIc
                        name: "backups"; size: 15; color: Backups.failed ? Theme.red : mb.fg; reactive: false
                        RotationAnimation on rot { running: Backups.running; from: 0; to: -360; duration: Theme.dur(2000); loops: Animation.Infinite }
                        Connections { target: Backups; function onRunningChanged() { if (!Backups.running) tmIc.rot = 0 } }
                    }
                }

                    }
                }

                Component {
                    id: cmpFocus
                    Row {
                        height: mb.barH
                BarBtn {
                    dragKey: "focus"
                    visible: Focus.active
                    onClicked: mb.ipc("controlcenter", "openFocus")
                    Icon { name: Focus.icon; size: 14; color: mb.fg }
                }

                    }
                }

                Component {
                    id: cmpBt
                    Row {
                        height: mb.barH
                BarBtn {
                    dragKey: "bluetooth"
                    visible: MenuPins.has("bluetooth")
                    onClicked: mb.ipc("controlcenter", "openBluetooth")
                    Icon { name: "bluetooth"; size: 15; color: mb.fg; opacity: mb.btOn ? 1 : 0.4 }
                }

                    }
                }

                Component {
                    id: cmpWifi
                    Row {
                        height: mb.barH
                BarBtn {
                    dragKey: "wifi"
                    visible: MenuPins.has("wifi")
                    onClicked: mb.ipc("controlcenter", "openWifi")
                    Icon { name: mb.link === "eth" ? "ethernet" : mb.wifiIcon; size: 15; color: mb.fg; opacity: mb.link === "none" ? 0.4 : 1 }
                }

                    }
                }

                Component {
                    id: cmpBat
                    Row {
                        height: mb.barH
                BarBtn {
                    dragKey: "battery"
                    visible: mb.bat >= 0
                    onClicked: mb.ipc("controlcenter", "openBattery")
                    Text {
                        text: mb.bat + "%"
                        color: mb.bat <= 15 && mb.bstat !== "Charging" ? Theme.red : mb.fg
                        font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                    }
                    Item {
                        id: batIcon
                        width: 26; height: 12
                        anchors.verticalCenter: parent.verticalCenter
                        readonly property bool low: mb.bat <= 15 && mb.bstat !== "Charging"
                        Rectangle {
                            width: 23; height: 12; radius: 3.5
                            color: "transparent"
                            border.width: 1; border.color: Qt.rgba(mb.fg.r, mb.fg.g, mb.fg.b, 0.55)
                            Rectangle {
                                x: 2; y: 2
                                width: Math.max(2, (parent.width - 4) * mb.batStep / 100)
                                Behavior on width { NumberAnimation { duration: Theme.dur(400); easing.type: Easing.OutCubic } }
                                height: parent.height - 4
                                radius: 1.8
                                color: mb.bstat === "Charging" ? Theme.green : (batIcon.low ? Theme.red : mb.fg)
                            }
                        }
                        Rectangle {
                            x: 23.5; y: 4; width: 1.8; height: 4; radius: 0.9
                            color: Qt.rgba(mb.fg.r, mb.fg.g, mb.fg.b, 0.55)
                        }
                        Icon {
                            x: 5.5; anchors.verticalCenter: parent.verticalCenter
                            name: "bolt"; size: 9; reactive: false
                            color: Theme.dark ? "#000000" : "#ffffff"
                            opacity: mb.bstat === "Charging" ? 0.9 : 0
                            Behavior on opacity { NumberAnimation { duration: 250 } }
                        }
                    }
                }

                    }
                }

                Component {
                    id: cmpCc
                    Row {
                        height: mb.barH
                BarBtn {
                    dragKey: "cc"
                    pressOpen: true
                    active: LocalIpc.openPanel === "controlcenter"
                    onClicked: mb.ipc("controlcenter", "toggle")
                    Icon { name: "controlcenter"; size: 15; color: mb.fg }
                }

                    }
                }

                Component {
                    id: cmpClock
                    Row {
                        height: mb.barH
                BarBtn {
                    dragKey: "clock"
                    padX: 9
                    active: LocalIpc.openPanel === "notifcenter"
                    onClicked: mb.ipc("notifcenter", "toggle")
                    Text {
                        text: mb.clockText
                        color: mb.fg
                        font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                    }
                }
                    }
                }
            }
        }
    }

    LazyLoader {
        active: mb.menuKind !== ""

        PanelWindow {
            id: mwin
            readonly property int pad: 28
            readonly property real wantX: Math.max(6, mb.menuX)
            readonly property real winX: Math.max(0, wantX - pad)
            screen: mb.menuScreen
            anchors { top: true; left: true }
            margins { top: mb.barH + 3; left: winX }
            implicitWidth: sheet.width + (wantX - winX) + pad
            implicitHeight: sheet.height + pad + 6
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell-menu"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            mask: Region { item: sheet }

            HyprlandFocusGrab {
                id: grab
                windows: [mwin].concat(mb.barWins)
                active: false
                onCleared: mb.closeMenu()
            }
            Timer { running: true; interval: 80; onTriggered: grab.active = true }

            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: mb.closeMenu()
            }

            readonly property bool dk: Theme.dark
            readonly property color cText: dk ? Qt.rgba(1, 1, 1, 0.88) : Qt.rgba(0, 0, 0, 0.85)
            readonly property color cHint: dk ? Qt.rgba(1, 1, 1, 0.36) : Qt.rgba(0, 0, 0, 0.30)
            readonly property color cOff:  dk ? Qt.rgba(1, 1, 1, 0.26) : Qt.rgba(0, 0, 0, 0.26)
            readonly property color cSep:  dk ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.09)

            Repeater {
                model: 18
                Rectangle {
                    required property int index
                    readonly property int d: index + 1
                    x: sheet.x - d; y: sheet.y - d
                    width: sheet.width + 2 * d; height: sheet.height + 2 * d + Math.min(d, 6)
                    radius: sheet.radius + d
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(0, 0, 0, (mwin.dk ? 0.10 : 0.075) * Math.pow(1 - d / 19, 2) * sheet.opacity)
                }
            }

            Rectangle {
                id: sheet
                x: mwin.wantX - mwin.winX
                y: 0
                width: 270
                height: mcol.implicitHeight + 12
                radius: 13
                color: mwin.dk ? Qt.rgba(0.17, 0.17, 0.18, 0.86) : Qt.rgba(0.965, 0.965, 0.97, 0.86)
                border.width: 1
                border.color: mwin.dk ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.10)
                antialiasing: true
                opacity: 0
                Component.onCompleted: opacity = 1
                Behavior on opacity { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }

                Column {
                    id: mcol
                    x: 5; y: 6
                    width: parent.width - 10
                    spacing: 0

                    Repeater {
                        model: mb.entries

                        delegate: Item {
                            id: me
                            required property var modelData
                            readonly property bool isSep: modelData.id === "sep"
                            readonly property bool isTitle: modelData.id === "title"
                            readonly property bool off: !!modelData.disabled
                            readonly property bool asking: !!modelData.danger && mb.confirm === modelData.id
                            readonly property bool hot: !isSep && !isTitle && !off && (mma.containsMouse || asking)
                            width: mcol.width
                            height: isSep ? 11 : (isTitle ? 22 : 24)

                            Rectangle {
                                visible: me.isSep
                                x: 11; width: parent.width - 22
                                y: 5; height: 1
                                color: mwin.cSep
                            }
                            Rectangle {
                                visible: me.hot
                                anchors.fill: parent
                                radius: 7
                                color: me.asking ? Theme.danger : Theme.accent
                            }
                            Text {
                                visible: !me.isSep
                                x: 12
                                width: parent.width - 24 - (hintT.visible ? hintT.implicitWidth + 16 : 0)
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                text: me.asking ? Tr.t("Click again to confirm") : (me.modelData.text || "")
                                color: me.hot ? "white" : (me.isTitle || me.off ? (me.isTitle ? mwin.cHint : mwin.cOff) : mwin.cText)
                                font.family: Theme.font
                                font.pixelSize: me.isTitle ? 11 : 13
                                font.weight: me.isTitle ? Font.DemiBold : Font.Normal
                            }
                            Text {
                                id: hintT
                                visible: !me.isSep && !!(me.modelData.hint || me.modelData.key) && !me.asking
                                anchors.right: parent.right; anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: me.modelData.hint ? me.modelData.hint : (me.modelData.key ? mb.hintOf(me.modelData.key) : "")
                                color: me.hot ? Qt.rgba(1, 1, 1, 0.8) : (me.off ? mwin.cOff : mwin.cHint)
                                font.family: Theme.font; font.pixelSize: Theme.tBody
                                font.letterSpacing: 1.5
                            }
                            MouseArea {
                                id: mma
                                anchors.fill: parent
                                enabled: !me.isSep && !me.isTitle && !me.off
                                hoverEnabled: true
                                onClicked: mb.run(me.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
