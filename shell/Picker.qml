pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "fmt.js" as Fmt

Singleton {
    id: pk
    readonly property string home: Quickshell.env("HOME")
    property bool shown: false
    property string title: Tr.t("Open")
    property var filters: []
    property int filterIdx: 0
    property string kind: "file"
    property string key: ""
    property var cb: null
    property var lastDirs: ({})

    property string cwd: home
    property var entries: []
    property bool loading: false
    property string sel: ""
    property var sels: []
    property bool multiple: false
    property string saveName: ""
    property var cancelCb: null
    property var backStack: []
    property var fwdStack: []
    property string viewMode: "list"
    property bool hidden: false
    property string query: ""
    property string sortKey: "name"
    property bool sortDesc: false

    function open(opts, callback) {
        opts = opts || {}
        if (shown && cancelCb) { const c = cancelCb; cancelCb = null; c() }
        title = opts.title || (opts.kind === "folder" ? Tr.t("Choose Folder") : Tr.t("Open"))
        filters = opts.filters || []
        filterIdx = 0
        kind = opts.kind || "file"
        key = opts.key || ""
        multiple = opts.multiple === true && kind === "file"
        saveName = opts.name || ""
        cancelCb = opts.onCancel || null
        cb = callback || null
        query = ""
        backStack = []; fwdStack = []
        let d = (key !== "" && lastDirs[key]) ? lastDirs[key] : (opts.dir || home)
        d = d.replace(/^~/, home)
        go(d, false)
        shown = true
    }
    function cancel() { const c = cancelCb; shown = false; cb = null; cancelCb = null; if (c) c() }
    function accept(p) {
        if (key !== "") { const o = Object.assign({}, lastDirs); o[key] = cwd; lastDirs = o }
        const f = cb
        shown = false; cb = null; cancelCb = null
        if (f) f(p)
    }

    function isSel(p) { return sels.indexOf(p) >= 0 }
    function clickSel(p, mods) {
        const e = entryOf(p)
        if (kind === "save" && e && !e.dir) saveName = e.n
        if (!multiple || !(mods & (Qt.ControlModifier | Qt.ShiftModifier))) { sels = [p]; sel = p; return }
        if (mods & Qt.ShiftModifier) {
            const a = shownEntries.map(x => x.p)
            const i0 = a.indexOf(sel), i1 = a.indexOf(p)
            if (i0 < 0 || i1 < 0) { sels = [p]; sel = p; return }
            const r = a.slice(Math.min(i0, i1), Math.max(i0, i1) + 1)
            sels = (mods & Qt.ControlModifier) ? Array.from(new Set(sels.concat(r))) : r
            return
        }
        if (isSel(p)) sels = sels.filter(x => x !== p)
        else { sels = sels.concat([p]); sel = p }
    }
    function setSels(arr) { sels = multiple ? arr : arr.slice(0, 1); if (sels.length > 0 && sels.indexOf(sel) < 0) sel = sels[0] }
    readonly property var selFiles: sels.map(p => entryOf(p)).filter(e => e && !e.dir && matches(e)).map(e => e.p)

    function go(d, record) {
        if (!d || d === "") return
        if (d.length > 1) d = d.replace(/\/+$/, "")
        if (record !== false && d !== cwd) { backStack = backStack.concat([cwd]); fwdStack = [] }
        cwd = d
        sel = ""
        sels = []
        query = ""
        loading = true
        lister.running = false
        lister.command = ["find", d, "-mindepth", "1", "-maxdepth", "1", "-printf", "%Y\t%s\t%T@\t%f\n"]
        lister.running = true
    }
    function back() { if (backStack.length === 0) return; fwdStack = fwdStack.concat([cwd]); const d = backStack[backStack.length - 1]; backStack = backStack.slice(0, -1); go(d, false) }
    function forward() { if (fwdStack.length === 0) return; backStack = backStack.concat([cwd]); const d = fwdStack[fwdStack.length - 1]; fwdStack = fwdStack.slice(0, -1); go(d, false) }
    function up() { if (cwd !== "/") go(Fmt.dir(cwd)) }

    Process {
        id: lister
        stdout: StdioCollector {
            onStreamFinished: {
                const out = []
                for (const l of text.split("\n")) {
                    if (l === "") continue
                    const a = l.split("\t")
                    if (a.length < 4) continue
                    const n = a.slice(3).join("\t")
                    out.push({ n: n, p: (pk.cwd === "/" ? "" : pk.cwd) + "/" + n, dir: a[0] === "d", size: parseInt(a[1]), mtime: parseFloat(a[2]) })
                }
                pk.entries = out
                pk.loading = false
            }
        }
    }

    function matches(e) {
        if (e.dir) return true
        if (kind === "folder") return false
        if (filters.length === 0) return true
        const f = filters[Math.min(filterIdx, filters.length - 1)]
        if (!f || !f.exts || f.exts.length === 0) return true
        return f.exts.indexOf(Fmt.ext(e.n)) >= 0
    }
    readonly property var shownEntries: {
        const q = query.trim().toLowerCase()
        let a = entries.filter(e => (hidden || !e.n.startsWith(".")) && (q === "" || e.n.toLowerCase().indexOf(q) >= 0))
        const k = sortKey, desc = sortDesc
        a.sort((x, y) => {
            let r = 0
            if (k === "date") r = x.mtime - y.mtime
            else if (k === "size") r = (x.dir ? -1 : x.size) - (y.dir ? -1 : y.size)
            else if (k === "kind") r = Fmt.kind(x.n, x.dir).localeCompare(Fmt.kind(y.n, y.dir))
            if (r === 0) r = x.n.localeCompare(y.n, undefined, { numeric: true, sensitivity: "base" })
            return desc ? -r : r
        })
        if (k === "name") a = a.filter(e => e.dir).concat(a.filter(e => !e.dir))
        return a
    }
    function setSort(k) { if (sortKey === k) sortDesc = !sortDesc; else { sortKey = k; sortDesc = k === "date" } }
    function entryOf(p) { for (const e of entries) if (e.p === p) return e; return null }
    readonly property var selEntry: sel !== "" ? entryOf(sel) : null
    readonly property bool canAccept: kind === "folder" ? true
        : kind === "save" ? saveName.trim() !== "" && saveName.indexOf("/") < 0
        : multiple ? selFiles.length > 0
        : (selEntry !== null && !selEntry.dir && matches(selEntry))
    function activate(e) {
        if (!e) return
        if (e.dir) go(e.p)
        else if (kind === "save") { saveName = e.n; acceptCurrent() }
        else if (matches(e)) accept(multiple ? [e.p] : e.p)
    }
    function acceptCurrent() {
        if (kind === "folder") accept(selEntry && selEntry.dir ? selEntry.p : cwd)
        else if (kind === "save") {
            if (selEntry && selEntry.dir && sels.length === 1 && saveName === "") go(selEntry.p)
            else if (canAccept) accept((cwd === "/" ? "" : cwd) + "/" + saveName.trim())
        }
        else if (selEntry && selEntry.dir && sels.length <= 1) go(selEntry.p)
        else if (canAccept) accept(multiple ? selFiles : sel)
    }
    function moveSel(n) {
        const a = shownEntries
        if (a.length === 0) return
        let i = -1
        for (let k = 0; k < a.length; k++) if (a[k].p === sel) { i = k; break }
        i = Math.max(0, Math.min(a.length - 1, i < 0 ? (n > 0 ? 0 : a.length - 1) : i + n))
        sel = a[i].p
        sels = [sel]
        if (kind === "save" && !a[i].dir) saveName = a[i].n
    }

    readonly property var favDefs: [
        { n: Tr.t("Home"), d: "", icon: "home" }, { n: Tr.t("Desktop"), d: "Desktop", icon: "desktop" },
        { n: Tr.t("Documents"), d: "Documents", icon: "doc" }, { n: Tr.t("Downloads"), d: "Downloads", icon: "download" },
        { n: Tr.t("Pictures"), d: "Pictures", icon: "image" }, { n: Tr.t("Videos"), d: "Videos", icon: "film" },
        { n: Tr.t("Music"), d: "Music", icon: "music2" }
    ]
    property var favs: []
    property var volumes: []
    Process {
        id: sideScan
        command: ["sh", "-c", 'for d in Desktop Documents Downloads Pictures Videos Music; do [ -d "$HOME/$d" ] && echo "F$d"; done; ' +
                  'for v in /run/media/"$USER"/* /media/"$USER"/*; do [ -d "$v" ] && echo "V$v"; done; true']
        running: pk.shown
        stdout: StdioCollector {
            onStreamFinished: {
                const have = {}, vols = []
                for (const l of text.split("\n")) {
                    if (l.startsWith("F")) have[l.slice(1)] = true
                    else if (l.startsWith("V")) vols.push(l.slice(1))
                }
                pk.favs = pk.favDefs.filter(f => f.d === "" || have[f.d]).map(f => ({ n: f.n, icon: f.icon, p: f.d === "" ? pk.home : pk.home + "/" + f.d }))
                pk.volumes = vols
            }
        }
    }

    readonly property var ancestors: {
        const out = []
        let p = cwd
        while (true) {
            out.push(p)
            if (p === "/") break
            p = Fmt.dir(p)
        }
        return out
    }
    function label(p) { return p === "/" ? Tr.t("Computer") : (p === home ? Fmt.base(home) : Fmt.base(p)) }
    function folderIcon(p) {
        if (p === home) return "home"
        for (const f of favDefs) if (f.d !== "" && p === home + "/" + f.d) return f.icon
        return p === "/" ? "drive" : "folder"
    }

}
