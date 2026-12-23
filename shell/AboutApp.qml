import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: aa
    property bool shown: false
    property string appId: ""
    property string appName: ""
    property var entry: null

    IpcHandler {
        target: "aboutapp"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function show(id: string, name: string): void {
            aa.appId = id
            aa.appName = name
            aa.entry = DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(id) || null
            aa.shown = true
        }
        function close(): void { aa.shown = false }
    }

    readonly property string dispName: appName !== "" ? appName : (entry ? entry.name : appId)
    readonly property string comment: entry && entry.comment ? entry.comment : (entry && entry.genericName ? entry.genericName : "")
    readonly property string execLine: entry && entry.execString ? entry.execString : ""
    property string version: ""

    onShownChanged: {
        version = ""
        if (shown && aa.execLine !== "") verProc.running = true
    }
    Process {
        id: verProc
        command: ["sh", "-c",
            'b=$(printf "%s" "$1" | awk "{print \\$1}"); b=${b##*/}; ' +
            'command -v "$b" >/dev/null 2>&1 || exit 0; ' +
            'timeout 2 "$b" --version 2>/dev/null | head -n1 | grep -oE "[0-9]+(\\.[0-9]+)+" | head -n1',
            "_", aa.execLine]
        stdout: StdioCollector { onStreamFinished: aa.version = text.trim() }
    }

    AppWin {
        id: win
        open: aa.shown
        title: aa.dispName
        implicitWidth: 340
        implicitHeight: col.implicitHeight + 76
        onCloseRequested: aa.shown = false

        TrafficLights { x: 16; y: 14; minimize: false; zoom: false; onClose: aa.shown = false }

        Column {
            id: col
            y: 44
            width: parent.width
            spacing: 0

            Item {
                width: parent.width; height: 132
                Image {
                    anchors.centerIn: parent
                    width: 104; height: 104
                    sourceSize: Qt.size(208, 208)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    source: Theme.appIcon(aa.entry && aa.entry.icon ? aa.entry.icon : aa.appId)
                }
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: aa.dispName
                color: Theme.fg
                font.family: Theme.font; font.pixelSize: Theme.tTitle2
                font.weight: Font.DemiBold; font.letterSpacing: Theme.tracking(Theme.tTitle2)
            }
            Item { width: 1; height: 4 }
            Text {
                visible: aa.version !== ""
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: Tr.t("Version") + " " + aa.version
                color: Theme.fg2
                font.family: Theme.font; font.pixelSize: Theme.tSubhead
            }
            Item { width: 1; height: 10 }
            Text {
                visible: aa.comment !== ""
                x: 28; width: parent.width - 56
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: aa.comment
                color: Theme.fg2
                font.family: Theme.font; font.pixelSize: Theme.tCallout
            }
            Item { width: 1; height: 18 }
        }
    }
}
