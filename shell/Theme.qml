pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: themeRoot
    property var userIcons: ({})
    IpcHandler { target: "icons"; function reload(): void { themeRoot.rescanIcons() } Component.onCompleted: LocalIpc.reg(target, this) }
    function rescanIcons() { iconScan.running = false; iconScan.running = true }
    FileView {
        id: iconStamp
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/icons-stamp"
        watchChanges: true
        printErrors: false
        onFileChanged: { iconStamp.reload(); themeRoot.rescanIcons() }
    }
    Process {
        id: iconScan
        running: true
        command: ["sh", "-c", 'for f in "$HOME"/.local/share/lazure-icons/*.* "$HOME"/.local/share/icons/hicolor/scalable/apps/lazure-*.* "$HOME"/.local/share/icons/hicolor/512x512/apps/lazure-*.*; do [ -f "$f" ] && echo "$f|$(stat -c %Y "$f")"; done']
        stdout: StdioCollector {
            onStreamFinished: {
                const m = {}
                for (const l of text.split("\n")) {
                    if (l === "") continue
                    const p = l.split("|")
                    const path = p[0], ver = p[1] || "0"
                    const base = path.slice(path.lastIndexOf("/") + 1).replace(/\.[^.]*$/, "")
                    if (m[base] === undefined) m[base] = path + "?v=" + ver
                }
                themeRoot.userIcons = m
            }
        }
    }
    function userIconFor(key) {
        const c = [key, key.toLowerCase()]
        const p = key.toLowerCase().split(".")
        if (p.length > 1) {
            c.push(p.slice(1).join("-"))
            c.push(p.slice(1).join(""))
            c.push(p[p.length - 1])
        }
        for (const k of c) if (userIcons[k] !== undefined) return userIcons[k]
        return undefined
    }
    function appIcon(name) {
        if (!name) return Quickshell.iconPath("application-x-executable")
        let key = name
        if (key.startsWith("/")) key = key.slice(key.lastIndexOf("/") + 1).replace(/\.[^.]*$/, "")
        const u = userIconFor(key)
        if (u !== undefined) return "file://" + u
        if (name.startsWith("/")) return "file://" + name
        if (name.startsWith("lazure-"))
            return Qt.resolvedUrl("icons/apps/" + name + ".svg")
        return Quickshell.iconPath(name, "application-x-executable")
    }

    property string mode: "dark"
    property string accentKey: "blue"
    property string highlightKey: "auto"
    property string folderKey: "auto"
    property bool refractWin: false

    property bool reduceMotion: false
    property bool reduceTransparency: false
    property bool increaseContrast: false
    property bool lowPower: false
    property bool fsFocus: false

    readonly property int bounce: (lowPower || reduceMotion) ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
    readonly property real springK: reduceMotion ? 9.0 : 5.2
    readonly property real springDamp: reduceMotion ? 1.0 : 0.42
    readonly property real springFastK: reduceMotion ? 12.0 : 8.0
    readonly property real springFastDamp: reduceMotion ? 1.0 : 0.55
    function dur(ms) { return reduceMotion ? Math.min(ms, 120) : ms }
    function ease(t) { return reduceMotion ? Easing.OutCubic : t }
    property bool sounds: true
    function sound(name) { if (sounds && !lowPower) Quickshell.execDetached(["lazure-sound", name]) }
    property string glassStyle: "clear"
    property string widgetStyle: "clear"
    property string iconStyle: "default"
    property color iconTint: "#0a84ff"
    property real iconStrength: 1.0
    property real iconBright: 0.5
    readonly property bool iconTinted: iconStyle === "dark" || iconStyle === "tinted" || iconStyle === "clear"
    property bool refraction: true
    property bool refractFull: false
    property string wallChosen: ""
    property string wallApplied: ""
    readonly property string wallpaperPath: wallApplied !== "" ? wallApplied : wallChosen
    property bool autoDark: true
    readonly property bool dark: mode === "light" ? false : (mode === "auto" ? autoDark : true)

    readonly property var accents: ({
        blue:     ["#0a84ff", "#007aff"],
        purple:   ["#bf5af2", "#af52de"],
        pink:     ["#ff375f", "#ff2d55"],
        red:      ["#ff453a", "#ff3b30"],
        orange:   ["#ff9f0a", "#ff9500"],
        yellow:   ["#ffd60a", "#ffcc00"],
        green:    ["#30d158", "#34c759"],
        multicolor: ["#0a84ff", "#007aff"],
        graphite: ["#8e8e93", "#8e8e93"]
    })

    FileView {
        id: appFile
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/appearance"
        watchChanges: true
        printErrors: false
        onFileChanged: appFile.reload()
        onLoaded: {
            const t = appFile.text()
            const m = t.match(/^mode=(\w+)/m)
            if (m && ["light", "dark", "auto"].indexOf(m[1]) >= 0) mode = m[1]
            const a = t.match(/^accent=(\w+)/m)
            if (a && accents[a[1]] !== undefined) accentKey = a[1]
            const hl = t.match(/^highlight=(\w+)/m)
            highlightKey = hl && (hl[1] === "auto" || accents[hl[1]] !== undefined) ? hl[1] : "auto"
            const fk = t.match(/^folder=(\w+)/m)
            folderKey = fk ? fk[1] : "auto"
            const r = t.match(/^refract=(\w+)/m)
            refraction = !(r && r[1] === "off")
            const gs = t.match(/^glass=(\w+)/m)
            glassStyle = (gs && gs[1] === "tinted") ? "tinted" : "clear"
            const fr = t.match(/^fontrev=(\d+)/m)
            if ((fr ? fr[1] : "") !== fontRevSeen) { fontRevSeen = fr ? fr[1] : ""; fontLs.running = false; fontLs.running = true }
            const fo = t.match(/^font=(.+)$/m)
            fontPref = fo ? fo[1].trim() : ""
            const so = t.match(/^sounds=(\w+)/m)
            sounds = !(so && so[1] === "off")
            const ws = t.match(/^widgets=(\w+)/m)
            widgetStyle = (ws && ws[1] === "tinted") ? "tinted" : "clear"
            const is = t.match(/^icons=(\w+)/m)
            iconStyle = (is && (is[1] === "dark" || is[1] === "tinted" || is[1] === "clear")) ? is[1] : "default"
            const it = t.match(/^icon_tint=(#[0-9a-fA-F]{6})/m)
            if (it) iconTint = it[1]
            const ist = t.match(/^icon_strength=(\d+)/m)
            iconStrength = ist ? Math.max(0, Math.min(100, parseInt(ist[1]))) / 100 : 1.0
            const ibr = t.match(/^icon_bright=(\d+)/m)
            iconBright = ibr ? Math.max(0, Math.min(100, parseInt(ibr[1]))) / 100 : 0.5
            const rf = t.match(/^refract_full=(\w+)/m)
            refractFull = !!(rf && rf[1] === "on")
            const rw = t.match(/^refract_win=(\w+)/m)
            refractWin = !!(rw && rw[1] === "on")
            const rm = t.match(/^reduce_motion=(\w+)/m)
            reduceMotion = !!(rm && rm[1] === "on")
            const rt = t.match(/^reduce_transparency=(\w+)/m)
            reduceTransparency = !!(rt && rt[1] === "on")
            const ic = t.match(/^increase_contrast=(\w+)/m)
            increaseContrast = !!(ic && ic[1] === "on")
            const gg = t.match(/^glass_gloss=(\d+)/m)
            glassGloss = gg ? Math.max(0, Math.min(400, parseInt(gg[1]))) / 100 : 1.0
            const gle = t.match(/^glass_legibility=(\d+)/m)
            glassLegibility = gle ? Math.max(0, Math.min(150, parseInt(gle[1]))) / 100 : 0.0
            const gdi = t.match(/^glass_dither=(\d+)/m)
            glassDither = gdi ? Math.max(0, Math.min(300, parseInt(gdi[1]))) / 100 : 1.0
            const gcv = t.match(/^glass_cc_veil=(\d+)/m)
            glassCCVeil = gcv ? Math.max(0, Math.min(150, parseInt(gcv[1]))) / 100 : 0.0
            const wve = t.match(/^widget_veil=(\d+)/m)
            widgetVeil = wve ? Math.max(0, Math.min(150, parseInt(wve[1]))) / 100 : 0.0
            const iga = t.match(/^icon_glass=(\d+)/m)
            iconGlassAmt = iga ? Math.max(0, Math.min(200, parseInt(iga[1]))) / 100 * 0.06 : 0.0
        }
    }
    FileView {
        id: wallFile
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/wallpaper"
        watchChanges: true
        printErrors: false
        onFileChanged: wallFile.reload()
        onLoaded: wallChosen = wallFile.text().trim()
    }
    FileView {
        id: wallAppliedFile
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/wallpaper-applied"
        watchChanges: true
        printErrors: false
        onFileChanged: wallAppliedFile.reload()
        onLoaded: wallApplied = wallAppliedFile.text().trim()
    }
    Timer { interval: 3000; repeat: true; running: wallApplied === ""; onTriggered: wallAppliedFile.reload() }
    Timer { interval: 5000; repeat: true; running: true; onTriggered: appFile.reload() }
    function updateAuto() { const h = new Date().getHours(); autoDark = (h >= 19 || h < 7) }
    Timer { interval: 60000; repeat: true; running: true; triggeredOnStart: true; onTriggered: updateAuto() }

    property bool svgIcons: true
    property real iconScale: 1.3

    readonly property color glass:    reduceTransparency ? (dark ? Qt.rgba(0.13, 0.13, 0.14, 0.97) : Qt.rgba(0.95, 0.95, 0.96, 0.97))
                                    : glassStyle === "tinted" ? Qt.rgba(0.14, 0.14, 0.15, 0.42) : Qt.rgba(0.28, 0.28, 0.28, 0.27)
    readonly property color glassDock: reduceTransparency || glassStyle === "tinted" ? glass : Qt.rgba(0.20, 0.20, 0.20, 0.27)
    readonly property color glassCC:   reduceTransparency || glassStyle === "tinted" ? glass : Qt.rgba(0.32, 0.32, 0.32, 0.39)
    property real glassCCVeil: 0.0
    readonly property real glassCCVeilEff: reduceTransparency ? 0 : glassCCVeil * (increaseContrast ? 1.35 : 1.0)
    property real glassLegibility: 0.0
    property real glassGloss: 1.0
    property real glassDither: 1.0
    readonly property real widgetRadius: 26
    property real widgetVeil: 0.0
    property real iconGlassAmt: 0.0
    readonly property real glassVeil: reduceTransparency ? 0 : glassLegibility * (increaseContrast ? 1.35 : 1.0)
    readonly property bool  glassDark: true
    readonly property color glassFg:   "#ffffff"
    readonly property color glassFg2:  Qt.rgba(1, 1, 1, increaseContrast ? 0.88 : 0.78)
    readonly property color glassOff:   Qt.rgba(1, 1, 1, 0.16)
    readonly property color glassTrack: Qt.rgba(1, 1, 1, 0.26)
    readonly property color glassHover: Qt.rgba(1, 1, 1, 0.10)
    readonly property real glassShadow: dark ? 0.10 : 0.09
    readonly property color glassHi:  Qt.rgba(1, 1, 1, dark ? 0.14 : 0.40)
    readonly property color glassHi0: Qt.rgba(1, 1, 1, 0)
    readonly property color stroke:   Qt.rgba(1, 1, 1, increaseContrast ? (dark ? 0.34 : 0.70) : (dark ? 0.12 : 0.40))
    readonly property color strokeHi: Qt.rgba(1, 1, 1, dark ? 0.42 : 0.90)

    readonly property var sysColors: ({
        red:    ["#ff453a", "#ff3b30"],
        orange: ["#ff9f0a", "#ff9500"],
        yellow: ["#ffd60a", "#ffcc00"],
        green:  ["#30d158", "#34c759"],
        mint:   ["#63e6e2", "#00c7be"],
        teal:   ["#40c8e0", "#30b0c7"],
        cyan:   ["#64d2ff", "#32ade6"],
        blue:   ["#0a84ff", "#007aff"],
        indigo: ["#5e5ce6", "#5856d6"],
        purple: ["#bf5af2", "#af52de"],
        pink:   ["#ff375f", "#ff2d55"],
        brown:  ["#ac8e68", "#a2845e"],
        gray:   ["#8e8e93", "#8e8e93"]
    })
    function sys(name) { const c = sysColors[name] || sysColors.gray; return c[dark ? 0 : 1] }
    readonly property color red:    sys("red")
    readonly property color orange: sys("orange")
    readonly property color yellow: sys("yellow")
    readonly property color green:  sys("green")
    readonly property color mint:   sys("mint")
    readonly property color teal:   sys("teal")
    readonly property color cyan:   sys("cyan")
    readonly property color blue:   sys("blue")
    readonly property color indigo: sys("indigo")
    readonly property color purple: sys("purple")
    readonly property color pink:   sys("pink")
    readonly property color brown:  sys("brown")
    readonly property color gray:   sys("gray")

    readonly property color off:    dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color track:  dark ? Qt.rgba(1, 1, 1, 0.26) : Qt.rgba(0, 0, 0, 0.16)
    readonly property color fg:     dark ? Qt.rgba(1, 1, 1, increaseContrast ? 1.0 : 0.85) : (increaseContrast ? "#000000" : "#1d1d1f")
    readonly property color fg2:    dark ? Qt.rgba(1, 1, 1, increaseContrast ? 0.82 : 0.62) : Qt.rgba(0, 0, 0, increaseContrast ? 0.72 : 0.50)
    readonly property color fg3:    dark ? Qt.rgba(1, 1, 1, increaseContrast ? 0.62 : 0.40) : Qt.rgba(0, 0, 0, increaseContrast ? 0.52 : 0.30)
    readonly property color fg4:    dark ? Qt.rgba(1, 1, 1, increaseContrast ? 0.42 : 0.24) : Qt.rgba(0, 0, 0, increaseContrast ? 0.34 : 0.18)
    readonly property color card:   dark ? Qt.rgba(1, 1, 1, 0.045) : Qt.rgba(0, 0, 0, 0.032)
    readonly property color sep:    increaseContrast ? stroke : dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color hover:  dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color danger: "#ff453a"
    readonly property color accent: (accents[accentKey] || accents.blue)[dark ? 0 : 1]
    readonly property color highlight: highlightKey === "auto" ? accent : (accents[highlightKey] || accents.blue)[dark ? 0 : 1]
    readonly property string folderTone: {
        const k = folderKey === "auto" ? accentKey : folderKey
        return k === "graphite" ? "gray" : (k === "multicolor" ? "blue" : k)
    }

    property string fontPref: ""
    property var fontFiles: []
    property int fontsRev: 0
    property string fontRevSeen: "-"
    Process {
        id: fontLs
        command: ["sh", "-c", 'for f in "$HOME/.local/share/fonts/lazure-shell"/*; do [ -f "$f" ] && echo "$f"; done; true']
        stdout: StdioCollector { onStreamFinished: themeRoot.fontFiles = text.split("\n").filter(x => x !== "") }
    }
    Instantiator {
        model: themeRoot.fontFiles
        delegate: FontLoader {
            required property string modelData
            source: "file://" + modelData
            onStatusChanged: if (status === FontLoader.Ready) themeRoot.fontsRev++
        }
    }
    function fontInstalled(name) { const _r = fontsRev; return name !== "" && Qt.fontFamilies().indexOf(name) >= 0 }
    readonly property string font: fontInstalled(fontPref) ? fontPref : "Inter"

    readonly property int tLargeTitle: 26
    readonly property int tTitle1:     22
    readonly property int tTitle2:     17
    readonly property int tTitle3:     15
    readonly property int tHeadline:   13
    readonly property int tBody:       13
    readonly property int tCallout:    12
    readonly property int tSubhead:    11
    readonly property int tFootnote:   10
    readonly property int tCaption:    10
    function tracking(px) {
        const t = { 8:0.21, 9:0.17, 10:0.12, 11:0.06, 12:0.0, 13:-0.08, 14:-0.15, 15:-0.23, 16:-0.31, 17:-0.43,
                    18:-0.44, 19:-0.45, 20:-0.45, 21:-0.36, 22:-0.26, 23:-0.10, 24:0.07, 25:0.15, 26:0.22,
                    27:0.29, 28:0.38, 30:0.40, 32:0.41, 34:0.40, 36:0.37 }
        if (t[px] !== undefined) return t[px]
        if (px < 8) return 0.24
        if (px > 36) return px * 0.0098
        let lo = 8, hi = 36
        for (const k in t) { const n = parseInt(k); if (n < px && n > lo) lo = n; if (n > px && n < hi) hi = n }
        return t[lo] + (t[hi] - t[lo]) * (px - lo) / (hi - lo)
    }

    readonly property int rPill:    999
    readonly property int rControl:   7
    readonly property int rCard:     12
    readonly property int rPanel:    20
    readonly property int rWindow:   24
    readonly property string iconFont: "JetBrainsMono Nerd Font"
}
