import QtQuick
import Quickshell
import "fmt.js" as Fmt

Item {
    id: v
    property var pk: null
    focus: true

    Keys.onPressed: e => {
        const ctrl = e.modifiers & Qt.ControlModifier, alt = e.modifiers & Qt.AltModifier
        if (e.key === Qt.Key_Escape) pk.cancel()
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) pk.acceptCurrent()
        else if (e.key === Qt.Key_Down) pk.moveSel(v.colsNow())
        else if (e.key === Qt.Key_Up && alt) pk.up()
        else if (e.key === Qt.Key_Up) pk.moveSel(-v.colsNow())
        else if (e.key === Qt.Key_Right && pk.viewMode === "icons") pk.moveSel(1)
        else if (e.key === Qt.Key_Left && pk.viewMode === "icons") pk.moveSel(-1)
        else if (e.key === Qt.Key_Backspace && field.text === "") pk.up()
        else if (e.key === Qt.Key_H && ctrl) pk.hidden = !pk.hidden
        else if (e.key === Qt.Key_F && ctrl) field.input.forceActiveFocus()
        else return
        e.accepted = true
    }
    function colsNow() { return pk.viewMode === "icons" ? Math.max(1, Math.floor(grid.width / grid.cellWidth)) : 1 }

    property bool banding: false
    property point bandA: Qt.point(0, 0)
    property point bandB: Qt.point(0, 0)
    property var bandBase: []
    readonly property var activeView: pk && pk.viewMode === "icons" ? grid : list
    function scrollBy(view, e) {
        const dy = e.pixelDelta.y !== 0 ? e.pixelDelta.y : e.angleDelta.y / 120 * 66
        const lo = view.originY, hi = view.originY + Math.max(0, view.contentHeight - view.height)
        view.contentY = Math.max(lo, Math.min(hi, view.contentY - dy))
        if (banding) bandUpdate()
    }
    function toContent(view, item, x, y) { const p = item.mapToItem(view, x, y); return Qt.point(p.x + view.contentX, p.y + view.contentY) }
    function bandBegin(view, item, x, y, mods) {
        if (!pk || !pk.multiple) return
        banding = true
        bandA = toContent(view, item, x, y); bandB = bandA
        bandBase = (mods & Qt.ControlModifier) ? pk.sels.slice() : []
        bandUpdate()
    }
    function bandMove(view, item, x, y) { if (!banding) return; bandB = toContent(view, item, x, y); bandUpdate() }
    function bandEnd() { banding = false }
    function bandUpdate() {
        const a = pk.shownEntries
        const x0 = Math.min(bandA.x, bandB.x), x1 = Math.max(bandA.x, bandB.x)
        const y0 = Math.min(bandA.y, bandB.y), y1 = Math.max(bandA.y, bandB.y)
        const out = bandBase.slice()
        for (let i = 0; i < a.length; i++) {
            let rx, ry, rw, rh
            if (pk.viewMode === "icons") {
                const cols = Math.max(1, Math.floor(grid.width / grid.cellWidth))
                rx = (i % cols) * grid.cellWidth + grid.cellWidth / 2 - 37; ry = Math.floor(i / cols) * grid.cellHeight + 6; rw = 74; rh = 92
            } else { rx = 6; ry = i * 26; rw = list.width - 12; rh = 26 }
            if (rx < x1 && rx + rw > x0 && ry < y1 && ry + rh > y0 && pk.matches(a[i]) && out.indexOf(a[i].p) < 0) out.push(a[i].p)
        }
        pk.setSels(out)
    }
    component SelArea: MouseArea {
        id: sa
        property var view
        property string path: ""
        property bool ok: true
        property real px: 0
        property real py: 0
        property bool dragged: false
        anchors.fill: parent
        onPressed: m => { px = m.x; py = m.y; dragged = false; v.forceActiveFocus() }
        onPositionChanged: m => {
            if (!pressed) return
            if (!dragged && Math.abs(m.x - px) + Math.abs(m.y - py) > 6 && v.pk.multiple) { dragged = true; v.bandBegin(view, sa, px, py, m.modifiers) }
            if (dragged) v.bandMove(view, sa, m.x, m.y)
        }
        onReleased: m => {
            if (dragged) { v.bandEnd(); return }
            if (path === "") { if (!(m.modifiers & Qt.ControlModifier)) v.pk.setSels([]) }
            else if (ok) v.pk.clickSel(path, m.modifiers)
        }
    }

    Rectangle {
        id: side
        x: 8; y: 8; width: 196; height: parent.height - 16
        radius: 16
        color: Theme.dark ? Qt.rgba(1, 1, 1, 0.055) : Qt.rgba(1, 1, 1, 0.6)
        border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.05)
        Flickable {
            anchors.fill: parent; anchors.topMargin: 14; anchors.bottomMargin: 8
            contentHeight: sideCol.height; clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: sideCol
                x: 8; width: parent.width - 16
                spacing: 1
                Text { x: 9; text: Tr.t("Favourites"); color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold; bottomPadding: 4 }
                Repeater {
                    model: v.pk ? v.pk.favs : []
                    delegate: SideItem {
                        required property var modelData
                        icon: modelData.icon; label: modelData.n
                        active: v.pk.cwd === modelData.p
                        onClicked: v.pk.go(modelData.p)
                    }
                }
                Item { width: 1; height: 12 }
                Text { x: 9; text: Tr.t("Locations"); color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold; bottomPadding: 4 }
                SideItem { icon: "drive"; label: Tr.t("Computer"); active: v.pk && v.pk.cwd === "/"; onClicked: v.pk.go("/") }
                Repeater {
                    model: v.pk ? v.pk.volumes : []
                    delegate: SideItem {
                        required property var modelData
                        icon: "drive"; label: Fmt.base(modelData)
                        active: v.pk.cwd === modelData
                        onClicked: v.pk.go(modelData)
                    }
                }
            }
        }
    }

    Item {
        id: bar
        anchors { left: side.right; right: parent.right; top: parent.top; leftMargin: 12; rightMargin: 12; topMargin: 10 }
        height: 40
        Capsule {
            id: nav
            anchors.verticalCenter: parent.verticalCenter
            IconBtn { icon: "back"; active: v.pk && v.pk.backStack.length > 0; onClicked: v.pk.back() }
            IconBtn { icon: "chevron"; active: v.pk && v.pk.fwdStack.length > 0; onClicked: v.pk.forward() }
        }
        Item {
            id: crumb
            anchors.left: nav.right; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
            width: crumbRow.implicitWidth + 20; height: 32
            Rectangle { anchors.fill: parent; radius: 10; color: cma.containsMouse || menu.visible ? Theme.hover : "transparent" }
            Row {
                id: crumbRow
                anchors.verticalCenter: parent.verticalCenter; x: 10; spacing: 6
                Text {
                    width: Math.min(implicitWidth, Math.max(60, bar.width - nav.width - right.width - 80))
                    text: v.pk ? v.pk.label(v.pk.cwd) : ""; elide: Text.ElideMiddle
                    color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
                }
                Icon { anchors.verticalCenter: parent.verticalCenter; name: "chevronDown"; size: 11; color: Theme.fg2; reactive: false }
            }
            MouseArea { id: cma; anchors.fill: parent; hoverEnabled: true; onClicked: menu.visible = !menu.visible }
        }
        Row {
            id: right
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Segmented {
                anchors.verticalCenter: parent.verticalCenter
                model: [{ icon: "grid" }, { icon: "list" }]
                currentIndex: v.pk && v.pk.viewMode === "icons" ? 0 : 1
                onActivated: i => v.pk.viewMode = i === 0 ? "icons" : "list"
            }
            MacField {
                id: field
                anchors.verticalCenter: parent.verticalCenter
                width: 170
                placeholder: Tr.t("Search")
                onEdited: v.pk.query = text
                Connections { target: v.pk; function onCwdChanged() { field.text = "" } }
            }
        }
    }

    Item {
        id: body
        anchors { left: side.right; right: parent.right; top: bar.bottom; bottom: foot.top; leftMargin: 8; topMargin: 8 }
        clip: true

        Item {
            id: listView
            anchors.fill: parent
            visible: v.pk && v.pk.viewMode === "list"
            readonly property real wDate: 150
            readonly property real wSize: 78
            readonly property real wKind: 110
            readonly property real wName: width - wDate - wSize - wKind - 24
            Row {
                id: hdr
                x: 12; height: 26
                component Hd: Item {
                    id: hd
                    property string label; property string k; property real w; property bool alignRight: false
                    width: w; height: 26
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: hd.alignRight ? parent.right : undefined; anchors.rightMargin: 10
                        x: hd.alignRight ? 0 : 6
                        text: hd.label + (v.pk && v.pk.sortKey === hd.k ? (v.pk.sortDesc ? "  ˅" : "  ˄") : "")
                        color: v.pk && v.pk.sortKey === hd.k ? Theme.fg : Theme.fg2
                        font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold
                    }
                    MouseArea { anchors.fill: parent; onClicked: v.pk.setSort(hd.k) }
                }
                Hd { label: Tr.t("Name"); k: "name"; w: listView.wName }
                Hd { label: Tr.t("Date Modified"); k: "date"; w: listView.wDate }
                Hd { label: Tr.t("Size"); k: "size"; w: listView.wSize; alignRight: true }
                Hd { label: Tr.t("Kind"); k: "kind"; w: listView.wKind }
            }
            Rectangle { anchors.top: hdr.bottom; x: 12; width: parent.width - 24; height: 1; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.07) }
            ListView {
                id: list
                anchors { left: parent.left; right: parent.right; top: hdr.bottom; bottom: parent.bottom; topMargin: 4 }
                clip: true
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                model: v.pk ? v.pk.shownEntries : []
                SelArea { z: -1; view: list; width: list.width; height: Math.max(list.height, list.contentHeight) }
                currentIndex: {
                    if (!v.pk) return -1
                    const a = v.pk.shownEntries
                    for (let i = 0; i < a.length; i++) if (a[i].p === v.pk.sel) return i
                    return -1
                }
                onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool ok: v.pk.matches(modelData)
                    readonly property bool isSel: v.pk.isSel(modelData.p)
                    width: list.width; height: 26
                    Rectangle {
                        x: 6; width: parent.width - 12; height: parent.height; radius: 6
                        color: row.isSel ? Theme.accent : (row.index % 2 === 1 ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.025) : Qt.rgba(0, 0, 0, 0.022)) : "transparent")
                    }
                    Row {
                        x: 12; height: parent.height
                        opacity: row.ok ? 1 : 0.38
                        Item {
                            width: listView.wName; height: parent.height
                            FileGlyph { id: gl; x: 6; anchors.verticalCenter: parent.verticalCenter; size: 18; entry: row.modelData; onAccent: row.isSel }
                            Text {
                                x: 32; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 40
                                text: row.modelData.n; elide: Text.ElideMiddle
                                color: row.isSel ? "white" : Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody
                            }
                        }
                        Text {
                            width: listView.wDate; anchors.verticalCenter: parent.verticalCenter; leftPadding: 6
                            text: Fmt.date(row.modelData.mtime); elide: Text.ElideRight
                            color: row.isSel ? "white" : Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                        Text {
                            width: listView.wSize; anchors.verticalCenter: parent.verticalCenter; rightPadding: 10
                            horizontalAlignment: Text.AlignRight
                            text: row.modelData.dir ? "--" : Fmt.size(row.modelData.size)
                            color: row.isSel ? "white" : Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                        Text {
                            width: listView.wKind; anchors.verticalCenter: parent.verticalCenter; leftPadding: 6
                            text: Fmt.kind(row.modelData.n, row.modelData.dir); elide: Text.ElideRight
                            color: row.isSel ? "white" : Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                    }
                    SelArea {
                        view: list; path: row.modelData.p; ok: row.ok
                        onDoubleClicked: v.pk.activate(row.modelData)
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: listView; anchors.topMargin: 30
            z: 10
            visible: listView.visible
            acceptedButtons: Qt.NoButton
            onWheel: w => v.scrollBy(list, w)
        }
        MouseArea {
            anchors.fill: grid
            z: 10
            visible: grid.visible
            acceptedButtons: Qt.NoButton
            onWheel: w => v.scrollBy(grid, w)
        }

        GridView {
            id: grid
            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
            visible: v.pk && v.pk.viewMode === "icons"
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            SelArea { z: -1; view: grid; width: grid.width; height: Math.max(grid.height, grid.contentHeight) }
            cellWidth: Math.floor(width / Math.max(1, Math.floor(width / 108))); cellHeight: 112
            model: visible && v.pk ? v.pk.shownEntries : []
            delegate: Item {
                id: tile
                required property var modelData
                readonly property bool ok: v.pk.matches(modelData)
                readonly property bool isSel: v.pk.isSel(modelData.p)
                width: grid.cellWidth; height: grid.cellHeight
                opacity: ok ? 1 : 0.38
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 6
                    width: 74; height: 70; radius: 10
                    color: tile.isSel ? Theme.hover : "transparent"
                    border.width: tile.isSel ? 1 : 0; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.1)
                }
                FileGlyph { anchors.horizontalCenter: parent.horizontalCenter; y: 10; size: 62; entry: tile.modelData; thumb: true }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 80
                    width: Math.min(nm.implicitWidth + 10, parent.width - 8); height: nm.height + 2; radius: 5
                    color: tile.isSel ? Theme.accent : "transparent"
                    Text {
                        id: nm
                        anchors.centerIn: parent; width: Math.min(implicitWidth, tile.width - 18)
                        text: tile.modelData.n; elide: Text.ElideMiddle; horizontalAlignment: Text.AlignHCenter
                        color: tile.isSel ? "white" : Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tCallout
                    }
                }
                SelArea {
                    view: grid; path: tile.modelData.p; ok: tile.ok
                    onDoubleClicked: v.pk.activate(tile.modelData)
                }
            }
        }

        Rectangle {
            visible: v.banding
            readonly property var vw: v.activeView
            readonly property point o: vw.mapToItem(body, 0, 0)
            x: o.x + Math.min(v.bandA.x, v.bandB.x) - vw.contentX
            y: o.y + Math.min(v.bandA.y, v.bandB.y) - vw.contentY
            width: Math.abs(v.bandB.x - v.bandA.x); height: Math.abs(v.bandB.y - v.bandA.y)
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
            border.width: 1; border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.7)
            radius: 2
        }

        Text {
            anchors.centerIn: parent
            visible: v.pk && !v.pk.loading && v.pk.shownEntries.length === 0
            text: v.pk && v.pk.query !== "" ? Tr.t("No Results") : Tr.t("Folder is empty")
            color: Theme.fg2; font.family: Theme.font; font.pixelSize: 14
        }
    }

    Item {
        id: foot
        anchors { left: side.right; right: parent.right; bottom: parent.bottom; leftMargin: 12; rightMargin: 14 }
        height: 56
        Rectangle { width: parent.width + 14; x: -12; height: 1; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.07) }
        Column {
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - btns.width - 20
            spacing: 2
            Text {
                width: parent.width
                text: v.pk ? v.pk.title + (v.pk.multiple && v.pk.sels.length > 1 ? "  ·  " + v.pk.sels.length + " " + Tr.t("selected") : "") : ""
                elide: Text.ElideRight
                color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
            }
            Row {
                visible: v.pk && v.pk.kind === "save"
                spacing: 8
                Text { anchors.verticalCenter: parent.verticalCenter; text: Tr.t("Save As:"); color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout }
                MacField {
                    id: nameField
                    width: 260
                    text: v.pk ? v.pk.saveName : ""
                    onEdited: v.pk.saveName = text
                    onAccepted: v.pk.acceptCurrent()
                    Connections { target: v.pk; function onSaveNameChanged() { if (nameField.text !== v.pk.saveName) nameField.text = v.pk.saveName } }
                }
            }
            Text {
                visible: v.pk && v.pk.filters.length > 0
                text: v.pk && v.pk.filters.length > 0 ? v.pk.filters[v.pk.filterIdx].name + (v.pk.filters.length > 1 ? "  ⌄" : "") : ""
                color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                MouseArea { anchors.fill: parent; enabled: v.pk && v.pk.filters.length > 1; onClicked: v.pk.filterIdx = (v.pk.filterIdx + 1) % v.pk.filters.length }
            }
        }
        Row {
            id: btns
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            component PBtn: Rectangle {
                id: pb
                property string label; property bool primary: false; property bool active: true
                signal clicked()
                width: Math.max(88, pt.implicitWidth + 32); height: 30; radius: 15
                opacity: active ? 1 : 0.45
                color: primary ? (pma.pressed ? Qt.darker(Theme.accent, 1.15) : Theme.accent)
                               : (pma.containsMouse ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.16) : Theme.hover)
                Text { id: pt; anchors.centerIn: parent; text: pb.label; color: pb.primary ? "white" : Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium }
                MouseArea { id: pma; anchors.fill: parent; hoverEnabled: true; onClicked: if (pb.active) pb.clicked() }
            }
            PBtn { label: Tr.t("Cancel"); onClicked: v.pk.cancel() }
            PBtn {
                label: v.pk && v.pk.kind === "folder" ? Tr.t("Choose") : (v.pk && v.pk.kind === "save" ? Tr.t("Save") : Tr.t("Open"))
                primary: true
                active: v.pk ? (v.pk.canAccept || (v.pk.selEntry !== null && v.pk.selEntry.dir)) : false
                onClicked: v.pk.acceptCurrent()
            }
        }
    }

    MouseArea { anchors.fill: parent; visible: menu.visible; onClicked: menu.visible = false }
    Rectangle {
        id: menu
        visible: false
        x: crumb.x + bar.x; y: bar.y + bar.height + 4
        width: 230; height: mcol.height + 12; radius: 12
        color: Theme.dark ? "#2c2c2e" : "#fbfbfd"
        border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.1)
        Column {
            id: mcol
            x: 6; y: 6; width: parent.width - 12
            Repeater {
                model: v.pk ? v.pk.ancestors : []
                delegate: SideItem {
                    required property var modelData
                    icon: v.pk.folderIcon(modelData); label: v.pk.label(modelData)
                    active: modelData === v.pk.cwd
                    onClicked: { menu.visible = false; v.pk.go(modelData) }
                }
            }
        }
    }
}
