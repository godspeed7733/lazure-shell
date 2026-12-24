import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Notifications

Scope {
    id: nc

    property bool shown: false
    readonly property bool dnd: Focus.active
    property double closedAt: 0
    property var wg: null
    Binding { target: nc.wg; property: "ncOpen"; value: win.visible; when: nc.wg !== null }
    property var banners: []
    property var times: ({})
    property var badged: ({})

    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/lazure-settings"
    readonly property var list: server.trackedNotifications.values
    readonly property int total: list.length

    NotificationServer {
        id: server
        keepOnReload: true
        actionsSupported: true
        bodySupported: true
        imageSupported: true

        onNotification: n => {
            n.tracked = true
            const t = nc.times
            t[n.id] = new Date()
            nc.times = t
            ScreenTime.noteNotification(n)
            nc.pushBanner(n)
        }
    }

    function pushBanner(n) {
        if (shown || ScreenTime.locked) return
        if (dnd && n.urgency !== NotificationUrgency.Critical && !Focus.allows(n)) return
        banners = banners.concat([{ k: ++seq, n: n }]).slice(-4)
    }
    property var leaving: []
    property int seq: 0
    function dropBanner(k) {
        if (k === undefined || k === null || k < 0 || leaving.indexOf(k) >= 0) return
        leaving = leaving.concat([k])
    }
    function finalDrop(k) {
        banners = banners.filter(b => b && b.k !== k)
        leaving = leaving.filter(x => x !== k)
    }

    function defaultAction(n) {
        if (!n || !n.actions) return null
        for (const a of n.actions) if (a.identifier === "default") return a
        return n.actions.length === 1 ? n.actions[0] : null
    }
    function activate(n, k) {
        if (n) {
            const a = defaultAction(n)
            if (a) a.invoke()
        }
        dropBanner(k)
        if (n) n.dismiss()
    }
    function clearAll() {
        const all = Array.from(list)
        for (const n of all) n.dismiss()
        banners = []
    }
    property bool clearing: false
    property bool clearFold: false
    property var clearSet: []
    function clearAllAnimated() {
        if (clearing) return
        if (total === 0 || !shown) { clearAll(); return }
        clearSet = Array.from(list)
        clearing = true
        clearAnim.restart()
    }
    SequentialAnimation {
        id: clearAnim
        PauseAnimation { duration: Math.min(Math.max(nc.clearSet.length - 1, 0), 5) * 45 + 230 }
        ScriptAction { script: nc.clearFold = true }
        PauseAnimation { duration: 280 }
        ScriptAction { script: {
            for (const n of Array.from(nc.list)) if (nc.clearSet.indexOf(n) >= 0) n.dismiss()
            nc.clearSet = []; nc.clearing = false; nc.clearFold = false
        } }
    }

    function iconFor(n) {
        if (!n) return ""
        if (n.image && n.image !== "") return n.image
        const a = n.appIcon
        if (a && a !== "") {
            if (a.startsWith("/")) return "file://" + a
            return Quickshell.iconPath(a, "dialog-information")
        }
        const key = n.desktopEntry || n.appName
        if (key) {
            const e = DesktopEntries.heuristicLookup(key)
            if (e && e.icon) return Quickshell.iconPath(e.icon, "dialog-information")
        }
        return Quickshell.iconPath("dialog-information")
    }
    function ago(n) {
        const t = n ? times[n.id] : null
        if (!t) return ""
        const m = Math.floor((Date.now() - t.getTime()) / 60000)
        if (m < 1) return Tr.t("now")
        if (m < 60) return m + "m ago"
        return Qt.formatTime(t, "HH:mm")
    }

    function setDnd(v) {
        if (v) { Focus.set("dnd", 0); banners = [] }
        else Focus.off()
    }
    onDndChanged: { badgeTimer.restart(); if (dnd) banners = banners.filter(b => b && b.n && (b.n.urgency === NotificationUrgency.Critical || Focus.allows(b.n))) }
    IpcHandler {
        target: "focus"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { Focus.toggle() }
        function off(): void { Focus.off() }
        function set(mode: string, minutes: int): void { Focus.set(mode, minutes > 0 ? Date.now() + minutes * 60000 : 0) }
        function current(): string { return Focus.mode }
    }

    Connections {
        target: server.trackedNotifications
        function onValuesChanged() { badgeTimer.restart() }
    }
    Timer { id: badgeTimer; interval: 200; onTriggered: { nc.syncBadges(); nc.syncUnseen() } }

    function syncUnseen() {
        const out = []
        for (const n of list) {
            const t = times[n.id]
            if (!n || n.transient || !t || t.getTime() <= NotifFeed.seenAt) continue
            if (dnd && n.urgency !== NotificationUrgency.Critical && !Focus.allows(n)) continue
            out.push({ id: n.id, app: n.appName || "", title: NotifFeed.plain(n.summary), body: NotifFeed.plain(n.body), icon: iconFor(n), at: t.getTime() })
        }
        NotifFeed.unseen = out.sort((a, b) => b.at - a.at)
    }

    function syncBadges() {
        const cnt = {}
        for (const n of list) {
            const k = (n.desktopEntry || n.appName || "").toString().toLowerCase().replace(/\.desktop$/, "")
            if (k === "") continue
            cnt[k] = (cnt[k] || 0) + 1
        }
        for (const k in cnt)
            if (badged[k] !== cnt[k])
                LocalIpc.run(["dock", "setBadge", k, String(cnt[k])])
        for (const k in badged)
            if (!cnt[k])
                LocalIpc.run(["dock", "clearBadge", k])
        badged = cnt
    }

    function open() {
        banners = []
        shown = true
    }
    onShownChanged: {
        LocalIpc.setOpen("notifcenter", shown)
        if (shown) grabTimer.restart()
        else { grab.active = false; closedAt = Date.now() }
        NotifFeed.markSeen()
    }

    IpcHandler {
        target: "notifcenter"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void {
            if (nc.shown) nc.shown = false
            else if (Date.now() - nc.closedAt > 300) nc.open()
        }
        function open(): void { nc.open() }
        function close(): void { nc.shown = false }
        function toggleDnd(): void { Focus.toggle() }
        function dnd(): bool { return nc.dnd }
        function count(): int { return nc.total }
        function clear(): void { nc.clearAll() }
    }

    PanelWindow {
        id: bwin
        visible: nc.banners.length > 0
        anchors { top: true; right: true }
        margins { top: 44; right: 12 }
        implicitWidth: 380
        implicitHeight: Math.max(1, bcol.implicitHeight)
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-banner"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Backdrop { id: bbackdrop; active: !Theme.refractWin; screenW: bwin.screen ? bwin.screen.width : 1920; screenH: bwin.screen ? bwin.screen.height : 1080 }
        WindowBackdrop {
            id: bwbd
            active: bwin.visible
            screenW: bwin.screen ? bwin.screen.width : 1920; screenH: bwin.screen ? bwin.screen.height : 1080
            screenX: bwin.screen ? bwin.screen.x : 0; screenY: bwin.screen ? bwin.screen.y : 0
            roi: Qt.rect(screenW - 12 - bwin.width, 44, bwin.width, Math.max(1, bwin.height))
        }

        Column {
            id: bcol
            width: parent.width
            spacing: 8
            property bool lensCtx: true
            property real glassVeil: Theme.reduceTransparency ? 0 : Math.max(0.7, Theme.glassVeil)
            property var lensSrc: Theme.refractWin ? bwbd : bbackdrop
            property real lensBaseX: (bwin.screen ? bwin.screen.width : 1920) - 12 - bwin.width
            property real lensBaseY: 44

            Repeater {
                model: nc.banners

                delegate: Glass {
                    id: bn
                    fill: Theme.glassCC
                    required property var modelData
                    readonly property var nobj: modelData ? modelData.n : null
                    readonly property bool crit: nobj ? nobj.urgency === NotificationUrgency.Critical : false
                    width: bcol.width
                    height: 78
                    radius: 22
                    hovered: bma.containsMouse

                    property bool vis: false
                    property bool gone: false
                    readonly property int key: modelData ? modelData.k : -1
                    readonly property bool out: nc.leaving.indexOf(key) >= 0
                    Component.onCompleted: { vis = true; if (!nobj) nc.dropBanner(key) }
                    onNobjChanged: if (!nobj) nc.dropBanner(key)
                    onOutChanged: if (out) gone = true
                    x: (vis && !gone) ? 0 : 120
                    opacity: (vis && !gone) ? 1 : 0
                    Behavior on x {
                        NumberAnimation {
                            duration: bn.gone ? 220 : 420
                            easing.type: bn.gone ? Easing.InCubic : Easing.OutBack
                            easing.overshoot: 0.9
                        }
                    }
                    Behavior on opacity { NumberAnimation { duration: bn.gone ? 180 : 220; easing.type: Easing.OutCubic } }
                    Timer { running: bn.gone; interval: 260; onTriggered: nc.finalDrop(bn.key) }

                    Timer {
                        running: !bma.containsMouse
                        interval: bn.crit ? 12000 : 5000
                        onTriggered: nc.dropBanner(bn.key)
                    }
                    Connections {
                        target: bn.nobj
                        function onClosed() { nc.dropBanner(bn.key) }
                    }

                    Image {
                        x: 14; anchors.verticalCenter: parent.verticalCenter
                        width: 44; height: 44
                        source: nc.iconFor(bn.nobj)
                        sourceSize: Qt.size(88, 88)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        asynchronous: true
                    }
                    Column {
                        x: 70; width: parent.width - 70 - 40
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: bn.nobj ? (bn.nobj.appName || "") : ""
                            color: Theme.glassFg2
                            font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                        }
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: bn.nobj ? bn.nobj.summary : ""
                            color: Theme.glassFg
                            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                        }
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            text: bn.nobj ? bn.nobj.body : ""
                            color: Theme.glassFg
                            opacity: 0.85
                            font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                    }

                    MouseArea {
                        id: bma
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: nc.activate(bn.nobj, bn.key)
                    }
                    Rectangle {
                        anchors.right: parent.right; anchors.rightMargin: 10
                        anchors.top: parent.top; anchors.topMargin: 10
                        width: 22; height: 22; radius: 11
                        visible: bma.containsMouse || xma.containsMouse
                        color: xma.containsMouse ? Theme.danger : Qt.rgba(0.15, 0.15, 0.17, 0.85)
                        Icon { anchors.centerIn: parent; name: "close"; size: 12; reactive: false; color: "white" }
                        MouseArea {
                            id: xma
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: { nc.dropBanner(bn.key); if (bn.nobj) bn.nobj.dismiss() }
                        }
                    }
                }
            }
        }
    }

    PanelWindow {
        id: win
        visible: nc.shown || panel.opacity > 0.01
        anchors { top: true; right: true }
        margins { top: 38; right: 12 }
        implicitWidth: nc.wg ? nc.wg.ncW : 336
        implicitHeight: (win.screen ? win.screen.height : 1080) - 38 - 12
        mask: Region { item: hit }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell-center"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        HyprlandFocusGrab {
            id: grab
            windows: [win]
            active: false
            onCleared: nc.shown = false
        }
        Timer {
            id: grabTimer
            interval: 120
            onTriggered: if (nc.shown && win.visible) grab.active = true
        }

        Item { anchors.fill: parent; focus: true; Keys.onEscapePressed: nc.shown = false }

        Backdrop { id: backdrop; active: !Theme.refractWin; screenW: win.screen ? win.screen.width : 1920; screenH: win.screen ? win.screen.height : 1080 }
        WindowBackdrop {
            id: wbd
            active: win.visible
            screenW: win.screen ? win.screen.width : 1920; screenH: win.screen ? win.screen.height : 1080
            screenX: win.screen ? win.screen.x : 0; screenY: win.screen ? win.screen.y : 0
        }

        Item { id: hit; width: win.width; height: Math.min(win.height, pcol.height) }
        Item {
            id: panel
            anchors.fill: parent
            property bool lensCtx: true
            property real glassVeil: Theme.reduceTransparency ? 0 : Math.max(0.7, Theme.glassVeil)
            property var lensSrc: Theme.refractWin ? wbd : backdrop
            property real lensBaseX: (win.screen ? win.screen.width : 1920) - 12 - win.width
            property real lensBaseY: 38
            opacity: nc.shown ? 1 : 0
            scale: nc.shown ? 1 : 0.95
            transformOrigin: Item.TopRight
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on scale { SpringAnimation { spring: Theme.springK; damping: Theme.springDamp; epsilon: 0.0005 } }

            Flickable {
                anchors.fill: parent
                contentHeight: pcol.height
                interactive: contentHeight > height
                boundsBehavior: Theme.bounce

            Column {
                id: pcol
                width: panel.width
                spacing: 16

                Glass {
                    fill: Theme.glassCC
                    width: parent.width
                    height: 60 + (nc.total === 0 || nc.clearFold ? 70 : Math.max(70, Math.min(nlist.contentHeight, 340))) + 10
                    Behavior on height { enabled: nc.clearing; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                    radius: 28

                    Text {
                        x: 22; y: 18
                        text: Tr.t("Notifications")
                        color: Theme.glassFg
                        font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
                    }
                    Icon {
                        x: 130; y: 20
                        visible: nc.dnd
                        name: Focus.icon; size: 14; color: Theme.glassFg2
                    }
                    Text {
                        anchors.right: parent.right; anchors.rightMargin: 22
                        y: 20
                        visible: opacity > 0.01
                        opacity: nc.total > 0 && !nc.clearing ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                        text: Tr.t("Clear All")
                        color: clearMa.containsMouse ? Theme.glassFg : Theme.glassFg2
                        font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                        MouseArea {
                            id: clearMa
                            anchors.fill: parent; anchors.margins: -6
                            hoverEnabled: true
                            onClicked: nc.clearAllAnimated()
                        }
                    }

                    Text {
                        x: 0; y: 60
                        width: parent.width; height: 70
                        visible: opacity > 0.01
                        opacity: nc.total === 0 || nc.clearFold ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: nc.dnd ? Focus.name + " · " + Focus.untilText() : Tr.t("No Notifications")
                        color: Theme.glassFg2
                        font.family: Theme.font; font.pixelSize: Theme.tBody
                    }

                    ListView {
                        id: nlist
                        x: 10; y: 56
                        width: parent.width - 20
                        height: Math.min(contentHeight, 340)
                        clip: true
                        spacing: 4
                        boundsBehavior: Theme.bounce
                        interactive: contentHeight > 340
                        enabled: !nc.clearing
                        model: server.trackedNotifications

                        displaced: Transition { NumberAnimation { properties: "y"; duration: 220; easing.type: Easing.OutCubic } }

                        delegate: Item {
                            id: row
                            required property var modelData
                            required property int index
                            width: ListView.view.width
                            property bool leaving: false
                            property bool bulk: false
                            height: leaving ? 0 : 70
                            Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.InOutCubic } }
                            clip: leaving
                            function leave() {
                                if (leaving) return
                                slide.start()
                            }
                            SequentialAnimation {
                                id: slide
                                ParallelAnimation {
                                    NumberAnimation { target: card; property: "x"; to: row.width * 0.6; duration: 220; easing.type: Easing.InCubic }
                                    NumberAnimation { target: card; property: "opacity"; to: 0; duration: 220 }
                                }
                                ScriptAction { script: if (!row.bulk) row.leaving = true }
                                PauseAnimation { duration: 210 }
                                ScriptAction { script: { if (!row.bulk && row.modelData) row.modelData.dismiss() } }
                            }
                            Connections {
                                target: nc
                                function onClearingChanged() { if (nc.clearing) { row.bulk = true; staggerT.start() } }
                            }
                            Timer { id: staggerT; interval: Math.max(0, Math.min(Math.round((row.y - nlist.contentY) / 74), 5)) * 45; onTriggered: row.leave() }

                            Item {
                            id: card
                            width: parent.width; height: 70

                            Rectangle {
                                anchors.fill: parent
                                radius: 18
                                color: Qt.rgba(1, 1, 1, 0.10)
                                opacity: rma.containsMouse ? 1 : 0.55
                                Behavior on opacity { NumberAnimation { duration: 100 } }
                            }
                            Image {
                                x: 12; anchors.verticalCenter: parent.verticalCenter
                                width: 38; height: 38
                                source: nc.iconFor(row.modelData)
                                sourceSize: Qt.size(76, 76)
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                asynchronous: true
                            }
                            Column {
                                x: 60; width: parent.width - 60 - 36
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1
                                Row {
                                    width: parent.width
                                    spacing: 6
                                    Text {
                                        width: Math.min(implicitWidth, parent.width - 70)
                                        elide: Text.ElideRight
                                        text: row.modelData ? (row.modelData.appName || "") : ""
                                        color: Theme.glassFg2
                                        font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                                    }
                                    Text {
                                        text: nc.ago(row.modelData)
                                        color: Theme.glassFg2
                                        opacity: 0.8
                                        font.family: Theme.font; font.pixelSize: Theme.tSubhead
                                    }
                                }
                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: row.modelData ? row.modelData.summary : ""
                                    color: Theme.glassFg
                                    font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                                }
                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: row.modelData ? row.modelData.body : ""
                                    color: Theme.glassFg
                                    opacity: 0.85
                                    font.family: Theme.font; font.pixelSize: Theme.tCallout
                                }
                            }
                            MouseArea {
                                id: rma
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: nc.activate(row.modelData, -1)
                            }
                            Rectangle {
                                anchors.right: parent.right; anchors.rightMargin: 10
                                anchors.top: parent.top; anchors.topMargin: 10
                                width: 22; height: 22; radius: 11
                                visible: rma.containsMouse || rxma.containsMouse
                                color: rxma.containsMouse ? Theme.danger : Qt.rgba(0.15, 0.15, 0.17, 0.85)
                                Icon { anchors.centerIn: parent; name: "close"; size: 12; reactive: false; color: "white" }
                                MouseArea {
                                    id: rxma
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: row.leave()
                                }
                            }
                            }
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: nc.wg ? nc.wg.ncPlaces.h : 0
                    visible: win.visible && height > 0
                    Repeater {
                        model: ScriptModel { values: nc.wg ? nc.wg.ncIds : [] }
                        delegate: WidgetCard {
                            required property string modelData
                            readonly property var it: { for (const i of nc.wg.ncItems) if (i.id === modelData) return i; return { id: modelData, s: 0 } }
                            readonly property var cell: nc.wg.ncCell(modelData, it.s)
                            readonly property var pl: nc.wg.ncPlaces.p[modelData] || { x: 0, y: 0 }
                            w: nc.wg; kind: modelData
                            veil: Theme.reduceTransparency ? 0 : Math.max(0.7, Theme.widgetVeil, Theme.glassVeil)
                            x: pl.x; y: pl.y
                            width: cell.w; height: cell.h
                            faceW: cell.fw; faceH: cell.fh
                        }
                    }
                }
                Item {
                    width: parent.width; height: 30
                    Glass {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: edT.implicitWidth + 32; height: 30; radius: 15
                        fill: Theme.glassCC
                        hovered: edMa.containsMouse; pressed: edMa.pressed
                        Text {
                            id: edT
                            anchors.centerIn: parent
                            text: Tr.t("Edit Widgets"); color: Theme.glassFg
                            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                        }
                        MouseArea {
                            id: edMa
                            anchors.fill: parent; hoverEnabled: true
                            onClicked: { nc.shown = false; nc.wg.editNotif() }
                        }
                    }
                }
            }
            }
        }
    }
}
