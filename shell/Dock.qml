import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: dock

    readonly property var defaultPinned: [
        "lazure-files", "lazure-browser", "lazure-photos", "lazure-notes",
        "lazure-store", "kitty", "lazure-settings"
    ]
    property var pinnedList: defaultPinned

    readonly property int minSize: 32
    readonly property int maxSize: 96
    property int iconSize: 40
    readonly property var sizePresets: [32, 40, 56]
    function snapSize(n) {
        let b = sizePresets[0]
        for (const p of sizePresets) if (Math.abs(p - n) < Math.abs(b - n)) b = p
        return b
    }
    property int bottomMargin: 6
    property bool magnify: true
    property var recentList: []
    property bool showDivider: true
    property bool showDots: true
    property bool bounceOn: true
    property bool dragging: false
    property bool itemDragging: false
    property bool menuOpen: false
    property var menuItem: null
    property real menuU: 0
    readonly property real menuX: stage.rowX + menuU

    property string autoHide: "off"
    property var genie: null
    property bool overlap: false
    property bool hoverIn: false
    readonly property bool hidden: autoHide !== "off" && (autoHide === "always" || overlap)
                                   && !hoverIn && !dragging && !itemDragging && !menuOpen && !stackOpen
    property real hideShift: hidden ? (iconSize + 2 * padV + bottomMargin + 14) : 0
    Behavior on hideShift { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

    property var badges: ({})

    property bool stackOpen: false
    property real stackU: 0
    readonly property real stackX: stage.rowX + stackU
    property var stackFiles: []

    readonly property real gap: Math.round(iconSize * 0.39)
    readonly property real iconFill: 1.0
    readonly property real sepW: 17
    readonly property real padH: Math.round(iconSize * 0.26)
    property real magPad: 0
    Behavior on magPad { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    readonly property real padV: Math.round(iconSize * 0.34)
    property real magMax: 1.55
    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/lazure-settings"
    readonly property bool trashFull: trashWatch.item ? trashWatch.item.count > 0 : false
    Loader {
        id: trashWatch
        source: "TrashWatch.qml"
        onLoaded: item.path = Quickshell.env("HOME") + "/.local/share/Trash/files"
    }

    property real reservedZone: 60
    function updateZone() { if (!dragging) reservedZone = iconSize + 2 * padV + bottomMargin + 6 }
    onIconSizeChanged: updateZone()
    onBottomMarginChanged: updateZone()
    onDraggingChanged: updateZone()

    Behavior on iconSize { enabled: !dock.dragging; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    property string bounceKey: ""
    property bool bounceRun: false
    property real bounceY: 0

    function bounceFor(it) {
        if (!bounceOn || !it || it.kind !== "app" || it.wins.length > 0) return
        bounceKey = it.key
        bounceRun = true
        bounceTimeout.restart()
    }
    Timer { id: bounceTimeout; interval: 12000; onTriggered: dock.bounceRun = false }

    onItemsChanged: {
        Qt.callLater(noteRecent)
        if (!bounceRun) return
        for (const it of items)
            if (it.key === bounceKey && it.wins && it.wins.length > 0) { bounceRun = false; return }
    }

    SequentialAnimation {
        running: dock.bounceRun
        loops: Animation.Infinite
        alwaysRunToEnd: true
        NumberAnimation { target: dock; property: "bounceY"; to: dock.iconSize * 0.55
                          duration: 280; easing.type: Easing.OutQuad }
        NumberAnimation { target: dock; property: "bounceY"; to: 0
                          duration: 280; easing.type: Easing.InQuad }
        NumberAnimation { target: dock; property: "bounceY"; to: dock.iconSize * 0.12
                          duration: 90; easing.type: Easing.OutQuad }
        NumberAnimation { target: dock; property: "bounceY"; to: 0
                          duration: 90; easing.type: Easing.InQuad }
        PauseAnimation { duration: 120 }
        onRunningChanged: if (!running) { dock.bounceKey = ""; dock.bounceY = 0 }
    }

    FileView {
        id: sizeFile
        path: dock.stateDir + "/dock"
        watchChanges: true
        printErrors: false
        onFileChanged: sizeFile.reload()
        onLoaded: {
            if (dock.dragging) return
            const t = sizeFile.text()
            const s = t.match(/ICON_SIZE=(\d+)/)
            if (s) dock.iconSize = Math.max(dock.minSize, Math.min(dock.maxSize, parseInt(s[1])))
            const m = t.match(/MARGIN=(\d+)/)
            if (m) dock.bottomMargin = Math.max(0, Math.min(40, parseInt(m[1])))
        }
    }
    FileView {
        id: optsFile
        path: dock.stateDir + "/dock-opts"
        watchChanges: true
        printErrors: false
        onFileChanged: optsFile.reload()
        onLoaded: {
            const t = optsFile.text()
            const g = k => { const m = t.match(new RegExp("\\b" + k + "=(\\S+)")); return m ? m[1] : "" }
            const mag = parseFloat(g("mag"))
            if (!isNaN(mag)) dock.magMax = Math.max(1.1, Math.min(2.2, mag))
            dock.showDivider = g("divider") !== "off"
            dock.showDots = g("dots") !== "off"
            dock.bounceOn = g("bounce") !== "off"
        }
    }
    FileView {
        id: hoverFile
        path: dock.stateDir + "/dock-hover"
        watchChanges: true
        printErrors: false
        onFileChanged: hoverFile.reload()
        onLoaded: dock.magnify = hoverFile.text().trim() !== "off"
    }
    FileView {
        id: pinFile
        path: dock.stateDir + "/dock-pinned.json"
        printErrors: false
        onLoaded: {
            try {
                const a = JSON.parse(pinFile.text())
                if (Array.isArray(a)) dock.pinnedList = a.filter(x => typeof x === "string").map(x => x === "org.gnome.Nautilus" ? "lazure-files" : x)
            } catch (e) {}
        }
    }

    FileView {
        id: recentFile
        path: dock.stateDir + "/dock-recent.json"
        printErrors: false
        onLoaded: {
            try {
                const a = JSON.parse(recentFile.text())
                if (Array.isArray(a)) dock.recentList = a.filter(x => typeof x === "string")
            } catch (e) {}
        }
    }

    FileView {
        id: hideFile
        path: dock.stateDir + "/dock-autohide"
        watchChanges: true
        printErrors: false
        onFileChanged: hideFile.reload()
        onLoaded: {
            const t = hideFile.text().trim()
            dock.autoHide = (t === "always" || t === "smart") ? t : "off"
        }
    }

    IpcHandler {
        target: "dock"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function setBadge(app: string, count: int): void { dock.setBadge(app, count) }
        function clearBadge(app: string): void { dock.setBadge(app, 0) }
        function clearBadges(): void { dock.badges = ({}) }
        function debug(): string {
            return "magnify=" + dock.magnify + " dragging=" + dock.dragging + " itemDragging=" + dock.itemDragging
                 + " menuOpen=" + dock.menuOpen + " stackOpen=" + dock.stackOpen + " hidden=" + dock.hidden
                 + " items=" + dock.items.length + " seps=" + dock.sepCount + " iconSize=" + dock.iconSize
                 + " | hovered=" + hover.hovered + " mag=" + stage.mag + " u=" + Math.round(stage.u) + " w0=" + Math.round(stage.w0)
                 + " stageW=" + Math.round(stage.width) + " glassW=" + Math.round(glass.width)
        }
        function contains(x: int, y: int): bool {
            if (dock.hidden) return false
            const top = glass.y + (backdrop.screenH - win.height) - dock.iconSize * (dock.magMax - 1) - 8
            return x >= glass.x - 8 && x <= glass.x + glass.width + 8 && y >= top
        }
        function toggleStack(): void { dock.openStack(dock.stackU > 0 ? dock.stackU : stage.w0 / 2) }
    }

    onAutoHideChanged: {
        hoverIn = false
        if (autoHide === "smart") refreshOverlap()
        else overlap = false
    }
    Timer { id: hideTimer; interval: 400; onTriggered: dock.hoverIn = false }

    function refreshOverlap() {
        if (autoHide !== "smart") return
        Hyprland.refreshToplevels()
        Hyprland.refreshMonitors()
        overlapSoon.restart()
    }
    Timer { id: overlapSoon; interval: 120; onTriggered: dock.recomputeOverlap() }
    Timer { interval: 600; repeat: true; running: dock.autoHide === "smart"; onTriggered: dock.refreshOverlap() }
    Connections {
        target: Hyprland
        function onRawEvent(ev) { if (dock.autoHide === "smart") evTimer.restart() }
    }
    Timer { id: evTimer; interval: 80; onTriggered: dock.refreshOverlap() }

    function recomputeOverlap() {
        if (autoHide !== "smart") { overlap = false; return }
        const mon = Hyprland.monitorFor(win.screen)
        const mo = mon ? mon.lastIpcObject : null
        if (!mo || mo.height === undefined) return
        const sc = mo.scale || 1
        const mx = mo.x || 0, my = mo.y || 0
        const mw = mo.width / sc, mh = mo.height / sc
        const wsId = mon.activeWorkspace ? mon.activeWorkspace.id
                   : (mo.activeWorkspace ? mo.activeWorkspace.id : -1)
        const zoneTop = my + mh - (iconSize + 2 * padV + bottomMargin + 6)
        const dockL = mx + mw / 2 - glass.width / 2
        const dockR = dockL + glass.width
        let found = false
        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject
            if (!o || !o.at || !o.size) continue
            if (o.mapped === false || o.hidden === true) continue
            const id = t.workspace ? t.workspace.id : (o.workspace ? o.workspace.id : -99)
            if (id !== wsId) continue
            if (o.at[1] + o.size[1] > zoneTop && o.at[0] < dockR && o.at[0] + o.size[0] > dockL) { found = true; break }
        }
        overlap = found
    }

    function badgeKey(s) { return norm(s).replace(/\.desktop$/, "") }
    function badgeKeys(it) {
        const e = it.entry
        return [it.appId, it.pinKey, it.name, e ? e.id : "", e ? e.startupClass : ""]
            .map(badgeKey).filter(k => k !== "")
    }
    function badgeFor(it) {
        if (!it || it.kind !== "app") return 0
        const b = badges
        for (const k of badgeKeys(it)) if (b[k] > 0) return b[k]
        return 0
    }
    function setBadge(app, n) {
        const o = Object.assign({}, badges)
        const k = badgeKey(app)
        if (k === "") return
        if (n > 0) o[k] = n; else delete o[k]
        badges = o
    }
    function clearBadgeFor(it) {
        if (!it || it.kind !== "app") return
        const o = Object.assign({}, badges)
        let ch = false
        for (const k of badgeKeys(it)) if (o[k] !== undefined) { delete o[k]; ch = true }
        if (ch) badges = o
    }

    Process {
        id: stackProc
        command: ["sh", "-c", 'd="$HOME/Downloads"; [ -d "$d" ] || exit 0; find "$d" -mindepth 1 -maxdepth 1 -not -name ".*" -not -name "*.part" -not -name "*.crdownload" -printf "%T@\\t%y\\t%f\\n" 2>/dev/null | sort -rn | head -n 15']
        stdout: StdioCollector { onStreamFinished: dock.parseStack(text) }
    }
    function parseStack(t) {
        const out = []
        const base = Quickshell.env("HOME") + "/Downloads/"
        for (const l of t.split("\n")) {
            const p = l.split("\t")
            if (p.length < 3) continue
            const name = p.slice(2).join("\t")
            out.push({ name: name, isDir: p[1] === "d", path: base + name })
        }
        stackFiles = out
        if (stackPending) { stackPending = false; stackOpen = true }
    }
    property bool stackPending: false
    function openStack(cu) {
        if (stackOpen || stackPending) { stackOpen = false; stackPending = false; return }
        menuOpen = false
        stackU = cu
        stackPending = true
        if (!stackProc.running) stackProc.running = true
        stackSafety.restart()
    }
    Timer { id: stackSafety; interval: 700; onTriggered: if (dock.stackPending) { dock.stackPending = false; dock.stackOpen = true } }
    function fileExt(n) { const i = n.lastIndexOf("."); return i > 0 ? n.slice(i + 1).toLowerCase() : "" }
    function isImageFile(f) { return !f.isDir && ["png", "jpg", "jpeg", "webp", "gif", "bmp"].indexOf(fileExt(f.name)) >= 0 }
    function fileIconName(f) {
        if (f.isDir) return "folder"
        const e = fileExt(f.name)
        if (e === "pdf") return "application-pdf"
        if (["heic", "heif", "tif", "tiff", "svg", "avif", "raw"].indexOf(e) >= 0) return "image-x-generic"
        if (["zip", "tar", "gz", "xz", "bz2", "7z", "rar", "deb", "rpm", "appimage"].indexOf(e) >= 0) return "package-x-generic"
        if (["mp3", "flac", "ogg", "wav", "m4a", "opus"].indexOf(e) >= 0) return "audio-x-generic"
        if (["mp4", "mkv", "webm", "mov", "avi"].indexOf(e) >= 0) return "video-x-generic"
        if (["doc", "docx", "odt", "rtf"].indexOf(e) >= 0) return "x-office-document"
        if (["xls", "xlsx", "ods", "csv"].indexOf(e) >= 0) return "x-office-spreadsheet"
        if (["ppt", "pptx", "odp"].indexOf(e) >= 0) return "x-office-presentation"
        return "text-x-generic"
    }
    function fileSrc(f) {
        if (isImageFile(f)) return "file://" + f.path.split("/").map(encodeURIComponent).join("/")
        return Quickshell.iconPath(fileIconName(f), "text-x-generic")
    }
    function openFile(f) {
        stackOpen = false
        Quickshell.execDetached(["xdg-open", f.path])
    }

    function folderClicked(it, cu) {
        menuOpen = false
        if (it.key === "downloads") openStack(cu)
        else { stackOpen = false; Quickshell.execDetached(it.cmd) }
    }

    function dropFiles(it, urls) {
        if (!urls || urls.length === 0) return
        if (it.key === "trash") { Quickshell.execDetached(["gio", "trash", "--"].concat(urls)); return }
        if (it.kind !== "app") return
        bounceFor(it)
        if (it.entry) Quickshell.execDetached(["gtk-launch", it.entry.id].concat(urls))
        else Quickshell.execDetached([it.appId].concat(urls))
    }

    function saveSize() {
        Quickshell.execDetached(["sh", "-c",
            'mkdir -p "$2" && printf "ICON_SIZE=%s\\nMARGIN=%s\\n" "$1" "$3" > "$2/dock"',
            "_", String(dock.iconSize), dock.stateDir, String(dock.bottomMargin)])
    }
    function savePinned() {
        Quickshell.execDetached(["sh", "-c",
            'mkdir -p "$2" && printf "%s" "$1" > "$2/dock-pinned.json"',
            "_", JSON.stringify(dock.pinnedList), dock.stateDir])
    }

    property real dragY0: 0
    property int dragSize0: 40
    function dragStart(y) { dragY0 = y; dragSize0 = iconSize; dragging = true }
    function dragMove(y) {
        if (!dragging) return
        iconSize = Math.max(minSize, Math.min(maxSize, Math.round(dragSize0 + (dragY0 - y))))
    }
    function dragEnd() {
        if (!dragging) return
        dragging = false
        saveSize()
    }

    function setPinned(list) { pinnedList = list; savePinned() }
    function setRecent(list) {
        recentList = list
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$2" && printf "%s" "$1" > "$2/dock-recent.json"', "_", JSON.stringify(list), stateDir])
    }
    function forgetRecent(it) { setRecent(recentList.filter(k => k !== it.appId)) }
    function noteRecent() {
        const run = items.filter(x => x.kind === "app" && !x.pinned && x.wins.length > 0 && (x.entry ? !x.entry.noDisplay : !!fallbackApps[x.appId]))
        const add = run.map(x => x.appId).filter(k => recentList.indexOf(k) < 0)
        if (add.length === 0) return
        const list = recentList.concat(add)
        let over = items.length + 1 - Math.floor(win.width / (iconSize + gap))
        const live = run.map(x => x.appId)
        setRecent(list.filter(k => live.indexOf(k) >= 0 || over-- <= 0))
    }

    property int dragFrom: -1
    property int dragTo: -1
    property bool overTrash: false
    readonly property int pinnedCount: { let n = 0; for (const it of items) if (it.pinned) n++; return n }
    function slotCenter(i) { return i * (iconSize + gap) - (items[i] ? items[i].sepsBefore || 0 : 0) * (iconSize - sepW) + iconSize / 2 }
    function dragUpdate(it, sx, sy) {
        const u = sx - (stage.width - stage.w0) / 2
        const ti = items.findIndex(x => x.key === "trash")
        const inBand = sy > glass.y - iconSize * 0.8
        overTrash = inBand && ti >= 0 && Math.abs(u - slotCenter(ti)) < iconSize * 0.7
        if (!inBand || overTrash) { dragTo = dragFrom; return }
        const t = Math.round((u - iconSize / 2) / (iconSize + gap))
        if (!it.pinned && t > pinnedCount) { dragTo = dragFrom; return }
        dragTo = Math.max(0, Math.min(it.pinned ? pinnedCount - 1 : pinnedCount, t))
    }
    function shiftFor(i) {
        if (!itemDragging || dragFrom < 0 || i === dragFrom || dragTo === dragFrom) return 0
        const s = iconSize + gap
        if (dragFrom < dragTo && i > dragFrom && i <= dragTo) return -s
        if (dragTo < dragFrom && i >= dragTo && i < dragFrom) return s
        return 0
    }
    function dropItem(it, x, y) {
        const key = it.pinKey
        const toTrash = overTrash, to = dragTo, from = dragFrom
        dragFrom = -1; dragTo = -1; overTrash = false
        if (toTrash) {
            if (it.pinned) setPinned(pinnedList.filter(k => k !== key))
            else forgetRecent(it)
            return
        }
        if (to < 0 || to === from) return
        const vis = items.filter(x => x.pinned).map(x => x.pinKey)
        const hidden = pinnedList.filter(k => vis.indexOf(k) < 0 && k !== key)
        const list = vis.filter(k => k !== key)
        list.splice(Math.min(to, list.length), 0, key)
        setPinned(list.concat(hidden))
    }

    function openMenu(it, cu) {
        if (it.kind === "sep") it = { kind: "dockopts" }
        else if (it.kind !== "app") return
        stackOpen = false
        menuItem = it
        menuU = cu
        menuOpen = true
    }

    function launch(it) {
        bounceFor(it)
        if (it.entry) it.entry.execute()
        else if (it.appId) Quickshell.execDetached([it.appId])
    }

    readonly property var menuEntries: {
        const it = menuItem
        if (!it) return []
        if (it.kind === "dockopts") return [
            { id: "dhide", text: autoHide !== "off" ? Tr.t("Turn Hiding Off") : Tr.t("Turn Hiding On") },
            { id: "dmag",  text: magnify ? Tr.t("Turn Magnification Off") : Tr.t("Turn Magnification On") },
            { id: "sep" },
            { id: "dsettings", text: Tr.t("Dock Settings…") }
        ]
        const out = []
        if (it.wins.length > 0) {
            for (let i = 0; i < it.wins.length && i < 6; i++)
                out.push({ id: "win", text: it.wins[i].title || it.name, win: it.wins[i], check: it.wins[i].activated })
            out.push({ id: "sep" })
            out.push({ id: "expose", text: Tr.t("Show All Windows") })
        }
        out.push({ id: "open", text: it.wins.length > 0 ? Tr.t("New Window") : Tr.t("Open") })
        out.push({ id: "sep" })
        out.push({ id: "pin", text: it.pinned ? Tr.t("Remove from Dock") : Tr.t("Keep in Dock") })
        if (!it.pinned && it.wins.length === 0) out.push({ id: "forget", text: Tr.t("Remove from Dock") })
        if (it.wins.length > 0) {
            out.push({ id: "sep" })
            out.push({ id: "hide", text: Tr.t("Hide") })
            out.push({ id: "quit", text: Tr.t("Quit") })
        }
        return out
    }
    FontMetrics { id: menuFm; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium }
    readonly property real menuW: {
        let m = 0
        for (const e of menuEntries) if (e.text) m = Math.max(m, menuFm.advanceWidth(e.text))
        return Math.max(170, Math.min(320, m + 52))
    }

    function menuAction(e) {
        const it = menuItem
        menuOpen = false
        if (!it) return
        if (e.id === "dhide") { autoHide = autoHide !== "off" ? "off" : "always"; Quickshell.execDetached(["lazure-dock-set-autohide", autoHide]); return }
        if (e.id === "dmag") { magnify = !magnify; Quickshell.execDetached(["lazure-dock-set-hover", magnify ? "on" : "off"]); return }
        if (e.id === "dsettings") { LocalIpc.run(["settings", "openPage", "dock"]); return }
        if (e.id === "open") launch(it)
        else if (e.id === "win") Reveal.activate(e.win)
        else if (e.id === "expose") LocalIpc.run(["mission", "appOf", winKey(it.wins[0])])
        else if (e.id === "quit") { for (const w of it.wins) w.close() }
        else if (e.id === "hide") {
            const hs = Hyprland.toplevels.values
            const ws = Hyprland.focusedWorkspace
            const anim = [], cmds = []
            for (const w of it.wins) {
                const h = hs.find(x => x.wayland === w)
                if (!h) continue
                const a = "0x" + String(h.address).replace(/^0x/, "")
                if (dock.genie && h.workspace && ws && h.workspace.id === ws.id) anim.push(a)
                else cmds.push("dispatch movetoworkspacesilent special:minimized," + "address:" + a + " ; dispatch setprop address:" + a + " no_focus 1")
            }
            if (cmds.length) Quickshell.execDetached(["hyprctl", "--batch", cmds.join(" ; ")])
            if (anim.length) dock.genie.minimizeAll(anim)
            if (cmds.length && dock.genie) dock.genie.syncMins()
        }
        else if (e.id === "forget") forgetRecent(it)
        else if (e.id === "pin") {
            if (it.pinned) setPinned(pinnedList.filter(k => k !== it.pinKey))
            else setPinned(pinnedList.concat([it.pinKey]))
        }
    }

    function lookup(name) { return DesktopEntries.byId(name) || DesktopEntries.heuristicLookup(name) }
    function norm(s) { return (s || "").toString().toLowerCase() }
    function winKey(t) {
        if (norm(t.appId).indexOf("quickshell") >= 0) {
            const ti = t.title || ""
            if (ti.indexOf("Calendar") === 0) return "lazure-calendar"
            if (ti.indexOf("System Settings") === 0) return "lazure-settings"
            if (ti.indexOf("About This Computer") === 0) return ""
            if (ti.indexOf("Calculator") === 0) return "lazure-calculator"
            if (ti.indexOf("Notes") === 0) return "lazure-notes"
            if (ti.indexOf("Reminders") === 0) return "lazure-reminders"
            if (ti === "Clock") return "lazure-clock"
            if (ti.indexOf("Weather") === 0) return "lazure-weather"
            if (ti.indexOf("Activity Monitor") === 0) return "lazure-activity"
            if (ti.indexOf("Preview") === 0) return "lazure-preview"
            if (ti === "Photos") return "lazure-photos"
            if (ti === "Files") return "lazure-files"
            if (ti === "Store") return "lazure-store"
            if (ti === "Backups") return "lazure-backups"
        }
        return t.appId
    }
    readonly property var fallbackApps: ({
        "lazure-calendar": { name: "Calendar", icon: "lazure-calendar" },
        "lazure-settings": { name: "System Settings", icon: "lazure-settings" },
        "lazure-calculator": { name: "Calculator", icon: "lazure-calculator" },
        "lazure-notes": { name: "Notes", icon: "lazure-notes" },
        "lazure-reminders": { name: "Reminders", icon: "lazure-reminders" },
        "lazure-clock": { name: Tr.t("Clock"), icon: "lazure-clock" },
        "lazure-weather": { name: "Weather", icon: "lazure-weather" },
        "lazure-activity": { name: "Activity Monitor", icon: "lazure-activity" },
        "lazure-preview": { name: "Preview", icon: "lazure-preview" },
        "lazure-photos": { name: "Photos", icon: "lazure-photos" },
        "lazure-files": { name: "Files", icon: "lazure-files" },
        "lazure-store": { name: "Store", icon: "lazure-store" },
        "lazure-backups": { name: "Backups", icon: "lazure-backups" }
    })
    function pointAt(it, dx) {
        const p = it.mapToItem(null, dx, 0)
        const sh = win.screen ? win.screen.height : 0
        return { x: p.x, y: sh - win.height + glass.y + glass.height / 2 }
    }
    function minRect(addr, screen) {
        if (win.screen !== screen) return null
        const it = itemRep.itemAt(items.findIndex(x => x.kind === "min" && x.addr === addr))
        if (!it) return null
        const p = it.mapToItem(null, it.width / 2, it.height - it.iconSize * it.fa / 2)
        const y0 = screen.height - win.height
        return { cx: p.x, cy: y0 + p.y, box: it.thumbSize, top: y0 + glass.y }
    }
    readonly property int slotIdx: genie && genie.flying !== "" ? items.findIndex(x => x.kind === "min" && x.addr === genie.flying) : -1
    readonly property real slotCut: slotIdx >= 0 ? (1 - genie.slotK) * (iconSize + gap) : 0
    function iconPoint(tl) {
        for (let i = 0; i < items.length; i++) {
            const w = items[i].wins
            if (!w) continue
            let hit = false
            for (let j = 0; j < w.length; j++) if (w[j] === tl) hit = true
            if (!hit) continue
            const it = itemRep.itemAt(i)
            if (!it) return null
            return pointAt(it, it.width / 2)
        }
        return null
    }
    function matches(entry, appId) {
        const a = norm(appId)
        if (a === "") return false
        const id = norm(entry.id)
        if (a === id || norm(entry.startupClass) === a) return true
        return id.endsWith("." + a)
    }

    property var iconNorm: ({})
    readonly property var normPaths: {
        const out = [], seen = {}
        for (const it of items) {
            if (it.kind !== "app" && it.kind !== "folder") continue
            const p = Theme.appIcon(it.icon).toString().replace(/^file:\/\//, "")
            if (p.charAt(0) === "/" && !seen[p]) { seen[p] = 1; out.push(p) }
        }
        return out
    }
    function normOf(src) {
        const v = iconNorm[(src || "").toString().replace(/^file:\/\//, "")]
        return v !== undefined ? v : 0
    }
    onNormPathsChanged: normT.restart()
    Timer { id: normT; interval: 500; onTriggered: if (dock.normPaths.length > 0) { normProc.command = ["lazure-icon-bbox"].concat(dock.normPaths); normProc.running = true } }
    Process {
        id: normProc
        stdout: StdioCollector {
            onStreamFinished: {
                const m = Object.assign({}, dock.iconNorm)
                for (const line of text.split("\n")) {
                    const t = line.split("\t")
                    const v = parseFloat(t[1])
                    if (t.length === 2 && v > 0.05) m[t[0]] = v
                }
                dock.iconNorm = m
            }
        }
    }

    readonly property var items: {
        const tl = ToplevelManager.toplevels.values
        const used = {}
        const out = []
        for (const name of pinnedList) {
            const e = lookup(name)
            if (!e) continue
            const wins = []
            for (let i = 0; i < tl.length; i++)
                if (matches(e, winKey(tl[i]))) { wins.push(tl[i]); used[i] = true }
            out.push({ kind: "app", key: "p:" + name, pinKey: name, pinned: true,
                       entry: e, appId: e.id, name: e.name, icon: e.icon, wins: wins })
        }
        const extra = {}
        const extras = []
        const addExtra = id => {
            const e = lookup(id)
            extra[id] = { kind: "app", key: "r:" + id, pinKey: e ? e.id : id, pinned: false,
                          entry: e, appId: id,
                          name: e ? e.name : (fallbackApps[id] ? fallbackApps[id].name : id),
                          icon: e ? e.icon : (fallbackApps[id] ? fallbackApps[id].icon : id), wins: [] }
            extras.push(extra[id])
        }
        for (const id of recentList) {
            const e = lookup(id)
            if (extra[id] || (!e && !fallbackApps[id]) || out.some(x => x.appId === (e ? e.id : id))) continue
            addExtra(id)
        }
        for (let i = 0; i < tl.length; i++) {
            if (used[i]) continue
            const id = winKey(tl[i])
            if (!id) continue
            if (!extra[id]) addExtra(id)
            extra[id].wins.push(tl[i])
        }
        if (extras.length > 0) {
            if (showDivider && out.length > 0) out.push({ kind: "div", key: "div" })
            for (const x of extras) out.push(x)
        }
        out.push({ kind: "sep", key: "sep" })
        out.push({ kind: "folder", key: "downloads", name: Tr.t("Downloads"), icon: "folder-download",
                   cmd: ["lazure-files", Quickshell.env("HOME") + "/Downloads"] })
        if (genie) {
            const _r = genie.minsRev
            const ms = Object.keys(genie.mins).map(a => ({ a: a, m: genie.mins[a] })).sort((x, y) => x.m.seq - y.m.seq)
            for (const o of ms) {
                const id = winKey({ appId: o.m.cls, title: o.m.title }) || o.m.cls
                const e = lookup(id)
                out.push({ kind: "min", key: "min:" + o.a, addr: o.a, name: o.m.title || (e ? e.name : id),
                           icon: e ? e.icon : (fallbackApps[id] ? fallbackApps[id].icon : id),
                           thumb: genie.cacheDir + "/" + o.a + ".png", seq: o.m.seq })
            }
        }
        if (showDivider && out.length > 0) out.push({ kind: "div", key: "divtrash" })
        out.push({ kind: "folder", key: "trash", name: Tr.t("Trash"),
                   icon: dock.trashFull ? "lazure-trash-full" : "lazure-trash",
                   cmd: ["lazure-files", "trash:///"] })
        let n = 0
        for (const it of out) {
            it.sepsBefore = n
            if (it.kind === "sep" || it.kind === "div") n++
        }
        return out
    }
    readonly property int sepCount: {
        let n = 0
        for (const it of items) if (it.kind === "sep" || it.kind === "div") n++
        return n
    }

    PanelWindow {
        id: win
        anchors { bottom: true; left: true; right: true }
        implicitHeight: dock.maxSize * dock.magMax + 100 + 320
        color: "transparent"
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: dock.autoHide === "off" ? dock.reservedZone : 0
        WlrLayershell.namespace: "quickshell-dock"
        WlrLayershell.layer: WlrLayer.Top

        mask: Region {
            item: (dock.dragging || dock.itemDragging || dock.menuOpen || dock.stackOpen) ? stage
                : (dock.hidden ? edge : hit)
        }

        Backdrop { id: backdrop; active: !Theme.refractWin; screenW: win.screen ? win.screen.width : 1920; screenH: win.screen ? win.screen.height : 1080 }
        WindowBackdrop {
            id: wbd
            active: win.visible
            screenW: win.screen ? win.screen.width : 1920; screenH: win.screen ? win.screen.height : 1080
            screenX: win.screen ? win.screen.x : 0; screenY: win.screen ? win.screen.y : 0
            readonly property real band: (dock.menuOpen || dock.stackOpen) ? win.height : dock.maxSize * dock.magMax + 100
            roi: Qt.rect(0, screenH - band, screenW, band)
        }

        Item {
            id: stage
            anchors.fill: parent

            property bool iconLensCtx: true
            property var iconLensSrc: Theme.refractWin ? wbd : backdrop
            property real iconLensBaseX: 0
            property real iconLensBaseY: backdrop.screenH - win.height

            MouseArea {
                anchors.fill: parent
                enabled: dock.menuOpen || dock.stackOpen
                acceptedButtons: Qt.AllButtons
                onPressed: { dock.menuOpen = false; dock.stackOpen = false }
            }

            HoverHandler {
                id: hover
                onHoveredChanged: {
                    if (hovered) {
                        hideTimer.stop(); dock.hoverIn = true
                        if (point.pressedButtons === 0) {
                            dock.itemDragging = false
                            if (dock.dragging) dock.dragEnd()
                        }
                    } else hideTimer.restart()
                }
            }

            Item {
                id: edge
                x: glass.x - 80; width: glass.width + 160
                y: stage.height - 3; height: 3
            }

            readonly property real w0: dock.items.length * (dock.iconSize + dock.gap) - dock.gap
                                       - dock.sepCount * (dock.iconSize - dock.sepW) - dock.slotCut
            readonly property real u: hover.point.position.x - (width - w0) / 2
            readonly property real rowX: (width - w0) / 2
            readonly property bool mag: hover.hovered && dock.magnify && !dock.dragging
                                        && !dock.itemDragging && !dock.menuOpen && !dock.stackOpen
            onMagChanged: dock.magPad = mag ? Math.round(dock.iconSize * 0.10) : 0

            Item {
                id: hit
                readonly property real ovf: stage.mag ? dock.iconSize * (dock.magMax - 1) + 8 : 0
                readonly property real extra: dock.autoHide !== "off" ? dock.bottomMargin : 0
                x: glass.x; width: glass.width
                y: stage.height - glass.height - dock.bottomMargin - ovf
                height: glass.height + ovf + extra
            }

            Glass {
                id: glass
                legible: false
                fill: Theme.glassDock
                lensAmp: 30
                blur: 1.8
                rim: 1.35
                lensSource: Theme.refractWin ? wbd : backdrop
                lensX: x
                lensY: y + backdrop.screenH - win.height
                height: dock.iconSize + 2 * dock.padV
                width: row.width + 2 * (dock.padH + dock.magPad)
                x: (stage.width - width) / 2
                y: stage.height - height - dock.bottomMargin + dock.hideShift
                radius: Math.min(height / 2, dock.iconSize * 0.20 + dock.padV)

                Row {
                    id: row
                    spacing: dock.gap
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: dock.padV

                    Repeater {
                        id: itemRep
                        model: ScriptModel { values: dock.items; objectProp: "key" }
                        delegate: DockItem {
                            genie: dock.genie
                            iconSize: dock.iconSize
                            slotShift: dock.slotIdx >= 0 && index > dock.slotIdx ? dock.slotCut : 0
                            fill: dock.iconFill
                            norm: dock.normOf(Theme.appIcon(modelData.icon))
                            gap: dock.gap
                            sepW: dock.sepW
                            padV: dock.padV
                            magMax: dock.magMax
                            magOn: stage.mag
                            showDot: dock.showDots
                            mouseU: stage.u
                            dragging: dock.dragging || dock.menuOpen || dock.stackOpen
                            onDragStarted: sy => dock.dragStart(sy)
                            onDragMoved: sy => dock.dragMove(sy)
                            onDragEnded: dock.dragEnd()
                            onReorderStarted: { dock.dragFrom = index; dock.dragTo = index; dock.itemDragging = true }
                            onReorderMoved: (sx, sy) => dock.dragUpdate(modelData, sx, sy)
                            onReorderEnded: (sx, sy) => { dock.itemDragging = false; dock.dropItem(modelData, sx, sy) }
                            onReorderCanceled: { dock.itemDragging = false; dock.dragFrom = -1; dock.dragTo = -1; dock.overTrash = false }
                            shiftX: dock.shiftFor(index)
                            animShift: dock.itemDragging
                            hot: dock.overTrash && modelData.key === "trash"
                            onContextRequested: cx => dock.openMenu(modelData, cx)
                            bounceOffset: dock.bounceKey === modelData.key ? dock.bounceY : 0
                            badge: dock.badgeFor(modelData)
                            onLaunched: { dock.bounceFor(modelData); dock.clearBadgeFor(modelData) }
                            onActivated: dock.clearBadgeFor(modelData)
                            onFolderRequested: cx => dock.folderClicked(modelData, cx)
                            onFilesDropped: urls => dock.dropFiles(modelData, urls)
                        }
                    }
                }
            }

            Glass {
                visible: dock.dragging
                width: 64; height: 26; radius: 13
                x: glass.x + (glass.width - width) / 2
                y: glass.y - height - 10
                Text {
                    anchors.centerIn: parent
                    text: dock.iconSize + " px"
                    color: Theme.fg
                    font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                }
            }

            Item {
                id: menuBox
                readonly property color tint: Theme.dark ? Qt.rgba(0.13, 0.13, 0.15, 0.55) : Qt.rgba(0.97, 0.97, 0.98, 0.62)
                visible: opacity > 0.01
                opacity: dock.menuOpen ? 1 : 0
                scale: dock.menuOpen ? 1 : 0.94
                transformOrigin: Item.Bottom
                Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                Behavior on scale { SpringAnimation { spring: Theme.springK; damping: Theme.springDamp; epsilon: 0.0005 } }
                width: dock.menuW
                height: menu.height + 9
                x: Math.max(8, Math.min(stage.width - width - 8, dock.menuX - width / 2))
                y: glass.y - height - 4

                Glass {
                    id: menu
                    width: parent.width
                    height: mcol.implicitHeight + 12
                    radius: 13
                    Rectangle { anchors.fill: parent; radius: 13; color: menuBox.tint }

                    Column {
                        id: mcol
                        x: 6; y: 6
                        width: parent.width - 12
                        spacing: 0

                        Repeater {
                            model: dock.menuEntries
                            delegate: Item {
                                id: me
                                required property var modelData
                                readonly property bool isSep: modelData.id === "sep"
                                width: mcol.width
                                height: isSep ? 11 : 26

                                Rectangle {
                                    visible: me.isSep
                                    x: 8; y: 5; width: parent.width - 16; height: 1
                                    color: Theme.stroke
                                }
                                Rectangle {
                                    visible: !me.isSep && mma.containsMouse
                                    anchors.fill: parent
                                    radius: 7
                                    color: Theme.accent
                                }
                                Icon {
                                    visible: !me.isSep && !!me.modelData.check
                                    x: 9
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "check"; size: 11; reactive: false
                                    color: mma.containsMouse ? "white" : Theme.fg
                                }
                                Text {
                                    visible: !me.isSep
                                    x: 26; width: parent.width - 36
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    text: me.modelData.text || ""
                                    color: mma.containsMouse ? "white" : Theme.fg
                                    font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                                }
                                MouseArea {
                                    id: mma
                                    anchors.fill: parent
                                    enabled: !me.isSep
                                    hoverEnabled: true
                                    onClicked: dock.menuAction(me.modelData)
                                }
                            }
                        }
                    }
                }

                Canvas {
                    id: tail
                    width: 18; height: 9
                    y: menu.height - 0.5
                    x: Math.max(menu.radius, Math.min(parent.width - menu.radius - width, dock.menuX - menuBox.x - width / 2))
                    onPaint: {
                        const c = getContext("2d")
                        c.reset()
                        c.fillStyle = menuBox.tint
                        c.beginPath(); c.moveTo(0, 0); c.lineTo(width, 0); c.lineTo(width / 2, height); c.closePath(); c.fill()
                        c.strokeStyle = Theme.stroke; c.lineWidth = 1
                        c.beginPath(); c.moveTo(0, 0.5); c.lineTo(width / 2, height - 0.5); c.lineTo(width, 0.5); c.stroke()
                    }
                    Connections { target: Theme; function onDarkChanged() { tail.requestPaint() } }
                }
            }

            Glass {
                id: stack
                readonly property real cell: 104
                readonly property int perRow: 5
                readonly property int rowsMax: Math.max(1, Math.min(3,
                    Math.floor((glass.y - 20 - 8 - 62) / cell)))
                readonly property var shownFiles: dock.stackFiles.slice(0, perRow * rowsMax)
                readonly property int n: shownFiles.length
                readonly property int cols: Math.max(2, Math.min(perRow, n))
                readonly property int rows: Math.max(1, Math.ceil(n / perRow))

                visible: opacity > 0.01
                opacity: dock.stackOpen ? 1 : 0
                scale: dock.stackOpen ? 1 : 0.92
                transformOrigin: Item.Bottom
                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                width: cols * cell + 28
                height: 48 + (n === 0 ? 56 : rows * cell) + 14
                radius: 24
                x: Math.max(8, Math.min(stage.width - width - 8, dock.stackX - width / 2))
                y: Math.max(8, glass.y - height - 20)

                MouseArea { anchors.fill: parent }

                Text {
                    x: 20; y: 14
                    text: Tr.t("Downloads")
                    color: Theme.fg
                    font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold
                }
                Text {
                    anchors.right: parent.right; anchors.rightMargin: 20
                    y: 15
                    text: Tr.t("Show in Files")
                    color: openMa.containsMouse ? Theme.fg : Theme.accent
                    font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                    MouseArea {
                        id: openMa
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        onClicked: {
                            dock.stackOpen = false
                            Quickshell.execDetached(["lazure-files", Quickshell.env("HOME") + "/Downloads"])
                        }
                    }
                }

                Text {
                    visible: stack.n === 0
                    x: 0; y: 48
                    width: parent.width; height: 56
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: Tr.t("Downloads is empty")
                    color: Theme.fg2
                    font.family: Theme.font; font.pixelSize: Theme.tBody
                }

                Item {
                    x: 14; y: 48
                    width: stack.perRow * stack.cell; height: stack.rows * stack.cell

                    Repeater {
                        model: stack.shownFiles

                        delegate: Item {
                            id: fcell
                            required property var modelData
                            required property int index
                            x: (index % stack.perRow) * stack.cell
                            y: Math.floor(index / stack.perRow) * stack.cell
                            width: stack.cell; height: stack.cell

                            Rectangle {
                                anchors.fill: parent; anchors.margins: 3
                                radius: 14
                                color: Qt.rgba(1, 1, 1, 0.16)
                                opacity: fma.containsMouse ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 100 } }
                            }
                            Image {
                                x: (parent.width - 60) / 2; y: 10
                                width: 60; height: 60
                                source: dock.fileSrc(fcell.modelData)
                                sourceSize: Qt.size(128, 128)
                                fillMode: dock.isImageFile(fcell.modelData) ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                                smooth: true; mipmap: true
                                asynchronous: true
                            }
                            Text {
                                x: 6; y: 74
                                width: parent.width - 12
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideMiddle
                                text: fcell.modelData.name
                                color: Theme.fg
                                font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                            }
                            MouseArea {
                                id: fma
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: dock.openFile(fcell.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
