import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: sa
    property bool shown: false

    property bool ready: false
    property string busy: ""
    property string setupError: ""
    property var apps: []
    property var byId: ({})
    property var rankOf: ({})
    property var rankList: []
    property int builtAt: 0
    property var installed: ({})
    property var installedList: []
    property var updates: ({})
    property var updateList: []
    property bool updatesChecked: false
    property bool checkingUpdates: false
    property var jobs: []
    property var cur: null
    property real pct: -1
    property string line: ""
    property string errLine: ""
    property bool cancelling: false
    property string toast: ""
    property var info: ({})
    property string infoWant: ""
    property string infoCur: ""
    property real diskKB: -1

    readonly property string home: Quickshell.env("HOME")
    readonly property string catalogPath: home + "/.cache/lazure-store/catalog.json"

    readonly property var groups: [
        { k: "games",    t: "Games",               icon: "gamepad" },
        { k: "creative", t: "Creativity",          icon: "image" },
        { k: "media",    t: "Music & Video",       icon: "music" },
        { k: "work",     t: "Productivity",        icon: "calc" },
        { k: "internet", t: "Internet",            icon: "web" },
        { k: "chat",     t: "Chat & Mail",         icon: "phone" },
        { k: "dev",      t: "Development",         icon: "terminal" },
        { k: "learn",    t: "Education & Science", icon: "info" },
        { k: "utils",    t: "Utilities",           icon: "settings" }
    ]
    function groupTitle(k) { for (const g of groups) if (g.k === k) return g.t; return k }

    IpcHandler {
        target: "store"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { sa.shown = !sa.shown }
        function open(): void { sa.shown = true }
        function close(): void { sa.shown = false }
        function refresh(): void { sa.shown = true; sa.refreshCatalog() }
    }

    LazyLoader {
        active: sa.shown
        AppWin {
            open: sa.shown
            title: "Store"
            implicitWidth: 1040
            implicitHeight: 700
            onCloseRequested: sa.shown = false
            StoreView { anchors.fill: parent; st: sa }
        }
    }

    onShownChanged: {
        if (shown) begin()
        else release()
    }

    function begin() {
        refreshInstalled()
        if (!ready && !setupProc.running) runSetup(false)
    }
    function release() {
        apps = []; byId = ({}); rankOf = ({}); rankList = []; ready = false
        setupError = ""; busy = ""
    }

    function runSetup(force) {
        busy = "Preparing the catalog…"
        setupError = ""
        setupProc.command = ["sh", "-c", `
f="$HOME/.cache/lazure-store/catalog.json"
if [ "$1" != force ] && [ -s "$f" ] && [ -n "$(find "$f" -mtime -7 2>/dev/null)" ]; then echo FRESH; exit 0; fi
echo STEP remote
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || exit 11
echo STEP catalog
flatpak update --user --appstream >/dev/null 2>&1 || echo WARN offline
echo STEP index
lazure-store-index || exit 13
echo DONE
`, "_", force ? "force" : ""]
        setupProc.running = true
    }
    function refreshCatalog() {
        if (setupProc.running) return
        ready = false
        runSetup(true)
    }
    Process {
        id: setupProc
        stdout: SplitParser {
            onRead: l => {
                const s = l.trim()
                if (s === "STEP remote") sa.busy = "Connecting to Flathub…"
                else if (s === "STEP catalog") sa.busy = "Downloading the app catalog… (the first time can take a minute)"
                else if (s === "STEP index") sa.busy = "Building the catalog…"
            }
        }
        onExited: code => {
            sa.setupCode = code
            if (!sa.shown) { sa.busy = ""; return }
            catProc.running = true
        }
    }
    property int setupCode: 0

    Process {
        id: catProc
        command: ["cat", sa.catalogPath]
        stdout: StdioCollector { onStreamFinished: { if (text.length > 0) sa.parseCatalog(text) } }
        onExited: code => {
            if (code !== 0 && sa.shown && !sa.ready)
                sa.setupError = sa.setupCode === 11
                    ? "Couldn't reach Flathub. Check your internet connection and try again."
                    : "Couldn't build the app catalog. Try again in a moment."
        }
    }

    readonly property var cache: ({ src: null, g: ({}) })

    function parseCatalog(txt) {
        if (!shown) return
        try {
            const d = JSON.parse(txt)
            const by = {}
            for (const a of d.apps) by[a.id] = a
            const rank = {}
            const list = []
            for (const id of (d.popular || [])) if (by[id] && rank[id] === undefined) { rank[id] = list.length; list.push(id) }
            for (const id of (d.featured || [])) if (by[id] && rank[id] === undefined) { rank[id] = list.length; list.push(id) }
            byId = by; rankOf = rank; rankList = list; builtAt = d.built || 0
            apps = d.apps
            ready = true
            setupError = ""
            busy = ""
            if (!updatesChecked && !checkingUpdates) checkUpdates()
        } catch (e) {
            setupError = "The catalog file is damaged. Try refreshing it."
        }
    }

    function entry(id) { return byId[id] || null }
    function byRank(a, b) {
        const ra = rankOf[a.id] !== undefined ? rankOf[a.id] : 1000000
        const rb = rankOf[b.id] !== undefined ? rankOf[b.id] : 1000000
        return ra - rb || a.n.localeCompare(b.n)
    }
    function rankedIn(group, primaryOnly) {
        const key = group + (primaryOnly ? "!" : "")
        if (cache.src !== apps) { cache.src = apps; cache.g = ({}) }
        const c = cache.g
        if (c[key]) return c[key]
        const out = []
        for (const a of apps) if (primaryOnly ? a.c[0] === group : a.c.indexOf(group) >= 0) out.push(a)
        out.sort(byRank)
        c[key] = out
        return out
    }
    function topApps(n) {
        const out = []
        for (let i = 0; i < rankList.length && out.length < n; i++) { const a = byId[rankList[i]]; if (a) out.push(a) }
        return out
    }
    function search(q) {
        const terms = q.trim().toLowerCase().split(/\s+/).filter(t => t !== "")
        if (terms.length === 0) return []
        const out = []
        for (const a of apps) {
            const n = a.n.toLowerCase()
            const hay = n + " " + (a.k || "") + " " + a.id.toLowerCase() + " " + (a.s || "").toLowerCase()
            let ok = true
            for (const t of terms) if (hay.indexOf(t) < 0) { ok = false; break }
            if (!ok) continue
            const t0 = terms[0]
            let s = 100
            if (n === terms.join(" ")) s = 1000
            else if (n.indexOf(t0) === 0) s = 800
            else if (n.indexOf(t0) >= 0) s = 600
            else if ((a.k || "").indexOf(t0) >= 0) s = 300
            else if (a.id.toLowerCase().indexOf(t0) >= 0) s = 250
            const r = rankOf[a.id]
            if (r !== undefined) s += Math.max(0, 100 - r)
            out.push({ a: a, s: s })
        }
        out.sort((x, y) => y.s - x.s || x.a.n.localeCompare(y.a.n))
        return out.slice(0, 300).map(x => x.a)
    }

    function stateOf(id) {
        const c = cur
        if (c && (c.id === id || (c.kind === "updateall" && updates[id] !== undefined)))
            return c.kind === "remove" ? "removing" : "working"
        for (const j of jobs) if (j.id === id) return j.kind === "remove" ? "removing" : "queued"
        if (updates[id] !== undefined) return "update"
        if (installed[id] !== undefined) return "installed"
        return "get"
    }
    function pctOf(id) {
        const c = cur
        return c && (c.id === id || c.kind === "updateall") ? pct : -1
    }

    function splitCols(l) {
        const f = l.indexOf("\t") >= 0 ? l.split("\t") : l.split(/\s{2,}/)
        return f.map(x => x.trim())
    }
    property bool relist: false
    function refreshInstalled() { if (listProc.running) relist = true; else listProc.running = true }
    Process {
        id: listProc
        command: ["env", "LC_ALL=C", "flatpak", "list", "--app", "--columns=application,name,version,installation"]
        stdout: StdioCollector { onStreamFinished: sa.parseInstalled(text) }
        onExited: { if (sa.relist) { sa.relist = false; listProc.running = true } }
    }
    function parseInstalled(text) {
        if (relist) return
        const m = {}
        const list = []
        for (const l of text.split("\n")) {
            if (l.trim() === "") continue
            const f = splitCols(l)
            if (!/^[\w-]+(\.[\w-]+)+$/.test(f[0])) continue
            const o = { id: f[0], name: f[1] || f[0], version: f[2] || "", scope: (f[3] || "user") === "user" ? "user" : "system" }
            m[o.id] = o
            list.push(o)
        }
        list.sort((a, b) => a.name.localeCompare(b.name))
        installed = m
        installedList = list
    }

    function checkUpdates() {
        if (updProc.running) return
        checkingUpdates = true
        updProc.running = true
    }
    Process {
        id: updProc
        command: ["env", "LC_ALL=C", "flatpak", "remote-ls", "--user", "--updates", "--app", "--columns=application,name,version", "flathub"]
        stdout: StdioCollector { onStreamFinished: sa.parseUpdates(text) }
        onExited: { sa.checkingUpdates = false; sa.updatesChecked = true }
    }
    function parseUpdates(text) {
        const m = {}
        const list = []
        for (const l of text.split("\n")) {
            if (l.trim() === "") continue
            const f = splitCols(l)
            if (!/^[\w-]+(\.[\w-]+)+$/.test(f[0]) || installed[f[0]] === undefined) continue
            const o = { id: f[0], name: f[1] || f[0], version: f[2] || "" }
            m[o.id] = o
            list.push(o)
        }
        list.sort((a, b) => a.name.localeCompare(b.name))
        updates = m
        updateList = list
    }

    function nameOf(id) { const a = byId[id]; if (a) return a.n; const i = installed[id]; return i ? i.name : id }
    function enqueue(kind, id, name, wipe) {
        if (cur && cur.kind === kind && cur.id === id) return
        for (const j of jobs) if (j.kind === kind && j.id === id) return
        jobs = jobs.concat([{ kind: kind, id: id, name: name || id, wipe: !!wipe }])
        pump()
    }
    function install(id) { enqueue("install", id, nameOf(id), false) }
    function update(id) { enqueue("update", id, nameOf(id), false) }
    function updateAll() { enqueue("updateall", "*", "all apps", false) }
    function remove(id, wipe) { enqueue("remove", id, nameOf(id), wipe) }
    function cleanUnused() { enqueue("unused", "*", "unused runtimes", false) }
    function launch(id) { Quickshell.execDetached(["flatpak", "run", id]) }
    function cancel(id) {
        if (cur && cur.id === id) { cancelling = true; jobProc.running = false; return }
        jobs = jobs.filter(j => j.id !== id)
    }

    function pump() {
        if (cur || jobs.length === 0) return
        const j = jobs[0]
        jobs = jobs.slice(1)
        cur = j
        pct = -1; line = ""; errLine = ""; cancelling = false
        const base = ["env", "LC_ALL=C", "flatpak"]
        if (j.kind === "install") jobProc.command = base.concat(["install", "--user", "--noninteractive", "-y", "flathub", j.id])
        else if (j.kind === "update") jobProc.command = base.concat(["update", "--user", "--noninteractive", "-y", j.id])
        else if (j.kind === "updateall") jobProc.command = base.concat(["update", "--user", "--noninteractive", "-y"])
        else if (j.kind === "remove") jobProc.command = base.concat(["uninstall", "--user", "--noninteractive", "-y"], j.wipe ? ["--delete-data"] : [], [j.id])
        else jobProc.command = base.concat(["uninstall", "--user", "--unused", "--noninteractive", "-y"])
        jobProc.running = true
    }

    function jobLine(raw) {
        const parts = raw.replace(/\x1b\[[0-9;?]*[A-Za-z]/g, "").split("\r")
        for (const p of parts) {
            const l = p.trim()
            if (l === "") continue
            line = l
            const m = /(\d{1,3})%/.exec(l)
            if (m) pct = Math.min(100, parseInt(m[1])) / 100
            if (/error|failed|denied|not found|no remote|unable|cannot/i.test(l)) errLine = l
        }
    }
    Process {
        id: jobProc
        stdout: SplitParser { onRead: raw => sa.jobLine(raw) }
        stderr: SplitParser { onRead: raw => sa.jobLine(raw) }
        onExited: code => sa.jobDone(code)
    }

    function say(t) { toast = t; toastT.restart() }
    Timer { id: toastT; interval: 4500; onTriggered: sa.toast = "" }
    function notify(title, body) {
        if (!shown) Quickshell.execDetached(["notify-send", "-a", "Store", title, body])
    }

    function jobDone(code) {
        const j = cur
        cur = null
        pct = -1
        if (!j) { pump(); return }
        const ok = code === 0
        if (ok) {
            const ins = Object.assign({}, installed)
            const upd = Object.assign({}, updates)
            if (j.kind === "install") ins[j.id] = { id: j.id, name: j.name, version: "", scope: "user" }
            else if (j.kind === "remove") delete ins[j.id]
            else if (j.kind === "update") delete upd[j.id]
            else if (j.kind === "updateall") { for (const k in upd) delete upd[k] }
            installed = ins
            updates = upd
            updateList = updateList.filter(u => upd[u.id] !== undefined)
            if (j.kind === "install") { say(j.name + " installed"); notify("Installed", j.name) }
            else if (j.kind === "remove") say(j.name + " removed")
            else if (j.kind === "unused") say("Unused runtimes removed")
            else say(j.kind === "updateall" ? "All apps updated" : j.name + " updated")
            diskKB = -1
        } else if (cancelling) {
            say("Cancelled")
        } else {
            const what = j.kind === "install" ? "install " : j.kind === "remove" ? "remove " : "update "
            const why = errLine !== "" ? ": " + errLine.replace(/^error:\s*/i, "") : ""
            say("Couldn't " + what + j.name + why)
            notify("Store", "Couldn't " + what + j.name)
        }
        cancelling = false
        refreshInstalled()
        pump()
    }

    function loadInfo(id) {
        if (info[id] !== undefined) return
        infoWant = id
        if (!infoProc.running) startInfo()
    }
    function startInfo() {
        const id = infoWant
        if (id === "" || info[id] !== undefined) return
        infoCur = id
        infoProc.command = ["env", "LC_ALL=C", "flatpak", "remote-info", "--user", "flathub", id]
        infoProc.running = true
    }
    Process {
        id: infoProc
        stdout: StdioCollector {
            onStreamFinished: {
                const dl = /^\s*Download:\s*(.+)$/m.exec(text)
                const ins = /^\s*Installed:\s*(.+)$/m.exec(text)
                const o = Object.assign({}, sa.info)
                o[sa.infoCur] = { dl: dl ? dl[1].trim() : "", inst: ins ? ins[1].trim() : "" }
                sa.info = o
            }
        }
        onExited: { if (sa.infoWant !== sa.infoCur) sa.startInfo() }
    }

    function loadDisk() { if (diskKB < 0 && !diskProc.running) diskProc.running = true }
    Process {
        id: diskProc
        command: ["sh", "-c", 'du -sk "$HOME/.local/share/flatpak" 2>/dev/null | cut -f1']
        stdout: StdioCollector { onStreamFinished: { const v = parseInt(text.trim()); sa.diskKB = isNaN(v) ? -1 : v } }
    }
}
