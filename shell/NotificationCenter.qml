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

    property var openGroups: ({})
    function groupKey(n) { return (n.desktopEntry || n.appName || "").toString().toLowerCase().replace(/\.desktop$/, "") }
    function setGroup(k, on) { const o = Object.assign({}, openGroups); o[k] = on; openGroups = o }
    readonly property var rows: {
        const g = {}, order = [], out = []
        const at = n => { const t = times[n.id]; return t ? t.getTime() : Infinity }
        for (const n of list) {
            if (!n) continue
            const k = groupKey(n)
            if (!g[k]) { g[k] = []; order.push(k) }
            g[k].push(n)
        }
        for (const k of order) g[k].sort((a, b) => at(b) - at(a) || b.id - a.id)
        order.sort((a, b) => at(g[b][0]) - at(g[a][0]) || g[b][0].id - g[a][0].id)
        for (const k of order) {
            const ns = g[k], open = ns.length > 1 && openGroups[k] === true
            if (open) out.push({ id: "h" + k, n: null, key: k, name: ns[0].appName || "", more: 0, ns: ns })
            for (const n of open ? ns : ns.slice(0, 1)) out.push({ id: "n" + n.id, n: n, key: k, more: open ? 0 : ns.length - 1, ns: open ? [n] : ns })
        }
        return out
    }
    readonly property var rowIds: rows.map(r => r.id)
    readonly property var rowMap: { const o = {}; for (const r of rows) o[r.id] = r; return o }

    function buttons(n) {
        const a = []
        if (n && n.actions) for (const x of n.actions) if (x.identifier !== "default" && (x.text || "") !== "") a.push(x)
        return a.slice(0, 3)
    }
    component Buttons: Row {
        id: bs
        property var n: null
        property real room: 200
        readonly property var acts: nc.buttons(n)
        signal used()
        spacing: 6
        Repeater {
            model: bs.acts.length
            Rectangle {
                id: ab
                required property int index
                readonly property var a: bs.acts[index] || null
                width: Math.min(abT.implicitWidth + 24, (bs.room - 6 * (bs.acts.length - 1)) / bs.acts.length); height: 26; radius: 13
                color: Qt.rgba(1, 1, 1, abMa.pressed ? 0.34 : (abMa.containsMouse ? 0.26 : 0.16))
                Text {
                    id: abT
                    anchors.centerIn: parent; width: Math.min(implicitWidth, parent.width - 16)
                    elide: Text.ElideRight; textFormat: Text.PlainText
                    text: ab.a ? ab.a.text : ""; color: Theme.glassFg
                    font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                }
                MouseArea { id: abMa; anchors.fill: parent; hoverEnabled: true; onClicked: { const a = ab.a; bs.used(); if (a) a.invoke() } }
            }
        }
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
            const k = groupKey(n)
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

    property real pull: -1
    property real pull0: 0
    Connections {
        target: Trackpad
        function onEdgeBegin(open) {
            if (open === nc.shown || (open && !Trackpad.on("notifications"))) return
            pullAnim.stop()
            nc.pull0 = nc.pull = open ? 0 : 1
            if (open) nc.open()
        }
        function onEdgeMove(mm) { if (nc.pull >= 0 && !pullAnim.running) nc.pull = Math.max(0, Math.min(1, nc.pull0 + (nc.pull0 === 0 ? mm : -mm) / 28)) }
        function onEdgeEnd(v) {
            if (nc.pull < 0 || pullAnim.running) return
            const go = Math.abs(v) > 80 ? v > 0 : (nc.pull0 === 0 ? nc.pull > 0.4 : nc.pull < 0.6)
            pullAnim.to = go === (nc.pull0 === 0) ? 1 : 0
            pullAnim.start()
        }
    }
    NumberAnimation {
        id: pullAnim
        target: nc; property: "pull"; duration: 260; easing.type: Easing.OutCubic
        onFinished: { if (nc.pull < 0.5) nc.shown = false; nc.pull = -1 }
    }
    PanelWindow {
        visible: nc.pull >= 0
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "trackpad-shield"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    }

    function open() {
        banners = []
        openGroups = ({})
        shown = true
    }
    onShownChanged: {
        Trackpad.panelOpen = shown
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
                    readonly property bool acts: nc.buttons(nobj).length > 0
                    width: bcol.width
                    height: acts ? 114 : 78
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
                        running: !bnHov.hovered
                        interval: bn.crit ? 12000 : 5000
                        onTriggered: nc.dropBanner(bn.key)
                    }
                    HoverHandler { id: bnHov }
                    Connections {
                        target: bn.nobj
                        function onClosed() { nc.dropBanner(bn.key) }
                    }

                    Image {
                        x: 14; y: 17
                        width: 44; height: 44
                        source: nc.iconFor(bn.nobj)
                        sourceSize: Qt.size(88, 88)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        asynchronous: true
                    }
                    Column {
                        x: 70; width: parent.width - 70 - 40
                        y: (78 - height) / 2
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
                    Buttons { x: 70; y: 76; room: parent.width - 70 - 14; n: bn.nobj; onUsed: nc.dropBanner(bn.key) }
                    Rectangle {
                        anchors.right: parent.right; anchors.rightMargin: 10
                        anchors.top: parent.top; anchors.topMargin: 10
                        width: 22; height: 22; radius: 11
                        visible: bnHov.hovered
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
        margins { top: 38 }
        implicitWidth: (nc.wg ? nc.wg.ncW : 336) + 12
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

        Item { id: hit; width: panel.width; height: Math.min(win.height, pcol.height) }
        Item {
            id: panel
            width: parent.width - 12; height: parent.height
            x: nc.pull >= 0 ? (1 - nc.pull) * (width + 14) : 0
            property bool lensCtx: true
            property real glassVeil: Theme.reduceTransparency ? 0 : Math.max(0.7, Theme.glassVeil)
            property var lensSrc: Theme.refractWin ? wbd : backdrop
            property real lensBaseX: (win.screen ? win.screen.width : 1920) - win.width + panel.x
            property real lensBaseY: 38
            opacity: nc.pull >= 0 ? (nc.pull > 0 ? 1 : 0) : nc.shown ? 1 : 0
            scale: nc.pull >= 0 || nc.shown ? 1 : 0.95
            transformOrigin: Item.TopRight
            Behavior on opacity { enabled: nc.pull < 0; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Behavior on scale { enabled: nc.pull < 0; SpringAnimation { spring: Theme.springK; damping: Theme.springDamp; epsilon: 0.0005 } }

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
                        model: ScriptModel { values: nc.rowIds }

                        displaced: Transition {
                            NumberAnimation { properties: "y"; duration: 260; easing.type: Easing.OutCubic }
                            NumberAnimation { properties: "opacity,scale"; to: 1; duration: 160 }
                        }
                        add: Transition {
                            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220 }
                            NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: Theme.dur(320); easing.type: Theme.ease(Easing.OutBack) }
                        }

                        delegate: Item {
                            id: row
                            required property string modelData
                            required property int index
                            property var info: ({ n: null, key: "", more: 0, ns: [] })
                            readonly property var live: nc.rowMap[modelData]
                            onLiveChanged: if (live) info = live
                            readonly property var n: info.n
                            readonly property bool head: modelData[0] === "h"
                            readonly property real cardH: head ? 28 : nc.buttons(n).length > 0 ? 104 : 70
                            width: ListView.view.width
                            property bool leaving: false
                            property bool bulk: false
                            height: leaving ? 0 : cardH + (info.more > 0 ? 8 : 0)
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
                                ScriptAction { script: { if (!row.bulk && row.live) for (const n of Array.from(row.info.ns)) if (n) n.dismiss() } }
                            }
                            Connections {
                                target: nc
                                function onClearingChanged() { if (nc.clearing) { row.bulk = true; staggerT.start() } }
                            }
                            Timer { id: staggerT; interval: Math.max(0, Math.min(Math.round((row.y - nlist.contentY) / 74), 5)) * 45; onTriggered: row.leave() }

                            Item {
                                visible: row.head
                                width: parent.width; height: 28
                                Text {
                                    x: 12; anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 24 - lessR.width - 8; elide: Text.ElideRight
                                    text: row.head ? row.info.name || "" : ""
                                    color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Bold
                                }
                                Row {
                                    id: lessR
                                    anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6
                                    Rectangle {
                                        width: lessT.implicitWidth + 20; height: 22; radius: 11
                                        color: Qt.rgba(1, 1, 1, lessMa.containsMouse ? 0.26 : 0.16)
                                        Text { id: lessT; anchors.centerIn: parent; text: Tr.t("Show Less"); color: Theme.glassFg; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold }
                                        MouseArea { id: lessMa; anchors.fill: parent; hoverEnabled: true; onClicked: nc.setGroup(row.info.key, false) }
                                    }
                                    Rectangle {
                                        width: 22; height: 22; radius: 11
                                        color: gxMa.containsMouse ? Theme.danger : Qt.rgba(1, 1, 1, 0.16)
                                        Icon { anchors.centerIn: parent; name: "close"; size: 12; reactive: false; color: "white" }
                                        MouseArea { id: gxMa; anchors.fill: parent; hoverEnabled: true; onClicked: { const g = row.info; nc.setGroup(g.key, false); for (const n of Array.from(g.ns)) if (n) n.dismiss() } }
                                    }
                                }
                            }

                            Item {
                            id: card
                            visible: !row.head
                            width: parent.width; height: row.cardH

                            Item {
                                visible: row.info.more > 0
                                x: 12; y: parent.height; width: parent.width - 24; height: 6; clip: true
                                Rectangle { y: -30; width: parent.width; height: 36; radius: 16; color: Qt.rgba(1, 1, 1, 0.2) }
                            }
                            Rectangle {
                                anchors.fill: parent
                                radius: 18
                                color: Qt.rgba(1, 1, 1, 0.10)
                                opacity: rma.containsMouse ? 1 : 0.55
                                Behavior on opacity { NumberAnimation { duration: 100 } }
                            }
                            Image {
                                x: 12; y: 16
                                width: 38; height: 38
                                source: row.head ? "" : nc.iconFor(row.n)
                                sourceSize: Qt.size(76, 76)
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                asynchronous: true
                            }
                            Column {
                                x: 60; width: parent.width - 60 - 36
                                y: (70 - height) / 2
                                spacing: 1
                                Row {
                                    width: parent.width
                                    spacing: 6
                                    Text {
                                        width: Math.min(implicitWidth, parent.width - 70)
                                        elide: Text.ElideRight
                                        text: row.n ? (row.n.appName || "") : ""
                                        color: Theme.glassFg2
                                        font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
                                    }
                                    Text {
                                        text: nc.ago(row.n)
                                        color: Theme.glassFg2
                                        opacity: 0.8
                                        font.family: Theme.font; font.pixelSize: Theme.tSubhead
                                    }
                                }
                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: row.n ? row.n.summary : ""
                                    color: Theme.glassFg
                                    font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                                }
                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: row.n ? row.n.body : ""
                                    color: Theme.glassFg
                                    opacity: 0.85
                                    font.family: Theme.font; font.pixelSize: Theme.tCallout
                                }
                            }
                            MouseArea {
                                id: rma
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: { if (row.info.more > 0) nc.setGroup(row.info.key, true); else nc.activate(row.n, -1) }
                            }
                            Buttons { x: 60; y: 68; room: parent.width - 60 - 12; n: row.n }
                            Text {
                                visible: row.info.more > 0 && !rma.containsMouse && !rxma.containsMouse
                                anchors.right: parent.right; anchors.rightMargin: 14; y: 14
                                text: "+" + row.info.more; color: Theme.glassFg2
                                font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Bold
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
