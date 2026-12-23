import QtQuick
import Quickshell
import Quickshell.Io
import "fmt.js" as Fmt

Scope {
    id: phApp
    property bool shown: false
    readonly property string home: Quickshell.env("HOME")
    readonly property string libPath: home + "/.cache/lazure-photos/library.json"
    readonly property string favPath: home + "/.local/state/lazure-settings/photos-favorites.json"

    property var items: []
    property bool loaded: false
    property bool indexing: false
    property int progDone: 0
    property int progTotal: 0
    property var favs: ({})

    property string section: "library"
    property string album: ""
    property string grouping: "months"
    property int zoom: 1
    property string query: ""

    property var viewList: []
    property int viewIdx: -1
    readonly property var current: viewIdx >= 0 && viewIdx < viewList.length ? viewList[viewIdx] : null
    property bool infoOpen: false
    property string toast: ""

    IpcHandler {
        target: "photos"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { phApp.shown = !phApp.shown }
        function open(): void { phApp.shown = true }
        function close(): void { phApp.shown = false }
        function refresh(): void { phApp.reindex() }
        function openFile(p: string): void { phApp.openExternal(p) }
    }

    onShownChanged: {
        if (shown) {
            if (!loaded) loadLib()
            reindex()
        } else {
            viewIdx = -1
        }
    }

    function loadLib() { if (!libReader.running) libReader.running = true }
    Process {
        id: libReader
        command: ["cat", phApp.libPath]
        stdout: StdioCollector {
            onStreamFinished: {
                let a = []
                try { a = JSON.parse(text).items || [] } catch (e) { a = [] }
                phApp.items = a
                phApp.loaded = true
            }
        }
        onExited: code => { if (code !== 0) phApp.loaded = true }
    }
    function reindex() {
        if (indexer.running) return
        progDone = 0; progTotal = 0
        indexing = true
        indexer.running = true
    }
    Process {
        id: indexer
        command: ["lazure-photos-index"]
        stdout: SplitParser {
            onRead: l => {
                const a = l.split(" ")
                if (a[0] === "progress") { phApp.progDone = parseInt(a[1]); phApp.progTotal = parseInt(a[2]) }
            }
        }
        onExited: code => { phApp.indexing = false; phApp.loadLib() }
    }

    Process {
        id: favReader
        command: ["cat", phApp.favPath]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const o = {}
                try { for (const p of JSON.parse(text)) o[p] = true } catch (e) {}
                phApp.favs = o
            }
        }
    }
    function isFav(p) { return favs[p] === true }
    function toggleFav(p) {
        const o = Object.assign({}, favs)
        if (o[p]) delete o[p]; else o[p] = true
        favs = o
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$2")" && printf "%s" "$1" > "$2.tmp" && mv "$2.tmp" "$2"',
                                 "_", JSON.stringify(Object.keys(o)), favPath])
    }

    function trash(p) {
        Quickshell.execDetached(["gio", "trash", p])
        items = items.filter(x => x.p !== p)
        if (favs[p]) toggleFav(p)
        const i = viewList.findIndex(x => x.p === p)
        if (i >= 0) {
            const l = viewList.slice(0, i).concat(viewList.slice(i + 1))
            viewList = l
            if (l.length === 0) viewIdx = -1
            else viewIdx = Math.min(i, l.length - 1)
        }
        say(Tr.t("Moved to Trash"))
    }
    function say(t) { toast = t; toastT.restart() }
    Timer { id: toastT; interval: 2600; onTriggered: phApp.toast = "" }

    function isShot(it) { return /^screen ?shot|^képernyőkép/i.test(Fmt.base(it.p)) || it.a.toLowerCase() === "screenshots" }
    readonly property var albums: {
        const m = {}
        for (const it of items) if (it.a !== "" && it.a.toLowerCase() !== "screenshots") { if (!m[it.a]) m[it.a] = { name: it.a, n: 0, cover: it }; m[it.a].n++ }
        return Object.keys(m).sort((x, y) => x.localeCompare(y)).map(k => m[k])
    }
    readonly property var counts: {
        let f = 0, v = 0, s = 0
        for (const it of items) { if (favs[it.p]) f++; if (it.v) v++; if (isShot(it)) s++ }
        return { all: items.length, fav: f, vid: v, shot: s }
    }
    readonly property var filtered: {
        const q = query.trim().toLowerCase()
        let a = items
        if (section === "favorites") a = a.filter(it => favs[it.p])
        else if (section === "videos") a = a.filter(it => it.v)
        else if (section === "screenshots") a = a.filter(it => isShot(it))
        else if (section === "album") a = a.filter(it => it.a === album)
        else if (section === "recents") a = a.slice().sort((x, y) => y.m - x.m).slice(0, 300)
        if (q !== "") a = a.filter(it => Fmt.base(it.p).toLowerCase().indexOf(q) >= 0 || it.a.toLowerCase().indexOf(q) >= 0
                                      || Fmt.monthTitle(it.t).toLowerCase().indexOf(q) >= 0)
        return a
    }
    readonly property string sectionTitle: {
        switch (section) {
        case "favorites":   return Tr.t("Favourites")
        case "recents":     return Tr.t("Recently Added")
        case "videos":      return Tr.t("Videos")
        case "screenshots": return Tr.t("Screenshots")
        case "album":       return album
        default:            return Tr.t("Library")
        }
    }
    function show(sec, alb) { section = sec; album = alb || ""; viewIdx = -1 }

    function openViewer(list, idx) { viewList = list; viewIdx = idx; infoOpen = false }
    function closeViewer() { viewIdx = -1 }
    function step(n) { if (viewList.length > 0 && viewIdx >= 0) viewIdx = Math.max(0, Math.min(viewList.length - 1, viewIdx + n)) }

    property string pendingPath: ""
    function openExternal(p) {
        p = (p || "").replace(/^file:\/\//, "")
        shown = true
        if (p === "") return
        const i = items.findIndex(x => x.p === p)
        if (i >= 0) { openViewer(items, i); return }
        pendingPath = p
        sib.command = ["sh", "-c", 'd=$(dirname "$1"); find "$d" -mindepth 1 -maxdepth 1 -type f -printf "%T@\\t%s\\t%f\\n" 2>/dev/null', "_", p]
        sib.running = true
    }
    Process {
        id: sib
        stdout: StdioCollector {
            onStreamFinished: {
                const d = Fmt.dir(phApp.pendingPath)
                const list = []
                for (const l of text.split("\n")) {
                    const a = l.split("\t")
                    if (a.length < 3) continue
                    const n = a.slice(2).join("\t"), p = d + "/" + n
                    if (!Fmt.isImage(n) && !Fmt.isVideo(n)) continue
                    list.push({ p: p, t: Math.round(parseFloat(a[0])), m: Math.round(parseFloat(a[0])), s: parseInt(a[1]), w: 0, h: 0, v: Fmt.isVideo(n), d: 0, a: "", th: "" })
                }
                list.sort((x, y) => Fmt.base(x.p).localeCompare(Fmt.base(y.p), undefined, { numeric: true }))
                let i = list.findIndex(x => x.p === phApp.pendingPath)
                if (i < 0) { list.unshift({ p: phApp.pendingPath, t: 0, m: 0, s: -1, w: 0, h: 0, v: Fmt.isVideo(phApp.pendingPath), d: 0, a: "", th: "" }); i = 0 }
                phApp.openViewer(list, i)
            }
        }
    }
    function showInFiles(p) { Quickshell.execDetached(["lazure-files", Fmt.dir(p)]) }
    function setWallpaper(p) { Quickshell.execDetached(["lazure-set-wallpaper", p]); say(Tr.t("Set as Wallpaper")) }

    LazyLoader {
        active: phApp.shown
        AppWin {
            open: phApp.shown
            title: "Photos"
            implicitWidth: 1100
            implicitHeight: 720
            onCloseRequested: phApp.shown = false
            PhotosView { anchors.fill: parent; ph: phApp }
        }
    }
}
