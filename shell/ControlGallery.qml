import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: gw
    required property var cc
    readonly property real sh: screen ? screen.height : 1080
    readonly property real sw: screen ? screen.width : 1920
    readonly property bool on: cc.shown && cc.editing && cc.page === "main"

    visible: on || fade.opacity > 0.01
    anchors { top: true; right: true }
    margins { top: 38; right: 12 + cc.panelW + 14 }
    implicitWidth: Math.min(700, sw - 12 - cc.panelW - 14 - 12)
    implicitHeight: Math.min(560, sh - 38 - 24)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "quickshell-controlcenter"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    property string cat: "all"
    property string query: ""
    onOnChanged: if (on) { cat = "all"; query = "" }

    readonly property var catDefs: [
        { k: "conn",    name: Tr.t("Connectivity"),         icon: "wifi",     ids: ["wifi", "bluetooth", "phone", "mirror", "airplay", "localsend"] },
        { k: "display", name: Tr.t("Display & Brightness"), icon: "sunHigh",  ids: ["s:display", "night", "appearance", "autoappearance"] },
        { k: "sound",   name: Tr.t("Sound"),                icon: "volHigh",  ids: ["soundmenu", "s:sound", "mute", "player"] },
        { k: "focus",   name: Tr.t("Focus"),                icon: "moon",     ids: ["focus", "notifications"] },
        { k: "screen",  name: Tr.t("Screen"),               icon: "computer", ids: ["screenshot", "record", "lock"] },
        { k: "desk",    name: Tr.t("Desktop & Windows"),    icon: "tiling",   ids: ["tiling", "game"] },
        { k: "short",   name: Tr.t("Shortcuts"),            icon: "bolt",     ids: ["search", "terminal", "files"] }
    ]
    function item(id) {
        if (id === "s:sound")   return { id: id, slider: "sound",   kind: "slider", name: Tr.t("Sound"),   icon: "volHigh", color: Theme.gray }
        if (id === "s:display") return { id: id, slider: "display", kind: "slider", name: Tr.t("Display"), icon: "sunHigh", color: Theme.gray }
        const d = cc.defs[id]
        if (!d) return null
        return { id: id, kind: d.kind, name: d.name, icon: d.icon, color: d.color || "#8e8e93", custom: d.custom === true }
    }
    readonly property var sections: {
        const placed = {}
        for (const c of catDefs) for (const id of c.ids) placed[id] = true
        const q = query.trim().toLowerCase()
        const out = []
        for (const c of catDefs) {
            if (cat !== "all" && cat !== c.k) continue
            let ids = c.ids.slice()
            if (c.k === "short") for (const id of Object.keys(cc.defs)) if (!placed[id]) ids.push(id)
            const items = []
            for (const id of ids) {
                const it = item(id)
                if (!it) continue
                if (q !== "" && (it.name + " " + c.name).toLowerCase().indexOf(q) < 0) continue
                items.push(it)
            }
            if (items.length > 0) out.push({ name: c.name, items: items })
        }
        return out
    }
    function present(it) { return it.slider ? cc.hasSlider(it.slider) : cc.tiles.indexOf(it.id) >= 0 }
    function toggle(it) {
        if (it.slider) { if (cc.hasSlider(it.slider)) cc.removeSlider(it.slider); else cc.addSlider(it.slider) }
        else if (cc.tiles.indexOf(it.id) >= 0) cc.removeTile(it.id)
        else cc.addTile(it.id)
    }

    Item {
        id: fade
        anchors.fill: parent
        opacity: gw.on ? 1 : 0
        scale: gw.on ? 1 : 0.96
        transformOrigin: Item.TopRight
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on scale { SpringAnimation { spring: Theme.springK; damping: Theme.springDamp; epsilon: 0.0005 } }

        Loader {
            anchors.fill: parent
            active: gw.visible
            sourceComponent: Glass {
                id: card
                radius: 28
                Rectangle { anchors.fill: parent; radius: 28; color: Theme.glassDark ? Qt.rgba(0.10, 0.10, 0.12, 0.42) : Qt.rgba(1, 1, 1, 0.38) }
                MouseArea { anchors.fill: parent }

                Item {
                    id: side
                    x: 0; y: 0; width: 216; height: parent.height
                    Rectangle { anchors.right: parent.right; y: 14; width: 1; height: parent.height - 28; color: Theme.stroke }

                    Rectangle {
                        id: search
                        x: 14; y: 16; width: parent.width - 28; height: 30; radius: 15
                        color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.7)
                        border.width: qIn.activeFocus ? 2.5 : 1
                        border.color: qIn.activeFocus ? Theme.accent : Theme.stroke
                        Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 13; color: Theme.glassFg2; reactive: false }
                        Text {
                            x: 30; anchors.verticalCenter: parent.verticalCenter
                            visible: qIn.text === ""
                            text: Tr.t("Search Controls"); color: Theme.glassFg2
                            font.family: Theme.font; font.pixelSize: Theme.tBody
                        }
                        TextInput {
                            id: qIn
                            x: 30; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter
                            color: Theme.glassFg; selectionColor: Theme.accent
                            font.family: Theme.font; font.pixelSize: Theme.tBody
                            clip: true
                            onTextChanged: { gw.query = text; if (text !== "") gw.cat = "all" }
                            Keys.onEscapePressed: { if (text !== "") text = ""; else gw.cc.editing = false }
                        }
                    }

                    Column {
                        x: 10; y: search.y + search.height + 12
                        width: parent.width - 20
                        spacing: 2
                        Repeater {
                            model: [{ k: "all", name: Tr.t("All Controls"), icon: "grid" }].concat(gw.catDefs)
                            delegate: Rectangle {
                                id: crow
                                required property var modelData
                                readonly property bool cur: gw.cat === modelData.k
                                width: parent.width; height: 36; radius: 10
                                color: cur ? (Theme.glassDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)) : (cma.containsMouse ? Theme.glassHover : "transparent")
                                Rectangle {
                                    x: 8; anchors.verticalCenter: parent.verticalCenter
                                    width: 24; height: 24; radius: 7
                                    color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.07)
                                    Icon { anchors.centerIn: parent; name: crow.modelData.icon; size: 13; color: Theme.glassFg; reactive: false }
                                }
                                Text {
                                    x: 42; width: parent.width - 50; elide: Text.ElideRight
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: crow.modelData.name
                                    color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody
                                    font.weight: crow.cur ? Font.DemiBold : Font.Normal
                                }
                                MouseArea { id: cma; anchors.fill: parent; hoverEnabled: true; onClicked: { gw.cat = crow.modelData.k; qIn.text = "" } }
                            }
                        }
                    }
                }

                Flickable {
                    id: flick
                    x: side.width + 4; y: 6
                    width: parent.width - side.width - 8; height: parent.height - 6 - foot.height
                    contentWidth: width; contentHeight: secCol.height + 24
                    clip: true
                    boundsBehavior: Theme.bounce

                    Column {
                        id: secCol
                        x: 16; y: 12
                        width: flick.width - 32
                        spacing: 18

                        Text {
                            visible: gw.sections.length === 0
                            text: Tr.t("No Results")
                            color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: 14
                        }

                        Repeater {
                            model: gw.sections
                            delegate: Column {
                                id: sec
                                required property var modelData
                                width: secCol.width
                                spacing: 10
                                Text {
                                    text: sec.modelData.name
                                    color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                                }
                                Flow {
                                    width: parent.width
                                    spacing: 14
                                    Repeater {
                                        model: sec.modelData.items
                                        delegate: Item {
                                            id: tile
                                            required property var modelData
                                            readonly property bool wide: modelData.kind === "pill" || modelData.kind === "slider"
                                            readonly property bool big: modelData.kind === "player"
                                            readonly property bool has: { const _t = gw.cc.tiles, _s = gw.cc.sliders; return gw.present(modelData) }
                                            readonly property real bw: big ? 132 : (wide ? 164 : 64)
                                            readonly property real bh: big ? 132 : 64
                                            width: Math.max(bw, 92)
                                            height: bh + 8 + lbl.height

                                            Glass {
                                                id: body
                                                x: (parent.width - width) / 2
                                                width: tile.bw; height: tile.bh
                                                radius: tile.big ? 26 : 32
                                                pressed: tma.pressed; hovered: tma.containsMouse
                                                scale: tma.pressed ? (tma.moved ? 0.86 : 0.94) : 1
                                                opacity: tma.pressed && tma.moved ? 0.6 : 1
                                                Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                                                Rectangle {
                                                    id: bub
                                                    x: tile.wide ? 12 : (parent.width - width) / 2
                                                    y: tile.big ? 16 : (parent.height - height) / 2
                                                    width: 40; height: 40; radius: 20
                                                    color: tile.has ? tile.modelData.color : (Theme.glassDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08))
                                                    Behavior on color { ColorAnimation { duration: 160 } }
                                                    Icon {
                                                        anchors.centerIn: parent
                                                        name: tile.modelData.icon || "terminal"; size: 18
                                                        color: tile.has ? "white" : Theme.glassFg
                                                        reactive: false
                                                    }
                                                }
                                                Text {
                                                    visible: tile.modelData.kind === "pill"
                                                    x: 62; width: parent.width - 72; elide: Text.ElideRight
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: tile.modelData.name
                                                    color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                                                }
                                                Rectangle {
                                                    visible: tile.modelData.kind === "slider"
                                                    x: 62; width: parent.width - 78; height: 6; radius: 3
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    color: Theme.glassDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.10)
                                                    Rectangle { width: parent.width * 0.6; height: parent.height; radius: 3; color: Theme.glassFg }
                                                }
                                                Column {
                                                    visible: tile.big
                                                    x: 16; anchors.bottom: parent.bottom; anchors.bottomMargin: 18; spacing: 6
                                                    Rectangle { width: 54; height: 7; radius: 3.5; color: Theme.glassFg }
                                                    Rectangle { width: 84; height: 7; radius: 3.5; color: Theme.glassFg2 }
                                                }
                                                MouseArea {
                                                    id: tma
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    preventStealing: true
                                                    readonly property string pinId: tile.modelData.slider ? tile.modelData.slider : tile.modelData.id
                                                    property real px: 0
                                                    property real py: 0
                                                    property bool moved: false
                                                    onPressed: m => { px = m.x; py = m.y; moved = false }
                                                    onPositionChanged: m => {
                                                        if (!pressed) return
                                                        if (!moved && Math.abs(m.x - px) + Math.abs(m.y - py) > 8) moved = true
                                                        if (moved) gw.cc.pinDragMove(pinId, tma, m.x, m.y, 12 + gw.cc.panelW + 14, gw.width)
                                                    }
                                                    onReleased: { if (moved) gw.cc.pinDragEnd(pinId) }
                                                    onCanceled: { if (moved) gw.cc.pinDragEnd(""); moved = false }
                                                    onClicked: if (!moved) gw.toggle(tile.modelData)
                                                }
                                            }
                                            Rectangle {
                                                visible: tile.has
                                                x: body.x + body.width - 16; y: -4
                                                width: 20; height: 20; radius: 10
                                                color: Theme.green; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.5)
                                                Icon { anchors.centerIn: parent; name: "check"; size: 10; color: "white"; reactive: false }
                                            }
                                            Rectangle {
                                                visible: tile.modelData.custom === true && !tile.has
                                                x: body.x - 4; y: -4
                                                width: 20; height: 20; radius: 10
                                                color: Theme.danger; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.5)
                                                Rectangle { anchors.centerIn: parent; width: 9; height: 2; radius: 1; color: "white" }
                                                MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: gw.cc.removeCustom(tile.modelData.id) }
                                            }
                                            Text {
                                                id: lbl
                                                y: tile.bh + 8
                                                width: parent.width
                                                horizontalAlignment: Text.AlignHCenter
                                                wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                                                text: tile.modelData.name
                                                color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                                                lineHeight: 0.95
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    id: foot
                    x: side.width; y: parent.height - height
                    width: parent.width - side.width; height: 56
                    Rectangle { x: 16; width: parent.width - 32; height: 1; color: Theme.stroke }
                    Text {
                        x: 20; width: parent.width - 40 - btns.width - 12
                        anchors.verticalCenter: parent.verticalCenter
                        wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                        text: Tr.t("Click a control to add it to Control Center. Click it again to remove it.")
                        color: Theme.glassFg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                    }
                    Row {
                        id: btns
                        anchors.right: parent.right; anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        MacBtn { text: Tr.t("New Button…"); onClicked: gw.cc.newOpen = !gw.cc.newOpen }
                        MacBtn { text: Tr.t("Done"); tintOn: true; fg: "white"; onClicked: gw.cc.editing = false }
                    }
                }
            }
        }
    }
}
