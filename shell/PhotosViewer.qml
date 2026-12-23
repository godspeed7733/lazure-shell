import QtQuick
import Quickshell
import "fmt.js" as Fmt

Item {
    id: pv
    property var ph: null
    readonly property var it: ph ? ph.current : null
    signal closed()
    signal deleteAsked(string path)

    property real zoom: 1
    property real rot: 0
    property real panX: 0
    property real panY: 0
    function reset() { zoom = 1; rot = 0; panX = 0; panY = 0 }
    onItChanged: reset()
    onVisibleChanged: if (visible) keys.forceActiveFocus()
    function clampZoom(z) { return Math.max(1, Math.min(12, z)) }

    Rectangle { anchors.fill: parent; color: Theme.dark ? "#161617" : "#f2f2f4" }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Escape) pv.closed()
            else if (e.key === Qt.Key_Right) pv.ph.step(1)
            else if (e.key === Qt.Key_Left) pv.ph.step(-1)
            else if (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal) pv.zoom = pv.clampZoom(pv.zoom * 1.25)
            else if (e.key === Qt.Key_Minus) pv.zoom = pv.clampZoom(pv.zoom / 1.25)
            else if (e.key === Qt.Key_0) pv.reset()
            else if (e.key === Qt.Key_R) pv.rot += (e.modifiers & Qt.ShiftModifier) ? 90 : -90
            else if (e.key === Qt.Key_Period && pv.it) pv.ph.toggleFav(pv.it.p)
            else if (e.key === Qt.Key_I) pv.ph.infoOpen = !pv.ph.infoOpen
            else if (e.key === Qt.Key_Delete && pv.it) pv.deleteAsked(pv.it.p)
            else if (e.key === Qt.Key_Space && pv.it && pv.it.v && video.item) video.item.toggle()
            else return
            e.accepted = true
        }
    }

    Item {
        id: stage
        anchors { left: parent.left; right: info.visible ? info.left : parent.right; top: parent.top; bottom: parent.bottom; topMargin: 58 }
        clip: true

        Item {
            id: holder
            visible: !!pv.it && !pv.it.v
            width: stage.width; height: stage.height
            x: pv.panX; y: pv.panY
            scale: pv.zoom
            rotation: pv.rot
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Behavior on rotation { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Image {
                anchors.fill: parent; anchors.margins: 12
                visible: full.status !== Image.Ready
                source: pv.it && !pv.it.v && pv.it.th ? "file://" + pv.it.th : ""
                fillMode: Image.PreserveAspectFit; smooth: true
            }
            Image {
                id: full
                anchors.fill: parent; anchors.margins: 12
                source: pv.it && !pv.it.v ? "file://" + pv.it.p : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true; autoTransform: true; mipmap: true; smooth: true
                sourceSize.width: 4096; sourceSize.height: 4096
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: !!pv.it && !pv.it.v
            acceptedButtons: Qt.LeftButton
            cursorShape: pv.zoom > 1 ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
            property real px: 0
            property real py: 0
            onPressed: m => { px = m.x; py = m.y }
            onPositionChanged: m => { if (pressed && pv.zoom > 1) { pv.panX += m.x - px; pv.panY += m.y - py; px = m.x; py = m.y } }
            onDoubleClicked: { if (pv.zoom > 1) pv.reset(); else pv.zoom = 2.5 }
            onWheel: w => {
                if (w.modifiers & Qt.ControlModifier || Math.abs(w.angleDelta.y) >= Math.abs(w.angleDelta.x)) {
                    pv.zoom = pv.clampZoom(pv.zoom * (w.angleDelta.y > 0 ? 1.12 : 1 / 1.12))
                    if (pv.zoom === 1) { pv.panX = 0; pv.panY = 0 }
                }
            }
        }

        Loader {
            id: video
            anchors.fill: parent; anchors.margins: 12
            active: !!pv.it && pv.it.v && pv.visible
            source: "VideoView.qml"
            onLoaded: { item.path = Qt.binding(() => pv.it ? pv.it.p : "") }
        }
        Column {
            anchors.centerIn: parent
            visible: !!pv.it && pv.it.v && video.status === Loader.Error
            spacing: 14
            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(stage.width - 80, 560); height: width * 9 / 16
                source: pv.it && pv.it.th ? "file://" + pv.it.th : ""
                fillMode: Image.PreserveAspectFit
            }
            MacBtn {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Tr.t("Play in External Player"); icon: "play"; tintOn: true
                onClicked: Quickshell.execDetached(["sh", "-c",
                    'for p in celluloid mpv vlc totem; do command -v "$p" >/dev/null && exec "$p" "$1"; done; exec xdg-open "$1"', "_", pv.it.p])
            }
        }

        component Edge: Item {
            id: ed
            property bool isLeft: true
            width: 70; height: parent.height
            anchors.left: isLeft ? parent.left : undefined; anchors.right: isLeft ? undefined : parent.right
            visible: !!pv.ph && pv.ph.viewList.length > 1
            HoverHandler { id: hh }
            Rectangle {
                anchors.centerIn: parent
                width: 36; height: 36; radius: 18
                opacity: hh.hovered ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 140 } }
                color: Qt.rgba(0, 0, 0, 0.42)
                Icon { anchors.centerIn: parent; name: ed.isLeft ? "back" : "chevron"; size: 15; color: "white"; reactive: false }
                MouseArea { anchors.fill: parent; onClicked: pv.ph.step(ed.isLeft ? -1 : 1) }
            }
        }
        Edge { isLeft: true; visible: !!pv.ph && pv.ph.viewIdx > 0 && !(pv.it && pv.it.v) }
        Edge { isLeft: false; visible: !!pv.ph && pv.ph.viewIdx < pv.ph.viewList.length - 1 && !(pv.it && pv.it.v) }
    }

    Item {
        id: bar
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 12; rightMargin: 12; topMargin: 10 }
        height: 40
        Capsule {
            id: backC
            anchors.verticalCenter: parent.verticalCenter
            IconBtn { icon: "back"; onClicked: pv.closed() }
        }
        Column {
            anchors.centerIn: parent
            width: Math.min(420, parent.width - 400)
            Text {
                width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle
                text: pv.it ? (pv.it.t ? Fmt.longDate(pv.it.t) : Fmt.base(pv.it.p)) : ""
                color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
            }
            Text {
                width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle
                text: pv.it ? Fmt.base(pv.it.p) + (pv.ph.viewList.length > 1 ? "  ·  " + (pv.ph.viewIdx + 1) + " of " + pv.ph.viewList.length : "") : ""
                color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
            }
        }
        Row {
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Capsule {
                visible: !!pv.it && !pv.it.v
                IconBtn { icon: "zoomOut"; active: pv.zoom > 1; onClicked: { pv.zoom = pv.clampZoom(pv.zoom / 1.4); if (pv.zoom === 1) { pv.panX = 0; pv.panY = 0 } } }
                IconBtn { icon: "zoomIn"; active: pv.zoom < 12; onClicked: pv.zoom = pv.clampZoom(pv.zoom * 1.4) }
            }
            Capsule {
                IconBtn { icon: pv.it && pv.ph.isFav(pv.it.p) ? "heartFill" : "heart"; fg: pv.it && pv.ph.isFav(pv.it.p) ? Theme.pink : Theme.fg; onClicked: pv.ph.toggleFav(pv.it.p) }
                IconBtn { icon: "info"; on: pv.ph && pv.ph.infoOpen; onClicked: pv.ph.infoOpen = !pv.ph.infoOpen }
                IconBtn { icon: "rotateL"; visible: !!pv.it && !pv.it.v; onClicked: pv.rot -= 90 }
            }
            Capsule {
                IconBtn { icon: "lazdrop"; onClicked: if (pv.it) LocalIpc.run(["lazdrop", "share", pv.it.p]) }
                IconBtn { visible: Phone.connected; icon: "sendfile"; tip: Phone.sendLabel; onClicked: if (pv.it) Phone.share([pv.it.p]) }
            }
            Capsule {
                IconBtn { icon: "trash"; onClicked: pv.deleteAsked(pv.it.p) }
            }
        }
    }

    Rectangle {
        id: info
        visible: !!pv.ph && pv.ph.infoOpen && !!pv.it
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom; topMargin: 58; rightMargin: 8; bottomMargin: 8 }
        width: 260; radius: 16
        color: Theme.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.7)
        border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.05)
        Column {
            x: 16; y: 16; width: parent.width - 32
            spacing: 12
            Text {
                width: parent.width; wrapMode: Text.WrapAnywhere
                text: pv.it ? Fmt.base(pv.it.p) : ""
                color: Theme.fg; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold
            }
            component Kv: Column {
                property string k; property string val
                width: parent.width; spacing: 2; visible: val !== ""
                Text { text: parent.k; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead }
                Text { width: parent.width; text: parent.val; wrapMode: Text.WrapAnywhere; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tCallout }
            }
            Kv { k: Tr.t("Date"); val: pv.it && pv.it.t ? Fmt.longDate(pv.it.t) : "" }
            Kv { k: Tr.t("Dimensions"); val: pv.it && pv.it.w > 0 ? pv.it.w + " × " + pv.it.h + (pv.it.v ? "" : "  ·  " + (pv.it.w * pv.it.h / 1e6).toFixed(1) + " MP") : (full.status === Image.Ready ? full.implicitWidth + " × " + full.implicitHeight : "") }
            Kv { k: Tr.t("Duration"); val: pv.it && pv.it.v && pv.it.d > 0 ? Fmt.duration(pv.it.d) : "" }
            Kv { k: Tr.t("Size"); val: pv.it && pv.it.s >= 0 ? Fmt.size(pv.it.s) : "" }
            Kv { k: Tr.t("Kind"); val: pv.it ? Fmt.kind(pv.it.p, false) : "" }
            Kv { k: Tr.t("Album"); val: pv.it ? pv.it.a : "" }
            Kv { k: Tr.t("Location"); val: pv.it ? Fmt.dir(pv.it.p).replace(pv.ph.home, "~") : "" }
            Column {
                width: parent.width; spacing: 8; topPadding: 4
                MacBtn { text: Tr.t("Show in Files"); onClicked: pv.ph.showInFiles(pv.it.p) }
                MacBtn { visible: !!pv.it && !pv.it.v; text: Tr.t("Set as Wallpaper"); onClicked: pv.ph.setWallpaper(pv.it.p) }
            }
        }
    }
}
