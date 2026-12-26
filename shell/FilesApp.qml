import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: fa

    property bool shown: false
    readonly property string home: Quickshell.env("HOME")
    readonly property string trashDir: home + "/.local/share/Trash/files"
    property string cwd: ""
    property var chain: []
    property var hist: []
    property int hidx: -1
    property string viewMode: "icon"
    property bool showHidden: false
    property string sortKey: "date"
    property bool sortAsc: false
    property string query: ""
    property bool searching: false
    property var searchResults: []
    property var sel: []
    property string anchorPath: ""
    property string renaming: ""
    property var clipPaths: []
    property bool clipCut: false
    property var previewEntry: null
    property var cache: ({})
    property var rawCache: ({})
    property int rev: 0
    property var devices: []
    property var favs: []
    readonly property bool isRecents: cwd === "recents://"
    readonly property bool isApps: cwd === "apps://"
    readonly property bool isVirtual: isRecents || isApps
    property double recentsAt: 0
    readonly property bool grouped: sortKey === "date" && !isApps && !searching

    readonly property string sidePath: home + "/.local/share/lazure-files/sidebar.json"
    property var sideFavs: null
    FileView {
        id: sideFile
        path: fa.sidePath
        printErrors: false
        onLoaded: { try { const o = JSON.parse(sideFile.text()); if (o && Array.isArray(o.favorites)) fa.sideFavs = o.favorites } catch (e) {} }
    }
    readonly property var favList: {
        if (sideFavs !== null) return sideFavs
        const l = ["apps://"]
        for (const f of ["Desktop", "Documents", "Downloads"]) if (favs.indexOf(f) >= 0) l.push(home + "/" + f)
        l.push(home)
        for (const f of ["Pictures", "Music", "Videos"]) if (favs.indexOf(f) >= 0) l.push(home + "/" + f)
        return l
    }
    function saveFavs(l) {
        sideFavs = l
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s" "$2" > "$1"', "_", sidePath, JSON.stringify({ favorites: l })])
    }
    function addFavs(paths, before) {
        const l = favList.filter(p => paths.indexOf(p) < 0)
        let i = before ? l.indexOf(before) : -1
        if (i < 0) i = l.length
        saveFavs(l.slice(0, i).concat(paths, l.slice(i)))
    }
    function removeFav(p) { saveFavs(favList.filter(x => x !== p)) }
    function favName(p) {
        if (p === "apps://") return Tr.t("Applications")
        if (p === "recents://") return Tr.t("Recents")
        if (p === home) return Quickshell.env("USER") || Tr.t("Home")
        const b = baseName(p)
        return ["Desktop", "Documents", "Downloads", "Pictures", "Music", "Videos"].indexOf(b) >= 0 && dirName(p) === home ? Tr.t(b) : b
    }
    function favGlyph(p) {
        if (p === "apps://") return "grid"
        if (p === "recents://") return "recent"
        if (p === home) return "home"
        if (dirName(p) === home) {
            const g = { Desktop: "desktop", Documents: "doc", Downloads: "download", Pictures: "image", Music: "music", Videos: "film" }[baseName(p)]
            if (g) return g
        }
        return "folder"
    }
    function dragDirs() {
        if (!dragOn) return []
        const out = []
        for (const p of dragPaths) { const e = entryByPath(p); if (e && e.dir) out.push(p) }
        return out
    }
    property string status: ""
    property bool busy: false
    property int gridCols: 1

    readonly property bool isTrash: cwd === "trash:///"

    property var meta: ({})
    property var unlocked: ({})
    readonly property string metaPath: home + "/.local/share/lazure-files/meta.json"
    property string metaJson: ""
    FileView {
        id: metaFile
        path: fa.metaPath
        printErrors: false
        onLoaded: {
            try { const o = JSON.parse(metaFile.text()); if (o && typeof o === "object") fa.meta = o } catch (e) {}
            fa.relockAll()
        }
    }
    Process {
        id: metaSaver
        stdinEnabled: true
        command: ["sh", "-c", 'mkdir -p "$(dirname "$1")"; cat > "$1"', "_", fa.metaPath]
        onStarted: { metaSaver.write(fa.metaJson); metaSaver.stdinEnabled = false }
        onExited: metaSaver.stdinEnabled = true
    }
    Timer { id: metaT; interval: 250; onTriggered: { if (metaSaver.running) { metaT.restart(); return } fa.metaJson = JSON.stringify(fa.meta); metaSaver.running = true } }
    function setMeta(m) { meta = m; metaT.restart() }
    function toneOf(p) { const m = meta[p]; return (m && m.color) ? m.color : "none" }
    function isLocked(p) { const m = meta[p]; return !!(m && m.lock) }
    function moveMeta(from, to) {
        const m = Object.assign({}, meta)
        let ch = false
        for (const k of Object.keys(m)) {
            if (k === from || k.indexOf(from + "/") === 0) { m[to + k.slice(from.length)] = m[k]; delete m[k]; ch = true }
        }
        if (ch) setMeta(m)
    }
    function setTone(paths, tone) {
        const m = Object.assign({}, meta)
        for (const p of paths) {
            const o = Object.assign({}, m[p] || {})
            if (tone === "none") delete o.color; else o.color = tone
            if (o.color || o.lock) m[p] = o; else delete m[p]
        }
        setMeta(m)
    }
    function relockAll() {
        const ps = []
        for (const k of Object.keys(meta)) if (meta[k].lock && !unlocked[k]) ps.push(k)
        if (ps.length > 0) relockProc.exec(["chmod", "000"].concat(ps))
    }
    function relockStale(path) {
        const ps = []
        for (const k of Object.keys(unlocked)) {
            if (path === k || path.indexOf(k + "/") === 0) continue
            ps.push(k)
        }
        if (ps.length === 0) return
        const u = Object.assign({}, unlocked)
        for (const k of ps) delete u[k]
        unlocked = u
        relockProc.exec(["chmod", "000"].concat(ps))
    }
    Process { id: relockProc }
    onShownChanged: if (!shown) relockStale("/\u0000")

    property bool dragOn: false
    property var dragPaths: []
    property var dragNames: ""
    property bool dragCopy: false
    property point dragPos: Qt.point(0, 0)
    function beginDrag(e, p) {
        if (e.app) return
        if (sel.indexOf(e.path) < 0) { sel = [e.path]; anchorPath = e.path }
        dragPaths = sel.slice()
        dragNames = dragPaths.length === 1 ? baseName(dragPaths[0]) : dragPaths.length + " items"
        dragPos = p; dragCopy = false
        dragOn = true; dragLive = false
        const go = () => { if (fa.dragOn && !fa.dragLive) { fa.dragLive = true; dragGhost.Drag.active = true; dragGhost.Drag.startDrag(Qt.CopyAction | Qt.MoveAction) } }
        if (!dragPill.grabToImage(r => { if (!fa.dragOn) return; fa.dragShot = r; dragGhost.Drag.imageSource = r.url; Qt.callLater(go) })) Qt.callLater(go)
    }
    property bool dragLive: false
    property var dragShot: null
    function fileUri(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/") }
    function moveDrag(p, mods) { dragPos = p; dragCopy = (mods & Qt.ControlModifier) !== 0 }
    function endDrag(cancel) {
        if (!dragOn || dragLive) return
        dragOn = false
    }
    function dropFrom(drop, target) {
        dragCopy = drop.proposedAction === Qt.CopyAction
        drop.accept(dragCopy ? Qt.CopyAction : Qt.MoveAction)
        dropOn(target)
    }
    property real wheelV: 0
    property real wheelT: 0
    property real swX: 0
    property int swAxis: 0
    property real swT: 0
    readonly property bool swFull: Math.abs(swX) > 110
    Timer { id: swEnd; interval: 1500; onTriggered: fa.swipeDone() }
    function swipeDone() {
        swEnd.stop()
        if (swAxis === 1 && swFull) { if (swX > 0) back(); else forward() }
        swX = 0; swAxis = 0
    }
    function swipeOn(w) {
        if (w.phase === Qt.NoScrollPhase || !Trackpad.on("pages") || dragOn) return false
        const now = Date.now()
        if (w.phase === Qt.ScrollBegin || now - swT > 1500) { swX = 0; swAxis = 0; swSum = Qt.point(0, 0) }
        swT = now
        if (w.phase === Qt.ScrollEnd) { const mine = swAxis === 1; swipeDone(); return mine }
        const dx = w.pixelDelta.x, dy = w.pixelDelta.y
        if (swAxis === 0) {
            swSum = Qt.point(swSum.x + dx, swSum.y + dy)
            if (Math.max(Math.abs(swSum.x), Math.abs(swSum.y)) < 8) return false
            swAxis = Math.abs(swSum.x) > 1.5 * Math.abs(swSum.y) && (swSum.x > 0 ? hidx > 0 : hidx < hist.length - 1) ? 1 : 2
        }
        if (swAxis !== 1) return false
        swX = swSum.x > 0 ? Math.max(0, swX + dx) : Math.min(0, swX + dx)
        swEnd.restart()
        return true
    }
    property point swSum: Qt.point(0, 0)

    function wheelOn(f, w, horiz) {
        let dx = w.pixelDelta.x, dy = w.pixelDelta.y
        const px = dx !== 0 || dy !== 0
        if (!px) { dx = w.angleDelta.x / 2; dy = w.angleDelta.y / 2 }
        if (horiz && dx === 0) { dx = dy; dy = 0 }
        if (horiz) {
            const maxX = Math.max(0, f.contentWidth - f.width)
            f.contentX = Math.max(0, Math.min(maxX, f.contentX - dx))
            return
        }
        f.cancelFlick()
        const lo = f.originY, hi = f.originY + Math.max(0, f.contentHeight - f.height)
        f.contentY = Math.max(lo, Math.min(hi, f.contentY - dy))
        const now = Date.now()
        if (px) { const dt = Math.max(1, now - wheelT); wheelV = 0.6 * wheelV + 0.4 * (dy / dt * 1000) }
        const recent = now - wheelT < 80
        wheelT = now
        if (w.phase === Qt.ScrollEnd) { if (px && recent && Math.abs(wheelV) > 300) f.flick(0, wheelV); wheelV = 0 }
    }
    function canDropOn(target) {
        if (!dragOn) return false
        if (target === "recents://" || target === "apps://") return false
        for (const p of dragPaths) if (p === target || target.indexOf(p + "/") === 0) return false
        return true
    }
    function dropOn(target) {
        if (!dragOn || dragPaths.length === 0) return
        const copy = dragCopy
        const paths = dragPaths.filter(p => p !== target && target.indexOf(p + "/") !== 0 && (target === "trash:///" || dirName(p) !== target || copy))
        if (paths.length === 0) return
        const dirs = []
        for (const p of paths) { const d = dirName(p); if (dirs.indexOf(d) < 0) dirs.push(d) }
        if (target === "trash:///") {
            runOp('gio trash -- "$@"', paths, dirs.concat(["trash:///"]))
            sel = []; previewEntry = null
            return
        }
        if (isLocked(target) && !unlocked[target]) { status = "Error: the folder is locked"; return }
        runOp(pasteScript, [target, copy ? "copy" : "cut"].concat(paths), dirs.concat([target]), (out, code) => {
            if (code === 0 && !copy) for (const p of paths) fa.moveMeta(p, target + "/" + fa.baseName(p))
        })
        sel = []; previewEntry = null
        if (!copy && viewMode === "column") {  }
    }

    property var ow: null
    property double homeAt: 0
    function openWith(paths) {
        if (!paths.length) return
        ow = { paths: paths, name: baseName(paths[0]), mime: "", defId: "", apps: [], pick: -1, always: false, all: false }
        owProc.command = ["sh", "-c",
            'm=$(gio info -a standard::content-type -- "$1" 2>/dev/null | sed -n "s/^ *standard::content-type: //p"); ' +
            'echo "M $m"; [ -n "$m" ] && LC_ALL=C gio mime "$m" 2>/dev/null', "_", paths[0]]
        owProc.running = true
    }
    Process {
        id: owProc
        stdout: StdioCollector { onStreamFinished: fa.gotOpenWith(text) }
    }
    function entryOf(id) {
        const k = String(id).replace(/\.desktop$/, "")
        return DesktopEntries.byId(k) || null
    }
    function gotOpenWith(out) {
        if (!ow) return
        let mime = "", def = ""
        const ids = []
        for (const l of out.split("\n")) {
            if (l.indexOf("M ") === 0) mime = l.slice(2).trim()
            else if (/^Default application/.test(l)) { const m = l.match(/:\s*(\S+\.desktop)\s*$/); if (m) def = m[1] }
            else if (/^\s+\S+\.desktop\s*$/.test(l)) { const id = l.trim(); if (ids.indexOf(id) < 0) ids.push(id) }
        }
        if (def !== "" && ids.indexOf(def) < 0) ids.unshift(def)
        const apps = []
        for (const id of ids) { const e = entryOf(id); if (e && apps.indexOf(e) < 0) apps.push(e) }
        if (def !== "") { const d = entryOf(def); const i = apps.indexOf(d); if (i > 0) { apps.splice(i, 1); apps.unshift(d) } }
        const o = Object.assign({}, ow, { mime: mime, defId: def.replace(/\.desktop$/, ""), apps: apps, pick: apps.length ? 0 : -1, all: apps.length === 0 })
        ow = o
    }
    function allApps() {
        const out = []
        for (const e of DesktopEntries.applications.values) if (!e.noDisplay) out.push(e)
        out.sort((a, b) => a.name.localeCompare(b.name))
        return out
    }
    function owList() { return !ow ? [] : (ow.all ? allApps() : ow.apps) }
    function shq(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }
    function launchWith(app, paths) {
        const one = shq(paths[0]), many = paths.map(shq).join(" ")
        let used = false
        let cmd = String(app.execString || "").replace(/%%/g, "\u0001")
            .replace(/%[fu]/g, () => { used = true; return one })
            .replace(/%[FU]/g, () => { used = true; return many })
            .replace(/%[a-zA-Z]/g, "").replace(/\u0001/g, "%")
        if (!used) cmd += " " + many
        if (app.runInTerminal) cmd = "kitty -e " + cmd
        Quickshell.execDetached(["sh", "-c", cmd])
    }
    function finishOpenWith() {
        if (!ow) return
        const list = owList()
        const app = list[ow.pick]
        if (!app) return
        if (ow.always && ow.mime !== "") Quickshell.execDetached(["gio", "mime", ow.mime, app.id + ".desktop"])
        launchWith(app, ow.paths)
        ow = null
        frame.forceActiveFocus()
    }
    function closeOpenWith() { ow = null; frame.forceActiveFocus() }

    property var dlg: null
    property string dlgErr: ""
    property var pwCb: null
    function ask(o) { dlgErr = ""; dlg = o }
    function closeDlg() { dlg = null; dlgErr = ""; frame.forceActiveFocus() }
    function runPw(script, args, pw, cb) {
        pwCb = cb
        pwProc.command = ["bash", "-c", script, "_"].concat(args)
        pwProc.pw = pw
        pwProc.running = true
    }
    Process {
        id: pwProc
        property string pw: ""
        stdinEnabled: true
        stdout: StdioCollector { id: pwOut }
        onStarted: { pwProc.write(pwProc.pw + "\n"); pwProc.stdinEnabled = false }
        onExited: { pwProc.stdinEnabled = true; pwProc.pw = ""; if (fa.pwCb) fa.pwCb(pwOut.text.trim()) }
    }
    function lockFolder(p) {
        ask({ title: "Lock “" + baseName(p) + "”", msg: "Choose a password. The folder can only be opened with it from Files.",
              ok: Tr.t("Lock"), fields: [{ ph: Tr.t("Password"), secret: true }, { ph: Tr.t("Verify"), secret: true }],
              run: v => {
                  if (v[0] === "") { fa.dlgErr = "Enter a password."; return }
                  if (v[0] !== v[1]) { fa.dlgErr = "The passwords do not match."; return }
                  fa.runPw('p="$1"; read -r pw; salt="$(head -c 12 /dev/urandom | base64 | tr -d "=+/\n")"; ' +
                           'h="$(printf "%s" "$salt$pw" | sha256sum | cut -d" " -f1)"; m="$(stat -c %a "$p")"; ' +
                           'chmod 000 "$p" && printf "%s %s %s" "$salt" "$h" "$m"', [p], v[0], out => {
                      const t = out.split(" ")
                      if (t.length !== 3) { fa.dlgErr = "Could not lock the folder."; return }
                      const m = Object.assign({}, fa.meta)
                      const o = Object.assign({}, m[p] || {})
                      o.lock = { salt: t[0], hash: t[1], mode: t[2] }
                      m[p] = o
                      fa.setMeta(m)
                      const u = Object.assign({}, fa.unlocked); delete u[p]; fa.unlocked = u
                      fa.rawCache[p] = null; fa.cache[p] = []; fa.rev++
                      fa.closeDlg()
                      if (fa.cwd === p || fa.cwd.indexOf(p + "/") === 0) fa.go(fa.dirName(p))
                      else fa.load(fa.dirName(p))
                  })
              } })
    }
    function unlockFolder(p, remove, then) {
        const l = meta[p] && meta[p].lock
        if (!l) { if (then) then(); return }
        ask({ title: remove ? "Remove lock from “" + baseName(p) + "”" : "“" + baseName(p) + "” is locked",
              msg: remove ? "Enter the password to unlock this folder permanently." : "Enter the password to open it.",
              ok: remove ? Tr.t("Unlock") : Tr.t("Open"), fields: [{ ph: Tr.t("Password"), secret: true }],
              run: v => {
                  fa.runPw('p="$1"; read -r pw; h="$(printf "%s" "$2$pw" | sha256sum | cut -d" " -f1)"; ' +
                           '[ "$h" = "$3" ] && chmod "$4" "$p" && echo ok || echo bad', [p, l.salt, l.hash, l.mode], v[0], out => {
                      if (out !== "ok") { fa.dlgErr = "Wrong password."; return }
                      if (remove) {
                          const m = Object.assign({}, fa.meta)
                          const o = Object.assign({}, m[p]); delete o.lock
                          if (o.color) m[p] = o; else delete m[p]
                          fa.setMeta(m)
                      } else {
                          const u = Object.assign({}, fa.unlocked); u[p] = true; fa.unlocked = u
                      }
                      fa.closeDlg()
                      fa.load(fa.dirName(p))
                      if (then) then()
                  })
              } })
    }

    IpcHandler {
        target: "files"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { fa.shown = !fa.shown; if (fa.shown && fa.cwd === "") fa.go(fa.home) }
        function open(): void { fa.shown = true; if (fa.cwd === "") fa.go(fa.home) }
        function close(): void { fa.shown = false }
        function openPath(p: string): void {
            fa.shown = true
            p = p.replace(/^file:\/\//, "")
            if (p === "" || p === "~") p = fa.home
            fa.go(p)
        }
        function newFolder(): void { fa.shown = true; fa.newFolder() }
    }

    function realDir(p) { return p === "trash:///" ? trashDir : p }
    function baseName(p) { const i = p.lastIndexOf("/"); return i >= 0 ? p.slice(i + 1) : p }
    function dirName(p) { const i = p.lastIndexOf("/"); return i <= 0 ? "/" : p.slice(0, i) }
    function parentOf(p) { return p === "trash:///" ? home : dirName(p) }
    function folderTitle(p) {
        if (p === "trash:///") return Tr.t("Trash")
        if (p === "recents://") return Tr.t("Recents")
        if (p === "apps://") return Tr.t("Applications")
        if (p === home) return Quickshell.env("USER") || "Home"
        if (p === "/") return Tr.t("Computer")
        return baseName(p)
    }
    function fmtSize(n) {
        if (n < 1000) return n + " bytes"
        const u = ["KB", "MB", "GB", "TB"]
        let v = n / 1000, i = 0
        while (v >= 1000 && i < u.length - 1) { v /= 1000; i++ }
        return (v >= 100 ? v.toFixed(0) : v.toFixed(1)) + " " + u[i]
    }
    function fmtDate(sec) {
        const d = new Date(sec * 1000), now = new Date()
        const mo = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][d.getMonth()]
        const hm = ("0" + d.getHours()).slice(-2) + ":" + ("0" + d.getMinutes()).slice(-2)
        if (d.toDateString() === now.toDateString()) return "Today, " + hm
        return mo + " " + d.getDate() + ", " + d.getFullYear()
    }

    readonly property var kindMap: ({
        png: ["PNG image", "image-x-generic"], jpg: ["JPEG image", "image-x-generic"], jpeg: ["JPEG image", "image-x-generic"],
        webp: ["WebP image", "image-x-generic"], gif: ["GIF image", "image-x-generic"], bmp: ["BMP image", "image-x-generic"],
        svg: ["SVG image", "image-x-generic"], avif: ["AVIF image", "image-x-generic"], tif: ["TIFF image", "image-x-generic"], tiff: ["TIFF image", "image-x-generic"],
        pdf: [Tr.t("PDF document"), "application-pdf"],
        txt: [Tr.t("Plain text"), "text-x-generic"], md: ["Markdown", "text-x-generic"], log: ["Log", "text-x-generic"],
        json: ["JSON", "text-x-generic"], yml: ["YAML", "text-x-generic"], yaml: ["YAML", "text-x-generic"], toml: ["TOML", "text-x-generic"],
        csv: ["CSV", "text-x-generic"], conf: ["Config", "text-x-generic"], ini: ["Config", "text-x-generic"],
        py: ["Python script", "text-x-script"], js: ["JavaScript", "text-x-script"], ts: ["TypeScript", "text-x-script"],
        sh: ["Shell script", "text-x-script"], nix: ["Nix", "text-x-script"], qml: ["QML", "text-x-script"],
        c: ["C source", "text-x-script"], cpp: ["C++ source", "text-x-script"], h: ["C header", "text-x-script"],
        rs: ["Rust source", "text-x-script"], go: ["Go source", "text-x-script"], java: ["Java source", "text-x-script"],
        html: ["HTML", "text-html"], css: ["CSS", "text-css"],
        mp3: ["MP3 audio", "audio-x-generic"], flac: ["FLAC audio", "audio-x-generic"], wav: ["WAV audio", "audio-x-generic"],
        ogg: ["Ogg audio", "audio-x-generic"], m4a: ["AAC audio", "audio-x-generic"], opus: ["Opus audio", "audio-x-generic"],
        mp4: ["MPEG-4 video", "video-x-generic"], mkv: ["Matroska video", "video-x-generic"], webm: ["WebM video", "video-x-generic"],
        mov: ["QuickTime movie", "video-x-generic"], avi: ["AVI video", "video-x-generic"],
        zip: ["ZIP archive", "package-x-generic"], tar: ["Tar archive", "package-x-generic"], gz: ["Gzip archive", "package-x-generic"],
        xz: ["XZ archive", "package-x-generic"], bz2: ["Bzip2 archive", "package-x-generic"], "7z": ["7-Zip archive", "package-x-generic"],
        rar: ["RAR archive", "package-x-generic"], zst: ["Zstd archive", "package-x-generic"],
        doc: ["Word document", "x-office-document"], docx: ["Word document", "x-office-document"], odt: ["OpenDocument text", "x-office-document"],
        xls: ["Excel spreadsheet", "x-office-spreadsheet"], xlsx: ["Excel spreadsheet", "x-office-spreadsheet"], ods: ["OpenDocument spreadsheet", "x-office-spreadsheet"],
        ppt: ["PowerPoint", "x-office-presentation"], pptx: ["PowerPoint", "x-office-presentation"], odp: ["OpenDocument presentation", "x-office-presentation"],
        iso: ["Disc image", "media-optical"], img: ["Disk image", "media-optical"],
        appimage: [Tr.t("Application"), "application-x-executable"], desktop: ["Launcher", "application-x-executable"]
    })
    readonly property var imageExt: ({ png: 1, jpg: 1, jpeg: 1, webp: 1, gif: 1, bmp: 1, svg: 1, avif: 1, tif: 1, tiff: 1 })
    function kindOf(e) {
        if (e.app) return Tr.t("Application")
        if (e.dir) return Tr.t("Folder")
        const k = kindMap[e.ext]
        if (k) return k[0]
        return e.ext !== "" ? e.ext.toUpperCase() + " file" : Tr.t("Document")
    }
    function iconNameOf(e) {
        if (e.dir) return "folder"
        const k = kindMap[e.ext]
        return k ? k[1] : "text-x-generic"
    }
    function iconUrl(e) {
        if (e.app) return Quickshell.iconPath(e.app.icon || "", "application-x-executable")
        const n = iconNameOf(e)
        return Quickshell.iconPath(n, e.dir ? "inode-directory" : "text-x-generic")
    }
    function isImage(e) { return !e.dir && imageExt[e.ext] === 1 }

    property var lq: []
    property string lcur: ""
    function load(path) {
        if (!path || path === "@search") return
        if (lcur !== path && lq.indexOf(path) < 0) lq.push(path)
        pump()
    }
    function reloadAll() {
        const seen = {}
        const l = chain.length > 0 ? chain : (cwd !== "" ? [cwd] : [])
        for (const p of l) {
            if (seen[p]) continue
            seen[p] = 1
            if (p === "recents://" && cache[p] && Date.now() - recentsAt < 30000) continue
            load(p)
        }
        refreshDevices()
    }
    function pump() {
        if (listProc.running || lq.length === 0) return
        lcur = lq.shift()
        if (lcur === "apps://") { loadApps(); lcur = ""; Qt.callLater(pump); return }
        if (lcur === "recents://") {
            recentsAt = Date.now()
            listProc.command = ["bash", "-c",
                'find "$HOME" -xdev \\( -name ".*" -o -name node_modules -o -name __pycache__ -o -name target -o -name result \\) -prune ' +
                '-o -type f -mtime -30 -printf "%y%Y\\t%s\\t%T@\\t%p\\n" 2>/dev/null | sort -t "$(printf \'\\t\')" -k3,3 -rn | head -n 300']
        } else
            listProc.command = ["find", realDir(lcur), "-mindepth", "1", "-maxdepth", "1", "-printf", "%y%Y\t%s\t%T@\t%f\n"]
        listProc.running = true
    }
    Process {
        id: listProc
        stdout: StdioCollector { onStreamFinished: fa.gotList(fa.lcur, text) }
        onExited: { fa.lcur = ""; fa.pump() }
    }
    function parseLines(text, base, full) {
        const out = []
        for (const line of text.split("\n")) {
            if (line === "") continue
            const t = line.split("\t")
            if (t.length < 4) continue
            const name0 = t.slice(3).join("\t")
            const path = full ? name0 : (base === "/" ? "" : base) + "/" + name0
            const name = full ? baseName(name0) : name0
            const dir = t[0].charAt(0) === "d" || t[0].charAt(1) === "d"
            const dot = name.lastIndexOf(".")
            out.push({
                name: name, path: path, dir: dir,
                size: parseInt(t[1]) || 0, mtime: parseFloat(t[2]) || 0,
                hidden: name.charAt(0) === ".",
                ext: (!dir && dot > 0) ? name.slice(dot + 1).toLowerCase() : "",
                where: full ? dirName(path) : ""
            })
        }
        return out
    }
    function gotList(path, text) {
        if (path === "") return
        if (rawCache[path] === text) return
        rawCache[path] = text
        cache[path] = parseLines(text, realDir(path), path === "recents://")
        rev++
        if (sel.length > 0) {
            const ex = {}
            for (const e of cache[path]) ex[e.path] = 1
            const keep = sel.filter(p => dirName(p) !== realDir(path) || ex[p])
            if (keep.length !== sel.length) sel = keep
        }
    }

    function view(path) {
        const _r = rev
        let a = path === "@search" ? searchResults : (cache[path] || [])
        if (!showHidden && path !== "trash:///") a = a.filter(e => !e.hidden)
        const q = query.toLowerCase()
        if (q !== "" && path !== "@search") a = a.filter(e => e.name.toLowerCase().indexOf(q) >= 0)
        const k = path === "apps://" ? "name" : sortKey, s = path === "apps://" ? 1 : (sortAsc ? 1 : -1)
        const cmpName = (x, y) => x.name.toLowerCase() < y.name.toLowerCase() ? -1 : (x.name.toLowerCase() > y.name.toLowerCase() ? 1 : 0)
        return a.slice().sort((x, y) => {
            if (k === "name" || k === "kind") { if (x.dir !== y.dir) return x.dir ? -1 : 1 }
            let c = 0
            if (k === "date") c = x.mtime - y.mtime
            else if (k === "size") c = x.size - y.size
            else if (k === "kind") { const kx = kindOf(x), ky = kindOf(y); c = kx < ky ? -1 : (kx > ky ? 1 : 0) }
            if (c === 0) c = cmpName(x, y)
            else if (k === "name") c = cmpName(x, y)
            return c * s
        })
    }
    function loadApps() {
        const out = [], seen = {}
        for (const e of DesktopEntries.applications.values) {
            if (e.noDisplay) continue
            const key = (e.name || "").toLowerCase()
            if (key === "" || seen[key]) continue
            seen[key] = true
            out.push({ name: e.name, path: "app:" + e.id, dir: false, size: 0, mtime: 0, hidden: false, ext: "", where: "", app: e })
        }
        cache["apps://"] = out
        rev++
    }
    readonly property var monthNames: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    function dateGroup(sec) {
        const now = new Date()
        const day0 = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime() / 1000
        if (sec >= day0) return Tr.t("Today")
        if (sec >= day0 - 86400) return Tr.t("Yesterday")
        if (sec >= day0 - 7 * 86400) return Tr.t("Previous 7 Days")
        if (sec >= day0 - 30 * 86400) return Tr.t("Previous 30 Days")
        const d = new Date(sec * 1000)
        if (d.getFullYear() === now.getFullYear()) return Tr.t(monthNames[d.getMonth()])
        return String(d.getFullYear())
    }
    function iconRows(list, cols, grp) {
        const rows = []
        let cur = null, g = null
        for (const e of list) {
            if (grp) { const k = dateGroup(e.mtime); if (k !== g) { g = k; rows.push({ h: k, first: rows.length === 0 }); cur = null } }
            if (!cur || cur.items.length >= cols) { cur = { items: [] }; rows.push(cur) }
            cur.items.push(e)
        }
        return rows
    }
    function moveSelV(dir, rows) {
        const it = rows.filter(r => r.items)
        if (it.length === 0) return
        let ri = -1, ci = 0
        const last = sel.length > 0 ? sel[sel.length - 1] : ""
        for (let r = 0; r < it.length && ri < 0; r++) for (let c = 0; c < it[r].items.length; c++) if (it[r].items[c].path === last) { ri = r; ci = c; break }
        if (ri < 0) { const e = dir > 0 ? it[0].items[0] : it[it.length - 1].items[it[it.length - 1].items.length - 1]; sel = [e.path]; anchorPath = e.path; return }
        const nr = Math.max(0, Math.min(it.length - 1, ri + dir))
        const e = it[nr].items[Math.min(ci, it[nr].items.length - 1)]
        sel = [e.path]; anchorPath = e.path
    }
    readonly property string listPath: searching ? "@search" : (viewMode === "column" && chain.length > 0 ? chain[chain.length - 1] : cwd)
    function currentList() { return view(listPath) }

    function go(p, push) {
        if (p === undefined || p === "") return
        if (p.length > 1 && p.charAt(p.length - 1) === "/" && p.indexOf("://") < 0) p = p.slice(0, -1)
        if (isLocked(p) && !unlocked[p]) { unlockFolder(p, false, () => fa.go(p, push)); return }
        relockStale(p)
        if (push !== false) { hist = hist.slice(0, hidx + 1).concat([p]); hidx = hist.length - 1 }
        cwd = p; chain = [p]
        sel = []; anchorPath = ""; previewEntry = null; renaming = ""
        query = ""; searching = false; status = ""
        load(p)
    }
    function back() { if (hidx > 0) { hidx--; go(hist[hidx], false) } }
    function forward() { if (hidx < hist.length - 1) { hidx++; go(hist[hidx], false) } }
    function up() { if (cwd !== "/" ) go(parentOf(cwd)) }
    function setView(m) {
        if (viewMode === m) return
        viewMode = m
        if (m === "column") { chain = [cwd]; load(cwd) }
        previewEntry = null
    }
    function enterCol(i, e) {
        sel = [e.path]; anchorPath = e.path; renaming = ""
        if (e.dir && isLocked(e.path) && !unlocked[e.path]) { unlockFolder(e.path, false, () => fa.enterCol(i, e)); return }
        if (e.dir) {
            chain = chain.slice(0, i + 1).concat([e.path]); cwd = e.path; previewEntry = null
            relockStale(e.path)
            load(e.path)
        } else {
            chain = chain.slice(0, i + 1); cwd = chain[i]; previewEntry = e
        }
    }
    function openEntry(e) {
        if (e.app) { e.app.execute(); return }
        if (e.dir) {
            if (searching || viewMode === "icon") go(e.path)
            else go(e.path)
        } else if (isArchive(e) && !isTrash) {
            sel = [e.path]
            extractSel()
        } else {
            Quickshell.execDetached(["xdg-open", e.path])
        }
    }
    function openSelected() {
        const l = currentList()
        for (const p of sel) for (const e of l) if (e.path === p) { openEntry(e); return }
    }
    function selectedEntries() {
        const out = [], l = currentList()
        for (const p of sel) for (const e of l) if (e.path === p) { out.push(e); break }
        return out
    }
    function entryByPath(p) {
        for (const e of currentList()) if (e.path === p) return e
        return null
    }
    function selectOnly(e) { sel = [e.path]; anchorPath = e.path; if (viewMode === "column") previewEntry = e.dir ? null : e }
    function clickEntry(e, mods) {
        if (mods & (Qt.ControlModifier | Qt.MetaModifier)) {
            sel = sel.indexOf(e.path) >= 0 ? sel.filter(p => p !== e.path) : sel.concat([e.path]); anchorPath = e.path
        } else if ((mods & Qt.ShiftModifier) && anchorPath !== "") {
            const l = currentList()
            let a = -1, b = -1
            for (let i = 0; i < l.length; i++) { if (l[i].path === anchorPath) a = i; if (l[i].path === e.path) b = i }
            if (a >= 0 && b >= 0) sel = l.slice(Math.min(a, b), Math.max(a, b) + 1).map(x => x.path)
        } else {
            selectOnly(e)
        }
    }
    function moveSel(delta) {
        const l = currentList()
        if (l.length === 0) return
        let i = -1
        for (let k = 0; k < l.length; k++) if (sel.length > 0 && l[k].path === sel[sel.length - 1]) { i = k; break }
        i = i < 0 ? (delta > 0 ? 0 : l.length - 1) : Math.max(0, Math.min(l.length - 1, i + delta))
        const e = l[i]
        sel = [e.path]; anchorPath = e.path
        if (viewMode === "column") { enterCol(chain.length - 1, e) }
    }

    property var opq: []
    function runOp(cmd, args, refresh, after) {
        opq.push({ cmd: cmd, args: args, refresh: refresh, after: after })
        busy = true
        pumpOp()
    }
    function pumpOp() {
        if (opProc.running || opq.length === 0) return
        opProc.command = ["bash", "-c", opq[0].cmd, "_"].concat(opq[0].args)
        opProc.running = true
    }
    Process {
        id: opProc
        stdout: StdioCollector { id: opOut }
        stderr: StdioCollector { id: opErr }
        onExited: code => {
            const o = fa.opq.shift()
            if (code !== 0) { fa.status = "Error: " + (opErr.text.trim().split("\n")[0] || ("exit " + code)); Theme.sound("error") }
            for (const p of o.refresh) { fa.rawCache[p] = null; fa.load(p) }
            if (o.after) o.after(opOut.text.trim(), code)
            fa.busy = fa.opq.length > 0
            fa.pumpOp()
        }
    }

    function newFolder() {
        if (isTrash || isVirtual) return
        const d = viewMode === "column" && chain.length > 0 ? chain[chain.length - 1] : cwd
        runOp('d="$1/untitled folder"; n=2; while [ -e "$d" ]; do d="$1/untitled folder $n"; n=$((n+1)); done; mkdir -- "$d" && printf "%s" "$d"',
              [d], [d], (out, code) => { if (code === 0 && out !== "") { fa.sel = [out]; fa.anchorPath = out; fa.renaming = out } })
    }
    function doRename(path, name) {
        renaming = ""
        name = name.trim()
        if (name === "" || name.indexOf("/") >= 0 || name === baseName(path)) return
        const d = dirName(path)
        runOp('mv -n -- "$1" "$2/$3"', [path, d, name], [d], (out, code) => { if (code === 0) { fa.moveMeta(path, d + "/" + name); fa.sel = [d + "/" + name] } })
    }
    function copySel(cut) {
        const s = sel.slice()
        if (s.length === 0) return
        clipPaths = s; clipCut = cut
        status = (cut ? "Cut " : "Copied ") + s.length + (s.length === 1 ? " item" : " items")
    }
    readonly property string pasteScript: [
        'dest="$1"; mode="$2"; shift 2',
        'for s in "$@"; do',
        '  b="$(basename "$s")"; t="$dest/$b"',
        '  if [ -e "$t" ] && [ "$mode" = cut ] && [ "$(dirname "$s")" = "$dest" ]; then continue; fi',
        '  if [ -e "$t" ]; then',
        '    stem="${b%.*}"; ext=""',
        '    case "$b" in *.*) [ -n "$stem" ] && ext=".${b##*.}" ;; esac',
        '    [ -z "$stem" ] && stem="$b"',
        '    n=1; t="$dest/$stem copy$ext"',
        '    while [ -e "$t" ]; do n=$((n+1)); t="$dest/$stem copy $n$ext"; done',
        '  fi',
        '  if [ "$mode" = cut ]; then mv -- "$s" "$t"; else cp -a -- "$s" "$t"; fi',
        'done'
    ].join("\n")
    function paste() {
        if (clipPaths.length === 0 || isTrash || isVirtual) return
        const d = viewMode === "column" && chain.length > 0 ? chain[chain.length - 1] : cwd
        const refresh = [d]
        for (const p of clipPaths) { const pd = dirName(p); if (refresh.indexOf(pd) < 0) refresh.push(pd) }
        runOp(pasteScript, [d, clipCut ? "cut" : "copy"].concat(clipPaths), refresh)
        if (clipCut) { clipPaths = []; clipCut = false }
    }
    function duplicateSel() {
        const s = sel.slice()
        if (s.length === 0 || isTrash) return
        const d = dirName(s[0])
        runOp(pasteScript, [d, "copy"].concat(s), [d])
    }
    function trashSel() {
        const s = sel.slice()
        if (s.length === 0) return
        const dirs = []
        for (const p of s) { const d = dirName(p); if (dirs.indexOf(d) < 0) dirs.push(d) }
        if (isTrash) {
            ask({ title: Tr.t("Delete permanently?"), msg: s.length === 1 ? "“" + baseName(s[0]) + "” will be deleted immediately. This cannot be undone."
                                                                   : s.length + " items will be deleted immediately. This cannot be undone.",
                  ok: Tr.t("Delete"), danger: true, fields: [],
                  run: v => { fa.closeDlg(); fa.runOp('rm -rf -- "$@"', s, ["trash:///"]); fa.sel = [] } })
            return
        }
        runOp('gio trash -- "$@"', s, dirs.concat(["trash:///"]))
        sel = []; previewEntry = null
    }
    function putBack() {
        const s = sel.slice()
        if (s.length === 0) return
        runOp('t="$HOME/.local/share/Trash"; for f in "$@"; do n="$(basename "$f")"; i="$t/info/$n.trashinfo"; ' +
              'p="$(sed -n "s/^Path=//p" "$i" | head -n1)"; p="$(printf "%b" "${p//%/\\\\x}")"; ' +
              '[ -n "$p" ] && mkdir -p "$(dirname "$p")" && mv -n -- "$f" "$p" && rm -f "$i"; done', s, ["trash:///"])
        sel = []
    }
    function emptyTrash() {
        ask({ title: Tr.t("Empty the Trash?"), msg: "All items in the Trash will be deleted permanently. This cannot be undone.",
              ok: Tr.t("Empty Trash"), danger: true, fields: [],
              run: v => { fa.closeDlg(); Theme.sound("trash"); fa.runOp('gio trash --empty', [], ["trash:///"]); fa.sel = []; fa.previewEntry = null } })
    }
    function compressSel() {
        const s = sel.slice()
        if (s.length === 0 || isTrash) return
        const d = dirName(s[0])
        runOp(['cd "$(dirname "$1")" || exit 1',
               'if [ $# -eq 1 ]; then base="$(basename "$1")"; else base="Archive"; fi',
               'out="$base.zip"; n=1; while [ -e "$out" ]; do n=$((n+1)); out="$base $n.zip"; done',
               'args=(); for f in "$@"; do args+=("./$(basename "$f")"); done',
               'zip -q -r -X "$out" "${args[@]}"'].join("\n"), s, [d])
    }
    readonly property var archiveRe: /\.(zip|tar|tar\.gz|tgz|tar\.bz2|tbz|tbz2|tar\.xz|txz|tar\.zst|gz|bz2|xz|zst)$/i
    function isArchive(e) { return !!e && !e.dir && !e.app && archiveRe.test(e.name || baseName(e.path)) }
    function extractSel() {
        const s = selectedEntries().filter(isArchive).map(e => e.path)
        if (s.length === 0 || isTrash) return
        const d = dirName(s[0])
        runOp([
            'for a in "$@"; do',
            '  d="$(dirname "$a")"; b="$(basename "$a")"',
            '  case "$b" in',
            '    *.tar.gz) stem="${b%.tar.gz}" ;;',
            '    *.tar.bz2) stem="${b%.tar.bz2}" ;;',
            '    *.tar.xz) stem="${b%.tar.xz}" ;;',
            '    *.tar.zst) stem="${b%.tar.zst}" ;;',
            '    *) stem="${b%.*}" ;;',
            '  esac',
            '  [ -n "$stem" ] || stem="$b"',
            '  tmp="$(mktemp -d "$d/.unpack-XXXXXX")" || exit 1',
            '  case "$b" in',
            '    *.zip) unzip -q -o "$a" -d "$tmp" ;;',
            '    *.tar|*.tar.*|*.tgz|*.tbz|*.tbz2|*.txz) tar -xf "$a" -C "$tmp" ;;',
            '    *.gz) gunzip -c -- "$a" > "$tmp/$stem" ;;',
            '    *.bz2) bunzip2 -c -- "$a" > "$tmp/$stem" ;;',
            '    *.xz) unxz -c -- "$a" > "$tmp/$stem" ;;',
            '    *.zst) zstd -dqc -- "$a" > "$tmp/$stem" ;;',
            '    *) rm -rf "$tmp"; continue ;;',
            '  esac || { rm -rf "$tmp"; exit 1; }',
            '  n=0; only=""',
            '  for e in "$tmp"/* "$tmp"/.[!.]*; do [ -e "$e" ] || continue; n=$((n+1)); only="$e"; done',
            '  if [ "$n" = 1 ]; then name="$(basename "$only")"; else name="$stem"; fi',
            '  dest="$d/$name"; i=2',
            '  while [ -e "$dest" ]; do dest="$d/$name $i"; i=$((i+1)); done',
            '  if [ "$n" = 1 ]; then mv -- "$only" "$dest"; rmdir "$tmp"; else chmod 755 "$tmp"; mv -- "$tmp" "$dest"; fi',
            'done'
        ].join("\n"), s, [d])
    }
    function shareSel() {
        const s = sel.slice()
        if (s.length > 0) LocalIpc.run(["lazdrop", "share", s.join("\n")])
    }
    function terminalHere() {
        let d = viewMode === "column" && chain.length > 0 ? chain[chain.length - 1] : cwd
        if (d === "recents://" || d === "apps://") d = home
        Quickshell.execDetached(["kitty", "--directory", realDir(d)])
    }
    function quickLook() {
        const l = currentList().filter(e => fa.showHidden || !e.hidden)
        const s = selectedEntries()
        if (l.length === 0 || s.length === 0) return
        const items = l.map(e => ({ path: e.path, name: e.name, dir: e.dir, size: e.size, mtime: e.mtime }))
        let i = l.findIndex(e => e.path === s[0].path)
        QuickLook.toggle(items, Math.max(0, i), k => { const e = fa.entryByPath(items[k].path); if (e) fa.selectOnly(e) })
    }

    function runSearch() {
        const q = query.trim()
        if (q === "") { searching = false; return }
        searching = true; searchResults = []; sel = []
        searchProc.command = ["bash", "-c",
            'find "$1" -iname "*$2*" -not -path "*/.*" -printf "%y%Y\\t%s\\t%T@\\t%p\\n" 2>/dev/null | head -n 500',
            "_", realDir(viewMode === "column" && chain.length > 0 ? chain[chain.length - 1] : cwd), q]
        searchProc.running = true
    }
    Process {
        id: searchProc
        stdout: StdioCollector {
            onStreamFinished: { if (fa.searching) { fa.searchResults = fa.parseLines(text, "", true); fa.rev++ } }
        }
    }

    function refreshDevices() { if (!devProc.running) devProc.running = true }
    Process {
        id: devProc
        command: ["lsblk", "-J", "-o", "NAME,LABEL,MOUNTPOINT,RM,HOTPLUG,TYPE,FSTYPE,SIZE,PATH,PKNAME"]
        stdout: StdioCollector { onStreamFinished: fa.gotDev(text) }
    }
    function gotDev(t) {
        let j
        try { j = JSON.parse(t) } catch (e) { return }
        const yes = v => v === true || v === 1 || v === "1"
        const out = []
        const walk = (n, inherit) => {
            const rem = inherit || yes(n.rm) || yes(n.hotplug)
            const kids = n.children || []
            if (rem && (n.type === "part" || (n.type === "disk" && kids.length === 0) || n.type === "rom") && n.fstype) {
                const mp = n.mountpoint || ""
                if (mp.indexOf("/boot") !== 0 && mp !== "/" && mp !== "[SWAP]")
                    out.push({ name: n.label || (n.size ? n.size + " Volume" : n.name), path: n.path, mount: mp, disk: n.pkname ? "/dev/" + n.pkname : n.path })
            }
            for (const c of kids) walk(c, rem)
        }
        for (const n of (j.blockdevices || [])) walk(n, false)
        if (JSON.stringify(out) !== JSON.stringify(devices)) devices = out
    }
    function openDevice(d) {
        if (d.mount !== "") { go(d.mount); return }
        status = "Mounting " + d.name + "…"
        runOp('udisksctl mount -b "$1"', [d.path], [], (out, code) => {
            const m = out.match(/ at (.+?)\.?$/)
            fa.refreshDevices()
            if (code === 0 && m) { fa.status = ""; fa.go(m[1]) }
        })
    }
    function ejectDevice(d) {
        status = "Ejecting " + d.name + "…"
        runOp('udisksctl unmount -b "$1"; udisksctl power-off -b "$2" 2>/dev/null; true', [d.path, d.disk], [], () => {
            fa.status = ""; fa.refreshDevices()
            if (fa.cwd.indexOf(d.mount) === 0 && d.mount !== "") fa.go(fa.home)
        })
    }

    Process {
        id: favProc
        command: ["bash", "-c", 'for d in Desktop Documents Downloads Pictures Music Videos; do [ -d "$HOME/$d" ] && echo "$d"; done']
        stdout: StdioCollector { onStreamFinished: fa.favs = text.split("\n").filter(x => x !== "") }
    }

    Timer {
        interval: 3000; repeat: true; running: fa.shown && !fa.dragOn
        onTriggered: fa.reloadAll()
    }

    property var menu: null
    property var menuLast: null
    function openMenu(x, y, items) { menu = { x: x, y: y, items: items }; menuLast = menu }
    function closeMenu() { menu = null }
    property string menuCtx: ""
    property var menuDev: null
    function menuForEntry() {
        const one = sel.length === 1
        const es = selectedEntries()
        const allDirs = es.length > 0 && es.every(e => e.dir)
        const it = []
        if (isTrash) {
            it.push({ id: "putback", text: Tr.t("Put Back"), glyph: "\uf0e2" })
            it.push({ id: "delnow", text: Tr.t("Delete Immediately"), glyph: "\uf014" })
            it.push({ sep: true })
            it.push({ id: "emptytrash", text: Tr.t("Empty Trash"), glyph: "\uf1f8" })
            return it
        }
        if (isApps) return [{ id: "open", text: Tr.t("Open"), glyph: "\uf07c" }]
        it.push({ id: "open", text: Tr.t("Open"), glyph: "\uf07c" })
        if (es.length > 0 && !es.some(e => e.dir || e.app)) it.push({ id: "openwith", text: Tr.t("Open With…"), glyph: "\uf08e" })
        if (one && (isRecents || searching)) it.push({ id: "reveal", text: Tr.t("Show in Enclosing Folder"), glyph: "\uf07b" })
        if (allDirs && !isTrash) it.push({ id: "addside", text: Tr.t("Add to Sidebar"), glyph: "\uf005" })
        if (one && es.length > 0 && es[0].dir) it.push({ id: "terminal", text: Tr.t("Open in Terminal"), glyph: "\uf120" })
        it.push({ sep: true })
        if (allDirs) {
            it.push({ colorRow: true })
            if (one) {
                if (isLocked(es[0].path)) it.push({ id: "unlock", text: Tr.t("Remove Lock…"), glyph: "\uf09c" })
                else it.push({ id: "lock", text: Tr.t("Lock Folder…"), glyph: "\uf023" })
            }
            it.push({ sep: true })
        }
        if (one) it.push({ id: "rename", text: Tr.t("Rename"), glyph: "\uf040" })
        it.push({ id: "duplicate", text: Tr.t("Duplicate"), glyph: "\uf24d" })
        if (es.length > 0 && es.every(isArchive)) it.push({ id: "extract", text: Tr.t("Uncompress"), glyph: "\uf1c6" })
        it.push({ id: "compress", text: Tr.t("Compress"), glyph: "\uf1c6" })
        it.push({ id: "copy", text: Tr.t("Copy"), glyph: "\uf0c5" })
        it.push({ id: "cut", text: Tr.t("Cut"), glyph: "\uf0c4" })
        it.push({ id: "trash", text: Tr.t("Move to Trash"), glyph: "\uf014" })
        it.push({ sep: true })
        it.push({ id: "share", text: Tr.t("LazDrop…"), glyph: "\uf1e0" })
        if (Phone.connected) it.push({ id: "tophone", text: Phone.sendLabel, glyph: "\uf10b" })
        if (one) it.push({ id: "copypath", text: Tr.t("Copy Path"), glyph: "\uf0c1" })
        return it
    }
    function menuForEmpty() {
        const it = []
        if (isTrash) { it.push({ id: "emptytrash", text: Tr.t("Empty Trash"), glyph: "\uf1f8" }); it.push({ sep: true }) }
        else if (isVirtual) {}
        else {
            it.push({ id: "newfolder", text: Tr.t("New Folder"), glyph: "\uf07b" })
            it.push({ id: "paste", text: Tr.t("Paste"), glyph: "\uf0ea", off: clipPaths.length === 0 })
            it.push({ id: "terminal", text: Tr.t("Open Terminal Here"), glyph: "\uf120" })
            it.push({ sep: true })
        }
        it.push({ id: "v:icon", text: "as Icons", glyph: "\uf009", check: viewMode === "icon" })
        it.push({ id: "v:column", text: "as Columns", glyph: "\uf0db", check: viewMode === "column" })
        it.push({ sep: true })
        it.push({ id: "s:name", text: Tr.t("Sort by Name"), check: sortKey === "name" })
        it.push({ id: "s:date", text: Tr.t("Sort by Date"), check: sortKey === "date" })
        it.push({ id: "s:size", text: Tr.t("Sort by Size"), check: sortKey === "size" })
        it.push({ id: "s:kind", text: Tr.t("Sort by Kind"), check: sortKey === "kind" })
        it.push({ sep: true })
        it.push({ id: "hidden", text: Tr.t("Show Hidden Files"), glyph: "\uf06e", check: showHidden })
        return it
    }
    function menuForSide(m) {
        menuCtx = m.path || ""; menuDev = m.dev || null
        const it = []
        if (m.kind === "d") {
            it.push({ id: "sopen", text: Tr.t("Open"), glyph: "\uf07c" })
            it.push({ id: "eject", text: Tr.t("Eject"), glyph: "\uf052" })
        } else if (m.path === "trash:///") {
            it.push({ id: "sopen", text: Tr.t("Open"), glyph: "\uf07c" })
            it.push({ id: "emptytrash", text: Tr.t("Empty Trash"), glyph: "\uf1f8" })
        } else {
            it.push({ id: "sopen", text: Tr.t("Open"), glyph: "\uf07c" })
            if (m.path.indexOf("://") < 0) it.push({ id: "sterm", text: Tr.t("Open in Terminal"), glyph: "\uf120" })
        }
        if (m.fav) { it.push({ sep: true }); it.push({ id: "unfav", text: Tr.t("Remove from Sidebar"), glyph: "\uf00d" }) }
        return it
    }
    function doMenu(id) {
        closeMenu()
        if (id.indexOf("v:") === 0) { setView(id.slice(2)); return }
        if (id.indexOf("s:") === 0) {
            const k = id.slice(2)
            if (sortKey === k) sortAsc = !sortAsc; else { sortKey = k; sortAsc = k !== "date" }
            return
        }
        if (id.indexOf("color:") === 0) { setTone(selectedEntries().filter(e => e.dir).map(e => e.path), id.slice(6)); return }
        switch (id) {
        case "open": openSelected(); break
        case "openwith": openWith(selectedEntries().filter(e => !e.dir && !e.app).map(e => e.path)); break
        case "sopen": if (menuCtx !== "") go(menuCtx); break
        case "unfav": if (menuCtx !== "") removeFav(menuCtx); break
        case "addside": addFavs(selectedEntries().filter(e => e.dir).map(e => e.path), ""); break
        case "reveal": if (sel.length === 1) { const p = sel[0]; go(dirName(p)); sel = [p]; anchorPath = p } break
        case "sterm": if (menuCtx !== "") Quickshell.execDetached(["kitty", "--directory", menuCtx]); break
        case "eject": if (menuDev) ejectDevice(menuDev); break
        case "terminal": {
            const es = selectedEntries()
            if (es.length > 0 && es[0].dir) Quickshell.execDetached(["kitty", "--directory", es[0].path]); else terminalHere()
            break
        }
        case "lock": { const es = selectedEntries(); if (es.length === 1) lockFolder(es[0].path); break }
        case "unlock": { const es = selectedEntries(); if (es.length === 1) unlockFolder(es[0].path, true, null); break }
        case "rename": if (sel.length === 1) renaming = sel[0]; break
        case "duplicate": duplicateSel(); break
        case "extract": extractSel(); break
        case "compress": compressSel(); break
        case "copy": copySel(false); break
        case "cut": copySel(true); break
        case "paste": paste(); break
        case "trash": trashSel(); break
        case "delnow": trashSel(); break
        case "putback": putBack(); break
        case "emptytrash": emptyTrash(); break
        case "share": shareSel(); break
        case "tophone": Phone.share(sel.slice()); break
        case "copypath": if (sel.length > 0) Quickshell.execDetached(["wl-copy", sel[0]]); break
        case "newfolder": newFolder(); break
        case "hidden": showHidden = !showHidden; break
        }
    }

    AppWin {
        id: win
        open: fa.shown
        title: "Files"
        implicitWidth: 1040
        implicitHeight: 660
        onCloseRequested: fa.shown = false
        onOpened: {
            if (fa.cwd === "") fa.go(fa.home)
            favProc.running = true
            fa.reloadAll()
            frame.forceActiveFocus()
        }

        Item {
            id: frame
            anchors.fill: parent
            focus: true

            Keys.onPressed: ev => {
                const ctrl = ev.modifiers & Qt.ControlModifier, shift = ev.modifiers & Qt.ShiftModifier, alt = ev.modifiers & Qt.AltModifier
                const col = fa.viewMode === "column"
                if (ctrl && ev.key === Qt.Key_C) fa.copySel(false)
                else if (ctrl && ev.key === Qt.Key_X) fa.copySel(true)
                else if (ctrl && ev.key === Qt.Key_V) fa.paste()
                else if (ctrl && ev.key === Qt.Key_D) fa.duplicateSel()
                else if (ctrl && ev.key === Qt.Key_A) fa.sel = fa.currentList().map(e => e.path)
                else if (ctrl && shift && ev.key === Qt.Key_N) fa.newFolder()
                else if (ctrl && ev.key === Qt.Key_F) { search.input.forceActiveFocus(); search.input.selectAll() }
                else if (ctrl && ev.key === Qt.Key_1) fa.setView("icon")
                else if (ctrl && ev.key === Qt.Key_2) fa.setView("column")
                else if (ctrl && (ev.key === Qt.Key_Period || ev.key === Qt.Key_Greater) && shift) fa.showHidden = !fa.showHidden
                else if (fa.ow && (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter)) fa.finishOpenWith()
                else if (fa.ow && ev.key === Qt.Key_Escape) fa.closeOpenWith()
                else if (ctrl && ev.key === Qt.Key_Up) fa.up()
                else if (ctrl && ev.key === Qt.Key_Down) fa.openSelected()
                else if (ctrl && ev.key === Qt.Key_Home) fa.up()
                else if (ctrl && ev.key === Qt.Key_End) fa.openSelected()
                else if (ctrl && ev.nativeScanCode === 34) fa.back()
                else if (ctrl && ev.nativeScanCode === 35) fa.forward()
                else if (shift && ev.key === Qt.Key_Home) fa.homeAt = Date.now()
                else if (ev.key === Qt.Key_Backspace && Date.now() - fa.homeAt < 250) { fa.homeAt = 0; fa.trashSel() }
                else if (alt && ev.key === Qt.Key_Left) fa.back()
                else if (alt && ev.key === Qt.Key_Right) fa.forward()
                else if (ev.key === Qt.Key_Delete || (ctrl && ev.key === Qt.Key_Backspace)) fa.trashSel()
                else if (ev.key === Qt.Key_F2) { if (fa.sel.length === 1) fa.renaming = fa.sel[0] }
                else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { if (fa.sel.length === 1 && fa.renaming === "") fa.renaming = fa.sel[0]; else fa.openSelected() }
                else if (ev.key === Qt.Key_Space) fa.quickLook()
                else if (ev.key === Qt.Key_Escape) {
                    if (fa.dragOn) fa.endDrag(true)
                    else if (fa.dlg) fa.closeDlg()
                    else if (fa.menu) fa.closeMenu()
                    else if (fa.searching || fa.query !== "") { fa.query = ""; search.text = ""; fa.searching = false }
                    else if (fa.sel.length > 0) fa.sel = []
                    else { ev.accepted = false; return }
                }
                else if (ev.key === Qt.Key_Up) { if (col) fa.moveSel(-1); else fa.moveSelV(-1, grid.model) }
                else if (ev.key === Qt.Key_Down) { if (col) fa.moveSel(1); else fa.moveSelV(1, grid.model) }
                else if (ev.key === Qt.Key_Left) { if (col) { if (fa.chain.length > 1) { const prev = fa.chain[fa.chain.length - 2]; fa.chain = fa.chain.slice(0, -1); fa.cwd = prev; fa.previewEntry = null; fa.sel = [fa.chain.length > 0 ? fa.chain[fa.chain.length - 1] : prev] } } else fa.moveSel(-1) }
                else if (ev.key === Qt.Key_Right) { if (col) { const l = fa.currentList(); if (fa.sel.length === 1) { const e = fa.entryByPath(fa.sel[0]); if (e && e.dir) { const nl = fa.view(e.path); if (nl.length > 0) { fa.enterCol(fa.chain.length - 1, e); fa.enterCol(fa.chain.length - 1, nl[0]) } } } } else fa.moveSel(1) }
                else { ev.accepted = false; return }
                ev.accepted = true
            }

            Item {
                id: side
                x: 0; y: 0; width: 214; height: parent.height
                Rectangle { anchors.fill: parent; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0, 0, 0, 0.035) }
                Rectangle { x: parent.width - 1; width: 1; height: parent.height; color: Theme.stroke }
                TrafficLights { x: 18; y: 18; z: 5; onClose: fa.shown = false }

                readonly property var model: {
                    const m = []
                    m.push({ kind: "i", name: Tr.t("Recents"), path: "recents://", glyph: "recent" })
                    m.push({ kind: "h", name: Tr.t("Favorites"), favHead: true })
                    for (const p of fa.favList) m.push({ kind: "i", fav: true, name: fa.favName(p), path: p, glyph: fa.favGlyph(p) })
                    m.push({ kind: "h", name: Tr.t("Locations"), favEnd: true })
                    m.push({ kind: "i", name: Tr.t("Computer"), path: "/", glyph: "computer" })
                    m.push({ kind: "i", name: Tr.t("Trash"), path: "trash:///", glyph: "trash" })
                    if (fa.devices.length > 0) {
                        m.push({ kind: "h", name: Tr.t("Devices") })
                        for (const d of fa.devices) m.push({ kind: "d", name: d.name, path: d.mount, dev: d, glyph: "drive" })
                    }
                    return m
                }

                ListView {
                    id: sideList
                    x: 8; y: 50; width: parent.width - 16; height: parent.height - 58
                    clip: true; spacing: 1
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    model: side.model
                    MouseArea {
                        parent: side
                        x: sideList.x; y: sideList.y; width: sideList.width; height: sideList.height
                        z: 5
                        acceptedButtons: Qt.NoButton
                        onWheel: w => fa.wheelOn(sideList, w, false)
                    }
                    delegate: Item {
                        id: srow
                        required property var modelData
                        readonly property bool header: modelData.kind === "h"
                        readonly property bool cur: !header && modelData.path !== "" && fa.cwd === modelData.path
                        width: ListView.view.width
                        height: header ? 30 : 32
                        Rectangle {
                            visible: !srow.header
                            anchors.fill: parent; radius: 9
                            color: srow.cur ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.09)) : (sm.containsMouse ? Theme.hover : "transparent")
                        }
                        Text {
                            visible: srow.header
                            x: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                            text: srow.modelData.name
                            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold
                        }
                        Row {
                            visible: !srow.header
                            x: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 9
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: srow.modelData.glyph || "folder"
                                size: 18
                                reactive: false
                                color: srow.cur ? Theme.accent : Theme.fg
                            }
                            Text {
                                width: srow.width - 70; elide: Text.ElideRight
                                anchors.verticalCenter: parent.verticalCenter
                                text: srow.modelData.name
                                color: srow.cur ? Theme.accent : Theme.fg
                                font.family: Theme.font; font.pixelSize: 14
                                font.weight: srow.cur ? Font.Medium : Font.Normal
                            }
                        }
                        Rectangle {
                            visible: srow.modelData.kind === "d" && (sm.containsMouse || ej.containsMouse)
                            anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                            width: 22; height: 22; radius: 11
                            color: ej.containsMouse ? Theme.hover : "transparent"
                            Text { anchors.centerIn: parent; text: "⏏"; color: Theme.fg2; font.pixelSize: 14 }
                            MouseArea { id: ej; anchors.fill: parent; hoverEnabled: true; onClicked: fa.ejectDevice(srow.modelData.dev) }
                        }
                        Rectangle {
                            visible: !srow.header && sdrop.containsDrag
                            anchors.fill: parent; radius: 9
                            color: Qt.rgba(1, 1, 1, 0.10); border.width: 2; border.color: Theme.accent
                        }
                        DropArea {
                            id: sdrop
                            anchors.fill: parent
                            keys: ["application/x-lazure-files"]
                            readonly property string tp: srow.modelData.kind === "d" ? (srow.modelData.dev ? srow.modelData.dev.mount : "") : (srow.modelData.path || "")
                            enabled: !srow.header && tp !== "" && fa.canDropOn(tp)
                            onDropped: drop => fa.dropFrom(drop, tp)
                        }
                        DropArea {
                            id: ins
                            x: 0; y: -6; width: parent.width; height: 12
                            keys: ["application/x-lazure-files"]
                            enabled: (srow.modelData.fav || srow.modelData.favEnd === true) && fa.dragDirs().length > 0
                            onDropped: drop => {
                                drop.accepted = true
                                const ds = fa.dragDirs()
                                fa.addFavs(ds, srow.modelData.fav ? srow.modelData.path : "")
                            }
                        }
                        Rectangle {
                            visible: ins.containsDrag
                            x: 6; y: -1; width: parent.width - 12; height: 2; radius: 1
                            color: Theme.accent
                            Rectangle { x: -3; y: -2; width: 6; height: 6; radius: 3; color: "transparent"; border.width: 1.5; border.color: Theme.accent }
                        }
                        MouseArea {
                            id: sm
                            anchors.fill: parent; hoverEnabled: true
                            enabled: !srow.header
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            z: -1
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    const p = mapToItem(frame, mouse.x, mouse.y)
                                    fa.openMenu(p.x, p.y, fa.menuForSide(srow.modelData))
                                }
                                else if (srow.modelData.kind === "d") fa.openDevice(srow.modelData.dev)
                                else fa.go(srow.modelData.path)
                                frame.forceActiveFocus()
                            }
                        }
                    }
                }
            }

            Item {
                id: tool
                x: side.width; y: 0; width: parent.width - side.width; height: 54

                Row {
                    x: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                    MacBtn { icon: "back"; implicitWidth: 40; opacity: fa.hidx > 0 ? 1 : 0.4; onClicked: fa.back() }
                    MacBtn { icon: "chevron"; implicitWidth: 40; opacity: fa.hidx < fa.hist.length - 1 ? 1 : 0.4; onClicked: fa.forward() }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: 8
                        text: fa.searching ? Tr.t("Search") : fa.folderTitle(fa.cwd)
                        width: Math.max(60, tool.width - 560); elide: Text.ElideRight
                        color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.DemiBold
                    }
                }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Item {
                        width: 84; height: 32
                        Glass { anchors.fill: parent; radius: 16 }
                        Rectangle {
                            x: fa.viewMode === "icon" ? 3 : 43; y: 3; width: 38; height: 26; radius: 13
                            color: Theme.dark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(0, 0, 0, 0.12)
                            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        }
                        Grid {
                            x: 21 - width / 2; anchors.verticalCenter: parent.verticalCenter; columns: 2; spacing: 2
                            Repeater { model: 4; Rectangle { width: 6; height: 6; radius: 1.5; color: Theme.fg } }
                        }
                        Row {
                            x: 63 - width / 2; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                            Repeater { model: 3; Rectangle { width: 4; height: 14; radius: 1.5; color: Theme.fg } }
                        }
                        MouseArea { x: 0; width: 42; height: parent.height; onClicked: { fa.setView("icon"); frame.forceActiveFocus() } }
                        MouseArea { x: 42; width: 42; height: parent.height; onClicked: { fa.setView("column"); frame.forceActiveFocus() } }
                    }
                    MacBtn {
                        text: Tr.t("Sort")
                        onClicked: fa.openMenu(tool.x + tool.width - 270, 48, [
                            { id: "s:name", text: Tr.t("Name"), check: fa.sortKey === "name" },
                            { id: "s:date", text: Tr.t("Date"), check: fa.sortKey === "date" },
                            { id: "s:size", text: Tr.t("Size"), check: fa.sortKey === "size" },
                            { id: "s:kind", text: Tr.t("Kind"), check: fa.sortKey === "kind" },
                            { sep: true },
                            { id: "hidden", text: Tr.t("Show Hidden Files"), check: fa.showHidden }
                        ])
                    }
                    MacField {
                        id: search
                        width: 170
                        placeholder: Tr.t("Search")
                        onEdited: { fa.query = text; if (text === "") fa.searching = false }
                        onAccepted: { fa.runSearch(); frame.forceActiveFocus() }
                        input.Keys.onEscapePressed: { text = ""; fa.query = ""; fa.searching = false; frame.forceActiveFocus() }
                    }
                }
            }
            Rectangle { x: side.width; y: tool.height - 1; width: parent.width - side.width; height: 1; color: Theme.stroke }

            Item {
                id: content
                x: side.width; y: tool.height; width: parent.width - side.width; height: parent.height - tool.height - 30
                clip: true

                MouseArea {
                    id: band
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    property bool on: false
                    property real sx: 0
                    property real sy: 0
                    property real cx: 0
                    property real cy: 0
                    property int mods: 0
                    property var base: []
                    readonly property bool can: fa.viewMode === "icon" || fa.searching
                    onPressed: mouse => {
                        frame.forceActiveFocus()
                        on = false
                        if (mouse.button === Qt.RightButton) { fa.sel = []; fa.openMenu(content.x + mouse.x, content.y + mouse.y, fa.menuForEmpty()); return }
                        sx = mouse.x - grid.x + grid.contentX; sy = mouse.y - grid.y + grid.contentY
                        cx = mouse.x; cy = mouse.y; mods = mouse.modifiers
                        base = (mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) ? fa.sel.slice() : []
                    }
                    onPositionChanged: mouse => {
                        if (!(pressedButtons & Qt.LeftButton) || !can) return
                        cx = mouse.x; cy = mouse.y
                        if (!on && Math.abs(cx - (sx + grid.x - grid.contentX)) + Math.abs(cy - (sy + grid.y - grid.contentY)) > 4) on = true
                        if (on) pick()
                    }
                    onReleased: mouse => {
                        if (mouse.button !== Qt.LeftButton) return
                        if (!on && !(mods & (Qt.ControlModifier | Qt.ShiftModifier))) { fa.sel = []; fa.previewEntry = null }
                        on = false
                    }
                    onCanceled: on = false
                    function pick() {
                        const ex = cx - grid.x + grid.contentX, ey = cy - grid.y + grid.contentY
                        const x0 = Math.min(sx, ex), x1 = Math.max(sx, ex), y0 = Math.min(sy, ey), y1 = Math.max(sy, ey)
                        const hits = base.slice()
                        const f0 = grid.itemAtIndex(0)
                        let y = f0 ? f0.y : grid.originY
                        const cw = grid.cellWidth
                        for (const r of grid.model) {
                            const head = r.h !== undefined
                            const h = head ? (r.first ? 30 : 42) : grid.cellHeight
                            if (y > y1) break
                            if (!head && y + h - 6 > y0 && y + 6 < y1) {
                                for (let i = 0; i < r.items.length; i++) {
                                    const ix = i * cw + (cw - 80) / 2
                                    if (ix + 80 > x0 && ix < x1 && hits.indexOf(r.items[i].path) < 0) hits.push(r.items[i].path)
                                }
                            }
                            y += h
                        }
                        fa.sel = hits
                        if (hits.length) fa.anchorPath = hits[hits.length - 1]
                    }
                    Timer {
                        interval: 16; repeat: true; running: band.on
                        onTriggered: {
                            const m = 28
                            let d = 0
                            if (band.cy < grid.y + m) d = -Math.min(22, (grid.y + m - band.cy) / 2)
                            else if (band.cy > grid.y + grid.height - m) d = Math.min(22, (band.cy - grid.y - grid.height + m) / 2)
                            if (d === 0) return
                            const lo = grid.originY, hi = grid.originY + Math.max(0, grid.contentHeight - grid.height)
                            const ny = Math.max(lo, Math.min(hi, grid.contentY + d))
                            if (ny !== grid.contentY) { grid.contentY = ny; band.pick() }
                        }
                    }
                }

                Rectangle {
                    readonly property real k: Math.min(1, Math.abs(fa.swX) / 110)
                    readonly property bool back: fa.swX > 0
                    visible: fa.swX !== 0
                    z: 10
                    width: 46; height: 46; radius: 23
                    y: (parent.height - height) / 2
                    x: back ? -width + k * (width + 14) : parent.width - k * (width + 14)
                    color: fa.swFull ? Theme.accent : (Theme.dark ? "#3a3a3d" : "#ffffff")
                    border.width: 1; border.color: Theme.stroke
                    scale: fa.swFull ? 1.08 : 1
                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Icon { anchors.centerIn: parent; name: "chevron"; size: 20; reactive: false; rotation: parent.back ? 180 : 0; color: fa.swFull ? "white" : Theme.fg }
                }

                ListView {
                    id: grid
                    visible: fa.viewMode === "icon" || fa.searching
                    anchors.fill: parent; anchors.margins: 10
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    readonly property int cols: Math.max(1, Math.floor(width / 108))
                    readonly property real cellWidth: Math.floor(width / cols)
                    readonly property real cellHeight: fa.searching ? 128 : 116
                    onColsChanged: fa.gridCols = cols
                    readonly property var flat: fa.view(fa.listPath)
                    model: fa.iconRows(flat, cols, fa.grouped)
                    delegate: Item {
                        id: irow
                        required property var modelData
                        readonly property bool header: irow.modelData.h !== undefined
                        width: grid.width
                        height: header ? (irow.modelData.first ? 30 : 42) : grid.cellHeight
                        Text {
                            visible: irow.header
                            x: 8; anchors.bottom: parent.bottom; anchors.bottomMargin: 6
                            text: irow.modelData.h || ""
                            color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
                        }
                        Rectangle {
                            visible: irow.header
                            x: 8; width: parent.width - 16; height: 1; anchors.bottom: parent.bottom
                            color: Theme.stroke
                        }
                        Row {
                            visible: !irow.header
                            Repeater {
                                model: irow.header ? [] : irow.modelData.items
                                delegate: Item {
                                    id: cell
                                    required property var modelData
                                    readonly property bool selected: fa.sel.indexOf(modelData.path) >= 0
                                    readonly property bool editing: fa.renaming === modelData.path
                                    width: grid.cellWidth; height: grid.cellHeight
                                    Rectangle {
                                        x: (parent.width - 76) / 2; y: 6; width: 76; height: 76; radius: 12
                                        color: cell.selected ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.09)) : "transparent"
                                    }
                                    FolderIcon {
                                        visible: cell.modelData.dir
                                        x: (parent.width - 60) / 2; y: 14; size: 60
                                        tone: fa.toneOf(cell.modelData.path); locked: fa.isLocked(cell.modelData.path)
                                        opacity: cell.modelData.hidden ? 0.55 : 1
                                    }
                                    Image {
                                        visible: !cell.modelData.dir
                                        x: (parent.width - 64) / 2; y: 12; width: 64; height: 64
                                        source: fa.isImage(cell.modelData) ? "file://" + cell.modelData.path : fa.iconUrl(cell.modelData)
                                        sourceSize: Qt.size(160, 160)
                                        fillMode: Image.PreserveAspectFit
                                        asynchronous: true; smooth: true; mipmap: true
                                        opacity: cell.modelData.hidden ? 0.55 : 1
                                        layer.enabled: Theme.iconTinted && !fa.isImage(cell.modelData)
                                        layer.smooth: true
                                        layer.effect: IconTint {}
                                    }
                                    Item {
                                        visible: !cell.editing
                                        x: 4; y: 88; width: parent.width - 8; height: lcol.height + 4
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: Math.min(parent.width, Math.ceil(Math.max(lname.paintedWidth, lwhere.visible ? lwhere.paintedWidth : 0)) + 10)
                                            height: parent.height; radius: Math.min(7, height / 2)
                                            color: cell.selected ? Theme.accent : "transparent"
                                        }
                                        Column {
                                            id: lcol
                                            x: 2; y: 2; width: parent.width - 4
                                            Text {
                                                id: lname
                                                width: parent.width
                                                horizontalAlignment: Text.AlignHCenter
                                                wrapMode: Text.Wrap; maximumLineCount: fa.searching ? 1 : 2; elide: Text.ElideMiddle
                                                text: cell.modelData.name
                                                color: cell.selected ? "white" : Theme.fg
                                                font.family: Theme.font; font.pixelSize: Theme.tCallout
                                                lineHeight: 0.95
                                            }
                                            Text {
                                                id: lwhere
                                                visible: fa.searching
                                                width: parent.width; elide: Text.ElideMiddle
                                                horizontalAlignment: Text.AlignHCenter
                                                text: cell.modelData.where.replace(fa.home, "~")
                                                color: cell.selected ? Qt.rgba(1, 1, 1, 0.8) : Theme.fg2
                                                font.family: Theme.font; font.pixelSize: Theme.tCaption
                                            }
                                        }
                                    }
                                    Rectangle {
                                        visible: cell.editing
                                        x: 4; y: 88; width: parent.width - 8; height: 22; radius: 6
                                        color: Theme.dark ? "#2c2c2e" : "white"; border.width: 2; border.color: Theme.accent
                                        TextInput {
                                            id: gedit
                                            anchors.fill: parent; anchors.margins: 3
                                            horizontalAlignment: TextInput.AlignHCenter; verticalAlignment: TextInput.AlignVCenter
                                            color: Theme.fg; selectionColor: Theme.highlight; clip: true
                                            font.family: Theme.font; font.pixelSize: Theme.tCallout
                                            text: cell.modelData.name
                                            onVisibleChanged: if (visible) { forceActiveFocus(); const d = text.lastIndexOf("."); select(0, d > 0 && !cell.modelData.dir ? d : text.length) }
                                            Keys.onReturnPressed: fa.doRename(cell.modelData.path, text)
                                            Keys.onEnterPressed: fa.doRename(cell.modelData.path, text)
                                            Keys.onEscapePressed: { fa.renaming = ""; frame.forceActiveFocus() }
                                            onActiveFocusChanged: if (!activeFocus && cell.editing) fa.renaming = ""
                                        }
                                    }
                                    Rectangle {
                                        x: (parent.width - 76) / 2; y: 6; width: 76; height: 76; radius: 12
                                        visible: cdrop.containsDrag
                                        color: Qt.rgba(1, 1, 1, 0.12); border.width: 2; border.color: Theme.accent
                                    }
                                    DropArea {
                                        id: cdrop
                                        anchors.fill: parent
                                        keys: ["application/x-lazure-files"]
                                        enabled: cell.modelData.dir && fa.canDropOn(cell.modelData.path)
                                        onDropped: drop => fa.dropFrom(drop, cell.modelData.path)
                                    }
                                    MouseArea {
                                        id: cma
                                        property real px: 0
                                        property real py: 0
                                        property bool dragged: false
                                        property bool pend: false
                                        x: (parent.width - 84) / 2; y: 2; width: 84; height: parent.height - 4
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        enabled: !cell.editing
                                        onPressed: mouse => {
                                            frame.forceActiveFocus()
                                            px = mouse.x; py = mouse.y; dragged = false; pend = false
                                            if (mouse.button === Qt.RightButton) {
                                                if (!cell.selected) fa.selectOnly(cell.modelData)
                                                const p = mapToItem(frame, mouse.x, mouse.y)
                                                fa.openMenu(p.x, p.y, fa.menuForEntry())
                                            } else if (cell.selected && fa.sel.length > 1 && !(mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) pend = true
                                            else fa.clickEntry(cell.modelData, mouse.modifiers)
                                        }
                                        onPositionChanged: mouse => {
                                            if (!pressed || !(pressedButtons & Qt.LeftButton)) return
                                            const p = mapToItem(frame, mouse.x, mouse.y)
                                            if (!dragged) {
                                                if (Math.abs(mouse.x - px) + Math.abs(mouse.y - py) > 8) { dragged = true; fa.beginDrag(cell.modelData, p) }
                                            } else fa.moveDrag(p, mouse.modifiers)
                                        }
                                        onReleased: mouse => {
                                            if (dragged) fa.endDrag(false)
                                            else if (pend) fa.selectOnly(cell.modelData)
                                            dragged = false; pend = false
                                        }
                                        onCanceled: { if (dragged) fa.endDrag(true); dragged = false; pend = false }
                                        onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) fa.openEntry(cell.modelData) }
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        visible: grid.flat.length === 0
                        anchors.centerIn: parent
                        text: fa.searching ? Tr.t("No Results") : (fa.query !== "" ? Tr.t("No Results") : Tr.t("This folder is empty"))
                        color: Theme.fg2; font.family: Theme.font; font.pixelSize: 14
                    }
                }
                MouseArea {
                    anchors.fill: grid
                    visible: grid.visible
                    acceptedButtons: Qt.NoButton
                    onWheel: w => { if (!fa.swipeOn(w)) fa.wheelOn(grid, w, false) }
                }
                Rectangle {
                    visible: band.on && grid.visible
                    readonly property real ax: band.sx + grid.x - grid.contentX
                    readonly property real ay: band.sy + grid.y - grid.contentY
                    x: Math.min(ax, band.cx); y: Math.min(ay, band.cy)
                    width: Math.abs(band.cx - ax); height: Math.abs(band.cy - ay)
                    color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                    border.width: 1; border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.75)
                    radius: 2
                }

                Flickable {
                    id: colFlick
                    visible: fa.viewMode === "column" && !fa.searching
                    anchors.fill: parent
                    contentWidth: colRow.width; contentHeight: height
                    clip: true
                    flickableDirection: Flickable.HorizontalFlick
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    Behavior on contentX { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    onContentWidthChanged: contentX = Math.max(0, contentWidth - width)

                    Row {
                        id: colRow
                        height: colFlick.height
                        Repeater {
                            model: fa.chain
                            delegate: Item {
                                id: col
                                required property int index
                                required property string modelData
                                width: 230; height: colRow.height
                                Rectangle { x: parent.width - 1; width: 1; height: parent.height; color: Theme.stroke }
                                ListView {
                                    id: clist
                                    anchors.fill: parent; anchors.rightMargin: 1; anchors.margins: 6
                                    clip: true; spacing: 1
                                    interactive: false
                                    boundsBehavior: Flickable.StopAtBounds
                                    model: fa.view(col.modelData)
                                    MouseArea {
                                        parent: col
                                        anchors.fill: parent
                                        z: 5
                                        acceptedButtons: Qt.NoButton
                                        onWheel: w => {
                                            const d = w.pixelDelta.x, stuck = colFlick.contentX <= 0 && d > 0 || colFlick.contentX >= colFlick.contentWidth - colFlick.width && d < 0
                                            if ((stuck || fa.swAxis === 1 || w.phase === Qt.ScrollBegin || w.phase === Qt.ScrollEnd) && fa.swipeOn(w)) return
                                            const hz = (w.modifiers & Qt.ShiftModifier) || Math.abs(w.angleDelta.x) > Math.abs(w.angleDelta.y)
                                            fa.wheelOn(hz ? colFlick : clist, w, hz)
                                        }
                                    }
                                    delegate: Item {
                                        id: crow
                                        required property var modelData
                                        readonly property bool selected: fa.sel.indexOf(modelData.path) >= 0
                                        readonly property bool inChain: fa.chain.indexOf(modelData.path) >= 0
                                        readonly property bool editing: fa.renaming === modelData.path
                                        width: ListView.view.width; height: 26
                                        Rectangle {
                                            anchors.fill: parent; radius: 7
                                            color: (crow.selected || crow.inChain) ? (crow.selected ? Theme.accent : (Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.09))) : "transparent"
                                        }
                                        Row {
                                            x: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 7
                                            FolderIcon {
                                                visible: crow.modelData.dir
                                                size: 17; tone: fa.toneOf(crow.modelData.path); locked: fa.isLocked(crow.modelData.path)
                                                opacity: crow.modelData.hidden ? 0.55 : 1
                                            }
                                            Image {
                                                visible: !crow.modelData.dir
                                                width: 18; height: 18
                                                source: fa.isImage(crow.modelData) ? "file://" + crow.modelData.path : fa.iconUrl(crow.modelData)
                                                sourceSize: Qt.size(36, 36)
                                                fillMode: Image.PreserveAspectFit
                                                asynchronous: true
                                                opacity: crow.modelData.hidden ? 0.55 : 1
                                                layer.enabled: Theme.iconTinted && !fa.isImage(crow.modelData)
                                                layer.smooth: true
                                                layer.effect: IconTint {}
                                            }
                                            Text {
                                                visible: !crow.editing
                                                width: crow.width - 58; elide: Text.ElideRight
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: crow.modelData.name
                                                color: crow.selected ? "white" : Theme.fg
                                                font.family: Theme.font; font.pixelSize: Theme.tBody
                                            }
                                            TextInput {
                                                visible: crow.editing
                                                width: crow.width - 58
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: Theme.fg; selectionColor: Theme.highlight; clip: true
                                                font.family: Theme.font; font.pixelSize: Theme.tBody
                                                text: crow.modelData.name
                                                onVisibleChanged: if (visible) { forceActiveFocus(); const d = text.lastIndexOf("."); select(0, d > 0 && !crow.modelData.dir ? d : text.length) }
                                                Keys.onReturnPressed: fa.doRename(crow.modelData.path, text)
                                                Keys.onEnterPressed: fa.doRename(crow.modelData.path, text)
                                                Keys.onEscapePressed: { fa.renaming = ""; frame.forceActiveFocus() }
                                                onActiveFocusChanged: if (!activeFocus && crow.editing) fa.renaming = ""
                                            }
                                        }
                                        Text {
                                            visible: crow.modelData.dir
                                            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
                                            text: "›"
                                            color: crow.selected ? "white" : Theme.fg2; font.pixelSize: 16
                                        }
                                        Rectangle {
                                            anchors.fill: parent; radius: 7
                                            visible: rdrop.containsDrag
                                            color: Qt.rgba(1, 1, 1, 0.12); border.width: 2; border.color: Theme.accent
                                        }
                                        DropArea {
                                            id: rdrop
                                            anchors.fill: parent
                                            keys: ["application/x-lazure-files"]
                                            enabled: crow.modelData.dir && fa.canDropOn(crow.modelData.path)
                                            onDropped: drop => fa.dropFrom(drop, crow.modelData.path)
                                        }
                                        MouseArea {
                                            id: rma
                                            property real px: 0
                                            property real py: 0
                                            property bool dragged: false
                                            anchors.fill: parent
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                                            enabled: !crow.editing
                                            onPressed: mouse => {
                                                frame.forceActiveFocus()
                                                px = mouse.x; py = mouse.y; dragged = false
                                                if (mouse.button === Qt.RightButton) {
                                                    if (!crow.selected) fa.enterCol(col.index, crow.modelData)
                                                    const p = mapToItem(frame, mouse.x, mouse.y)
                                                    fa.openMenu(p.x, p.y, fa.menuForEntry())
                                                }
                                            }
                                            onPositionChanged: mouse => {
                                                if (!pressed || !(pressedButtons & Qt.LeftButton)) return
                                                const p = mapToItem(frame, mouse.x, mouse.y)
                                                if (!dragged) {
                                                    if (Math.abs(mouse.x - px) + Math.abs(mouse.y - py) > 8) {
                                                        dragged = true
                                                        if (fa.sel.indexOf(crow.modelData.path) < 0) { fa.sel = [crow.modelData.path]; fa.anchorPath = crow.modelData.path }
                                                        fa.beginDrag(crow.modelData, p)
                                                    }
                                                } else fa.moveDrag(p, mouse.modifiers)
                                            }
                                            onReleased: mouse => {
                                                if (dragged) fa.endDrag(false)
                                                else if (mouse.button === Qt.LeftButton) fa.enterCol(col.index, crow.modelData)
                                                dragged = false
                                            }
                                            onCanceled: { if (dragged) fa.endDrag(true); dragged = false }
                                            onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton && !crow.modelData.dir) fa.openEntry(crow.modelData) }
                                        }
                                    }
                                    Text {
                                        visible: clist.count === 0
                                        anchors.centerIn: parent
                                        text: fa.query !== "" ? Tr.t("No Results") : "Empty"
                                        color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                                    }
                                }
                            }
                        }
                        Item {
                            visible: fa.previewEntry !== null
                            width: fa.previewEntry !== null ? 280 : 0; height: colRow.height
                            Column {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 28; width: parent.width - 36; spacing: 8
                                Image {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 150; height: 150
                                    source: fa.previewEntry ? (fa.isImage(fa.previewEntry) ? "file://" + fa.previewEntry.path : fa.iconUrl(fa.previewEntry)) : ""
                                    sourceSize: Qt.size(300, 300)
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true; mipmap: true
                                }
                                Text {
                                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WrapAnywhere; maximumLineCount: 3; elide: Text.ElideRight
                                    text: fa.previewEntry ? fa.previewEntry.name : ""
                                    color: Theme.fg; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold
                                }
                                Text {
                                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                                    text: fa.previewEntry ? fa.kindOf(fa.previewEntry) + " – " + fa.fmtSize(fa.previewEntry.size) : ""
                                    color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                                }
                                Text {
                                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                                    text: fa.previewEntry ? "Modified " + fa.fmtDate(fa.previewEntry.mtime) : ""
                                    color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                                }
                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    spacing: 8; topPadding: 10
                                    MacBtn { text: Tr.t("Open"); onClicked: if (fa.previewEntry) fa.openEntry(fa.previewEntry) }
                                    MacBtn { text: Tr.t("Share"); onClicked: fa.shareSel() }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { x: side.width; y: parent.height - 30; width: parent.width - side.width; height: 1; color: Theme.stroke }
            Item {
                id: pathBar
                x: side.width; y: parent.height - 30; width: parent.width - side.width; height: 30
                readonly property var segs: {
                    const c = fa.searching ? fa.cwd : fa.cwd
                    if (c === "trash:///" || c === "recents://" || c === "apps://") return [{ name: fa.folderTitle(c), path: c }]
                    const out = []
                    let rest, base
                    if (c === fa.home || c.indexOf(fa.home + "/") === 0) { out.push({ name: Tr.t("Home"), path: fa.home }); rest = c.slice(fa.home.length); base = fa.home }
                    else { out.push({ name: Tr.t("Computer"), path: "/" }); rest = c === "/" ? "" : c; base = "" }
                    for (const s of rest.split("/")) { if (s === "") continue; base += "/" + s; out.push({ name: s, path: base }) }
                    return out
                }
                ListView {
                    x: 12; height: parent.height; width: parent.width - 220
                    orientation: ListView.Horizontal
                    interactive: false
                    spacing: 4
                    model: pathBar.segs
                        delegate: Item {
                            id: segD
                            required property int index
                            required property var modelData
                            height: 30
                            width: (index > 0 ? chev.implicitWidth + 4 : 0) + segT.implicitWidth
                            Text {
                                id: chev
                                visible: segD.index > 0
                                text: "›"; color: Theme.fg2; font.pixelSize: Theme.tBody
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                id: segT
                                x: segD.index > 0 ? chev.implicitWidth + 4 : 0
                                text: modelData.name
                                color: psd.containsDrag ? Theme.accent : (index === pathBar.segs.length - 1 ? Theme.fg : Theme.fg2)
                                font.family: Theme.font; font.pixelSize: Theme.tCallout
                                font.weight: psd.containsDrag ? Font.DemiBold : Font.Normal
                                anchors.verticalCenter: parent.verticalCenter
                                MouseArea { anchors.fill: parent; onClicked: { fa.go(modelData.path); frame.forceActiveFocus() } }
                                DropArea {
                                    id: psd
                                    anchors.fill: parent; anchors.margins: -4
                                    keys: ["application/x-lazure-files"]
                                    enabled: modelData.path !== "trash:///" && fa.canDropOn(modelData.path)
                                    onDropped: drop => fa.dropFrom(drop, modelData.path)
                                }
                            }
                        }
                }
                Text {
                    anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                    readonly property int n: fa.view(fa.listPath).length
                    text: fa.status !== "" ? fa.status
                          : (fa.busy ? Tr.t("Working…")
                          : (fa.sel.length > 0 ? fa.sel.length + " of " + n + " selected" : n + (n === 1 ? " item" : " items")))
                    color: fa.status.indexOf("Error") === 0 ? Theme.red : Theme.fg2
                    font.family: Theme.font; font.pixelSize: Theme.tCallout
                }
            }

            Item {
                id: dragGhost
                x: fa.dragPos.x; y: fa.dragPos.y
                width: 1; height: 1
                z: 100
                Drag.dragType: Drag.None
                Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
                Drag.proposedAction: Qt.MoveAction
                Drag.hotSpot: Qt.point(-12, -12)
                Drag.mimeData: ({
                    "text/uri-list": fa.dragPaths.map(p => fa.fileUri(p)).join("\r\n") + "\r\n",
                    "text/plain": fa.dragPaths.join("\n"),
                    "application/x-lazure-files": "1"
                })
                Drag.onDragFinished: { dragGhost.Drag.active = false; fa.dragLive = false; fa.dragOn = false; dragGhost.Drag.imageSource = ""; fa.dragShot = null }
            }
            Rectangle {
                id: dragPill
                x: -width - 40; y: 0
                width: dgl.implicitWidth + 24; height: 28; radius: 14
                color: Theme.accent
                Text {
                    id: dgl
                    anchors.centerIn: parent
                    text: fa.dragNames
                    color: "white"; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                }
            }

            MouseArea {
                visible: fa.menu !== null
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: { fa.closeMenu(); frame.forceActiveFocus() }
            }
            Item {
                id: menuBox
                visible: opacity > 0.01
                opacity: fa.menu !== null ? 1 : 0
                scale: fa.menu !== null ? 1 : 0.93
                transformOrigin: Item.TopLeft
                Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 190; easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 0.8 } }
                readonly property var items: fa.menuLast ? fa.menuLast.items : []
                width: 238
                height: { let h = 12; for (const it of items) h += it.sep ? 9 : (it.colorRow ? 40 : 28); return h }
                x: fa.menuLast ? Math.max(6, Math.min(frame.width - width - 6, fa.menuLast.x)) : 0
                y: fa.menuLast ? Math.max(6, Math.min(frame.height - height - 6, fa.menuLast.y)) : 0
                z: 50
                Rectangle {
                    anchors.fill: parent; radius: 14
                    color: Theme.dark ? Qt.rgba(0.17, 0.17, 0.19, 0.97) : Qt.rgba(0.98, 0.98, 0.99, 0.98)
                    border.width: 1; border.color: Theme.stroke
                }
                Glass { anchors.fill: parent; radius: 14; opacity: 0.6 }
                ListView {
                    x: 6; y: 6; width: parent.width - 12
                    height: parent.height - 12
                    interactive: false
                    model: menuBox.items
                        delegate: Item {
                            id: mi
                            required property var modelData
                            width: ListView.view.width
                            height: modelData.sep ? 9 : (modelData.colorRow ? 40 : 28)
                            Rectangle {
                                visible: mi.modelData.sep === true
                                x: 8; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 16; height: 1; color: Theme.stroke
                            }
                            Row {
                                visible: mi.modelData.colorRow === true
                                anchors.centerIn: parent
                                spacing: 8
                                Repeater {
                                    model: ["red", "orange", "yellow", "green", "blue", "purple", "gray", "none"]
                                    delegate: Item {
                                        id: cd
                                        required property string modelData
                                        readonly property bool cur: fa.sel.length > 0 && fa.toneOf(fa.sel[0]) === (modelData === "blue" ? "blue" : modelData)
                                        width: 18; height: 18
                                        Rectangle {
                                            anchors.fill: parent; radius: 9
                                            color: cd.modelData === "none" ? "transparent" : ({ red: Theme.red, orange: Theme.orange, yellow: Theme.yellow, green: Theme.green, blue: Theme.blue, purple: Theme.purple, gray: "#8e8e93" })[cd.modelData]
                                            border.width: cd.modelData === "none" ? 1.5 : 0
                                            border.color: Theme.fg2
                                            scale: cdm.pressed ? 0.85 : (cdm.containsMouse ? 1.12 : 1)
                                            Behavior on scale { NumberAnimation { duration: 90 } }
                                            Rectangle {
                                                visible: cd.modelData === "none"
                                                anchors.centerIn: parent; width: 14; height: 1.5; rotation: -45; color: Theme.fg2
                                            }
                                        }
                                        Rectangle {
                                            visible: cd.cur
                                            anchors.centerIn: parent; width: 24; height: 24; radius: 12
                                            color: "transparent"; border.width: 1.5; border.color: Theme.fg
                                        }
                                        MouseArea { id: cdm; anchors.fill: parent; anchors.margins: -2; hoverEnabled: true; onClicked: fa.doMenu("color:" + cd.modelData); }
                                    }
                                }
                            }
                            Rectangle {
                                visible: !mi.modelData.sep && !mi.modelData.colorRow
                                anchors.fill: parent; radius: 8
                                color: mm.containsMouse && !mi.modelData.off ? Theme.accent : "transparent"
                                Text {
                                    visible: (mi.modelData.glyph || "") !== ""
                                    x: 9; width: 16; horizontalAlignment: Text.AlignHCenter
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: mi.modelData.glyph || ""
                                    color: mi.modelData.off ? Theme.fg2 : (mm.containsMouse ? "white" : Theme.fg2)
                                    font.family: Theme.iconFont; font.pixelSize: Theme.tCallout
                                }
                                Text {
                                    x: 34; anchors.verticalCenter: parent.verticalCenter
                                    text: mi.modelData.text || ""
                                    color: mi.modelData.off ? Theme.fg2 : (mm.containsMouse ? "white" : Theme.fg)
                                    font.family: Theme.font; font.pixelSize: Theme.tBody
                                }
                                Icon {
                                    visible: mi.modelData.check === true
                                    anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                    name: "check"; size: 12; reactive: false
                                    color: mm.containsMouse ? "white" : Theme.fg
                                }
                                MouseArea {
                                    id: mm
                                    anchors.fill: parent; hoverEnabled: true
                                    enabled: !mi.modelData.off
                                    onClicked: { const id = mi.modelData.id; fa.doMenu(id); if (id !== "rename") frame.forceActiveFocus() }
                                }
                            }
                        }
                }
            }

            Item {
                id: owLayer
                anchors.fill: parent
                visible: fa.ow !== null
                z: 79
                Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.35) }
                MouseArea { anchors.fill: parent; onClicked: fa.closeOpenWith() }
                Item {
                    width: 380
                    height: owCol.implicitHeight + 40
                    anchors.centerIn: parent
                    MouseArea { anchors.fill: parent }
                    Rectangle {
                        anchors.fill: parent; radius: 22
                        color: Theme.dark ? Qt.rgba(0.17, 0.17, 0.19, 0.98) : Qt.rgba(0.98, 0.98, 0.99, 0.99)
                        border.width: 1; border.color: Theme.stroke
                    }
                    Glass { anchors.fill: parent; radius: 22; opacity: 0.5 }
                    Column {
                        id: owCol
                        x: 20; y: 20; width: parent.width - 40
                        spacing: 12
                        Text {
                            width: parent.width; wrapMode: Text.Wrap
                            text: !fa.ow ? "" : (fa.ow.paths.length > 1
                                  ? Tr.t("Open %1 items with:").replace("%1", fa.ow.paths.length)
                                  : Tr.t("Open “%1” with:").replace("%1", fa.ow.name))
                            color: Theme.fg; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.Bold
                        }
                        Rectangle {
                            width: parent.width
                            height: Math.min(owList.contentHeight, 280) + 8
                            radius: 12
                            color: Theme.dark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.04)
                            ListView {
                                id: owList
                                anchors.fill: parent; anchors.margins: 4
                                clip: true
                                interactive: false
                                boundsBehavior: Flickable.StopAtBounds
                                model: fa.ow ? fa.owList() : []
                                delegate: Rectangle {
                                    id: owRow
                                    required property var modelData
                                    required property int index
                                    readonly property bool picked: fa.ow && fa.ow.pick === index
                                    width: owList.width; height: 34; radius: 8
                                    color: picked ? Theme.accent : (owMa.containsMouse ? Theme.hover : "transparent")
                                    Image {
                                        x: 8; anchors.verticalCenter: parent.verticalCenter
                                        width: 22; height: 22; sourceSize: Qt.size(44, 44)
                                        source: Quickshell.iconPath(owRow.modelData.icon || "", "application-x-executable")
                                    }
                                    Text {
                                        x: 38; anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 46; elide: Text.ElideRight
                                        text: owRow.modelData.name + (fa.ow && owRow.modelData.id === fa.ow.defId ? "  " + Tr.t("(default)") : "")
                                        color: owRow.picked ? "white" : Theme.fg
                                        font.family: Theme.font; font.pixelSize: Theme.tBody
                                    }
                                    MouseArea {
                                        id: owMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: fa.ow = Object.assign({}, fa.ow, { pick: owRow.index })
                                        onDoubleClicked: { fa.ow = Object.assign({}, fa.ow, { pick: owRow.index }); fa.finishOpenWith() }
                                    }
                                }
                            }
                            MouseArea {
                                anchors.fill: owList
                                acceptedButtons: Qt.NoButton
                                onWheel: w => fa.wheelOn(owList, w, false)
                            }
                        }
                        Text {
                            visible: !!fa.ow && !fa.ow.all
                            text: Tr.t("Other…")
                            color: Theme.accent; font.family: Theme.font; font.pixelSize: Theme.tBody
                            MouseArea {
                                anchors.fill: parent
                                onClicked: fa.ow = Object.assign({}, fa.ow, { all: true, pick: -1 })
                            }
                        }
                        Row {
                            visible: !!fa.ow && fa.ow.mime !== ""
                            spacing: 8
                            Rectangle {
                                width: 16; height: 16; radius: 4
                                anchors.verticalCenter: parent.verticalCenter
                                color: fa.ow && fa.ow.always ? Theme.accent : "transparent"
                                border.width: fa.ow && fa.ow.always ? 0 : 1
                                border.color: Theme.fg2
                                Text {
                                    anchors.centerIn: parent; visible: !!fa.ow && fa.ow.always
                                    text: "\u2713"; color: "white"; font.pixelSize: Theme.tSubhead; font.weight: Font.Bold
                                }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Tr.t("Always open files of this type with this app")
                                color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody
                            }
                            TapHandler { onTapped: fa.ow = Object.assign({}, fa.ow, { always: !fa.ow.always }) }
                        }
                        Row {
                            anchors.right: parent.right
                            spacing: 8
                            MacBtn { text: Tr.t("Cancel"); onClicked: fa.closeOpenWith() }
                            MacBtn {
                                text: Tr.t("Open")
                                tintOn: true
                                tintColor: Theme.accent
                                opacity: fa.ow && fa.ow.pick >= 0 ? 1 : 0.5
                                onClicked: fa.finishOpenWith()
                            }
                        }
                    }
                }
            }

            Item {
                id: dlgLayer
                anchors.fill: parent
                visible: fa.dlg !== null
                z: 80
                function submit() {
                    if (!fa.dlg) return
                    const v = []
                    for (let i = 0; i < fRep.count; i++) v.push(fRep.itemAt(i).text)
                    fa.dlg.run(v)
                }
                onVisibleChanged: if (visible && fRep.count > 0) focusT.restart()
                Timer { id: focusT; interval: 60; onTriggered: if (fRep.itemAt(0)) fRep.itemAt(0).input.forceActiveFocus() }
                Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.35) }
                MouseArea { anchors.fill: parent; onClicked: fa.closeDlg() }
                Item {
                    id: dcard
                    width: 360
                    height: dcol.implicitHeight + 40
                    anchors.centerIn: parent
                    MouseArea { anchors.fill: parent }
                    Rectangle {
                        anchors.fill: parent; radius: 22
                        color: Theme.dark ? Qt.rgba(0.17, 0.17, 0.19, 0.98) : Qt.rgba(0.98, 0.98, 0.99, 0.99)
                        border.width: 1; border.color: Theme.stroke
                    }
                    Glass { anchors.fill: parent; radius: 22; opacity: 0.5 }
                    Column {
                        id: dcol
                        x: 20; y: 20; width: parent.width - 40
                        spacing: 12
                        Text {
                            width: parent.width; wrapMode: Text.Wrap
                            text: fa.dlg ? fa.dlg.title : ""
                            color: Theme.fg; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.Bold
                        }
                        Text {
                            width: parent.width; wrapMode: Text.Wrap
                            text: fa.dlg ? fa.dlg.msg : ""
                            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody
                        }
                        Repeater {
                            id: fRep
                            model: fa.dlg ? fa.dlg.fields : []
                            delegate: MacField {
                                required property var modelData
                                required property int index
                                width: dcol.width
                                placeholder: modelData.ph
                                input.echoMode: modelData.secret ? TextInput.Password : TextInput.Normal
                                onAccepted: { if (index < fRep.count - 1) fRep.itemAt(index + 1).input.forceActiveFocus(); else dlgLayer.submit() }
                                input.Keys.onEscapePressed: fa.closeDlg()
                            }
                        }
                        Text {
                            visible: fa.dlgErr !== ""
                            width: parent.width; wrapMode: Text.Wrap
                            text: fa.dlgErr
                            color: Theme.red; font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                        Row {
                            anchors.right: parent.right
                            spacing: 8
                            MacBtn { text: Tr.t("Cancel"); onClicked: fa.closeDlg() }
                            MacBtn {
                                text: fa.dlg ? fa.dlg.ok : "OK"
                                tintOn: true
                                tintColor: fa.dlg && fa.dlg.danger ? Theme.red : Theme.accent
                                onClicked: dlgLayer.submit()
                            }
                        }
                    }
                }
            }
        }
    }
}
