import QtQuick
import "fmt.js" as Fmt

Item {
    id: v
    property var ph: null
    focus: true

    property string selPath: ""
    property var sel: []
    readonly property var selMap: { const o = {}; for (const p of sel) o[p] = true; return o }
    readonly property bool viewing: ph && ph.current !== null
    onSelPathChanged: if (selPath !== "" && sel.indexOf(selPath) < 0 && !keepSel) sel = [selPath]
    property bool keepSel: false
    property double homeAt: 0
    function pick(p, mods) {
        const a = ph.filtered
        if (mods & (Qt.ControlModifier | Qt.MetaModifier)) {
            keepSel = true
            sel = sel.indexOf(p) >= 0 ? sel.filter(x => x !== p) : sel.concat([p])
            selPath = p
            keepSel = false
        } else if ((mods & Qt.ShiftModifier) && selPath !== "") {
            const i = idxOf(selPath), j = idxOf(p)
            if (i >= 0 && j >= 0) sel = a.slice(Math.min(i, j), Math.max(i, j) + 1).map(x => x.p)
        } else {
            sel = [p]
            selPath = p
        }
    }
    function selectAll() { sel = ph.filtered.map(x => x.p) }
    function shareSel() { if (sel.length > 0) LocalIpc.run(["lazdrop", "share", sel.join("\n")]) }
    Connections {
        target: v.ph
        function onFilteredChanged() {
            const live = {}
            for (const x of v.ph.filtered) live[x.p] = true
            const s = v.sel.filter(p => live[p])
            if (s.length !== v.sel.length) v.sel = s
        }
    }

    Keys.onPressed: e => {
        if (v.viewing) return
        const ctrl = e.modifiers & Qt.ControlModifier
        if (e.key === Qt.Key_Right) v.moveSel(1)
        else if (e.key === Qt.Key_Left) v.moveSel(-1)
        else if (e.key === Qt.Key_Down) v.moveSel(grid.cols)
        else if (e.key === Qt.Key_Up) v.moveSel(-grid.cols)
        else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Space) && v.selPath !== "") v.openSel()
        else if ((e.key === Qt.Key_Delete || (e.key === Qt.Key_Backspace && ctrl)) && v.sel.length > 0) confirmDel.ask(v.sel)
        else if (e.key === Qt.Key_Period && v.sel.length > 0) { for (const p of v.sel) v.ph.toggleFav(p) }
        else if (e.key === Qt.Key_A && ctrl) v.selectAll()
        else if ((e.modifiers & Qt.ShiftModifier) && e.key === Qt.Key_Home) v.homeAt = Date.now()
        else if (e.key === Qt.Key_Backspace && Date.now() - v.homeAt < 250 && v.sel.length > 0) { v.homeAt = 0; confirmDel.ask(v.sel) }
        else if (e.key === Qt.Key_Escape && v.sel.length > 1) v.sel = v.selPath !== "" ? [v.selPath] : []
        else if ((e.key === Qt.Key_Plus || e.key === Qt.Key_Equal) && ctrl) v.ph.zoom = Math.min(3, v.ph.zoom + 1)
        else if (e.key === Qt.Key_Minus && ctrl) v.ph.zoom = Math.max(0, v.ph.zoom - 1)
        else if (e.key === Qt.Key_F && ctrl) search.input.forceActiveFocus()
        else if (e.key === Qt.Key_Escape) v.ph.shown = false
        else return
        e.accepted = true
    }
    function idxOf(p) { const a = ph.filtered; for (let i = 0; i < a.length; i++) if (a[i].p === p) return i; return -1 }
    function moveSel(n) {
        const a = ph.filtered
        if (a.length === 0) return
        let i = idxOf(selPath)
        i = i < 0 ? 0 : Math.max(0, Math.min(a.length - 1, i + n))
        selPath = a[i].p
        grid.reveal(selPath)
    }
    function openSel() { const i = idxOf(selPath); if (i >= 0) ph.openViewer(ph.filtered, i) }

    Rectangle {
        id: side
        x: 8; y: 8; width: 212; height: parent.height - 16
        radius: 16
        color: Theme.dark ? Qt.rgba(1, 1, 1, 0.055) : Qt.rgba(1, 1, 1, 0.6)
        border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.05)
        TrafficLights { x: 12; y: 12; z: 5; onClose: if (v.ph) v.ph.shown = false }
        Flickable {
            anchors.fill: parent; anchors.topMargin: 40; anchors.bottomMargin: 40
            contentHeight: sc.height; clip: true
            boundsBehavior: Theme.bounce
            Column {
                id: sc
                x: 8; width: parent.width - 16
                spacing: 1
                Text { x: 9; text: "Photos"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold; bottomPadding: 4 }
                SideItem { icon: "image"; label: Tr.t("Library"); count: v.ph ? "" + v.ph.counts.all : ""; active: v.ph && v.ph.section === "library"; onClicked: v.ph.show("library") }
                SideItem { icon: "heart"; label: Tr.t("Favourites"); count: v.ph && v.ph.counts.fav > 0 ? "" + v.ph.counts.fav : ""; active: v.ph && v.ph.section === "favorites"; onClicked: v.ph.show("favorites") }
                SideItem { icon: "recent"; label: Tr.t("Recently Added"); active: v.ph && v.ph.section === "recents"; onClicked: v.ph.show("recents") }
                Item { width: 1; height: 12 }
                Text { x: 9; text: Tr.t("Media Types"); color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold; bottomPadding: 4 }
                SideItem { icon: "film"; label: Tr.t("Videos"); count: v.ph && v.ph.counts.vid > 0 ? "" + v.ph.counts.vid : ""; active: v.ph && v.ph.section === "videos"; onClicked: v.ph.show("videos") }
                SideItem { icon: "screenshot"; label: Tr.t("Screenshots"); count: v.ph && v.ph.counts.shot > 0 ? "" + v.ph.counts.shot : ""; active: v.ph && v.ph.section === "screenshots"; onClicked: v.ph.show("screenshots") }
                Item { width: 1; height: 12; visible: v.ph && v.ph.albums.length > 0 }
                Text { visible: v.ph && v.ph.albums.length > 0; x: 9; text: Tr.t("Albums"); color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold; bottomPadding: 4 }
                Repeater {
                    model: v.ph ? v.ph.albums : []
                    delegate: SideItem {
                        required property var modelData
                        icon: "album"; label: modelData.name; count: "" + modelData.n
                        active: v.ph.section === "album" && v.ph.album === modelData.name
                        onClicked: v.ph.show("album", modelData.name)
                    }
                }
            }
        }
        Item {
            anchors.bottom: parent.bottom; anchors.bottomMargin: 12; x: 16; width: parent.width - 32; height: 20
            Text {
                id: stt
                anchors.verticalCenter: parent.verticalCenter
                visible: v.ph && v.ph.indexing && v.ph.progTotal > 0
                text: v.ph ? Tr.t("Updating Library… ") + v.ph.progDone + " of " + v.ph.progTotal : ""
                color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: v.ph && !v.ph.indexing
                text: Tr.t("Update Library")
                color: ula.containsMouse ? Theme.fg : Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                MouseArea { id: ula; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: v.ph.reindex() }
            }
        }
    }

    Item {
        id: bar
        anchors { left: side.right; right: parent.right; top: parent.top; leftMargin: 18; rightMargin: 12; topMargin: 10 }
        height: 40
        Column {
            anchors.verticalCenter: parent.verticalCenter
            Text {
                text: v.ph ? v.ph.sectionTitle : ""
                color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tTitle2; font.weight: Font.Bold
            }
            Text {
                text: {
                    if (!v.ph) return ""
                    if (v.sel.length > 1) return v.sel.length + " " + Tr.t("items selected")
                    const a = v.ph.filtered
                    let ph = 0, vd = 0
                    for (const it of a) { if (it.v) vd++; else ph++ }
                    const parts = []
                    if (ph > 0) parts.push(ph.toLocaleString(Tr.loc, "f", 0) + (ph === 1 ? " Photo" : " Photos"))
                    if (vd > 0) parts.push(vd + (vd === 1 ? " Video" : " Videos"))
                    return parts.join(", ")
                }
                color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
            }
        }
        Row {
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Capsule {
                anchors.verticalCenter: parent.verticalCenter
                height: 32
                opacity: v.sel.length > 0 ? 1 : 0.45
                IconBtn { width: 30; height: 30; icon: "lazdrop"; iconSize: 16; onClicked: v.shareSel() }
                IconBtn { visible: Phone.connected; width: 30; height: 30; icon: "sendfile"; iconSize: 15; onClicked: if (v.sel.length > 0) Phone.share(v.sel) }
            }
            Segmented {
                anchors.verticalCenter: parent.verticalCenter
                model: [Tr.t("Years"), Tr.t("Months"), Tr.t("All Photos")]
                currentIndex: v.ph ? ["years", "months", "all"].indexOf(v.ph.grouping) : 1
                onActivated: i => v.ph.grouping = ["years", "months", "all"][i]
            }
            Capsule {
                anchors.verticalCenter: parent.verticalCenter
                height: 32
                IconBtn { width: 30; height: 30; icon: "zoomOut"; iconSize: 15; active: v.ph && v.ph.zoom > 0; onClicked: v.ph.zoom-- }
                IconBtn { width: 30; height: 30; icon: "zoomIn"; iconSize: 15; active: v.ph && v.ph.zoom < 3; onClicked: v.ph.zoom++ }
            }
            MacField {
                id: search
                anchors.verticalCenter: parent.verticalCenter
                width: 180
                placeholder: Tr.t("Search")
                onEdited: v.ph.query = text
            }
        }
    }

    PhotosGrid {
        id: grid
        anchors { left: side.right; right: parent.right; top: bar.bottom; bottom: parent.bottom; leftMargin: 8; topMargin: 6 }
        ph: v.ph
        selPath: v.selPath
        selMap: v.selMap
        onPicked: (p, mods) => { v.pick(p, mods); v.forceActiveFocus() }
        onOpened: p => { v.selPath = p; v.openSel() }
        onFavToggled: p => v.ph.toggleFav(p)
    }

    Column {
        anchors.centerIn: grid
        spacing: 8
        visible: v.ph && v.ph.loaded && v.ph.filtered.length === 0
        Icon { anchors.horizontalCenter: parent.horizontalCenter; name: v.ph && v.ph.section === "favorites" ? "heart" : "image"; size: 44; color: Theme.fg2; reactive: false }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: !v.ph ? "" : v.ph.query !== "" ? Tr.t("No Results") : v.ph.indexing && v.ph.items.length === 0 ? Tr.t("Importing Photos…") : v.ph.section === "favorites" ? Tr.t("No Favourites") : Tr.t("No Photos or Videos")
            color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tTitle2; font.weight: Font.DemiBold
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 340; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
            text: !v.ph ? "" : v.ph.section === "favorites" ? Tr.t("Click the heart on a photo to add it to your favourites.")
                : v.ph.query !== "" ? "" : Tr.t("Photos and videos in your Pictures and Videos folders appear here.")
            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
        }
    }

    PhotosViewer {
        anchors.fill: parent
        visible: v.viewing
        ph: v.ph
        onDeleteAsked: p => confirmDel.ask(p)
        onClosed: { if (v.ph.current) { v.selPath = v.ph.current.p; grid.reveal(v.selPath) } v.ph.closeViewer(); v.forceActiveFocus() }
    }

    Item {
        id: confirmDel
        anchors.fill: parent
        visible: paths.length > 0
        property var paths: []
        readonly property string path: paths.length > 0 ? paths[0] : ""
        function ask(p) { paths = Array.isArray(p) ? p.slice() : [p] }
        Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.35); MouseArea { anchors.fill: parent; onClicked: confirmDel.paths = [] } }
        Rectangle {
            anchors.centerIn: parent
            width: 300; height: dcol.height + 36; radius: 22
            color: Theme.dark ? "#2c2c2e" : "#f6f6f8"
            border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.08)
            Column {
                id: dcol
                anchors.centerIn: parent; width: parent.width - 40; spacing: 14
                Text {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                    text: confirmDel.paths.length > 1 ? Tr.t("Move %1 items to the Trash?").replace("%1", confirmDel.paths.length)
                                                      : "Move “" + Fmt.base(confirmDel.path) + "” to the Trash?"
                    color: Theme.fg; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                    text: Tr.t("You can restore it from the Trash in Files.")
                    color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; spacing: 10
                    Rectangle {
                        width: 116; height: 30; radius: 15; color: cma.containsMouse ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.16) : Theme.hover
                        Text { anchors.centerIn: parent; text: Tr.t("Cancel"); color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody }
                        MouseArea { id: cma; anchors.fill: parent; hoverEnabled: true; onClicked: confirmDel.paths = [] }
                    }
                    Rectangle {
                        width: 116; height: 30; radius: 15; color: dma.pressed ? Qt.darker(Theme.danger, 1.15) : Theme.danger
                        Text { anchors.centerIn: parent; text: Tr.t("Delete"); color: "white"; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium }
                        MouseArea {
                            id: dma; anchors.fill: parent
                            onClicked: {
                                const ps = confirmDel.paths; confirmDel.paths = []
                                for (const p of ps) v.ph.trash(p)
                                v.sel = v.sel.filter(p => ps.indexOf(p) < 0)
                                if (ps.indexOf(v.selPath) >= 0) v.selPath = ""
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        visible: v.ph && v.ph.toast !== ""
        anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 24
        width: tt.implicitWidth + 32; height: 34; radius: 17
        color: Theme.dark ? "#3a3a3c" : "#1d1d1f"
        Text { id: tt; anchors.centerIn: parent; text: v.ph ? v.ph.toast : ""; color: "white"; font.family: Theme.font; font.pixelSize: Theme.tBody }
    }
}
