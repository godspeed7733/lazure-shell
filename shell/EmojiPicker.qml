import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "emojidb.js" as Db

Scope {
    id: ep
    property bool shown: false
    property string query: ""
    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/lazure-settings"

    readonly property var cats: [
        { k: "recent",   icon: "recent", t: "Frequently Used" },
        { k: "smileys",  icon: "smiley", t: "Smileys & People" },
        { k: "animals",  icon: "paw",    t: "Animals & Nature" },
        { k: "food",     icon: "food",   t: "Food & Drink" },
        { k: "activity", icon: "ball",   t: "Activities" },
        { k: "travel",   icon: "car",    t: "Travel & Places" },
        { k: "objects",  icon: "bulb",   t: "Objects" },
        { k: "symbols",  icon: "heart",  t: "Symbols" },
        { k: "flags",    icon: "flag",   t: "Flags" }
    ]

    IpcHandler {
        target: "emoji"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { ep.shown = !ep.shown }
        function open(): void { ep.shown = true }
        function close(): void { ep.shown = false }
        function insert(ch: string): void { if (ch !== "") ep.pick(ch) }
        function search(q: string): void { ep.shown = true; searchIn.text = q }
    }

    onShownChanged: {
        query = ""
        toneFor = ""
        if (shown) {
            searchIn.text = ""
            cat = recents.length > 0 ? "recent" : "smileys"
            focusT.restart()
            grid.positionViewAtBeginning()
        }
    }
    Timer { id: focusT; interval: 60; onTriggered: if (ep.shown) searchIn.forceActiveFocus() }

    property var recents: []
    FileView {
        id: recF
        path: ep.stateDir + "/emoji-recents"
        watchChanges: true
        printErrors: false
        onFileChanged: recF.reload()
        onLoaded: ep.recents = recF.text().split("\n").filter(s => s !== "")
    }
    function remember(ch) {
        let r = recents.filter(x => x !== ch)
        r.unshift(ch)
        if (r.length > 24) r = r.slice(0, 24)
        recents = r
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s" "$2" > "$1"',
                                 "_", recF.path, r.join("\n")])
    }

    property int tone: 0
    FileView {
        id: toneF
        path: ep.stateDir + "/emoji-tone"
        watchChanges: true
        printErrors: false
        onFileChanged: toneF.reload()
        onLoaded: ep.tone = Math.max(0, Math.min(5, parseInt(toneF.text().trim()) || 0))
    }
    function setTone(i) {
        tone = i
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s" "$2" > "$1"',
                                 "_", toneF.path, String(i)])
    }
    function shade(ch) {
        if (tone === 0) return ch
        const v = Db.tones[ch]
        return (v && v.length >= tone) ? v[tone - 1] : ch
    }

    function pick(ch) {
        remember(ch)
        ep.shown = false
        Quickshell.execDetached(["sh", "-c",
            'printf %s "$1" | wl-copy; sleep 0.15; command -v wtype >/dev/null && wtype "$1"', "_", ch])
    }

    property var catStart: ({})
    readonly property var all: {
        const out = []
        const st = {}
        st["recent"] = 0
        for (const c of recents) out.push([c, ""])
        for (const g of Db.groups) {
            st[g.k] = out.length
            for (const e of g.e) out.push(e)
        }
        catStart = st
        return out
    }
    readonly property var items: {
        const q = query.trim().toLowerCase()
        if (q === "") return all
        const out = []
        for (const g of Db.groups)
            for (const e of g.e)
                if (e[1].indexOf(q) >= 0) { out.push(e); if (out.length >= 300) return out }
        return out
    }
    property string cat: "recent"
    function syncCat() {
        if (query !== "") return
        const i = grid.indexAt(grid.cellWidth / 2, grid.contentY + 4)
        if (i < 0) return
        let k = "recent"
        for (const c of cats) if (catStart[c.k] !== undefined && i >= catStart[c.k]) k = c.k
        cat = k
    }

    property string toneFor: ""
    property real toneX: 0
    property real toneY: 0

    PanelWindow {
        id: win
        visible: ep.shown || card.opacity > 0.01
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-center"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: ep.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Backdrop {
            id: backdrop
            active: !Theme.refractWin
            screenW: win.screen ? win.screen.width : 1920
            screenH: win.screen ? win.screen.height : 1080
        }
        WindowBackdrop {
            id: wbd
            active: win.visible
            screenW: win.screen ? win.screen.width : 1920; screenH: win.screen ? win.screen.height : 1080
            screenX: win.screen ? win.screen.x : 0; screenY: win.screen ? win.screen.y : 0
        }

        MouseArea {
            anchors.fill: parent
            onPressed: { ep.toneFor = ""; ep.shown = false }
        }

        readonly property real pw: 360
        readonly property real ph: 500

        Glass {
            id: card
            width: win.pw; height: win.ph
            x: Math.round((parent.width - width) / 2)
            y: Math.round((parent.height - height) / 2) - 30
            radius: 24
            veil: Math.max(Theme.glassVeil, 0.60)
            lensSource: Theme.refractWin ? wbd : backdrop
            lensX: x; lensY: y
            opacity: ep.shown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 140 } }
            transform: Scale {
                origin.x: card.width / 2; origin.y: card.height / 2
                xScale: ep.shown ? 1 : 0.96; yScale: xScale
                Behavior on xScale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            }

            MouseArea { anchors.fill: parent; onPressed: ep.toneFor = "" }

            Rectangle {
                x: 14; y: 14; width: 24; height: 24; radius: 12
                color: Qt.rgba(1, 1, 1, closeMa.containsMouse ? 0.26 : 0.15)
                Behavior on color { ColorAnimation { duration: 100 } }
                Icon { anchors.centerIn: parent; name: "close"; size: 11; color: Theme.glassFg; reactive: false }
                MouseArea {
                    id: closeMa; anchors.fill: parent; hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ep.shown = false
                }
            }

            Rectangle {
                id: toneBtn
                x: parent.width - 38; y: 14; width: 24; height: 24; radius: 12
                color: Qt.rgba(1, 1, 1, toneMenu.visible ? 0.26 : (toneBtnMa.containsMouse ? 0.20 : 0.10))
                Behavior on color { ColorAnimation { duration: 100 } }
                Text {
                    anchors.centerIn: parent
                    text: ep.shade("✋")
                    font.pixelSize: 14
                }
                MouseArea {
                    id: toneBtnMa; anchors.fill: parent; hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: toneMenu.visible = !toneMenu.visible
                }
            }
            Rectangle {
                id: toneMenu
                visible: false
                x: parent.width - 14 - width; y: 42
                width: 6 * 30 + 8; height: 34; radius: 12
                color: Theme.glassDark ? Qt.rgba(0.13, 0.13, 0.15, 0.96) : Qt.rgba(1, 1, 1, 0.96)
                border.width: 1; border.color: Theme.stroke
                Row {
                    anchors.centerIn: parent
                    Repeater {
                        model: 6
                        delegate: Item {
                            required property int index
                            width: 30; height: 28
                            Rectangle {
                                anchors.centerIn: parent; width: 26; height: 26; radius: 13
                                color: ep.tone === parent.index ? Qt.rgba(1, 1, 1, 0.22)
                                     : (tbm.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent")
                            }
                            Text {
                                anchors.centerIn: parent
                                text: parent.index === 0 ? "✋" : (Db.tones["✋"] ? Db.tones["✋"][parent.index - 1] : "✋")
                                font.pixelSize: 16
                            }
                            MouseArea {
                                id: tbm; anchors.fill: parent; hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { ep.setTone(parent.index); toneMenu.visible = false }
                            }
                        }
                    }
                }
            }

            Rectangle {
                x: 14; y: 48
                width: parent.width - 28; height: 36; radius: 12
                color: Qt.rgba(1, 1, 1, searchIn.activeFocus ? 0.17 : 0.11)
                Behavior on color { ColorAnimation { duration: 120 } }
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, searchIn.activeFocus ? 0.28 : 0.16)
                Icon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 14
                       color: Theme.glassFg2; reactive: false }
                TextInput {
                    id: searchIn
                    x: 36; width: parent.width - 48
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.glassFg
                    font.family: Theme.font; font.pixelSize: Theme.tTitle3
                    selectByMouse: true
                    selectionColor: Theme.accent
                    onTextChanged: { ep.query = text; grid.positionViewAtBeginning() }
                    Keys.onEscapePressed: { if (text !== "") text = ""; else ep.shown = false }
                    Keys.onReturnPressed: if (ep.items.length > 0) ep.pick(ep.shade(ep.items[0][0]))
                    Text {
                        anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                        visible: searchIn.text === ""
                        text: Tr.t("Search"); color: Theme.glassFg2
                        font.family: Theme.font; font.pixelSize: Theme.tTitle3
                    }
                }
            }

            Rectangle { x: 0; y: 96; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.12) }
            GridView {
                id: grid
                x: 10; y: 100
                width: parent.width - 20
                height: parent.height - 100 - 56
                clip: true
                cellWidth: Math.floor(width / 6)
                cellHeight: Math.round(cellWidth * 0.92)
                model: ep.items
                boundsBehavior: Flickable.StopAtBounds
                cacheBuffer: 600
                onContentYChanged: ep.syncCat()

                delegate: Item {
                    id: cell
                    required property var modelData
                    readonly property string ch: ep.shade(modelData[0])
                    readonly property bool hasTones: Db.tones[modelData[0]] !== undefined
                    width: grid.cellWidth; height: grid.cellHeight

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width - 6; height: parent.height - 4
                        radius: 10
                        color: Qt.rgba(1, 1, 1, cma.containsMouse ? 0.16 : 0)
                        Behavior on color { ColorAnimation { duration: 90 } }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: cell.ch
                        font.pixelSize: Math.round(grid.cellWidth * 0.62)
                    }
                    MouseArea {
                        id: cma
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: m => {
                            if (m.button === Qt.RightButton && cell.hasTones) {
                                const p = mapToItem(card, 0, 0)
                                ep.toneX = Math.max(8, Math.min(card.width - 8 - 5 * 34, p.x - 2 * 34))
                                ep.toneY = Math.max(100, p.y - 40)
                                ep.toneFor = cell.modelData[0]
                            } else {
                                ep.pick(cell.ch)
                            }
                        }
                    }
                }
            }
            Text {
                visible: ep.items.length === 0
                anchors.horizontalCenter: parent.horizontalCenter
                y: 180
                text: Tr.t("No Results"); color: Theme.glassFg2
                font.family: Theme.font; font.pixelSize: Theme.tBody
            }

            Rectangle {
                x: 0; y: parent.height - 56; width: parent.width; height: 1
                color: Qt.rgba(1, 1, 1, 0.12)
            }
            Row {
                id: catRow
                x: 10; y: parent.height - 50
                width: parent.width - 20
                height: 40
                Repeater {
                    model: ep.cats
                    delegate: Item {
                        required property var modelData
                        readonly property bool sel: ep.query === "" && ep.cat === modelData.k
                        width: catRow.width / ep.cats.length; height: catRow.height
                        Rectangle {
                            anchors.centerIn: parent
                            width: 30; height: 30; radius: 15
                            color: parent.sel ? Qt.rgba(1, 1, 1, 0.22)
                                 : (kma.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent")
                            Behavior on color { ColorAnimation { duration: 100 } }
                        }
                        Icon {
                            anchors.centerIn: parent
                            name: parent.modelData.icon; size: 16
                            color: parent.sel ? Theme.glassFg : Theme.glassFg2
                            reactive: false
                        }
                        MouseArea {
                            id: kma
                            anchors.fill: parent; hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                searchIn.text = ""
                                ep.toneFor = ""
                                const i = ep.catStart[parent.modelData.k]
                                if (i !== undefined) grid.positionViewAtIndex(i, GridView.Beginning)
                                ep.cat = parent.modelData.k
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: ep.toneFor !== ""
                x: ep.toneX; y: ep.toneY
                width: 5 * 34 + 8; height: 38; radius: 12
                color: Theme.glassDark ? Qt.rgba(0.13, 0.13, 0.15, 0.96) : Qt.rgba(1, 1, 1, 0.96)
                border.width: 1; border.color: Theme.stroke
                Row {
                    anchors.centerIn: parent
                    Repeater {
                        model: ep.toneFor !== "" && Db.tones[ep.toneFor] ? Db.tones[ep.toneFor] : []
                        delegate: Item {
                            required property string modelData
                            width: 34; height: 30
                            Rectangle {
                                anchors.centerIn: parent; width: 28; height: 28; radius: 8
                                color: Qt.rgba(1, 1, 1, tma.containsMouse ? 0.18 : 0)
                            }
                            Text { anchors.centerIn: parent; text: parent.modelData; font.pixelSize: 19 }
                            MouseArea {
                                id: tma
                                anchors.fill: parent; hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { ep.toneFor = ""; ep.pick(parent.modelData) }
                            }
                        }
                    }
                }
            }
        }

        Keys.onEscapePressed: ep.shown = false
    }
}
