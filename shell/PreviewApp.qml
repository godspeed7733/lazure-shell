import QtQuick
import Quickshell
import Quickshell.Io
import "fmt.js" as Fmt

Scope {
    id: pvApp
    property bool shown: false
    readonly property string home: Quickshell.env("HOME")
    readonly property string recentsPath: home + "/.local/state/lazure-settings/preview-recents.json"

    property string path: ""
    property string docTitle: ""
    property var pages: []
    property bool loading: false
    property string error: ""
    property string cacheDir: ""
    property int cur: 1
    property bool fit: true
    property real zoom: 1.0
    property int rot: 0
    property bool sidebar: true
    property var recents: []

    property string query: ""
    property var words: null
    property var results: []
    property int resIdx: -1
    property bool searching: false

    IpcHandler {
        target: "preview"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { pvApp.shown = !pvApp.shown }
        function open(): void { pvApp.shown = true }
        function close(): void { pvApp.shown = false }
        function openFile(p: string): void { pvApp.openFile(p) }
    }

    function openFile(p) {
        p = (p || "").replace(/^file:\/\//, "")
        if (p === "") { shown = true; return }
        if (Fmt.isImage(p) || Fmt.isVideo(p)) { LocalIpc.run(["photos", "openFile", p]); return }
        shown = true
        load(p)
    }
    function pick() {
        Picker.open({ title: Tr.t("Open a PDF"), key: "preview", dir: path !== "" ? Fmt.dir(path) : home + "/Documents",
                      filters: [{ name: Tr.t("PDF Documents"), exts: ["pdf"] }] }, p => pvApp.load(p))
    }
    function closeDoc() { path = ""; pages = []; error = ""; clearSearch() }

    function load(p) {
        path = p
        docTitle = Fmt.base(p)
        pages = []
        error = ""
        loading = true
        cur = 1; fit = true; rot = 0
        words = null
        clearSearch()
        info.running = false
        info.command = ["sh", "-c", 'stat -c %Y "$1" || exit 2; pdfinfo "$1" 2>&1 | sed -n "s/^Title: *//p" | head -n1 | sed "s/^/T /"; ' +
                        'pdfinfo -f 1 -l 100000 "$1" 2>/dev/null | sed -n "s/^Page *\\([0-9]*\\) *\\(size\\|rot\\): *\\([0-9.]*\\)\\( x \\([0-9.]*\\)\\)\\?.*/\\2 \\1 \\3 \\5/p"', "_", p]
        info.running = true
        Quickshell.execDetached(["sh", "-c", 'find "$1" -mindepth 1 -maxdepth 1 -type d -mtime +14 -exec rm -rf {} + 2>/dev/null', "_", home + "/.cache/lazure-preview"])
    }
    Process {
        id: info
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n")
                const mt = parseInt(lines[0])
                const ps = [], rots = {}
                for (const l of lines.slice(1)) {
                    const a = l.split(" ")
                    if (a[0] === "T") { const t = l.slice(2).trim(); if (t !== "" && t !== "untitled" && !/^Microsoft Word - /.test(t)) pvApp.docTitle = t }
                    else if (a[0] === "size") ps[parseInt(a[1]) - 1] = { w: parseFloat(a[2]), h: parseFloat(a[3]) }
                    else if (a[0] === "rot") rots[parseInt(a[1]) - 1] = parseInt(a[2]) || 0
                }
                const out = []
                for (let i = 0; i < ps.length; i++) {
                    const s = ps[i] || { w: 612, h: 792 }
                    out.push(((rots[i] || 0) % 180) === 90 ? { w: s.h, h: s.w } : s)
                }
                pvApp.loading = false
                if (isNaN(mt) || out.length === 0) { pvApp.error = "The file “" + Fmt.base(pvApp.path) + "” couldn’t be opened."; return }
                pvApp.cacheDir = pvApp.home + "/.cache/lazure-preview/" + Qt.md5(pvApp.path + "|" + mt).slice(0, 16)
                Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && touch "$1"', "_", pvApp.cacheDir])
                pvApp.pages = out
                pvApp.addRecent(pvApp.path)
            }
        }
    }

    property real viewW: 800
    readonly property real maxW: {
        let m = 0
        for (const p of pages) m = Math.max(m, rot % 180 === 0 ? p.w : p.h)
        return m || 612
    }
    readonly property real scale: fit ? Math.max(0.1, (viewW - 48) / maxW) : zoom
    function zoomBy(f) { zoom = Math.max(0.25, Math.min(6, scale * f)); fit = false }
    function actualSize() { zoom = 1.0 * 96 / 72; fit = false }
    readonly property int pct: Math.round(scale * 72 / 96 * 100)

    Process {
        id: recReader
        command: ["cat", pvApp.recentsPath]
        running: true
        stdout: StdioCollector { onStreamFinished: { try { pvApp.recents = JSON.parse(text) } catch (e) { pvApp.recents = [] } } }
    }
    function addRecent(p) {
        const l = [p].concat(recents.filter(x => x !== p)).slice(0, 8)
        recents = l
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$2")" && printf "%s" "$1" > "$2.tmp" && mv "$2.tmp" "$2"', "_", JSON.stringify(l), recentsPath])
    }

    function clearSearch() { query = ""; results = []; resIdx = -1; searching = false }
    function search(q) {
        query = q
        if (q.trim() === "") { results = []; resIdx = -1; return }
        if (words === null) {
            if (!wordsProc.running) {
                searching = true
                wordsProc.command = ["sh", "-c", 'mkdir -p "$2"; [ -s "$2/words.html" ] || pdftotext -bbox "$1" "$2/words.html" 2>/dev/null; cat "$2/words.html"', "_", path, cacheDir]
                wordsProc.running = true
            }
            return
        }
        runSearch()
    }
    function decode(s) { return s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&#39;/g, "'").replace(/&amp;/g, "&") }
    Process {
        id: wordsProc
        stdout: StdioCollector {
            onStreamFinished: {
                const all = []
                let curP = null
                const re = /<page [^>]*>|<word xMin="([\d.]+)" yMin="([\d.]+)" xMax="([\d.]+)" yMax="([\d.]+)">([^<]*)<\/word>/g
                let m
                while ((m = re.exec(text)) !== null) {
                    if (m[1] === undefined) { curP = []; all.push(curP) }
                    else if (curP) curP.push([parseFloat(m[1]), parseFloat(m[2]), parseFloat(m[3]), parseFloat(m[4]), pvApp.decode(m[5]).toLowerCase()])
                }
                pvApp.words = all
                pvApp.searching = false
                pvApp.runSearch()
            }
        }
    }
    function runSearch() {
        const toks = query.trim().toLowerCase().split(/\s+/).filter(t => t !== "")
        const out = []
        if (toks.length > 0 && words) {
            const k = toks.length
            for (let pi = 0; pi < words.length; pi++) {
                const ws = words[pi]
                for (let i = 0; i + k <= ws.length; i++) {
                    let ok
                    if (k === 1) ok = ws[i][4].indexOf(toks[0]) >= 0
                    else {
                        ok = ws[i][4].endsWith(toks[0]) && ws[i + k - 1][4].startsWith(toks[k - 1])
                        for (let j = 1; ok && j < k - 1; j++) ok = ws[i + j][4] === toks[j]
                    }
                    if (!ok) continue
                    const rects = []
                    for (let j = 0; j < k; j++) rects.push(ws[i + j].slice(0, 4))
                    const ctx = ws.slice(Math.max(0, i - 4), Math.min(ws.length, i + k + 6)).map(w => w[4]).join(" ")
                    out.push({ page: pi + 1, rects: rects, ctx: ctx })
                }
            }
        }
        results = out
        resIdx = out.length > 0 ? 0 : -1
    }
    function nextResult(n) { if (results.length > 0) resIdx = (resIdx + n + results.length) % results.length }

    LazyLoader {
        active: pvApp.shown
        AppWin {
            open: pvApp.shown
            title: "Preview"
            implicitWidth: 980
            implicitHeight: 720
            tint: Theme.dark ? Qt.rgba(0.11, 0.11, 0.12, 0.94) : Qt.rgba(0.95, 0.95, 0.96, 0.96)
            onCloseRequested: pvApp.shown = false
            PreviewView { anchors.fill: parent; pv: pvApp }
        }
    }
}
