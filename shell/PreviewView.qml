import QtQuick
import "fmt.js" as Fmt

Item {
    id: v
    property var pv: null
    focus: true
    readonly property bool hasDoc: pv && pv.pages.length > 0

    Keys.onPressed: e => {
        const ctrl = e.modifiers & Qt.ControlModifier
        if (e.key === Qt.Key_F && ctrl) { search.input.forceActiveFocus(); search.input.selectAll() }
        else if (e.key === Qt.Key_O && ctrl) v.pv.pick()
        else if (!v.hasDoc) { if (e.key === Qt.Key_Escape) v.pv.shown = false; else return }
        else if ((e.key === Qt.Key_Plus || e.key === Qt.Key_Equal) && ctrl) v.pv.zoomBy(1.2)
        else if (e.key === Qt.Key_Minus && ctrl) v.pv.zoomBy(1 / 1.2)
        else if (e.key === Qt.Key_0 && ctrl) v.pv.fit = true
        else if (e.key === Qt.Key_9 && ctrl) v.pv.actualSize()
        else if (e.key === Qt.Key_R && ctrl) v.pv.rot = (v.pv.rot + ((e.modifiers & Qt.ShiftModifier) ? 90 : 270)) % 360
        else if (e.key === Qt.Key_G && ctrl) v.pv.nextResult((e.modifiers & Qt.ShiftModifier) ? -1 : 1)
        else if (e.key === Qt.Key_Home) v.goPage(1)
        else if (e.key === Qt.Key_End) v.goPage(v.pv.pages.length)
        else if (e.key === Qt.Key_PageDown || e.key === Qt.Key_Space) v.scrollBy(pages.height * 0.9)
        else if (e.key === Qt.Key_PageUp) v.scrollBy(-pages.height * 0.9)
        else if (e.key === Qt.Key_Down) v.scrollBy(60)
        else if (e.key === Qt.Key_Up) v.scrollBy(-60)
        else if (e.key === Qt.Key_Right && pages.contentWidth <= pages.width) v.goPage(v.pv.cur + 1)
        else if (e.key === Qt.Key_Left && pages.contentWidth <= pages.width) v.goPage(v.pv.cur - 1)
        else if (e.key === Qt.Key_Escape) { if (v.pv.query !== "") { v.pv.clearSearch(); search.text = "" } else v.pv.shown = false }
        else return
        e.accepted = true
    }
    function scrollBy(d) {
        const top = pages.originY - pages.topMargin
        const max = pages.originY + pages.contentHeight + pages.bottomMargin - pages.height
        pages.contentY = Math.max(top, Math.min(max, pages.contentY + d))
    }
    function goPage(n) {
        if (!hasDoc) return
        n = Math.max(1, Math.min(pv.pages.length, n))
        pages.positionViewAtIndex(n - 1, ListView.Beginning)
        pages.contentY -= 12
        pv.cur = n
    }
    Connections {
        target: v.pv
        function onResIdxChanged() {
            if (!v.pv || v.pv.resIdx < 0) return
            const r = v.pv.results[v.pv.resIdx]
            pages.positionViewAtIndex(r.page - 1, ListView.Beginning)
            const b = r.rects[0], s = v.pv.scale, rot = v.pv.rot, pg = v.pv.pages[r.page - 1]
            let y = b[1] * s
            if (rot === 180) y = (pg.h - b[3]) * s
            else if (rot === 90) y = b[0] * s
            else if (rot === 270) y = (pg.w - b[2]) * s
            pages.contentY = Math.max(0, Math.min(pages.contentHeight - pages.height + pages.originY, pages.contentY + y - pages.height * 0.35))
        }
        function onPathChanged() { pages.contentY = 0; search.text = "" }
    }

    Item {
        id: bar
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 12; rightMargin: 12; topMargin: 10 }
        height: 40
        TrafficLights { id: lights; x: 6; anchors.verticalCenter: parent.verticalCenter; onClose: if (v.pv) v.pv.shown = false }
        Capsule {
            id: sideBtn
            anchors.left: lights.right; anchors.leftMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            IconBtn { icon: "sidebar"; on: v.pv && v.pv.sidebar; active: v.hasDoc; onClicked: v.pv.sidebar = !v.pv.sidebar }
        }
        Column {
            anchors.left: sideBtn.right; anchors.leftMargin: 14; anchors.verticalCenter: parent.verticalCenter
            width: Math.max(80, tools.x - x - 16)
            Text {
                width: parent.width; elide: Text.ElideRight
                text: v.pv && v.pv.path !== "" ? v.pv.docTitle : "Preview"
                color: Theme.fg; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold
            }
            Text {
                visible: v.hasDoc
                width: parent.width; elide: Text.ElideRight
                text: v.hasDoc ? Tr.t("Page ") + v.pv.cur + " of " + v.pv.pages.length + (v.pv.docTitle !== Fmt.base(v.pv.path) ? "  ·  " + Fmt.base(v.pv.path) : "") : ""
                color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
            }
        }
        Row {
            id: tools
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Capsule {
                visible: v.hasDoc
                IconBtn { icon: "zoomOut"; active: v.pv && v.pv.scale > 0.26; onClicked: v.pv.zoomBy(1 / 1.2) }
                Item {
                    width: pctT.implicitWidth + 16; height: 32
                    Rectangle { anchors.fill: parent; anchors.margins: 2; radius: height / 2; color: pma.containsMouse ? Theme.hover : "transparent" }
                    Text { id: pctT; anchors.centerIn: parent; text: v.pv ? (v.pv.fit ? Tr.t("Fit") : v.pv.pct + "%") : ""; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium; font.features: { "tnum": 1 } }
                    MouseArea { id: pma; anchors.fill: parent; hoverEnabled: true; onClicked: { if (v.pv.fit) v.pv.actualSize(); else v.pv.fit = true } }
                }
                IconBtn { icon: "zoomIn"; active: v.pv && v.pv.scale < 6; onClicked: v.pv.zoomBy(1.2) }
            }
            Capsule {
                visible: v.hasDoc
                IconBtn { icon: "rotateL"; onClicked: v.pv.rot = (v.pv.rot + 270) % 360 }
            }
            Item {
                visible: v.hasDoc
                width: search.width; height: 32
                anchors.verticalCenter: parent.verticalCenter
                MacField {
                    id: search
                    width: 210
                    placeholder: Tr.t("Search")
                    onEdited: qT.restart()
                    onAccepted: { if (text === v.pv.query && v.pv.results.length > 0) v.pv.nextResult(1); else { qT.stop(); v.pv.search(text) } }
                }
                Timer { id: qT; interval: 250; onTriggered: v.pv.search(search.text) }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 6; anchors.verticalCenter: parent.verticalCenter
                    visible: v.pv && v.pv.query.trim() !== ""
                    spacing: 0
                    Text {
                        anchors.verticalCenter: parent.verticalCenter; rightPadding: 2
                        text: !v.pv ? "" : v.pv.searching ? "…" : v.pv.results.length === 0 ? "0" : (v.pv.resIdx + 1) + "/" + v.pv.results.length
                        color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.features: { "tnum": 1 }
                    }
                    IconBtn { width: 22; height: 22; iconSize: 11; icon: "chevronUp"; active: v.pv && v.pv.results.length > 0; onClicked: v.pv.nextResult(-1) }
                    IconBtn { width: 22; height: 22; iconSize: 11; icon: "chevronDown"; active: v.pv && v.pv.results.length > 0; onClicked: v.pv.nextResult(1) }
                }
            }
            Capsule {
                IconBtn { icon: "sendfile"; visible: Phone.connected && v.hasDoc; tip: Phone.sendLabel; onClicked: Phone.share([v.pv.path]) }
                IconBtn { icon: "folder"; onClicked: v.pv.pick() }
            }
        }
    }

    Rectangle {
        id: side
        visible: v.hasDoc && v.pv.sidebar
        x: 8; y: bar.y + bar.height + 10
        width: visible ? 172 : 0; height: parent.height - y - 8
        radius: 16
        color: Theme.dark ? Qt.rgba(1, 1, 1, 0.055) : Qt.rgba(1, 1, 1, 0.6)
        border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.05)
        readonly property bool showResults: v.pv && v.pv.query.trim() !== ""

        ListView {
            id: thumbs
            visible: !side.showResults
            anchors.fill: parent; anchors.margins: 6
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: v.hasDoc ? v.pv.pages : []
            readonly property real tw: 104
            delegate: Item {
                id: td
                required property var modelData
                required property int index
                width: thumbs.width
                height: tp.height + 34
                readonly property bool isCur: v.pv.cur === index + 1
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 4
                    width: tp.width + 10; height: tp.height + 10; radius: 6
                    color: "transparent"
                    border.width: td.isCur ? 3 : 0; border.color: Theme.accent
                }
                PdfPage {
                    id: tp
                    anchors.horizontalCenter: parent.horizontalCenter; y: 9
                    pv: v.pv; page: td.index + 1; size: td.modelData; thumb: true
                    rot: v.pv.rot
                    zoomF: thumbs.tw / Math.max(1, v.pv.maxW)
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                    width: pn.implicitWidth + 12; height: 18; radius: 9
                    color: td.isCur ? Theme.accent : "transparent"
                    Text { id: pn; anchors.centerIn: parent; text: td.index + 1; color: td.isCur ? "white" : Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead }
                }
                MouseArea { anchors.fill: parent; onClicked: v.goPage(td.index + 1) }
            }
            Connections { target: v.pv; function onCurChanged() { if (v.pv.cur > 0) thumbs.positionViewAtIndex(v.pv.cur - 1, ListView.Contain) } }
        }

        ListView {
            id: hits
            visible: side.showResults
            anchors.fill: parent; anchors.margins: 6; anchors.topMargin: 34
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: side.showResults ? v.pv.results : []
            currentIndex: v.pv ? v.pv.resIdx : -1
            onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
            delegate: Item {
                id: hd
                required property var modelData
                required property int index
                width: hits.width; height: hcol.height + 12
                readonly property bool isCur: v.pv.resIdx === index
                Rectangle { anchors.fill: parent; radius: 8; color: hd.isCur ? Theme.accent : (hma.containsMouse ? Theme.hover : "transparent") }
                Column {
                    id: hcol
                    x: 8; y: 6; width: parent.width - 16; spacing: 2
                    Text { text: Tr.t("Page ") + hd.modelData.page; color: hd.isCur ? "white" : Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
                    Text {
                        width: parent.width; maximumLineCount: 2; wrapMode: Text.WordWrap; elide: Text.ElideRight
                        text: hd.modelData.ctx; color: hd.isCur ? Qt.rgba(1, 1, 1, 0.85) : Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                    }
                }
                MouseArea { id: hma; anchors.fill: parent; hoverEnabled: true; onClicked: v.pv.resIdx = hd.index }
            }
        }
        Text {
            visible: side.showResults
            x: 14; y: 12
            text: !v.pv ? "" : v.pv.searching ? Tr.t("Searching…") : v.pv.results.length + (v.pv.results.length === 1 ? " match" : " matches")
            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold
        }
    }

    ListView {
        id: pages
        visible: v.hasDoc
        anchors { left: side.visible ? side.right : parent.left; right: parent.right; top: bar.bottom; bottom: parent.bottom; topMargin: 10 }
        clip: true
        spacing: 16
        topMargin: 8; bottomMargin: 24
        cacheBuffer: 1200
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.AutoFlickIfNeeded
        model: v.hasDoc ? v.pv.pages : []
        contentWidth: Math.max(width, v.pv ? v.pv.maxW * v.pv.scale + 48 : width)
        onWidthChanged: if (v.pv) v.pv.viewW = width
        Component.onCompleted: if (v.pv) v.pv.viewW = width
        onContentYChanged: {
            const i = indexAt(contentX + width / 2, contentY + height * 0.3)
            if (i >= 0 && v.pv) v.pv.cur = i + 1
        }
        delegate: Item {
            id: pd
            required property var modelData
            required property int index
            width: Math.max(pages.width, pages.contentWidth)
            height: pp.height
            PdfPage {
                id: pp
                x: Math.max(24, (pages.width - width) / 2)
                pv: v.pv; page: pd.index + 1; size: pd.modelData
                zoomF: v.pv.scale; rot: v.pv.rot
            }
        }
        WheelHandler {
            acceptedModifiers: Qt.ControlModifier
            onWheel: e => v.pv.zoomBy(e.angleDelta.y > 0 ? 1.1 : 1 / 1.1)
        }
    }

    Text {
        anchors.centerIn: parent
        visible: v.pv && v.pv.loading
        text: Tr.t("Opening…")
        color: Theme.fg2; font.family: Theme.font; font.pixelSize: 14
    }
    Column {
        anchors.centerIn: parent
        visible: v.pv && !v.pv.loading && !v.hasDoc
        spacing: 14
        width: 360
        Icon { anchors.horizontalCenter: parent.horizontalCenter; name: v.pv && v.pv.error !== "" ? "info" : "doc"; size: 46; color: Theme.fg2; reactive: false }
        Text {
            width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
            text: v.pv && v.pv.error !== "" ? v.pv.error : Tr.t("Open a PDF to view it")
            color: Theme.fg; font.family: Theme.font; font.pixelSize: 16; font.weight: Font.DemiBold
        }
        MacBtn { anchors.horizontalCenter: parent.horizontalCenter; text: Tr.t("Open…"); tintOn: true; onClicked: v.pv.pick() }
        Item { width: 1; height: 6; visible: rec.count > 0 }
        Text { visible: rec.count > 0; text: Tr.t("Recent"); color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold; leftPadding: 10 }
        Column {
            width: parent.width
            Repeater {
                id: rec
                model: v.pv ? v.pv.recents.slice(0, 6) : []
                delegate: Item {
                    id: rd
                    required property var modelData
                    width: parent.width; height: 40
                    Rectangle { anchors.fill: parent; radius: 10; color: rma.containsMouse ? Theme.hover : "transparent" }
                    FileGlyph { x: 8; anchors.verticalCenter: parent.verticalCenter; size: 26; entry: ({ n: Fmt.base(rd.modelData), p: rd.modelData, dir: false }) }
                    Column {
                        x: 44; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 52
                        Text { width: parent.width; text: Fmt.base(rd.modelData); elide: Text.ElideMiddle; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody }
                        Text { width: parent.width; text: Fmt.dir(rd.modelData).replace(v.pv.home, "~"); elide: Text.ElideMiddle; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead }
                    }
                    MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true; onClicked: v.pv.load(rd.modelData) }
                }
            }
        }
    }
}
