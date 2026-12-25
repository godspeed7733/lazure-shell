import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: ar
    readonly property list<ArrangeWin> wins: [ArrangeWin {}, ArrangeWin {}, ArrangeWin {}, ArrangeWin {}]
    property int turn: 0
    function pick(a) {
        const n = s => String(s).replace(/^0x/, "")
        for (const w of wins) if (w.running && n(w.addr) === n(a)) return w
        for (let i = 0; i < wins.length; i++) {
            turn = (turn + 1) % wins.length
            if (!wins[turn].running) break
        }
        return wins[turn]
    }
    IpcHandler {
        target: "arrange"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function morph(a: string, x0: string, y0: string, w0: string, h0: string,
                       x: string, y: string, w: string, h: string, rad: string): void {
            LocalIpc.run(["tilemenu", "hide"])
            ar.pick(a).morph(a, +x0, +y0, +w0, +h0, +x, +y, +w, +h, +rad || 0)
        }
        function morphs(list: string): void {
            for (const l of list.split(";")) {
                const f = l.trim().split(" ")
                if (f.length === 10) morph(...f)
            }
        }
    }
}
