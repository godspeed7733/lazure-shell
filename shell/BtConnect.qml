pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: bc
    property string addr: ""
    property string failed: ""
    property bool slow: false
    property string next: ""
    signal done(string mac, bool ok)

    function connect(d) {
        if (/^audio/.test(d.icon || "") || /airpods|beats/i.test(d.deviceName || d.name || "")) start(d.address)
        else { failed = ""; d.connect(); other = d; otherT.restart() }
    }
    property var other: null
    Timer { id: otherT; interval: 15000; onTriggered: { if (bc.other && !bc.other.connected) bc.failed = bc.other.address; bc.other = null } }
    function start(mac) {
        failed = ""
        if (addr === mac) return
        if (p.running) { next = mac; p.running = false; return }
        addr = mac
        slow = false
        p.command = ["lazure-audio-reclaim", "now", mac, "quiet"]
        p.running = true
        slowT.restart()
    }

    Timer { id: slowT; interval: 7000; onTriggered: bc.slow = bc.addr !== "" }
    Process {
        id: p
        onExited: code => {
            const mac = bc.addr, n = bc.next
            slowT.stop()
            bc.addr = ""; bc.next = ""; bc.slow = false
            if (n !== "") { bc.start(n); return }
            if (code === 1) bc.failed = mac
            bc.done(mac, code === 0)
        }
    }
}
