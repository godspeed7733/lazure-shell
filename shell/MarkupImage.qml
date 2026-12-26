import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import "fmt.js" as Fmt

Item {
    id: v
    property string path: ""
    property bool busy: false
    signal focusBack()
    readonly property string busyText: Tr.t("Saving…")
    readonly property bool dirty: hist.length > 0 || (ed.visible && ed.text.trim() !== "")

    readonly property int iw: img.implicitWidth
    readonly property int ih: img.implicitHeight
    readonly property real u: Math.max(1, Math.min(iw, ih) / 900)
    property var items: []
    property var crop: null
    property int rot: 0
    property string tool: "pen"
    property string penColor: "#ff3b30"
    property string hlColor: "#ffcc00"
    readonly property string color: tool === "hl" ? hlColor : penColor
    property int size: 1
    property int sel: 0
    property int seq: 0
    property var hist: []
    property var fut: []
    property var live: null

    function snap() { return JSON.stringify({ i: items, c: crop, r: rot }) }
    function put(s) { const o = JSON.parse(s); items = o.i; crop = o.c; rot = o.r; sel = 0 }
    function mark() { hist = hist.concat([snap()]); fut = [] }
    function undo() { endText(); if (!hist.length) return; fut = fut.concat([snap()]); put(hist[hist.length - 1]); hist = hist.slice(0, -1) }
    function redo() { if (!fut.length) return; const s = fut[fut.length - 1]; hist = hist.concat([snap()]); fut = fut.slice(0, -1); put(s) }
    function revert() { ed.visible = false; items = []; crop = null; rot = 0; sel = 0; hist = []; fut = []; if (tool === "crop") tool = "pen" }
    function change(id, o) { mark(); items = items.map(i => i.id === id ? Object.assign({}, i, o) : i) }
    function remove(id) { mark(); items = items.filter(i => i.id !== id); sel = 0 }
    readonly property var cur: items.find(i => i.id === sel) || null
    readonly property var widths: [3, 5, 9]
    readonly property var fonts: [22, 34, 54]
    function setTool(t) { endText(); if (tool === "crop" && t !== "crop") cropR = null; tool = t; sel = 0; if (t === "crop") cropR = Object.assign({}, crop || full) }
    function setColor(c) { if (tool === "hl") hlColor = c; else penColor = c; if (cur) change(sel, { c: c }) }
    function setSize(n) { size = n; if (cur) change(sel, cur.t === "text" ? { fs: fonts[n] * u } : { w: widths[n] * u * (cur.t === "hl" ? 4 : 1) }) }
    function rotate() { endText(); mark(); rot = (rot + 1) % 4; sel = 0 }

    function key(e, cmd) {
        if (ed.visible) { if (e.key === Qt.Key_Escape) { endText(); return true } return false }
        if (cmd && e.key === Qt.Key_Z) { if (e.modifiers & Qt.ShiftModifier) redo(); else undo(); return true }
        if ((e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) && sel) { remove(sel); return true }
        if (e.key === Qt.Key_Escape && tool === "crop") { setTool("pen"); return true }
        if (e.key === Qt.Key_Escape && sel) { sel = 0; return true }
        if (e.key === Qt.Key_Return && tool === "crop") { applyCrop(); return true }
        return false
    }

    function save(then) {
        endText()
        if (tool === "crop") applyCrop()
        sel = 0
        if (!dirty) { then(); return }
        busy = true
        const raw = Quickshell.env("XDG_RUNTIME_DIR") + "/lazure-markup.bmp"
        if (!frame.grabToImage(r => {
            if (!r.saveToFile(raw)) { fail(); return }
            writer.then = then
            writer.command = ["sh", "-c", 't="$(dirname "$2")/.markup.png"; magick "$1" -crop "$3" +repage -define png:compression-level=3 "$t" && mv -f "$t" "$2"; e=$?; rm -f "$1" "$t"; [ $e = 0 ] && wl-copy < "$2" 2>/dev/null; exit $e',
                              "_", raw, path, fw + "x" + fh + "+0+0"]
            writer.running = true
        }, frame.grab)) fail()
    }
    function fail() { busy = false; Quickshell.execDetached(["notify-send", "-i", "image-x-generic", Tr.t("The picture couldn’t be saved"), Fmt.base(path)]) }
    Process {
        id: writer
        property var then: null
        onExited: code => { if (code === 0) { v.busy = false; then() } else v.fail() }
    }

    function svg(i) {
        const p = i.p, a = p[0], b = p[p.length - 1]
        if (i.t === "arrow") {
            const dx = b[0] - a[0], dy = b[1] - a[1], l = Math.hypot(dx, dy) || 1, g = Math.atan2(dy, dx), h = Math.min(l * 0.6, i.w * 4.2)
            const q = s => (b[0] - h * Math.cos(g + s)) + " " + (b[1] - h * Math.sin(g + s))
            return "M" + a[0] + " " + a[1] + "L" + b[0] + " " + b[1] + "M" + q(0.55) + "L" + b[0] + " " + b[1] + "L" + q(-0.55)
        }
        const x0 = Math.min(a[0], b[0]), x1 = Math.max(a[0], b[0]), y0 = Math.min(a[1], b[1]), y1 = Math.max(a[1], b[1])
        if (i.t === "rect") return "M" + x0 + " " + y0 + "H" + x1 + "V" + y1 + "H" + x0 + "Z"
        if (i.t === "oval") {
            const rx = Math.max(0.5, (x1 - x0) / 2), ry = Math.max(0.5, (y1 - y0) / 2), c = (y0 + y1) / 2
            return "M" + x0 + " " + c + "A" + rx + " " + ry + " 0 1 1 " + x1 + " " + c + "A" + rx + " " + ry + " 0 1 1 " + x0 + " " + c + "Z"
        }
        if (p.length < 2) return "M" + a[0] + " " + a[1] + "L" + (a[0] + 0.1) + " " + a[1]
        let d = "M" + a[0] + " " + a[1]
        for (let k = 1; k < p.length - 1; k++) d += "Q" + p[k][0] + " " + p[k][1] + " " + (p[k][0] + p[k + 1][0]) / 2 + " " + (p[k][1] + p[k + 1][1]) / 2
        return d + "L" + b[0] + " " + b[1]
    }
    function box(i) {
        let xs = i.p.map(q => q[0]), ys = i.p.map(q => q[1])
        if (i.t === "text") {
            const c = Math.round(Math.cos(i.a * Math.PI / 2)), s = Math.round(Math.sin(i.a * Math.PI / 2)), x = xs[0], y = ys[0]
            xs = [x, x + i.tw * c - i.th * s]; ys = [y, y + i.tw * s + i.th * c]
        }
        const m = i.t === "text" ? 6 / s : i.w / 2 + 6 / s
        const x0 = Math.min(...xs) - m, y0 = Math.min(...ys) - m
        return { x: x0, y: y0, w: Math.max(...xs) + m - x0, h: Math.max(...ys) + m - y0 }
    }
    function hit(x, y, text) {
        for (let k = items.length - 1; k >= 0; k--) {
            const b = box(items[k])
            if ((!text || items[k].t === "text") && x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h) return items[k]
        }
        return null
    }

    property var edit: null
    function startText(x, y, i) {
        edit = i ? { id: i.id, x: i.p[0][0], y: i.p[0][1], a: i.a, c: i.c, fs: i.fs } : { id: 0, x: x, y: y, a: rot, c: color, fs: fonts[size] * u }
        ed.text = i ? i.s : ""
        ed.visible = true
        ed.forceActiveFocus()
        ed.cursorPosition = ed.length
    }
    function endText() {
        if (!ed.visible) return
        const s = ed.text.replace(/\s+$/, ""), o = { s: s, tw: ed.contentWidth, th: ed.contentHeight }
        ed.visible = false
        const old = items.find(i => i.id === edit.id)
        if (old && s === "") remove(old.id)
        else if (old && s !== old.s) change(old.id, o)
        else if (!old && s !== "") { mark(); items = items.concat([Object.assign({ id: ++seq, t: "text", c: edit.c, w: 1, p: [[edit.x, edit.y]], a: edit.a, fs: edit.fs }, o)]) }
        edit = null
        focusBack()
    }

    readonly property var full: ({ x: 0, y: 0, w: iw, h: ih })
    property var cropR: null
    function applyCrop() {
        const r = cropR
        tool = "pen"; cropR = null
        if (!r) return
        const x = Math.round(r.x), y = Math.round(r.y), n = { x: x, y: y, w: Math.max(1, Math.round(r.x + r.w) - x), h: Math.max(1, Math.round(r.y + r.h) - y) }
        const old = crop || full
        if (n.x === old.x && n.y === old.y && n.w === old.w && n.h === old.h) return
        mark()
        crop = n.w === iw && n.h === ih ? null : n
    }

    readonly property var cr: tool === "crop" || !crop ? full : crop
    readonly property bool turned: rot % 2 === 1
    readonly property real fw: turned ? cr.h : cr.w
    readonly property real fh: turned ? cr.w : cr.h
    readonly property real s: Math.min(1, stage.width / Math.max(1, fw), stage.height / Math.max(1, fh))

    readonly property real dpr: QsWindow.window ? QsWindow.window.devicePixelRatio : 1

    component Sheet: Item {
        id: sh
        property real k: v.s
        width: v.iw; height: v.ih
        transform: [
            Translate { x: -v.cr.x - v.cr.w / 2; y: -v.cr.y - v.cr.h / 2 },
            Rotation { angle: -90 * v.rot },
            Scale { xScale: sh.k; yScale: sh.k },
            Translate { x: v.fw * sh.k / 2; y: v.fh * sh.k / 2 }
        ]
    }
    component Drawn: Item {
        id: dr
        property var i: null
        anchors.fill: parent
        opacity: i && i.t === "hl" ? 0.42 : 1
        layer.enabled: i && i.t === "hl"
        layer.textureSize: Qt.size(v.iw, v.ih)
        layer.smooth: true
        Shape {
            visible: !!dr.i && dr.i.t !== "text"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                readonly property var i: dr.i
                strokeColor: i ? i.c : "transparent"
                strokeWidth: i ? i.w : 1
                fillColor: "transparent"
                capStyle: i && i.t === "hl" ? ShapePath.FlatCap : ShapePath.RoundCap
                joinStyle: i && i.t === "rect" ? ShapePath.MiterJoin : ShapePath.RoundJoin
                PathSvg { path: dr.i && dr.i.t !== "text" ? v.svg(dr.i) : "" }
            }
        }
        Text {
            readonly property var i: dr.i && dr.i.t === "text" ? dr.i : null
            visible: !!i && !(ed.visible && v.edit && v.edit.id === i.id)
            x: i ? i.p[0][0] : 0; y: i ? i.p[0][1] : 0
            transformOrigin: Item.TopLeft; rotation: i ? 90 * i.a : 0
            text: i ? i.s : ""; color: i ? i.c : "black"
            textFormat: Text.PlainText
            font.family: Theme.font; font.pixelSize: i ? i.fs : 20; font.weight: Font.DemiBold
        }
    }

    Item {
        id: stage
        anchors { fill: parent; leftMargin: 24; rightMargin: 24; topMargin: 58; bottomMargin: 24 }

        Item {
            id: frame
            x: (stage.width - v.fw * v.s) / 2; y: (stage.height - v.fh * v.s) / 2
            readonly property size grab: Qt.size(Math.ceil(v.fw / v.dpr), Math.ceil(v.fh / v.dpr))
            width: Math.round(grab.width * v.dpr) / v.dpr; height: Math.round(grab.height * v.dpr) / v.dpr
            transformOrigin: Item.TopLeft; scale: v.s * v.dpr
            clip: true
            Sheet {
                k: 1 / v.dpr
                Image { id: img; source: v.path !== "" ? "file://" + v.path : ""; cache: false; mipmap: true }
                Repeater {
                    model: v.items
                    delegate: Drawn {
                        required property var modelData
                        i: modelData
                        transform: Translate { x: v.sel === modelData.id ? ma.mx : 0; y: v.sel === modelData.id ? ma.my : 0 }
                    }
                }
                Drawn { visible: v.live !== null; i: v.live }
            }
        }

        Item {
            x: frame.x; y: frame.y; width: v.fw * v.s; height: v.fh * v.s
            Sheet {
                MouseArea {
                    id: ma
                    anchors.fill: parent
                    hoverEnabled: v.tool === "crop"
                    cursorShape: v.tool === "select" ? Qt.ArrowCursor : v.tool === "text" ? Qt.IBeamCursor : Qt.CrossCursor
                    property real x0: 0
                    property real y0: 0
                    property real mx: 0
                    property real my: 0
                    property var grip: null
                    property var r0: null
                    onPressed: m => {
                        x0 = m.x; y0 = m.y
                        if (ed.visible) { v.endText(); if (v.tool === "text") { grip = "skip"; return } }
                        grip = null
                        if (v.tool === "crop") {
                            const r = v.cropR, t = 16 / v.s
                            r0 = r
                            grip = { l: Math.abs(m.x - r.x) < t, r: Math.abs(m.x - r.x - r.w) < t, t: Math.abs(m.y - r.y) < t, b: Math.abs(m.y - r.y - r.h) < t }
                            grip.move = !grip.l && !grip.r && !grip.t && !grip.b
                        } else if (v.tool === "select") { const h = v.hit(m.x, m.y); v.sel = h ? h.id : 0 }
                        else if (v.tool !== "text") {
                            const hl = v.tool === "hl"
                            v.live = { id: 0, t: v.tool, c: v.color, w: v.widths[v.size] * v.u * (hl ? 4 : 1), p: [[m.x, m.y]] }
                        }
                    }
                    onPositionChanged: m => {
                        if (!pressed) return
                        const x = Math.max(0, Math.min(v.iw, m.x)), y = Math.max(0, Math.min(v.ih, m.y))
                        if (v.live) {
                            const p = v.live.p, free = v.live.t === "pen" || v.live.t === "hl", l = p[p.length - 1]
                            if (free && Math.hypot(x - l[0], y - l[1]) < 2 / v.s) return
                            let q = [x, y]
                            if (!free && (m.modifiers & Qt.ShiftModifier)) {
                                const dx = x - p[0][0], dy = y - p[0][1], k = Math.max(Math.abs(dx), Math.abs(dy))
                                q = v.live.t !== "arrow" ? [p[0][0] + Math.sign(dx) * k, p[0][1] + Math.sign(dy) * k]
                                    : Math.abs(dx) > 2 * Math.abs(dy) ? [x, p[0][1]] : Math.abs(dy) > 2 * Math.abs(dx) ? [p[0][0], y] : [p[0][0] + Math.sign(dx) * k, p[0][1] + Math.sign(dy) * k]
                            }
                            v.live = Object.assign({}, v.live, { p: free ? p.concat([q]) : [p[0], q] })
                        } else if (v.tool === "select" && v.sel) { mx = m.x - x0; my = m.y - y0 }
                        else if (v.tool === "crop" && grip) {
                            const dx = m.x - x0, dy = m.y - y0, n = Object.assign({}, r0), min = 20 / v.s
                            if (grip.move) { n.x = Math.max(0, Math.min(v.iw - n.w, r0.x + dx)); n.y = Math.max(0, Math.min(v.ih - n.h, r0.y + dy)) }
                            if (grip.l) { n.x = Math.max(0, Math.min(r0.x + r0.w - min, r0.x + dx)); n.w = r0.x + r0.w - n.x }
                            else if (grip.r) n.w = Math.max(min, Math.min(v.iw - r0.x, r0.w + dx))
                            if (grip.t) { n.y = Math.max(0, Math.min(r0.y + r0.h - min, r0.y + dy)); n.h = r0.y + r0.h - n.y }
                            else if (grip.b) n.h = Math.max(min, Math.min(v.ih - r0.y, r0.h + dy))
                            v.cropR = n
                        }
                    }
                    onReleased: m => {
                        if (v.live) {
                            const i = v.live
                            v.live = null
                            if (i.t === "pen" || i.t === "hl" || (i.p.length > 1 && Math.hypot(i.p[1][0] - i.p[0][0], i.p[1][1] - i.p[0][1]) > 4 / v.s)) { v.mark(); i.id = ++v.seq; v.items = v.items.concat([i]) }
                        } else if (v.tool === "text" && grip !== "skip") v.startText(m.x, m.y, v.hit(m.x, m.y, true))
                        else if (v.sel && (mx || my)) {
                            const dx = mx, dy = my
                            mx = 0; my = 0
                            v.change(v.sel, { p: v.cur.p.map(q => [q[0] + dx, q[1] + dy]) })
                        }
                    }
                    onDoubleClicked: m => { const h = v.tool === "select" ? v.hit(m.x, m.y, true) : null; if (h) { v.sel = 0; v.startText(0, 0, h) } }
                }

                Rectangle {
                    readonly property var b: v.cur ? v.box(v.cur) : null
                    visible: !!b
                    x: b ? b.x + ma.mx : 0; y: b ? b.y + ma.my : 0; width: b ? b.w : 0; height: b ? b.h : 0
                    color: "transparent"; radius: 4 / v.s
                    border.width: 1.5 / v.s; border.color: Theme.accent
                }

                TextEdit {
                    id: ed
                    visible: false
                    x: v.edit ? v.edit.x : 0; y: v.edit ? v.edit.y : 0
                    transformOrigin: Item.TopLeft; rotation: v.edit ? 90 * v.edit.a : 0
                    color: v.edit ? v.edit.c : "black"
                    font.family: Theme.font; font.pixelSize: v.edit ? v.edit.fs : 20; font.weight: Font.DemiBold
                    selectByMouse: true
                    Keys.onEscapePressed: v.endText()
                    Rectangle { z: -1; anchors.fill: parent; anchors.margins: -5 / v.s; color: "transparent"; radius: 5 / v.s; border.width: 1.5 / v.s; border.color: Theme.accent }
                }

                Item {
                    visible: v.tool === "crop" && !!v.cropR
                    anchors.fill: parent
                    readonly property var r: v.cropR || v.full
                    component Dim: Rectangle { color: Qt.rgba(0, 0, 0, 0.5) }
                    Dim { width: parent.width; height: parent.r.y }
                    Dim { y: parent.r.y + parent.r.h; width: parent.width; height: parent.height - y }
                    Dim { y: parent.r.y; width: parent.r.x; height: parent.r.h }
                    Dim { x: parent.r.x + parent.r.w; y: parent.r.y; width: parent.width - x; height: parent.r.h }
                    Rectangle {
                        id: cf
                        x: parent.r.x; y: parent.r.y; width: parent.r.w; height: parent.r.h
                        color: "transparent"; border.width: 1.5 / v.s; border.color: "white"
                        Repeater {
                            model: 4
                            Rectangle {
                                required property int index
                                visible: ma.pressed
                                color: Qt.rgba(1, 1, 1, 0.45)
                                x: index < 2 ? cf.width * (index + 1) / 3 : 0; y: index < 2 ? 0 : cf.height * (index - 1) / 3
                                width: index < 2 ? 1 / v.s : cf.width; height: index < 2 ? cf.height : 1 / v.s
                            }
                        }
                        Repeater {
                            model: 8
                            Rectangle {
                                required property int index
                                readonly property real l: 22 / v.s
                                readonly property real t: 4 / v.s
                                readonly property bool far: index % 2 === 1
                                readonly property bool low: (index >> 1) % 2 === 1
                                color: "white"
                                width: index < 4 ? l : t; height: index < 4 ? t : l
                                x: far ? cf.width - width + t / 2 : -t / 2; y: low ? cf.height - height + t / 2 : -t / 2
                            }
                        }
                    }
                }
            }
        }
    }

    Row {
        id: tb
        anchors.horizontalCenter: parent.horizontalCenter
        y: 4
        spacing: 10
        readonly property bool cropping: v.tool === "crop"
        Capsule {
            Repeater {
                model: ["select", "pen", "hl", "arrow", "rect", "oval", "text"]
                IconBtn { required property string modelData; icon: "mk-" + modelData; iconSize: 17; on: v.tool === modelData; onClicked: v.setTool(modelData) }
            }
        }
        Capsule {
            IconBtn { icon: "mk-crop"; iconSize: 17; on: v.tool === "crop"; onClicked: v.setTool(v.tool === "crop" ? "pen" : "crop") }
            IconBtn { icon: "rotateL"; onClicked: v.rotate() }
        }
        Capsule {
            id: colors
            opacity: tb.cropping ? 0 : 1; enabled: !tb.cropping
            Repeater {
                model: ["#ff3b30", "#ff9500", "#ffcc00", "#34c759", "#007aff", "#af52de", "#000000", "#ffffff"]
                Item {
                    required property string modelData
                    width: 26; height: 32
                    Rectangle { anchors.centerIn: parent; width: 22; height: 22; radius: 11; color: "transparent"; border.width: 2; border.color: v.color === parent.modelData ? Theme.accent : "transparent" }
                    Rectangle { anchors.centerIn: parent; width: 15; height: 15; radius: 7.5; color: parent.modelData; border.width: 1; border.color: Qt.rgba(0.5, 0.5, 0.5, 0.5) }
                    MouseArea { anchors.fill: parent; onClicked: v.setColor(parent.modelData) }
                }
            }
        }
        Capsule {
            opacity: tb.cropping ? 0 : 1; enabled: !tb.cropping
            Repeater {
                model: 3
                Item {
                    required property int index
                    width: 30; height: 32
                    Rectangle { anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: v.size === parent.index ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22) : "transparent" }
                    Rectangle { anchors.centerIn: parent; width: 5 + 4 * parent.index; height: width; radius: width / 2; color: v.size === parent.index ? Theme.accent : Theme.fg }
                    MouseArea { anchors.fill: parent; onClicked: v.setSize(parent.index) }
                }
            }
        }
        Capsule {
            opacity: tb.cropping ? 0 : 1; enabled: !tb.cropping
            IconBtn { icon: "uturn"; iconSize: 15; active: v.hist.length > 0; onClicked: v.undo() }
            IconBtn { icon: "uturn"; iconSize: 15; active: v.fut.length > 0; onClicked: v.redo(); transform: Scale { origin.x: 16; xScale: -1 } }
        }
    }
    Row {
        visible: tb.cropping
        x: tb.x + colors.x; y: tb.y; height: tb.height
        spacing: 8
        MacBtn { anchors.verticalCenter: parent.verticalCenter; text: Tr.t("Cancel"); onClicked: v.setTool("pen") }
        MacBtn { anchors.verticalCenter: parent.verticalCenter; text: Tr.t("Crop"); tintOn: true; onClicked: v.applyCrop() }
    }
}
