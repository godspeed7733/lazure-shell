import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "emoji.js" as EmojiDb
import "convert.js" as Conv

Scope {
    id: sp
    property bool shown: false
    property string query: ""
    property var results: []
    property string mode: ""
    readonly property var modeDefs: [
        { k: "apps",    t: Tr.t("Apps"),      icon: "spot-apps",    glyph: "" },
        { k: "files",   t: "Files",           icon: "spot-files",   glyph: "" },
        { k: "actions", t: Tr.t("Actions"),   icon: "spot-actions", glyph: "" },
        { k: "clip",    t: Tr.t("Clipboard"), icon: "spot-clip",    glyph: "" }
    ]
    property bool moved: false
    property var moveFrom: null
    readonly property real fullW: 715
    readonly property int barH: 54
    readonly property real modesW: modeDefs.length * 72
    readonly property bool modesOut: shown && moved && query === "" && results.length === 0
    function modeTitle() { for (const m of modeDefs) if (m.k === mode) return "Search " + m.t; return Tr.t("Spotlight Search") }
    function setMode(k) {
        mode = (mode === k ? "" : k)
        input.text = ""
        rebuild()
        list.currentIndex = 0
        input.forceActiveFocus()
    }

    readonly property string terminal: "kitty"
    readonly property string webSearchUrl: "https://duckduckgo.com/?q="
    readonly property int rowH: 48
    readonly property int maxRows: 7
    readonly property real listH: Math.min(results.length, maxRows) * rowH
    readonly property var chips: {
        if (mode !== "" || query.trim() === "") return []
        const out = []
        for (const r of results) if (r.kind === "app") out.push(r)
        return out.length > 1 ? out.slice(1, 12) : []
    }
    readonly property real chipsH: chips.length > 0 ? 52 : 0
    readonly property var cur: results.length > 0 && list.currentIndex >= 0 ? results[Math.min(list.currentIndex, results.length - 1)] : null

    IpcHandler {
        target: "spotlight"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { sp.shown = !sp.shown }
        function open(): void { sp.shown = true }
        function close(): void { sp.shown = false }
    }

    onShownChanged: {
        if (!shown && QuickLook.shown) QuickLook.close()
        resetState()
        if (shown) { focusTimer.restart(); refreshRates() }
        else clipLoaded = false
    }
    function resetState() {
        moved = false; moveFrom = null
        fileTimer.stop(); docTimer.stop(); dictTimer.stop()
        mode = ""
        input.text = ""
        query = ""
        nameRes = []; contentRes = []
        results = []
        list.currentIndex = 0
    }
    function leaveMode() { if (mode !== "") setMode(mode) }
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

    readonly property var calcNames: ({
        sqrt: "Math.sqrt", cbrt: "Math.cbrt", sin: "Math.sin", cos: "Math.cos", tan: "Math.tan",
        asin: "Math.asin", acos: "Math.acos", atan: "Math.atan", log: "Math.log10", ln: "Math.log",
        exp: "Math.exp", abs: "Math.abs", floor: "Math.floor", ceil: "Math.ceil", round: "Math.round",
        pi: "Math.PI", e: "Math.E"
    })

    function tryCalc(s) {
        let t = s.toLowerCase().trim().replace(/×/g, "*").replace(/÷/g, "/")
        t = t.replace(/(\d+(?:[.,]\d+)?)\s*%\s*of\s*(\d+(?:[.,]\d+)?)/g, "($1/100*$2)")
        let bad = false
        let plain = t.replace(/[a-z]+/g, w => { if (!calcNames[w]) bad = true; return "" })
        if (bad) return null
        if (!/^[\d\s+\-*\/().,%^]+$/.test(plain)) return null
        if (!/\d/.test(plain)) return null
        const hasFn = /[a-z]/.test(t)
        if (!hasFn && !/[+\-*\/^%]/.test(plain.replace(/^\s*-/, ""))) return null
        try {
            const code = t.replace(/[a-z]+/g, w => calcNames[w]).replace(/,/g, ".").replace(/\^/g, "**")
            const v = eval(code)
            if (typeof v !== "number" || !isFinite(v)) return null
            return String(Math.round(v * 1e10) / 1e10)
        } catch (err) { return null }
    }

    property var clipItems: []
    property bool clipLoaded: false
    Process {
        id: clipProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const items = []
                for (const line of text.split("\n")) {
                    const k = line.indexOf("\t")
                    if (k <= 0) continue
                    const body = line.slice(k + 1)
                    if (body.startsWith("[[ binary data")) continue
                    items.push({ id: line.slice(0, k), text: body })
                    if (items.length >= 200) break
                }
                sp.clipItems = items
                sp.clipLoaded = true
                sp.rebuild()
            }
        }
    }

    function emojiResults(q) {
        const all = EmojiDb.list
        const terms = q.split(/\s+/).filter(x => x !== "")
        let out = []
        if (terms.length === 0) {
            out = all.slice(0, 30)
        } else {
            const hits = []
            for (const e of all) {
                let ok = true, sc = 0
                for (const w of terms) {
                    const idx = e[2].indexOf(w)
                    if (idx < 0) { ok = false; break }
                    sc += (idx === 0 || e[2][idx - 1] === " ") ? 2 : 1
                }
                if (ok) hits.push({ e: e, s: sc })
            }
            hits.sort((a, b) => b.s - a.s)
            out = hits.slice(0, 40).map(h => h.e)
        }
        return out.map(e => ({ kind: "emoji", title: e[1].charAt(0).toUpperCase() + e[1].slice(1),
                               label: Tr.t("Emoji"), value: e[0] }))
    }

    Timer { id: fileTimer; interval: 180; onTriggered: sp.runFiles() }
    function runFiles() {
        const q = query.trim()
        if (mode !== "files") return
        if (q.length < 2) { results = []; nameRes = []; contentRes = []; return }
        contentRes = []
        if (q.length >= 3) runContent(q)
        fileProc.running = false
        sp.fileAsk = q
        fileProc.command = ["sh", "-c",
            'find "$HOME" \\( -name ".*" -o -name node_modules -o -name target \\) -prune -o -iname "*$1*" -printf "%d %y %p\\n" 2>/dev/null | sort -n | cut -d" " -f2- | head -60',
            "_", q]
        fileProc.running = true
    }
    Process {
        id: fileProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (sp.fileAsk !== sp.query.trim() || sp.mode !== "files") return
                const home = Quickshell.env("HOME")
                const r = []
                for (const line of text.split("\n")) {
                    if (line.length < 3) continue
                    const isDir = line[0] === "d"
                    const path = line.slice(2)
                    const k = path.lastIndexOf("/")
                    let dir = path.slice(0, k)
                    if (dir.startsWith(home)) dir = "~" + dir.slice(home.length)
                    if (dir.length > 30) dir = "…" + dir.slice(dir.length - 29)
                    r.push({ kind: "file", title: path.slice(k + 1), label: dir, value: path, glyph: isDir ? "📁" : "📄" })
                }
                sp.nameRes = r
                sp.mergeFiles()
            }
        }
    }

    readonly property string cacheDir: Quickshell.env("HOME") + "/.cache/lazure-spotlight"
    property var rates: null
    property double ratesTs: 0
    property string ratesDate: ""
    function refreshRates() {
        if (Date.now() - ratesTs < 12 * 3600 * 1000 || rateProc.running) return
        rateProc.running = true
    }
    FileView {
        id: rateFile
        path: sp.cacheDir + "/rates.json"
        printErrors: false
        onLoaded: {
            try {
                const o = JSON.parse(rateFile.text())
                if (o && o.rates) { const r = Object.assign({ EUR: 1 }, o.rates); sp.rates = r; sp.ratesTs = o.fetched || 0; sp.ratesDate = o.date || "" }
            } catch (e) {}
        }
    }
    Process {
        id: rateProc
        command: ["sh", "-c", 'mkdir -p "$1"; J=$(curl -fsS --max-time 6 https://api.frankfurter.dev/v1/latest || curl -fsS --max-time 6 https://api.frankfurter.app/latest) || exit 1; ' +
                  'printf "%s" "$J" | sed "s/^{/{\\"fetched\\":$(date +%s)000,/" > "$1/rates.json.tmp" && mv "$1/rates.json.tmp" "$1/rates.json" && echo ok', "_", sp.cacheDir]
        stdout: StdioCollector { onStreamFinished: if (text.trim() === "ok") rateFile.reload() }
    }
    function convResults(raw) {
        let r = []
        try { r = Conv.parse(raw, rates, Tr.loc) } catch (e) { r = [] }
        return r.map(x => ({ kind: x.cur !== "" ? "cur" : "conv", title: x.title, sub: x.cur !== "" ? x.sub + (ratesDate ? " · " + Tr.t("ECB") + " " + ratesDate : "") : "",
                             label: x.cur !== "" ? Tr.t("Currency") : Tr.t("Conversion"), value: x.value }))
    }

    property string dictWord: ""
    property string dictFor: ""
    property var dictRes: []
    property bool dictBusy: false
    property string dictAsk: ""
    function dictQuery(raw) { const m = /^(?:define|def|dict|szótár|jelentése|definition|définir|bedeutung)\s+(.+)$/i.exec(raw); return m ? m[1].trim() : "" }
    Timer { id: dictTimer; interval: 380; onTriggered: { if (sp.dictWord !== "" && !dictProc.running) { sp.dictBusy = true; sp.dictAsk = sp.dictWord
            dictProc.command = ["curl", "-fsS", "--max-time", "6", "-H", "User-Agent: lazure-shell-spotlight/1.0",
                                "https://en.wiktionary.org/api/rest_v1/page/definition/" + encodeURIComponent(sp.dictWord)]
            dictProc.running = true } } }
    Process {
        id: dictProc
        stdout: StdioCollector {
            onStreamFinished: {
                const pref = [Tr.lang.slice(0, 2), "en"]
                sp.dictRes = Conv.dict(sp.dictAsk, text, pref)
                sp.dictFor = sp.dictAsk
                sp.dictBusy = false
                if (sp.dictWord !== sp.dictAsk) dictTimer.restart()
                else sp.rebuild()
            }
        }
        onExited: (code) => { if (code !== 0) { sp.dictBusy = false; sp.dictRes = []; sp.dictFor = sp.dictAsk; sp.rebuild() } }
    }

    property string docFor: ""
    property var docRes: []
    property string docAsk: ""
    Timer { id: docTimer; interval: 260; onTriggered: sp.runDocs() }
    function runDocs() {
        const q = query.trim()
        if (mode !== "" || q.length < 3 || docProc.running) { if (docProc.running) docTimer.restart(); return }
        sp.docAsk = q
        docProc.command = ["sh", "-c",
            'find "$HOME" -maxdepth 5 \\( -name ".*" -o -name node_modules -o -name target -o -name __pycache__ \\) -prune -o -type f -iname "*$1*" -printf "%d %p\\n" 2>/dev/null | sort -n | cut -d" " -f2- | head -4',
            "_", q]
        docProc.running = true
    }
    Process {
        id: docProc
        stdout: StdioCollector {
            onStreamFinished: {
                sp.docRes = sp.pathRows(text, false, "")
                sp.docFor = sp.docAsk
                if (sp.docAsk === sp.query.trim()) sp.rebuild(); else docTimer.restart()
            }
        }
    }
    function pathRows(text, withType, contains) {
        const home = Quickshell.env("HOME")
        const r = []
        for (let line of text.split("\n")) {
            if (line.length < 2) continue
            let isDir = false
            if (withType) { isDir = line[0] === "d"; line = line.slice(2) }
            const k = line.lastIndexOf("/")
            let dir = line.slice(0, k)
            if (dir.startsWith(home)) dir = "~" + dir.slice(home.length)
            if (dir.length > 30) dir = "…" + dir.slice(dir.length - 29)
            r.push({ kind: "file", title: line.slice(k + 1), label: dir, value: line, glyph: isDir ? "📁" : "📄",
                     sub: contains !== "" ? Tr.t("Contains “") + contains + "”" : "" })
        }
        return r
    }

    property var nameRes: []
    property string fileAsk: ""
    property var contentRes: []
    property string contentAsk: ""
    function mergeFiles() {
        const seen = {}
        const out = []
        for (const r of nameRes) { seen[r.value] = true; out.push(r) }
        for (const r of contentRes) if (!seen[r.value]) out.push(r)
        results = out
    }
    Process {
        id: contentProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (sp.contentAsk !== sp.query.trim() || sp.mode !== "files") return
                sp.contentRes = sp.pathRows(text, false, sp.contentAsk).slice(0, 40)
                sp.mergeFiles()
            }
        }
    }
    function runContent(q) {
        contentProc.running = false
        sp.contentAsk = q
        contentProc.command = ["sh", "-c",
            'cd "$HOME" || exit 0; if command -v rg >/dev/null; then ' +
            'timeout 4 rg -l -i -F --max-filesize 4M --max-count 1 -g "!*.{png,jpg,jpeg,gif,webp,mp4,mkv,mp3,flac,zip,gz,xz,iso,so,o,bin}" -- "$1" . 2>/dev/null | head -40; ' +
            'else timeout 4 grep -rIl -i -F --exclude-dir=".*" --exclude-dir=node_modules -- "$1" . 2>/dev/null | head -40; fi | sed "s|^\\./|$HOME/|"',
            "_", q]
        contentProc.running = true
    }

    readonly property var actionDefs: [
        { t: Tr.t("Lock Screen"),            cmd: ["lazure-lock"] },
        { t: Tr.t("Take Screenshot"),        cmd: ["lazure-ipc", "screenshot", "toolbar"] },
        { t: Tr.t("Open System Settings"),   cmd: ["lazure-settings"] },
        { t: "Mission Control",        cmd: ["lazure-ipc", "mission", "toggle"] },
        { t: "Launchpad",              cmd: ["lazure-ipc", "launchpad", "toggle"] },
        { t: Tr.t("Notification Center"),    cmd: ["lazure-ipc", "notifcenter", "toggle"] },
        { t: Tr.t("Toggle Do Not Disturb"),  cmd: ["lazure-ipc", "notifcenter", "toggleDnd"] },
        { t: Tr.t("Edit Widgets"),           cmd: ["lazure-ipc", "widgets", "edit"] },
        { t: Tr.t("Find My Phone"),          cmd: ["lazure-phone", "ring"] },
        { t: Tr.t("Send Clipboard to Phone"), cmd: ["lazure-phone", "clip"] },
        { t: Tr.t("Browse Phone Files"),     cmd: ["lazure-phone", "browse"] },
        { t: Tr.t("Sleep"),                  cmd: ["systemctl", "suspend"] },
        { t: Tr.t("Log Out"),                cmd: ["hyprctl", "dispatch", "exit"], danger: true },
        { t: Tr.t("Restart"),                cmd: ["systemctl", "reboot"], danger: true },
        { t: Tr.t("Shut Down"),              cmd: ["systemctl", "poweroff"], danger: true }
    ]
    function actionResults(q) {
        const r = []
        for (const a of actionDefs) {
            if (q !== "" && !a.t.toLowerCase().includes(q)) continue
            r.push({ kind: "action", title: a.t, label: Tr.t("Action"), cmd: a.cmd, danger: a.danger === true })
        }
        return r
    }

    function clipResults(f) {
        if (!clipLoaded && !clipProc.running) clipProc.running = true
        const r = []
        for (const it of clipItems) {
            const one = it.text.replace(/\s+/g, " ").trim()
            if (one === "" || (f !== "" && !one.toLowerCase().includes(f))) continue
            r.push({ kind: "clip", title: one.length > 90 ? one.slice(0, 90) + "…" : one, label: Tr.t("Clipboard"), value: it.id })
            if (r.length >= 40) break
        }
        return r
    }

    function appResults(q, limit) {
        const apps = []
        for (const e of DesktopEntries.applications.values) {
            if (e.noDisplay) continue
            const s = q === "" ? 1 : score(e, q)
            if (s > 0) apps.push({ e: e, s: s })
        }
        apps.sort((a, b) => b.s - a.s || a.e.name.localeCompare(b.e.name))
        return apps.slice(0, limit).map(a => ({ kind: "app", title: a.e.name, label: Tr.t("Application"), entry: a.e }))
    }

    function rebuild() {
        const raw = query.trim()
        const q = raw.toLowerCase()

        if (mode === "emoji")   { results = emojiResults(q); return }
        if (mode === "clip")    { results = clipResults(q); return }
        if (mode === "apps")    { results = appResults(q, 60); return }
        if (mode === "actions") { results = actionResults(q); return }
        if (mode === "files")   { fileTimer.restart(); return }

        if (q === "") { results = []; return }
        const out = []

        if (raw.startsWith(":")) {
            results = emojiResults(q.slice(1).trim())
            return
        }
        const cm = /^clip(?:\s+(.*))?$/i.exec(raw)
        if (cm) {
            results = clipResults((cm[1] || "").toLowerCase())
            return
        }

        const dw = dictQuery(raw)
        if (dw !== "") {
            if (dw !== dictWord) { dictWord = dw; dictTimer.restart() }
            if (dictFor === dw && !dictBusy) {
                if (dictRes.length === 0) out.push({ kind: "dict", title: Tr.t("No definition found for “") + dw + "”", label: Tr.t("Dictionary"), value: dw, sub: "" })
                for (const d of dictRes) out.push({ kind: "dict", title: d.title, sub: d.sub, label: Tr.t("Dictionary"), value: dw })
            } else out.push({ kind: "dict", title: Tr.t("Looking up “") + dw + "”…", label: Tr.t("Dictionary"), value: dw, sub: "" })
            out.push({ kind: "web", title: Tr.t("Search the web for “") + raw + "”", label: Tr.t("Web Search"), value: raw })
            results = out
            return
        }
        dictWord = ""

        const calc = tryCalc(raw)
        if (calc !== null)
            out.push({ kind: "calc", title: raw + " = " + calc, label: "Calculator", value: calc })
        for (const c of convResults(raw)) out.push(c)

        if (raw.startsWith(">")) {
            const cmd = raw.slice(1).trim()
            if (cmd !== "") out.push({ kind: "cmd", title: Tr.t("Run: ") + cmd, label: Tr.t("Command"), value: cmd })
        } else {
            for (const a of appResults(q, 20)) out.push(a)
            if (raw.length >= 3) {
                if (docFor === raw) for (const d of docRes) out.push(d)
                if (docFor !== raw) docTimer.restart()
            }
            out.push({ kind: "web", title: Tr.t("Search the web for “") + raw + "”", label: Tr.t("Web Search"), value: raw })
        }
        results = out
    }

    function iconSrc(name) {
        return Theme.appIcon(name)
    }

    function quickLook() {
        const cur = results[list.currentIndex]
        if (QuickLook.shown) { QuickLook.close(); return }
        if (!cur || cur.kind !== "file") return
        const files = results.filter(r => r.kind === "file")
        const items = files.map(r => ({ path: r.value, name: r.title, dir: r.glyph === "📁", size: 0, mtime: 0 }))
        QuickLook.open(items, Math.max(0, files.indexOf(cur)), k => { const i = sp.results.indexOf(files[k]); if (i >= 0) list.currentIndex = i })
    }
    function activate(r) {
        if (!r) return
        if (r.kind === "action" && r.danger && !r.confirmed) {
            results = [{ kind: "action", title: Tr.t("Press Return to confirm: ") + r.title, label: Tr.t("Action"), cmd: r.cmd, danger: true, confirmed: true }]
            list.currentIndex = 0
            return
        }
        shown = false
        if (r.kind === "action") {
            Quickshell.execDetached(r.cmd)
        } else if (r.kind === "file") {
            Quickshell.execDetached(["xdg-open", r.value])
        } else if (r.kind === "app") {
            const e = r.entry
            if (e.runInTerminal) Quickshell.execDetached([terminal, "-e"].concat(Array.from(e.command)))
            else e.execute()
        } else if (r.kind === "conv" || r.kind === "cur") {
            Quickshell.execDetached(["sh", "-c", "printf %s \"$1\" | wl-copy", "_", r.value])
        } else if (r.kind === "dict") {
            Quickshell.execDetached(["xdg-open", "https://en.wiktionary.org/wiki/" + encodeURIComponent(r.value)])
        } else if (r.kind === "calc") {
            Quickshell.execDetached(["sh", "-c", "printf %s \"$1\" | wl-copy", "_", r.value])
        } else if (r.kind === "emoji") {
            Quickshell.execDetached(["sh", "-c", "printf %s \"$1\" | wl-copy", "_", r.value])
        } else if (r.kind === "clip") {
            Quickshell.execDetached(["sh", "-c", "cliphist decode \"$1\" | wl-copy", "_", r.value])
        } else if (r.kind === "cmd") {
            Quickshell.execDetached(["sh", "-c", r.value])
        } else if (r.kind === "web") {
            Quickshell.execDetached(["xdg-open", webSearchUrl + encodeURIComponent(r.value)])
        }
    }

    Timer { id: openT; interval: 110; property var target: null; onTriggered: sp.activate(target) }
    function move(d) {
        if (list.count === 0) return
        list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + d))
        list.positionViewAtIndex(list.currentIndex, ListView.Contain)
    }

    PanelWindow {
        id: win
        visible: sp.shown || card.opacity > 0.01
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-spotlight"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: sp.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Backdrop { id: backdrop; active: !Theme.refractWin; screenW: win.screen ? win.screen.width : 1920; screenH: win.screen ? win.screen.height : 1080 }
        WindowBackdrop {
            id: wbd
            active: win.visible
            screenW: win.screen ? win.screen.width : 1920; screenH: win.screen ? win.screen.height : 1080
            screenX: win.screen ? win.screen.x : 0; screenY: win.screen ? win.screen.y : 0
        }

        MouseArea { anchors.fill: parent; onClicked: sp.shown = false }

        Item {
            anchors.fill: parent
            HoverHandler {
                onPointChanged: {
                    if (!sp.shown || sp.moved) return
                    const p = point.position
                    if (sp.moveFrom === null) { sp.moveFrom = Qt.point(p.x, p.y); return }
                    if (Math.abs(p.x - sp.moveFrom.x) + Math.abs(p.y - sp.moveFrom.y) > 8) sp.moved = true
                }
            }
        }

        Repeater {
            model: sp.modeDefs
            delegate: Glass {
                id: mb
                required property var modelData
                required property int index
                readonly property bool active: sp.mode === modelData.k
                property real t: sp.modesOut ? 1 : 0
                Behavior on t {
                    SequentialAnimation {
                        PauseAnimation { duration: sp.modesOut ? mb.index * 38 : (sp.modeDefs.length - 1 - mb.index) * 22 }
                        NumberAnimation { duration: sp.modesOut ? 300 : 200; easing.type: sp.modesOut ? Easing.OutBack : Easing.InCubic; easing.overshoot: 1.1 }
                    }
                }
                width: 63; height: 63; radius: 31.5
                x: card.x + card.width + (9 + mb.index * 72) * t - 56 * (1 - t)
                y: card.y + (sp.barH - height) / 2
                visible: t > 0.01 && card.opacity > 0.01
                opacity: Math.min(1, t * 2.2) * card.opacity
                lensSource: Theme.refractWin ? wbd : backdrop
                lensX: x
                lensY: y
                scale: (0.72 + 0.28 * Math.min(1, t)) * (mba.pressed ? 0.92 : (mba.containsMouse ? 1.06 : 1))
                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Rectangle {
                    anchors.fill: parent; radius: 31.5
                    color: Theme.accent
                    opacity: mb.active ? 0.9 : 0
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                }
                Item {
                    anchors.fill: parent
                    opacity: Math.max(0, Math.min(1, (mb.t - 0.55) / 0.4))
                    Icon {
                        anchors.centerIn: parent
                        visible: mb.modelData.icon !== ""
                        name: mb.modelData.icon !== "" ? mb.modelData.icon : "search"
                        size: 25; color: mb.active ? "white" : Theme.fg
                        reactive: false
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: mb.modelData.glyph !== ""
                        text: mb.modelData.glyph
                        font.pixelSize: Theme.tTitle1
                    }
                }
                MouseArea {
                    id: mba
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: mb.t > 0.9
                    onClicked: sp.setMode(mb.modelData.k)
                }
            }
        }

        Glass {
            id: card
            shadow: Theme.glassShadow
            lensSource: Theme.refractWin ? wbd : backdrop
            lensX: x
            lensY: y
            width: sp.modesOut ? sp.fullW - sp.modesW : sp.fullW
            Behavior on width { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }
            x: (win.width - sp.fullW) / 2
            y: win.height * 0.242
            height: sp.barH + sp.chipsH + (sp.results.length > 0 ? 8 + sp.listH + 10 : 0)
            radius: sp.results.length > 0 ? 28 : 32
            opacity: sp.shown ? 1 : 0
            scale: sp.shown ? 1 : 0.96
            transformOrigin: Item.Top

            Behavior on height { NumberAnimation { id: hAnim; duration: Theme.dur(320); easing.type: Easing.OutQuart } }
            Behavior on radius { NumberAnimation { duration: Theme.dur(320); easing.type: Easing.OutQuart } }
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on scale { SpringAnimation { spring: Theme.springK; damping: Theme.springDamp; epsilon: 0.0005 } }

            MouseArea { anchors.fill: parent }

            Item {
                id: bar
                width: parent.width; height: sp.barH

                Icon {
                    id: magnifier
                    x: 22; anchors.verticalCenter: parent.verticalCenter
                    name: "search"; size: 22; color: Theme.fg2
                }
                Text {
                    anchors.left: input.left; anchors.verticalCenter: parent.verticalCenter
                    visible: input.text === ""
                    text: sp.modeTitle()
                    color: Theme.fg2
                    font.family: Theme.font; font.pixelSize: 19; font.weight: Font.Normal
                }
                TextInput {
                    id: input
                    anchors.left: magnifier.right; anchors.leftMargin: 14
                    anchors.right: parent.right; anchors.rightMargin: 22
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.fg
                    selectionColor: Theme.highlight
                    selectedTextColor: "white"
                    font.family: Theme.font; font.pixelSize: 19
                    clip: true
                    focus: true

                    onTextChanged: { sp.query = text; sp.rebuild(); list.currentIndex = 0 }
                    rightPadding: hitIcon.visible ? 50 : 0

                    Keys.onPressed: event => {
                        const ctrl = event.modifiers & Qt.ControlModifier
                        if (event.key === Qt.Key_Escape) {
                            if (QuickLook.shown) QuickLook.close()
                            else if (input.text !== "") input.text = ""
                            else if (sp.mode !== "") sp.leaveMode()
                            else sp.shown = false
                            event.accepted = true
                        }
                        else if ((event.key === Qt.Key_Space && (event.modifiers & Qt.ShiftModifier)) || (ctrl && event.key === Qt.Key_Y)) { sp.quickLook(); event.accepted = true }
                        else if (event.key === Qt.Key_Backspace && input.text === "" && sp.mode !== "") { sp.setMode(sp.mode); event.accepted = true }
                        else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab || (ctrl && event.key === Qt.Key_N)) { sp.move(1); event.accepted = true }
                        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (ctrl && event.key === Qt.Key_P)) { sp.move(-1); event.accepted = true }
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { sp.activate(sp.results[list.currentIndex]); event.accepted = true }
                    }
                }
            }

            Rectangle {
                id: compl
                readonly property string txt: sp.cur && input.text !== "" && sp.mode === ""
                    && (sp.cur.kind === "app" || sp.cur.kind === "file") ? "— " + sp.cur.title : ""
                visible: txt !== "" && input.contentWidth + width < input.width - 60
                x: input.x + input.contentWidth + 6
                anchors.verticalCenter: bar.verticalCenter
                width: complT.implicitWidth + 12; height: 36; radius: 9
                color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.10)
                Text {
                    id: complT
                    anchors.centerIn: parent
                    text: compl.txt
                    color: Theme.fg2
                    font.family: Theme.font; font.pixelSize: 19
                }
            }
            Image {
                id: hitIcon
                visible: sp.cur !== null && sp.cur.kind === "app" && input.text !== ""
                anchors.right: parent.right; anchors.rightMargin: 20
                anchors.verticalCenter: bar.verticalCenter
                width: 36; height: 36
                source: visible ? sp.iconSrc(sp.cur.entry.icon) : ""
                sourceSize: Qt.size(72, 72)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }

            Rectangle {
                x: 20; y: bar.height
                width: parent.width - 40; height: 1
                color: Theme.stroke
                visible: sp.results.length > 0
            }

            ListView {
                id: chipRow
                visible: sp.chips.length > 0
                x: 20; y: bar.height + 14
                width: parent.width - 40; height: 25
                orientation: ListView.Horizontal
                spacing: 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: sp.chips
                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    height: 23; width: chipT.implicitWidth + 22; radius: 11.5
                    color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, chipMa.pressed ? 0.16 : (chipMa.containsMouse ? 0.12 : 0.07))
                    Text {
                        id: chipT
                        anchors.centerIn: parent
                        text: chip.modelData.title
                        color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tCallout
                    }
                    MouseArea { id: chipMa; anchors.fill: parent; hoverEnabled: true; onClicked: sp.activate(chip.modelData) }
                }
                MouseArea {
                    anchors.fill: parent; acceptedButtons: Qt.NoButton
                    onWheel: w => { chipRow.contentX = Math.max(0, Math.min(chipRow.contentWidth - chipRow.width, chipRow.contentX - (w.angleDelta.y || w.angleDelta.x) / 2)) }
                }
            }

            ListView {
                id: list
                x: 10; y: bar.height + 8 + sp.chipsH
                width: parent.width - 20
                height: Math.max(0, card.height - y - 10)
                clip: true
                model: sp.results
                currentIndex: 0
                boundsBehavior: Theme.bounce
                interactive: count > sp.maxRows
                highlightFollowsCurrentItem: true
                highlightMoveDuration: 150
                highlightMoveVelocity: -1
                highlight: Item {
                    width: list.width; height: sp.rowH
                    Rectangle { anchors.fill: parent; anchors.margins: 2; radius: 12; color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.11) }
                }

                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool sel: ListView.isCurrentItem
                    width: ListView.view.width
                    height: sp.rowH

                    property real appear: 1
                    opacity: appear
                    transform: Translate { y: (1 - row.appear) * 10 }
                    Component.onCompleted: if (hAnim.running) { appear = 0; appearAnim.start() }
                    SequentialAnimation {
                        id: appearAnim
                        PauseAnimation { duration: Math.min(row.index, 6) * 24 }
                        NumberAnimation { target: row; property: "appear"; to: 1; duration: Theme.dur(300); easing.type: Easing.OutCubic }
                    }

                    Item {
                        id: ico
                        x: 12; anchors.verticalCenter: parent.verticalCenter
                        width: 34; height: 34
                        Image {
                            anchors.fill: parent
                            visible: row.modelData.kind === "app"
                            source: row.modelData.kind === "app" ? sp.iconSrc(row.modelData.entry.icon) : ""
                            sourceSize: Qt.size(80, 80)
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            layer.enabled: Theme.iconTinted
                            layer.smooth: true
                            layer.effect: IconTint {}
                        }
                        Rectangle {
                            anchors.fill: parent
                            visible: row.modelData.kind !== "app" && row.modelData.kind !== "emoji" && row.modelData.kind !== "file"
                            anchors.margins: 3
                            radius: 9
                            color: row.modelData.kind === "calc" ? Theme.orange
                                 : row.modelData.kind === "conv" ? "#30b0c7"
                                 : row.modelData.kind === "cur" ? Theme.green
                                 : row.modelData.kind === "dict" ? "#8e6b3f"
                                 : row.modelData.kind === "web" ? Theme.blue
                                 : row.modelData.kind === "clip" ? "#8e8e93"
                                 : row.modelData.kind === "action" ? Theme.indigo : Theme.fg3
                            Icon {
                                anchors.centerIn: parent
                                visible: row.modelData.kind !== "clip" && row.modelData.kind !== "cur"
                                name: row.modelData.kind === "calc" ? "calc"
                                    : row.modelData.kind === "conv" ? "ruler"
                                    : row.modelData.kind === "dict" ? "book"
                                    : row.modelData.kind === "web" ? "web"
                                    : row.modelData.kind === "action" ? "bolt" : "terminal"
                                size: 15; color: "white"
                            }
                            Text {
                                anchors.centerIn: parent
                                visible: row.modelData.kind === "clip"
                                text: "📋"; font.pixelSize: Theme.tTitle3
                            }
                            Text {
                                anchors.centerIn: parent
                                visible: row.modelData.kind === "cur"
                                text: ({ EUR: "€", USD: "$", GBP: "£", JPY: "¥", HUF: "Ft", CHF: "Fr", INR: "₹", KRW: "₩", TRY: "₺", PLN: "zł" })[(row.modelData.title.match(/([A-Z]{3})$/) || [])[1]] || "¤"
                                color: "white"; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
                            }
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: row.modelData.kind === "emoji" || row.modelData.kind === "file"
                            text: row.modelData.kind === "emoji" ? row.modelData.value : (row.modelData.glyph || "")
                            font.pixelSize: row.modelData.kind === "file" ? 22 : 24
                        }
                    }

                    readonly property bool hasSub: !!row.modelData.sub
                    Text {
                        id: titleT
                        anchors.left: ico.right; anchors.leftMargin: 14
                        anchors.right: kindLabel.left; anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: row.hasSub ? -9 : 0
                        elide: Text.ElideRight
                        text: row.modelData.title
                        color: Theme.fg
                        font.family: Theme.font; font.pixelSize: Theme.tTitle3
                    }
                    Text {
                        visible: row.hasSub
                        anchors.left: titleT.left; anchors.right: titleT.right
                        anchors.top: titleT.bottom; anchors.topMargin: 1
                        elide: Text.ElideRight
                        text: row.modelData.sub || ""
                        color: Theme.fg2
                        font.family: Theme.font; font.pixelSize: Theme.tSubhead
                    }
                    Row {
                        id: kindLabel
                        anchors.right: parent.right; anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.sel ? (row.modelData.kind === "app" || row.modelData.kind === "file" ? Tr.t("Open") : row.modelData.label) : ""
                            color: Theme.fg2
                            font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                        Rectangle {
                            visible: row.sel
                            anchors.verticalCenter: parent.verticalCenter
                            width: keyT.implicitWidth + 16; height: 24; radius: 7
                            color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.08)
                            border.width: 1; border.color: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.12)
                            Text {
                                id: keyT
                                anchors.centerIn: parent
                                text: "return ↩"
                                color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: { list.currentIndex = row.index; openT.target = row.modelData; openT.restart() }
                    }
                }
            }
        }
    }
}
