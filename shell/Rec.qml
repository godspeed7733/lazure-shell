pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: rec
    property bool on: false
    property bool own: false
    property double since: 0
    Process {
        id: poll
        command: ["sh", "-c", "p=$(pgrep -xo 'wf-recorder|wl-screenrec|gpu-screen-reco') && ps -o etimes=,comm= -p \"$p\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = /^\s*(\d+)\s+(\S+)/.exec(text)
                if (m && !rec.on) { rec.since = Date.now() - 1000 * m[1]; rec.own = m[2] === "wf-recorder" }
                rec.on = m !== null
            }
        }
    }
    Timer { interval: 2000; repeat: true; running: true; triggeredOnStart: true; onTriggered: if (!poll.running) poll.running = true }
}
