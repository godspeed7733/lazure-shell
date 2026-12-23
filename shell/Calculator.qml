import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: calc
    property bool shown: false
    property bool sci: false
    property bool deg: true
    property bool menuOpen: false
    property string expr: ""
    property string prev: ""
    property bool done: false
    property real mem: 0
    readonly property string modePath: Quickshell.env("HOME") + "/.local/state/lazure-settings/calc-mode"

    IpcHandler {
        target: "calculator"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { calc.shown = !calc.shown }
        function open(): void { calc.shown = true }
        function close(): void { calc.shown = false }
    }
    FileView {
        id: modeFile
        path: calc.modePath
        printErrors: false
        onLoaded: calc.sci = modeFile.text().trim() === "scientific"
    }
    Timer {
        id: resizeT
        interval: 150
        onTriggered: Quickshell.execDetached(["hyprctl", "dispatch", "resizewindowpixel",
                                              "exact " + (calc.sci ? 640 : 300) + " 470,title:^Calculator$"])
    }
    onSciChanged: resizeT.restart()
    function setSci(on) {
        sci = on; menuOpen = false
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s" "$2" > "$1"', "_", modePath, on ? "scientific" : "basic"])
    }

    readonly property var fnNames: ["asin", "acos", "atan", "sin", "cos", "tan", "ln", "log", "abs", "exp", "sqrt", "cbrt"]
    function tokenize(s) {
        const out = []
        let i = 0
        while (i < s.length) {
            const ch = s[i]
            if (ch === " ") { i++; continue }
            const m = s.slice(i).match(/^(\d+\.?\d*|\.\d+)(e[+\-−]?\d+)?/)
            if (m) { out.push({ t: "n", v: parseFloat(m[0].replace("−", "-")) }); i += m[0].length; continue }
            if ("+−-×÷^()!%".indexOf(ch) >= 0) { out.push({ t: "o", v: ch === "-" ? "−" : ch }); i++; continue }
            if (ch === "π") { out.push({ t: "n", v: Math.PI }); i++; continue }
            if (ch === "√") { out.push({ t: "f", v: "sqrt" }); i++; continue }
            if (ch === "∛") { out.push({ t: "f", v: "cbrt" }); i++; continue }
            let hit = ""
            for (const f of fnNames) if (s.startsWith(f, i)) { hit = f; break }
            if (hit !== "") { out.push({ t: "f", v: hit }); i += hit.length; continue }
            if (ch === "e") { out.push({ t: "n", v: Math.E }); i++; continue }
            return null
        }
        return out
    }
    function applyFn(f, a) {
        const r = deg ? Math.PI / 180 : 1
        const z = v => Math.abs(v) < 1e-14 ? 0 : v
        switch (f) {
        case "sqrt": return Math.sqrt(a)
        case "cbrt": return Math.cbrt(a)
        case "sin": return z(Math.sin(a * r))
        case "cos": return z(Math.cos(a * r))
        case "tan": return (deg && Math.abs(((a % 180) + 180) % 180 - 90) < 1e-12) ? NaN : z(Math.tan(a * r))
        case "asin": return Math.asin(a) / r
        case "acos": return Math.acos(a) / r
        case "atan": return Math.atan(a) / r
        case "ln": return Math.log(a)
        case "log": return Math.log10(a)
        case "abs": return Math.abs(a)
        case "exp": return Math.exp(a)
        }
        return NaN
    }
    function fact(n) {
        if (n < 0 || n > 170 || Math.floor(n) !== n) return NaN
        let r = 1
        for (let k = 2; k <= n; k++) r *= k
        return r
    }
    function evaluate(s) {
        const toks = tokenize(s)
        if (toks === null) throw new Error("tok")
        let i = 0
        const peek = () => i < toks.length ? toks[i] : null
        const isOp = (t, v) => t !== null && t.t === "o" && t.v === v
        const startsPrimary = t => t !== null && (t.t === "n" || t.t === "f" || isOp(t, "("))
        let expr, term, unary, power, postfix, primary
        expr = () => {
            let v = term()
            for (;;) {
                const t = peek()
                if (isOp(t, "+")) { i++; v += term() }
                else if (isOp(t, "−")) { i++; v -= term() }
                else return v
            }
        }
        term = () => {
            let v = unary()
            for (;;) {
                const t = peek()
                if (isOp(t, "×")) { i++; v *= unary() }
                else if (isOp(t, "÷")) { i++; const d = unary(); v = d === 0 ? NaN : v / d }
                else if (startsPrimary(t)) v *= power()
                else return v
            }
        }
        unary = () => {
            const t = peek()
            if (isOp(t, "−")) { i++; return -unary() }
            if (isOp(t, "+")) { i++; return unary() }
            return power()
        }
        power = () => {
            const b = postfix()
            if (isOp(peek(), "^")) { i++; return Math.pow(b, unary()) }
            return b
        }
        postfix = () => {
            let v = primary()
            for (;;) {
                const t = peek()
                if (isOp(t, "!")) { i++; v = fact(v) }
                else if (isOp(t, "%")) { i++; v = v / 100 }
                else return v
            }
        }
        primary = () => {
            const t = peek()
            if (t === null) throw new Error("end")
            if (t.t === "n") { i++; return t.v }
            if (t.t === "f") {
                i++
                if (!isOp(peek(), "(")) throw new Error("fn")
                i++
                const a = expr()
                if (isOp(peek(), ")")) i++
                return applyFn(t.v, a)
            }
            if (isOp(t, "(")) {
                i++
                const a = expr()
                if (isOp(peek(), ")")) i++
                return a
            }
            throw new Error("syntax")
        }
        const v = expr()
        if (i < toks.length) throw new Error("trail")
        return v
    }
    function tryEval(s) { try { return evaluate(s) } catch (e) { return NaN } }

    function fmt(n) {
        if (!isFinite(n)) return "Error"
        return String(Number(n.toPrecision(12))).replace("e+", "e").replace(/^-/, "−")
    }
    function group(s) {
        if (!/^−?\d+(\.\d*)?$/.test(s)) return s
        const neg = s.charAt(0) === "−"
        if (neg) s = s.slice(1)
        const i = s.indexOf(".")
        const ip = i >= 0 ? s.slice(0, i) : s
        return (neg ? "−" : "") + ip.replace(/\B(?=(\d{3})+(?!\d))/g, ",") + (i >= 0 ? s.slice(i) : "")
    }

    readonly property string live: {
        deg
        if (done || expr === "" || expr === "Error") return ""
        if (/^−?(\d+\.?\d*|\.\d+)$/.test(expr)) return ""
        const v = tryEval(expr)
        return isFinite(v) ? "= " + group(fmt(v)) : ""
    }

    function isBin(c) { return "+−×÷^".indexOf(c) >= 0 }
    function insert(text) {
        if (expr === "Error") { expr = ""; done = false }
        const opLike = "+−×÷^!%".indexOf(text[0]) >= 0
        if (done) {
            if (!opLike) expr = ""
            done = false
        }
        if (isBin(text) && expr === "") { if (text === "+" || text === "−") { expr = text === "−" ? "−" : ""; return } expr = "0" }
        if (isBin(text) && expr.length > 0 && isBin(expr[expr.length - 1])) {
            if (text === "−" && "×÷^".indexOf(expr[expr.length - 1]) >= 0) { expr += text; return }
            expr = expr.slice(0, -1) + text
            return
        }
        expr += text
    }
    function digit(d) { insert(d) }
    function dot() {
        if (expr === "Error" || done) { expr = ""; done = false }
        const seg = (expr.match(/[\d.]*$/) || [""])[0]
        if (seg.indexOf(".") >= 0) return
        expr += seg === "" ? "0." : "."
    }
    function equals() {
        if (expr === "" || expr === "Error") return
        const v = tryEval(expr)
        prev = expr
        expr = isFinite(v) ? fmt(v) : "Error"
        done = true
    }
    function clearAll() { expr = ""; prev = ""; done = false }
    function back() {
        if (done || expr === "Error") { clearAll(); return }
        const m = expr.match(/(asin|acos|atan|sin|cos|tan|ln|log|abs|exp|√|∛)\($/)
        expr = m ? expr.slice(0, -m[0].length) : expr.slice(0, -1)
    }
    function negate() {
        if (expr === "Error") return
        if (expr === "" ) { expr = "−"; return }
        if (/^−?(\d+\.?\d*|\.\d+)$/.test(expr)) expr = expr[0] === "−" ? expr.slice(1) : "−" + expr
        else if (/^−\(.*\)$/.test(expr)) expr = expr.slice(2, -1)
        else expr = "−(" + expr + ")"
        done = false
    }
    function wrapInv() {
        if (expr === "Error") expr = ""
        expr = "1÷(" + expr + (expr === "" ? "" : ")")
        done = false
    }
    function curValue() { const v = tryEval(expr); return isFinite(v) ? v : 0 }
    function memKey(k) {
        if (k === "mc") mem = 0
        else if (k === "m+") mem += curValue()
        else if (k === "m−") mem -= curValue()
        else if (k === "mr") insert(fmt(mem))
    }
    function act(k) {
        if (k === "AC") clearAll()
        else if (k === "bs") back()
        else if (k === "neg") negate()
        else if (k === ".") dot()
        else if (k === "=") equals()
        else if (k === "inv") wrapInv()
        else if (k === "deg") deg = !deg
        else if (k === "mc" || k === "m+" || k === "m−" || k === "mr") memKey(k)
        else insert(k)
    }

    component CBtn: Item {
        id: b
        property string label: ""
        property color tint: "transparent"
        property real tintOpacity: 0.0
        property color fg: Theme.fg
        property bool wide: false
        property real fontSize: 22
        signal clicked()
        Glass {
            anchors.fill: parent; radius: height / 2
            hovered: bm.containsMouse; pressed: bm.pressed
        }
        Rectangle {
            anchors.fill: parent; radius: height / 2
            color: b.tint
            opacity: b.tintOpacity
        }
        Text {
            x: b.wide ? 24 : 0
            width: b.wide ? implicitWidth : b.width
            height: b.height
            horizontalAlignment: b.wide ? Text.AlignLeft : Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: b.label
            color: b.fg
            font.family: Theme.font; font.pixelSize: b.fontSize; font.weight: Font.Medium
        }
        MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; onClicked: b.clicked() }
    }

    AppWin {
        id: win
        open: calc.shown
        title: "Calculator"
        implicitWidth: calc.sci ? 640 : 300
        implicitHeight: 470
        onCloseRequested: { calc.shown = false; calc.menuOpen = false }
        onOpened: resizeT.restart()

        Item {
            id: pad
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => {
                const t = e.text
                if (t >= "0" && t <= "9" && t.length === 1) calc.digit(t)
                else if (t === "." || t === ",") calc.dot()
                else if (t === "+" || t === "^" || t === "(" || t === ")" || t === "!" || t === "%") calc.insert(t)
                else if (t === "-") calc.insert("−")
                else if (t === "*" || t === "x" || t === "X") calc.insert("×")
                else if (t === "/") calc.insert("÷")
                else if (t === "p" || t === "P") calc.insert("π")
                else if (t === "e") calc.insert("e")
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || t === "=") calc.equals()
                else if (e.key === Qt.Key_Backspace) calc.back()
                else if (e.key === Qt.Key_Delete || t === "c" || t === "C") calc.clearAll()
                else if (e.key === Qt.Key_Escape) { if (calc.menuOpen) calc.menuOpen = false; else calc.shown = false }
                else return
                e.accepted = true
            }

            TrafficLights { x: 14; y: 12; z: 5; zoom: false; onClose: calc.shown = false }

            Text {
                x: 20; y: 30
                width: parent.width - 40 - 44; height: 22
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                text: calc.done ? calc.prev + " =" : calc.live
                color: Theme.fg2
                elide: Text.ElideLeft
                font.family: Theme.font; font.pixelSize: Theme.tTitle3
            }
            Text {
                x: 20; y: 52
                width: parent.width - 40; height: 72
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                text: calc.expr === "" ? "0" : (calc.done ? calc.group(calc.expr) : calc.expr)
                color: Theme.fg
                font.family: Theme.font; font.pixelSize: 56; font.letterSpacing: Theme.tracking(56); font.weight: Font.Light
                fontSizeMode: Text.HorizontalFit; minimumPixelSize: 22
            }

            Rectangle {
                x: parent.width - 20 - 30; y: 10
                width: 30; height: 30; radius: 15
                color: modeMa.containsMouse || calc.menuOpen ? Theme.hover : Theme.off
                Icon { anchors.centerIn: parent; name: "calc"; size: 14; color: Theme.fg }
                MouseArea { id: modeMa; anchors.fill: parent; hoverEnabled: true; onClicked: calc.menuOpen = !calc.menuOpen }
            }

            readonly property real gap: 8
            readonly property int ncols: calc.sci ? 9 : 4
            readonly property real bw: (width - 40 - (ncols - 1) * gap) / ncols
            readonly property real bh: Math.min(bw, (height - 140 - 4 * gap) / 5)
            readonly property int rightOff: calc.sci ? 5 : 0

            Repeater {
                model: [
                    { l: "(", k: "(", c: 0, r: 0, f: true }, { l: ")", k: ")", c: 1, r: 0, f: true },
                    { l: "mc", k: "mc", c: 2, r: 0, f: true }, { l: "m+", k: "m+", c: 3, r: 0, f: true }, { l: "m−", k: "m−", c: 4, r: 0, f: true },
                    { l: "mr", k: "mr", c: 0, r: 1, f: true }, { l: "⌫", k: "bs", c: 1, r: 1, f: true },
                    { l: "1/x", k: "inv", c: 2, r: 1, f: true }, { l: "x!", k: "!", c: 3, r: 1, f: true }, { l: "|x|", k: "abs(", c: 4, r: 1, f: true },
                    { l: "x²", k: "^2", c: 0, r: 2, f: true }, { l: "x³", k: "^3", c: 1, r: 2, f: true }, { l: "xʸ", k: "^", c: 2, r: 2, f: true },
                    { l: "eˣ", k: "e^(", c: 3, r: 2, f: true }, { l: "10ˣ", k: "10^(", c: 4, r: 2, f: true },
                    { l: "√x", k: "√(", c: 0, r: 3, f: true }, { l: "∛x", k: "∛(", c: 1, r: 3, f: true },
                    { l: "ln", k: "ln(", c: 2, r: 3, f: true }, { l: "log", k: "log(", c: 3, r: 3, f: true }, { l: "e", k: "e", c: 4, r: 3, f: true },
                    { l: "sin", k: "sin(", c: 0, r: 4, f: true }, { l: "cos", k: "cos(", c: 1, r: 4, f: true }, { l: "tan", k: "tan(", c: 2, r: 4, f: true },
                    { l: "π", k: "π", c: 3, r: 4, f: true }, { l: "deg", k: "deg", c: 4, r: 4, f: true },
                    { l: "AC", k: "AC", c: 0, r: 0, g: true }, { l: "±", k: "neg", c: 1, r: 0, g: true },
                    { l: "%", k: "%", c: 2, r: 0, g: true }, { l: "÷", k: "÷", c: 3, r: 0, o: true },
                    { l: "7", k: "7", c: 0, r: 1 }, { l: "8", k: "8", c: 1, r: 1 }, { l: "9", k: "9", c: 2, r: 1 }, { l: "×", k: "×", c: 3, r: 1, o: true },
                    { l: "4", k: "4", c: 0, r: 2 }, { l: "5", k: "5", c: 1, r: 2 }, { l: "6", k: "6", c: 2, r: 2 }, { l: "−", k: "−", c: 3, r: 2, o: true },
                    { l: "1", k: "1", c: 0, r: 3 }, { l: "2", k: "2", c: 1, r: 3 }, { l: "3", k: "3", c: 2, r: 3 }, { l: "+", k: "+", c: 3, r: 3, o: true },
                    { l: "0", k: "0", c: 0, r: 4, w: true }, { l: ".", k: ".", c: 2, r: 4 }, { l: "=", k: "=", c: 3, r: 4, o: true }
                ]
                delegate: CBtn {
                    required property var modelData
                    readonly property bool fn: modelData.f === true
                    visible: !fn || calc.sci
                    x: 20 + (modelData.c + (fn ? 0 : pad.rightOff)) * (pad.bw + pad.gap)
                    y: 130 + modelData.r * (pad.bh + pad.gap)
                    width: modelData.w ? pad.bw * 2 + pad.gap : pad.bw
                    height: pad.bh
                    wide: modelData.w === true
                    label: modelData.k === "deg" ? (calc.deg ? "Deg" : "Rad") : modelData.l
                    fontSize: fn ? 16 : 22
                    tint: modelData.o ? Theme.orange : (modelData.g ? "#8e8e93" : "transparent")
                    tintOpacity: modelData.o ? 0.9 : (modelData.g ? 0.35 : 0)
                    fg: modelData.o ? "white" : Theme.fg
                    onClicked: calc.act(modelData.k)
                }
            }

            Rectangle {
                id: menu
                visible: calc.menuOpen
                x: parent.width - width - 20; y: 46
                width: 170; height: 2 * 36 + 12; radius: 14
                color: Theme.dark ? Qt.rgba(0.2, 0.2, 0.22, 0.97) : Qt.rgba(0.97, 0.97, 0.98, 0.98)
                border.width: 1; border.color: Theme.stroke
                z: 100
                Repeater {
                    model: [{ t: "Basic", s: false }, { t: "Scientific", s: true }]
                    delegate: Rectangle {
                        required property var modelData
                        x: 6; y: 6 + (modelData.s ? 36 : 0)
                        width: parent.width - 12; height: 34; radius: 9
                        color: mma.containsMouse ? Theme.accent : "transparent"
                        Icon {
                            x: 10; anchors.verticalCenter: parent.verticalCenter
                            name: "check"; size: 12
                            visible: calc.sci === modelData.s
                            color: mma.containsMouse ? "white" : Theme.fg
                        }
                        Text {
                            x: 32; anchors.verticalCenter: parent.verticalCenter
                            text: modelData.t
                            color: mma.containsMouse ? "white" : Theme.fg
                            font.family: Theme.font; font.pixelSize: 14
                        }
                        MouseArea { id: mma; anchors.fill: parent; hoverEnabled: true; onClicked: calc.setSci(modelData.s) }
                    }
                }
            }
        }
    }
}
