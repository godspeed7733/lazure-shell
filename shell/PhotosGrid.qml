import QtQuick
import "fmt.js" as Fmt

Item {
    id: g
    property var ph: null
    property string selPath: ""
    property var selMap: ({})
    signal picked(string path, int mods)
    signal opened(string path)
    signal favToggled(string path)

    readonly property real gap: 2
    readonly property real pad: 10
    readonly property var sizesMain: [92, 128, 176, 256]
    readonly property var sizesYears: [52, 68, 92, 124]
    readonly property real target: ph ? (ph.grouping === "years" ? sizesYears : sizesMain)[ph.zoom] : 128
    readonly property int cols: Math.max(1, Math.floor((width - pad * 2 + gap) / (target + gap)))
    readonly property real cell: Math.floor((width - pad * 2 - (cols - 1) * gap) / cols)

    readonly property var rows: {
        if (!ph) return []
        const a = ph.filtered, out = []
        const mode = ph.grouping, c = cols
        if (mode === "all" || ph.section === "recents") {
            for (let i = 0; i < a.length; i += c) out.push({ k: "r", s: i, n: Math.min(c, a.length - i) })
            return out
        }
        let i = 0
        while (i < a.length) {
            const key = mode === "years" ? Fmt.year(a[i].t) : Fmt.monthKey(a[i].t)
            let j = i
            while (j < a.length && (mode === "years" ? Fmt.year(a[j].t) : Fmt.monthKey(a[j].t)) === key) j++
            const n = j - i
            out.push({ k: "h", title: mode === "years" ? "" + key : Fmt.monthTitle(a[i].t), sub: n + (n === 1 ? " item" : " items") })
            for (let s = i; s < j; s += c) out.push({ k: "r", s: s, n: Math.min(c, j - s) })
            i = j
        }
        return out
    }
    function reveal(p) {
        if (!ph) return
        const a = ph.filtered
        let idx = -1
        for (let i = 0; i < a.length; i++) if (a[i].p === p) { idx = i; break }
        if (idx < 0) return
        for (let r = 0; r < rows.length; r++) {
            const row = rows[r]
            if (row.k === "r" && idx >= row.s && idx < row.s + row.n) { lv.positionViewAtIndex(r, ListView.Contain); return }
        }
    }

    ListView {
        id: lv
        anchors.fill: parent
        clip: true
        boundsBehavior: Theme.bounce
        cacheBuffer: 600
        model: g.rows
        verticalLayoutDirection: ListView.TopToBottom
        delegate: Loader {
            id: dl
            required property var modelData
            required property int index
            width: lv.width
            sourceComponent: modelData.k === "h" ? hdrC : rowC
            Component {
                id: hdrC
                Item {
                    width: lv.width; height: dl.index === 0 ? 46 : 58
                    Row {
                        x: g.pad + 4; anchors.bottom: parent.bottom; anchors.bottomMargin: 8; spacing: 10
                        Text {
                            text: dl.modelData.title
                            color: Theme.fg; font.family: Theme.font; font.pixelSize: g.ph && g.ph.grouping === "years" ? 24 : 19; font.weight: Font.Bold
                        }
                        Text {
                            anchors.baseline: parent.children[0].baseline
                            text: dl.modelData.sub
                            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                    }
                }
            }
            Component {
                id: rowC
                Item {
                    width: lv.width; height: g.cell + g.gap
                    Row {
                        x: g.pad; spacing: g.gap
                        Repeater {
                            model: dl.modelData.n
                            delegate: Thumb {
                                required property int index
                                item: g.ph.filtered[dl.modelData.s + index]
                                size: g.cell
                            }
                        }
                    }
                }
            }
        }
    }

    component Thumb: Item {
        id: t
        property var item: null
        property real size: 100
        readonly property bool sel: !!item && g.selMap[item.p] === true
        readonly property bool fav: !!item && !!g.ph && g.ph.isFav(item.p)
        width: size; height: size
        Rectangle { anchors.fill: parent; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.05) }
        Image {
            id: im
            anchors.fill: parent
            source: !t.item ? "" : t.item.th ? "file://" + t.item.th : (t.item.v ? "" : "file://" + t.item.p)
            sourceSize: Qt.size(Math.min(360, t.size * 1.6), Math.min(360, t.size * 1.6))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true; smooth: true
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 140 } }
        }
        Icon { visible: im.status !== Image.Ready && !!t.item && t.item.v; anchors.centerIn: parent; name: "film"; size: 22; color: Theme.fg2; reactive: false }
        Rectangle {
            visible: !!t.item && t.item.v && t.size >= 60
            anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 5
            width: dur.implicitWidth + 10; height: 18; radius: 9
            color: Qt.rgba(0, 0, 0, 0.45)
            Text { id: dur; anchors.centerIn: parent; text: t.item ? Fmt.duration(t.item.d) : ""; color: "white"; font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.DemiBold }
        }
        Icon {
            visible: t.fav && t.size >= 60
            anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 6
            name: "heartFill"; size: 13; color: "white"; reactive: false
        }
        Rectangle {
            anchors.fill: parent
            visible: t.sel
            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
            border.width: 3; border.color: Theme.accent
        }
        Rectangle {
            visible: t.sel && Object.keys(g.selMap).length > 1 && t.size >= 48
            anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 6
            width: 20; height: 20; radius: 10
            color: Theme.accent; border.width: 1.5; border.color: "white"
            Icon { anchors.centerIn: parent; name: "check"; size: 11; color: "white"; reactive: false }
        }
        Rectangle { anchors.fill: parent; visible: tma.containsMouse && !t.sel; color: Qt.rgba(1, 1, 1, 0.08) }
        MouseArea {
            id: tma
            anchors.fill: parent; hoverEnabled: true
            onClicked: mouse => { if (t.item) g.picked(t.item.p, mouse.modifiers) }
            onDoubleClicked: if (t.item) g.opened(t.item.p)
        }
    }
}
