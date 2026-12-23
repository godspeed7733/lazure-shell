pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: tw

    property int state0: 0
    property real targetTime: 0
    property real remainingMs: 0
    property real totalMs: 0

    Timer {
        interval: 100; repeat: true
        running: tw.state0 === 1
        onTriggered: {
            tw.remainingMs = Math.max(0, tw.targetTime - Date.now())
            if (tw.remainingMs === 0) {
                tw.state0 = 3
                Theme.sound("pop")
                Quickshell.execDetached(["notify-send", "-a", "Timer", "-i", "alarm-symbolic",
                                         Tr.t("Timer"), Tr.t("Time’s up!")])
                tw.save()
            }
        }
    }

    function start(minutes) {
        totalMs = minutes * 60000
        remainingMs = totalMs
        targetTime = Date.now() + totalMs
        state0 = 1
        save()
    }
    function pause() { remainingMs = Math.max(0, targetTime - Date.now()); state0 = 2; save() }
    function resume() { targetTime = Date.now() + remainingMs; state0 = 1; save() }
    function cancel() { state0 = 0; remainingMs = 0; totalMs = 0; save() }

    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/widget-timer"
        printErrors: false
        onLoaded: {
            let o = null
            try { o = JSON.parse(store.text()) } catch (e) { return }
            if (!o || !o.state) return
            tw.totalMs = o.total || 0
            if (o.state === 1) {
                const left = (o.target || 0) - Date.now()
                if (left > 0) { tw.targetTime = o.target; tw.remainingMs = left; tw.state0 = 1 }
                else { tw.remainingMs = 0; tw.state0 = 3 }
            } else if (o.state === 2) {
                tw.remainingMs = o.left || 0
                tw.state0 = tw.remainingMs > 0 ? 2 : 0
            }
        }
    }
    function save() {
        store.setText(JSON.stringify({ state: state0, target: targetTime,
                                       left: remainingMs, total: totalMs }))
    }
}
