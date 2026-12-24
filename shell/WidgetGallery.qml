import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: gw
    required property var wg
    readonly property real pw: Math.min(wg.sw - (wg.editNc ? 2 * (wg.ncW + 50) : 120), 900)
    readonly property real ph: Math.min(wg.sh - 140, 480)
    readonly property real ox: (wg.sw - pw) / 2
    readonly property real oy: wg.sh - ph - 14

    anchors { bottom: true }
    margins { bottom: 14 }
    implicitWidth: pw
    implicitHeight: ph
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "quickshell-center"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    property string cat: "all"
    property string query: ""
    readonly property var appIcon: ({ clock: "lazure-clock", weather: "lazure-weather", calendar: "lazure-calendar", reminders: "lazure-reminders",
                                      system: "lazure-activity", notes: "lazure-notes", player: "", timer: "lazure-clock", photos: "lazure-photos",
                                      world: "lazure-clock", upnext: "lazure-calendar", sun: "lazure-weather", network: "lazure-activity" })
    readonly property var order: ["calendar", "upnext", "clock", "world", "weather", "sun", "moon", "battery", "reminders", "screentime",
                                      "timer", "photos", "notes", "system", "network", "storage", "year", "player"]
    readonly property var shownIds: order.filter(k => {
        if (wg.defs[k] === undefined) return false
        if (cat !== "all" && k !== cat) return false
        const q = query.trim().toLowerCase()
        if (q === "") return true
        const d = wg.defs[k]
        return (Tr.t(d.name) + " " + d.name + " " + Tr.t(d.desc)).toLowerCase().indexOf(q) >= 0
    })
    readonly property var tiles: {
        const out = []
        for (const k of shownIds) {
            for (const v of wg.gSizes(k)) out.push({ id: k, s: v.s, w: v.fw, h: v.fh })
        }
        return out
    }
    readonly property real pscale: 0.66

    Glass {
        id: card
        anchors.fill: parent
        radius: 28
        property bool shown: false
        Timer { interval: 16; running: true; onTriggered: card.shown = true }
        readonly property bool on: shown && gw.wg.editing && !(gw.wg.galDrag !== null && !gw.wg.galDrag.inside)
        opacity: on ? 1 : 0
        transform: Translate { y: card.on ? 0 : 40; Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } } }
        Behavior on opacity { NumberAnimation { duration: 200 } }

        FocusScope {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: gw.wg.editing = false

            Item {
                id: side
                x: 0; y: 0; width: 210; height: parent.height - bottomBar.height
                Rectangle {
                    anchors.fill: parent; anchors.rightMargin: 0
                    color: Qt.rgba(0, 0, 0, 0.14)
                    radius: 28
                    Rectangle { anchors.right: parent.right; width: 28; height: parent.height; color: parent.color }
                }
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.glassOff }

                Rectangle {
                    id: search
                    x: 14; y: 16; width: parent.width - 28; height: 30; radius: 15
                    color: Qt.rgba(1, 1, 1, 0.12)
                    border.width: qIn.activeFocus ? 2.5 : 1
                    border.color: qIn.activeFocus ? Theme.accent : Theme.glassOff
                    Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 13; color: Theme.glassFg2; reactive: false }
                    Text {
                        x: 30; anchors.verticalCenter: parent.verticalCenter
                        visible: qIn.text === ""
                        text: Tr.t("Search Widgets"); color: Theme.glassFg2
                        font.family: Theme.font; font.pixelSize: Theme.tBody
                    }
                    TextInput {
                        id: qIn
                        x: 30; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter
                        color: Theme.glassFg; selectionColor: Theme.highlight
                        font.family: Theme.font; font.pixelSize: Theme.tBody
                        clip: true
                        onTextChanged: { gw.query = text; if (text !== "") gw.cat = "all" }
                    }
                }

                Flickable {
                    x: 10; y: search.y + search.height + 10
                    width: parent.width - 20; height: parent.height - y
                    contentHeight: catCol.height + 12
                    clip: true
                    boundsBehavior: Theme.bounce
                    Column {
                    id: catCol
                    width: parent.width
                    spacing: 2
                    Repeater {
                        model: ["all"].concat(gw.order.filter(k => gw.wg.defs[k] !== undefined))
                        delegate: Rectangle {
                            id: crow
                            required property string modelData
                            readonly property bool sel: gw.cat === modelData
                            width: parent.width; height: 34; radius: 9
                            color: sel ? Qt.rgba(1, 1, 1, 0.16) : (cma.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent")
                            Item {
                                x: 8; anchors.verticalCenter: parent.verticalCenter
                                width: 22; height: 22
                                Image {
                                    anchors.fill: parent
                                    visible: crow.modelData !== "all" && !!gw.appIcon[crow.modelData]
                                    source: visible ? Theme.appIcon(gw.appIcon[crow.modelData]) : ""
                                    sourceSize: Qt.size(44, 44)
                                }
                                Rectangle {
                                    anchors.fill: parent; radius: 6
                                    visible: crow.modelData === "all" || !gw.appIcon[crow.modelData]
                                    color: crow.modelData === "all" ? "transparent" : gw.wg.defs[crow.modelData].color
                                    border.width: crow.modelData === "all" ? 1.5 : 0; border.color: Theme.glassFg2
                                    Icon {
                                        anchors.centerIn: parent
                                        name: crow.modelData === "all" ? "tiling" : gw.wg.defs[crow.modelData].icon
                                        size: 12; color: crow.modelData === "all" ? Theme.glassFg2 : "white"; reactive: false
                                    }
                                }
                            }
                            Text {
                                x: 40; anchors.verticalCenter: parent.verticalCenter
                                text: crow.modelData === "all" ? Tr.t("All Widgets") : Tr.t(gw.wg.defs[crow.modelData].name)
                                color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody
                                font.weight: crow.sel ? Font.DemiBold : Font.Normal
                            }
                            MouseArea { id: cma; anchors.fill: parent; hoverEnabled: true; onClicked: { gw.cat = crow.modelData; qIn.text = "" } }
                        }
                    }
                    }
                }
            }

            Flickable {
                id: pane
                x: side.width; y: 0
                width: parent.width - side.width; height: parent.height - bottomBar.height
                contentHeight: rcol.height + 24
                clip: true
                boundsBehavior: Theme.bounce

                Rectangle {
                    x: 12; y: 12; width: 22; height: 22; radius: 11; z: 2
                    color: xma.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.12)
                    Icon { anchors.centerIn: parent; name: "close"; size: 12; reactive: false; color: Theme.glassFg2 }
                    MouseArea { id: xma; anchors.fill: parent; hoverEnabled: true; onClicked: gw.wg.editing = false }
                }

                Column {
                    id: rcol
                    x: 20; y: 16
                    width: pane.width - 40
                    spacing: 14

                    Rectangle {
                        visible: gw.cat === "all" && gw.query === ""
                        width: parent.width; height: 150; radius: 14
                        color: Qt.rgba(1, 1, 1, 0.08)
                        Column {
                            x: 24; anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - illus.width - 70
                            spacing: 6
                            Text { text: Tr.t("Widgets on Desktop"); color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold }
                            Text {
                                width: parent.width; wrapMode: Text.WordWrap
                                text: Tr.t("Place widgets directly on the desktop by dragging them from the widget gallery. Drag the handle on a widget's corner to resize it.")
                                color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                            }
                        }
                        Rectangle {
                            id: illus
                            anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter
                            width: 230; height: 122; radius: 8
                            gradient: Gradient {
                                GradientStop { position: 0; color: "#7f8ff2" }
                                GradientStop { position: 1; color: "#b66bd6" }
                            }
                            clip: true
                            Row {
                                x: parent.width - 168; y: 4; spacing: 4
                                Repeater { model: 5; delegate: Rectangle { width: 4; height: 2; radius: 1; color: Qt.rgba(1, 1, 1, 0.7) } }
                            }
                            Grid {
                                x: 8; y: 14; columns: 3; spacing: 5
                                Repeater {
                                    model: 3
                                    delegate: Rectangle {
                                        required property int index
                                        width: 34; height: 34; radius: 7
                                        color: Qt.rgba(1, 1, 1, index === 2 ? 0.75 : 0.45)
                                        border.width: index === 2 ? 1.5 : 0; border.color: "white"
                                    }
                                }
                            }
                            Rectangle { x: 8; y: 53; width: 73; height: 34; radius: 7; color: Qt.rgba(1, 1, 1, 0.45) }
                            Text { x: 95; y: 36; text: "➚"; color: "#1d1d1f"; font.pixelSize: Theme.tCaption; rotation: -30 }
                        }
                    }

                    Text {
                        text: gw.query !== "" ? Tr.t("Results") : gw.cat === "all" ? Tr.t("Suggestions") : Tr.t(gw.wg.defs[gw.cat].name)
                        color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
                    }
                    Text {
                        visible: gw.cat !== "all" && gw.wg.defs[gw.cat] !== undefined
                        width: parent.width; wrapMode: Text.WordWrap
                        text: gw.cat !== "all" && gw.wg.defs[gw.cat] ? Tr.t(gw.wg.defs[gw.cat].desc) : ""
                        color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                    }
                    Text {
                        visible: gw.tiles.length === 0
                        text: Tr.t("No Results"); color: Theme.glassFg2
                        font.family: Theme.font; font.pixelSize: Theme.tBody
                    }

                    Flow {
                        id: flow
                        width: parent.width
                        spacing: 12
                        Repeater {
                            model: gw.tiles
                            delegate: Item {
                                id: tile
                                required property var modelData
                                readonly property bool added: gw.wg.gHas(modelData.id)
                                readonly property bool cur: added && gw.wg.gIdx(modelData.id) === modelData.s
                                width: modelData.w * gw.pscale
                                height: modelData.h * gw.pscale
                                opacity: tma.drag ? 0.4 : 1

                                WidgetPreview {
                                    id: prev
                                    readonly property real vy: rcol.y + flow.y + tile.y - pane.contentY
                                    width: tile.width; height: tile.height
                                    kind: tile.modelData.id
                                    pw: tile.modelData.w; ph: tile.modelData.h
                                    wg: gw.wg
                                    visible: vy < pane.height && vy + height > 0
                                    lensSource: gbd
                                    lensX: gw.ox + pane.x + rcol.x + tile.x
                                    lensY: gw.oy + vy
                                    scale: tma.containsMouse && !tma.pressed ? 1.03 : 1
                                }
                                Rectangle {
                                    visible: tile.added
                                    anchors.right: parent.right; anchors.top: parent.top; anchors.margins: -5
                                    width: 22; height: 22; radius: 11
                                    color: tile.cur ? Theme.accent : Theme.off
                                    border.width: 1.5; border.color: Qt.rgba(1, 1, 1, 0.8)
                                    Icon { anchors.centerIn: parent; name: tile.cur ? "check" : "plus"; size: 11; color: "white"; reactive: false }
                                }
                                Rectangle {
                                    visible: !tile.added && tma.containsMouse && !tma.drag
                                    anchors.left: parent.left; anchors.top: parent.top; anchors.margins: -5
                                    width: 22; height: 22; radius: 11
                                    color: Theme.dark ? "#3a3a3c" : "#ffffff"
                                    border.width: 1; border.color: Theme.stroke
                                    Icon { anchors.centerIn: parent; name: "plus"; size: 11; color: Theme.fg; reactive: false }
                                }
                                MouseArea {
                                    id: tma
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: drag ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                    property bool drag: false
                                    property real px: 0
                                    property real py: 0
                                    preventStealing: true
                                    property real cx: 0
                                    property real cy: 0
                                    function carry(m) {
                                        const p = mapToItem(null, m.x, m.y)
                                        const inside = p.x >= 0 && p.x <= gw.pw && p.y >= 0 && p.y <= gw.ph
                                        gw.wg.galMove({ id: tile.modelData.id, s: tile.modelData.s, gx: gw.ox + p.x, gy: gw.oy + p.y, ox: cx, oy: cy, inside: inside })
                                    }
                                    onPressed: m => { px = m.x; py = m.y; cx = tile.width / 2 - m.x; cy = tile.height / 2 - m.y; drag = false }
                                    onPositionChanged: m => {
                                        if (!pressed) return
                                        if (!drag && Math.abs(m.x - px) + Math.abs(m.y - py) > 6) drag = true
                                        if (drag) carry(m)
                                    }
                                    property bool was: false
                                    onReleased: m => {
                                        was = drag
                                        if (drag) { carry(m); gw.wg.galDrop() }
                                        drag = false
                                    }
                                    onCanceled: { drag = false; gw.wg.galCancel() }
                                    onClicked: {
                                        if (was) return
                                        if (tile.cur) gw.wg.gRemove(tile.modelData.id)
                                        else gw.wg.gPick(tile.modelData.id, tile.modelData.s)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Item {
                id: bottomBar
                anchors.bottom: parent.bottom
                width: parent.width; height: 58
                Rectangle { width: parent.width; height: 1; color: Theme.glassOff }
                Text {
                    x: 22; anchors.verticalCenter: parent.verticalCenter
                    text: Tr.t(gw.wg.editNc ? "Drag a widget to Notification Center or the desktop…" : "Drag a widget to place it on the desktop…")
                    color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody
                }
                Rectangle {
                    anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter
                    width: doneT.implicitWidth + 44; height: 30; radius: 15
                    color: dma.pressed ? Qt.darker(Theme.accent, 1.15) : Theme.accent
                    Text { id: doneT; anchors.centerIn: parent; text: Tr.t("Done"); color: "white"; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold }
                    MouseArea { id: dma; anchors.fill: parent; onClicked: gw.wg.editing = false }
                }
            }
        }
    }

    Backdrop { id: gbd; screenW: gw.wg.sw; screenH: gw.wg.sh }
    WidgetCarry { wg: gw.wg; backdrop: gbd; baseX: gw.ox; baseY: gw.oy }
}
