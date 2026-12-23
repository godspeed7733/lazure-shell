import QtQuick

Item {
    id: v
    property var st: null

    property string page: "discover"
    property string group: ""
    property string appId: ""
    property var history: []
    property var results: []
    property var confirm: null
    property bool wipe: false

    function snap() { return { page: page, group: group, appId: appId } }
    function push() { history = history.concat([snap()]).slice(-20) }
    function navTo(p, g) {
        search.text = ""
        history = []
        group = g || ""
        page = p
    }
    function go(p, g) {
        push()
        group = g || ""
        page = p
    }
    function openApp(id) {
        if (page !== "app" || appId !== id) push()
        appId = id
        page = "app"
        if (st) st.loadInfo(id)
    }
    function back() {
        if (history.length === 0) { search.text = ""; page = "discover"; return }
        const h = history[history.length - 1]
        history = history.slice(0, -1)
        if (page === "search") search.text = ""
        group = h.group; appId = h.appId; page = h.page
    }
    function askRemove(id, name) { wipe = false; confirm = { id: id, name: name } }
    function applyQuery() {
        const q = search.text.trim()
        if (q === "") { if (page === "search") back(); return }
        if (page !== "search") { push(); page = "search" }
        results = st ? st.search(q) : []
    }
    readonly property bool canBack: history.length > 0 || page === "search" || page === "app"
    readonly property string title: {
        switch (page) {
        case "discover":  return Tr.t("Discover")
        case "group":     return st ? st.groupTitle(group) : ""
        case "search":    return Tr.t("Results for “") + search.text.trim() + "”"
        case "installed": return Tr.t("Installed")
        case "updates":   return Tr.t("Updates")
        default:          return ""
        }
    }

    component SideItem: Item {
        id: si
        property string icon
        property string label
        property bool active: false
        property int badge: 0
        signal clicked()
        width: parent ? parent.width : 180
        height: 34
        Rectangle {
            anchors.fill: parent; radius: 10
            color: si.active ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22) : (sma.containsMouse ? Theme.hover : "transparent")
        }
        Icon { x: 10; anchors.verticalCenter: parent.verticalCenter; name: si.icon; size: 16; color: si.active ? Theme.accent : Theme.fg2; reactive: false }
        Text {
            x: 38; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 38 - (si.badge > 0 ? 36 : 10)
            text: si.label; elide: Text.ElideRight
            color: Theme.fg
            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: si.active ? Font.DemiBold : Font.Normal
        }
        Rectangle {
            visible: si.badge > 0
            anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter
            width: Math.max(20, bt.implicitWidth + 12); height: 20; radius: 10
            color: Theme.accent
            Text { id: bt; anchors.centerIn: parent; text: si.badge; color: "white"; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Bold }
        }
        MouseArea { id: sma; anchors.fill: parent; hoverEnabled: true; onClicked: si.clicked() }
    }

    Rectangle {
        id: side
        width: 224; height: parent.height
        color: Theme.dark ? Qt.rgba(0, 0, 0, 0.20) : Qt.rgba(1, 1, 1, 0.42)
        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08) }

        TrafficLights { x: 18; y: 16; z: 5; onClose: if (v.st) v.st.shown = false }
        MacField {
            id: search
            x: 14; y: 44; width: parent.width - 28
            placeholder: Tr.t("Search apps")
            onEdited: qT.restart()
            onAccepted: { qT.stop(); v.applyQuery() }
        }
        Timer { id: qT; interval: 140; onTriggered: v.applyQuery() }

        Column {
            x: 10; y: 94; width: parent.width - 20
            spacing: 2
            SideItem { icon: "tiling"; label: Tr.t("Discover"); active: v.page === "discover"; onClicked: v.navTo("discover") }
            SideItem { icon: "computer"; label: Tr.t("Installed"); active: v.page === "installed"; onClicked: v.navTo("installed") }
            SideItem { icon: "bolt"; label: Tr.t("Updates"); badge: v.st ? v.st.updateList.length : 0; active: v.page === "updates"; onClicked: v.navTo("updates") }
            Item { width: 1; height: 14 }
            Text {
                x: 10
                text: Tr.t("CATEGORIES"); color: Theme.fg2
                font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Bold; font.letterSpacing: 0.6
            }
            Item { width: 1; height: 4 }
            Repeater {
                model: v.st ? v.st.groups : []
                delegate: SideItem {
                    required property var modelData
                    width: parent.width
                    icon: modelData.icon; label: modelData.t
                    active: v.page === "group" && v.group === modelData.k
                    onClicked: v.navTo("group", modelData.k)
                }
            }
        }

        Text {
            anchors.left: parent.left; anchors.leftMargin: 20
            anchors.bottom: parent.bottom; anchors.bottomMargin: 16
            visible: !!v.st && v.st.ready
            text: Tr.t("Refresh catalog")
            color: rfa.containsMouse ? Theme.fg : Theme.fg2
            font.family: Theme.font; font.pixelSize: Theme.tCallout
            MouseArea { id: rfa; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; onClicked: v.st.refreshCatalog() }
        }
    }

    Item {
        id: content
        anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }

        Item {
            id: head
            width: parent.width; height: 64
            Rectangle {
                id: backBtn
                visible: v.canBack
                x: 24; anchors.verticalCenter: parent.verticalCenter
                width: 32; height: 32; radius: 16
                color: bma.containsMouse ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.16) : Theme.hover
                Icon { anchors.centerIn: parent; name: "back"; size: 14; color: Theme.fg; reactive: false }
                MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true; onClicked: v.back() }
            }
            Text {
                x: v.canBack ? 66 : 28
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 28
                text: v.title; color: Theme.fg; elide: Text.ElideRight
                font.family: Theme.font; font.pixelSize: 28; font.letterSpacing: Theme.tracking(28); font.weight: Font.Bold
            }
        }

        Loader {
            id: pg
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom }
            sourceComponent: v.page === "discover" ? discoverC
                           : v.page === "group" || v.page === "search" ? gridC
                           : v.page === "installed" || v.page === "updates" ? installedC
                           : v.page === "app" ? detailC : null
        }
        Component { id: discoverC; StoreDiscover { st: v.st; view: v } }
        Component {
            id: gridC
            StoreGrid {
                st: v.st; view: v
                items: v.page === "search" ? v.results : (v.st ? v.st.rankedIn(v.group, false) : [])
                emptyText: v.page === "search" ? Tr.t("No apps match your search") : Tr.t("Nothing here yet")
            }
        }
        Component { id: installedC; StoreInstalled { st: v.st; view: v; mode: v.page } }
        Component { id: detailC; StoreDetail { st: v.st; view: v; appId: v.appId } }

        Rectangle {
            anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom }
            visible: !!v.st && !v.st.ready && v.page !== "installed" && v.page !== "updates"
            color: "transparent"
            Column {
                anchors.centerIn: parent
                spacing: 16
                width: Math.min(420, parent.width - 60)
                Item {
                    visible: !v.st || v.st.setupError === ""
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 30; height: 30
                    Icon {
                        anchors.fill: parent; name: "spinner"; size: 30; color: Theme.fg2; reactive: false
                        RotationAnimator on rotation { from: 0; to: 360; duration: Theme.dur(1100); loops: Animation.Infinite; running: parent.visible }
                    }
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                    text: v.st && v.st.setupError !== "" ? v.st.setupError : (v.st && v.st.busy !== "" ? v.st.busy : Tr.t("Preparing the catalog…"))
                    color: Theme.fg2; font.family: Theme.font; font.pixelSize: 14
                }
                Rectangle {
                    visible: !!v.st && v.st.setupError !== ""
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 110; height: 34; radius: 17
                    color: Theme.accent
                    Text { anchors.centerIn: parent; text: Tr.t("Try again"); color: "white"; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold }
                    MouseArea { anchors.fill: parent; onClicked: v.st.refreshCatalog() }
                }
            }
        }
    }

    Rectangle {
        id: toast
        visible: opacity > 0
        opacity: v.st && v.st.toast !== "" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 200 } }
        anchors.horizontalCenter: content.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 22
        width: Math.min(content.width - 60, tt.implicitWidth + 36); height: 38; radius: 19
        color: Theme.dark ? Qt.rgba(0.22, 0.22, 0.24, 0.96) : Qt.rgba(0.12, 0.12, 0.13, 0.92)
        Text {
            id: tt
            anchors.centerIn: parent; width: parent.width - 28
            horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
            text: v.st ? v.st.toast : ""; color: "white"
            font.family: Theme.font; font.pixelSize: Theme.tBody
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: v.confirm !== null
        color: Qt.rgba(0, 0, 0, 0.38)
        MouseArea { anchors.fill: parent; onClicked: v.confirm = null }
        Rectangle {
            anchors.centerIn: parent
            width: 380; height: dlg.height + 44; radius: 22
            color: Theme.dark ? "#2a2a2e" : "#f5f5f7"
            border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)
            MouseArea { anchors.fill: parent }
            Column {
                id: dlg
                x: 22; y: 22; width: parent.width - 44
                spacing: 14
                Text {
                    width: parent.width; wrapMode: Text.WordWrap
                    text: v.confirm ? "Remove “" + v.confirm.name + "”?" : ""
                    color: Theme.fg; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.Bold
                }
                Text {
                    width: parent.width; wrapMode: Text.WordWrap
                    text: "The app is removed from this computer. Its settings and files are kept unless you choose to delete them too."
                    color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody
                }
                Item {
                    width: parent.width; height: 34
                    Text { anchors.verticalCenter: parent.verticalCenter; text: Tr.t("Also delete the app’s data"); color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody }
                    Toggle { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; scale: 0.8; checked: v.wipe; onToggled: v.wipe = !v.wipe }
                }
                Row {
                    spacing: 10; anchors.right: parent.right
                    Rectangle {
                        width: 96; height: 34; radius: 17; color: Theme.hover
                        Text { anchors.centerIn: parent; text: Tr.t("Cancel"); color: Theme.fg; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Medium }
                        MouseArea { anchors.fill: parent; onClicked: v.confirm = null }
                    }
                    Rectangle {
                        width: 96; height: 34; radius: 17; color: Theme.danger
                        Text { anchors.centerIn: parent; text: Tr.t("Remove"); color: "white"; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: { const c = v.confirm; v.confirm = null; if (c && v.st) v.st.remove(c.id, v.wipe) }
                        }
                    }
                }
            }
        }
    }
}
