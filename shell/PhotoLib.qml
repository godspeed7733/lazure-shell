pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: pl
    readonly property string home: Quickshell.env("HOME")
    readonly property string statePath: home + "/.local/state/lazure-settings/widget-photos"

    property var all: []
    property var albums: []
    property string album: ""
    property string pinned: ""
    property var pics: []
    property int idx: -1

    readonly property string current: pinned !== "" ? pinned
                                    : (idx >= 0 && idx < pics.length ? pics[idx] : "")
    readonly property bool ready: all.length > 0

    FileView {
        id: lib
        path: pl.home + "/.cache/lazure-photos/library.json"
        watchChanges: true
        printErrors: false
        onFileChanged: lib.reload()
        onLoaded: {
            const out = []
            const cnt = ({})
            try {
                const o = JSON.parse(lib.text())
                for (const it of (o.items || [])) {
                    if (it.v || !it.p) continue
                    if (it.p.indexOf("/.") >= 0) continue
                    if (it.w && it.h && (it.w < 640 || it.h < 480)) continue
                    const a = it.a || ""
                    out.push({ p: it.p, a: a })
                    if (a !== "") cnt[a] = (cnt[a] || 0) + 1
                }
            } catch (e) {}
            pl.all = out
            const al = Object.keys(cnt).map(n => ({ n: n, c: cnt[n] }))
            al.sort((x, y) => y.c - x.c)
            pl.albums = al
            pl.reshuffle()
        }
    }

    FileView {
        id: cfg
        path: pl.statePath
        watchChanges: true
        printErrors: false
        onFileChanged: cfg.reload()
        onLoaded: {
            try {
                const o = JSON.parse(cfg.text())
                pl.album = o.album || ""
                pl.pinned = o.pinned || ""
            } catch (e) { pl.album = ""; pl.pinned = "" }
            pl.reshuffle()
        }
    }
    function save() {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s" "$2" > "$1"',
                                 "_", statePath, JSON.stringify({ album: album, pinned: pinned })])
    }

    function reshuffle() {
        let out = []
        for (const it of all) {
            if (album !== "") { if (it.a === album) out.push(it.p) }
            else if (it.a !== "Screenshots") out.push(it.p)
        }
        if (out.length === 0) out = all.map(it => it.p)
        for (let i = out.length - 1; i > 0; i--) {
            const j = Math.floor(Math.random() * (i + 1))
            const t = out[i]; out[i] = out[j]; out[j] = t
        }
        pics = out
        idx = out.length > 0 ? 0 : -1
    }
    function next() {
        if (pinned !== "" || pics.length === 0) return
        idx = (idx + 1) % pics.length
    }
    function fail(path) {
        if (path === "" ) return
        if (pinned === path) { pinned = ""; save() }
        const i = pics.indexOf(path)
        if (i < 0) return
        pics = pics.slice(0, i).concat(pics.slice(i + 1))
        all = all.filter(it => it.p !== path)
        if (pics.length === 0) { idx = -1; return }
        idx = i % pics.length
    }
    function setAlbum(a) { album = a; pinned = ""; reshuffle(); save() }
    function togglePin() { pinned = (pinned !== "" ? "" : current); save() }
}
