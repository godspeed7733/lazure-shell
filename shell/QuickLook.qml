pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "fmt.js" as Fmt

Singleton {
    id: ql
    property bool shown: false
    property var items: []
    property int idx: -1
    property var onIndex: null
    readonly property var cur: idx >= 0 && idx < items.length ? items[idx] : null
    readonly property string path: cur ? cur.path : ""
    readonly property string ext: cur && !cur.dir ? Fmt.ext(cur.name) : ""
    readonly property string kind: !cur ? "" : cur.dir ? "folder"
        : Fmt.isImage(cur.name) ? "image"
        : Fmt.isVideo(cur.name) ? "video"
        : ["mp3", "flac", "ogg", "opus", "wav", "m4a", "aac"].indexOf(ext) >= 0 ? "audio"
        : ext === "pdf" ? "pdf"
        : textExt.indexOf(ext) >= 0 || (ext === "" && cur.size < 512 * 1024) ? "text"
        : "other"
    readonly property var textExt: ["txt", "md", "log", "json", "yaml", "yml", "toml", "ini", "conf", "cfg", "nix", "qml", "js", "ts",
        "py", "sh", "bash", "zsh", "c", "h", "cpp", "hpp", "rs", "go", "java", "kt", "lua", "rb", "php", "html", "css", "xml", "csv", "desktop", "service", "patch", "diff"]

    function open(list, i, cb) {
        items = list || []
        idx = Math.max(0, Math.min(items.length - 1, i || 0))
        onIndex = cb || null
        shown = items.length > 0
    }
    function close() { shown = false }
    function toggle(list, i, cb) { if (shown) close(); else open(list, i, cb) }
    function step(n) {
        if (items.length === 0) return
        idx = Math.max(0, Math.min(items.length - 1, idx + n))
        if (onIndex) onIndex(idx)
    }
    function openFull() {
        if (!cur) return
        const p = cur.path
        if (kind === "image" || kind === "video") LocalIpc.run(["photos", "openFile", p])
        else if (kind === "pdf") LocalIpc.run(["preview", "openFile", p])
        else if (cur.dir) Quickshell.execDetached(["lazure-files", p])
        else Quickshell.execDetached(["xdg-open", p])
        close()
    }
    readonly property string openLabel: kind === "image" || kind === "video" ? Tr.t("Open with Photos")
        : kind === "pdf" ? Tr.t("Open with Preview") : Tr.t("Open")

    property string text: ""
    property bool textCut: false
    property bool textLoaded: false
    onPathChanged: { text = ""; textCut = false; textLoaded = false; pdfPages = []; Qt.callLater(loadCurrent) }
    function loadCurrent() {
        if (kind === "text") { txt.running = false; txt.command = ["head", "-c", "200001", path]; txt.running = true }
        else if (kind === "pdf") pdfLoad()
    }
    Process {
        id: txt
        stdout: StdioCollector {
            onStreamFinished: {
                let t = text
                ql.textCut = t.length > 200000
                if (ql.textCut) t = t.slice(0, 200000)
                ql.text = /[\x00-\x08\x0e-\x1f]/.test(t.slice(0, 4000)) ? "" : t
                ql.textLoaded = true
            }
        }
    }

    property var pdfPages: []
    readonly property QtObject pdf: QtObject {
        property string path: ql.kind === "pdf" ? ql.path : ""
        property string cacheDir: ""
        property var results: []
        property int resIdx: -1
    }
    function pdfLoad() {
        pinfo.command = ["sh", "-c", 'stat -c %Y "$1" || exit 2; pdfinfo -f 1 -l 30 "$1" 2>/dev/null | sed -n "s/^Page *\\([0-9]*\\) *size: *\\([0-9.]*\\) x \\([0-9.]*\\).*/\\1 \\2 \\3/p"', "_", path]
        pinfo.running = false
        pinfo.running = true
    }
    Process {
        id: pinfo
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n")
                const mt = parseInt(l[0])
                const out = []
                for (const x of l.slice(1)) { const a = x.split(" "); if (a.length === 3) out.push({ w: parseFloat(a[1]), h: parseFloat(a[2]) }) }
                if (isNaN(mt)) return
                ql.pdf.cacheDir = Quickshell.env("HOME") + "/.cache/lazure-preview/" + Qt.md5(ql.path + "|" + mt).slice(0, 16)
                ql.pdfPages = out
            }
        }
    }
}
