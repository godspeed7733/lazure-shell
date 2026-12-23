import QtQuick

Item {
    id: il
    property var st: null
    property var view: null
    property string mode: "installed"
    readonly property bool upd: mode === "updates"
    readonly property var rows: !st ? [] : (upd ? st.updateList : st.installedList)
    readonly property real side: 28

    function fmtDisk(kb) {
        if (kb < 0) return ""
        const mb = kb / 1024
        return mb >= 1024 ? (mb / 1024).toFixed(1) + " GB" : Math.round(mb) + " MB"
    }
    Component.onCompleted: if (!upd && st) st.loadDisk()

    Item {
        id: head
        x: il.side; width: parent.width - il.side * 2; height: 44
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - actions.width - 12
            elide: Text.ElideRight
            color: Theme.fg2
            font.family: Theme.font; font.pixelSize: Theme.tBody
            text: il.upd
                ? (il.st && il.st.checkingUpdates ? "Checking for updates…" : il.rows.length === 0 ? "" : il.rows.length + (il.rows.length === 1 ? " update available" : " updates available"))
                : il.rows.length + (il.rows.length === 1 ? " app" : " apps")
                  + (il.st && il.st.diskKB >= 0 ? " · Flatpak uses " + il.fmtDisk(il.st.diskKB) : "")
        }
        Row {
            id: actions
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Rectangle {
                visible: il.upd && il.rows.length > 0
                width: ua.implicitWidth + 28; height: 30; radius: 15
                color: Theme.accent
                Text { id: ua; anchors.centerIn: parent; text: "Update All"; color: "white"; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold }
                MouseArea { anchors.fill: parent; onClicked: il.st.updateAll() }
            }
            Rectangle {
                width: ck.implicitWidth + 28; height: 30; radius: 15
                color: cma.containsMouse ? Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.16) : Theme.hover
                Text {
                    id: ck; anchors.centerIn: parent
                    text: il.upd ? "Check again" : "Remove unused runtimes"
                    color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                }
                MouseArea {
                    id: cma; anchors.fill: parent; hoverEnabled: true
                    onClicked: { if (il.upd) il.st.checkUpdates(); else il.st.cleanUnused() }
                }
            }
        }
    }

    ListView {
        id: lv
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom }
        anchors.leftMargin: il.side; anchors.rightMargin: il.side
        model: il.rows
        spacing: 8
        clip: true
        boundsBehavior: Theme.bounce
        footer: Item { height: 24 }
        delegate: Item {
            id: row
            required property var modelData
            readonly property var app: il.st ? il.st.entry(modelData.id) : null
            width: ListView.view.width
            height: 68
            Rectangle {
                anchors.fill: parent; radius: 14
                color: Theme.dark ? Qt.rgba(1, 1, 1, rma.containsMouse ? 0.10 : 0.06) : Qt.rgba(1, 1, 1, rma.containsMouse ? 0.85 : 0.6)
                border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.05)
            }
            MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true; onClicked: il.view.openApp(row.modelData.id) }
            StoreIcon {
                id: ri
                app: row.app; label: row.modelData.name; iconName: row.modelData.id
                size: 44; x: 14; anchors.verticalCenter: parent.verticalCenter
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                x: ri.x + ri.width + 12
                width: Math.max(10, row.width - x - btns.width - 24)
                spacing: 2
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: row.modelData.name; color: Theme.fg
                    font.family: Theme.font; font.pixelSize: 14; font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: (row.modelData.version !== "" ? (il.upd ? "Update to " : "Version ") + row.modelData.version + " · " : "")
                          + (!il.upd && row.modelData.scope === "system" ? "Installed system-wide" : row.modelData.id)
                    color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                }
            }
            Row {
                id: btns
                anchors.right: parent.right; anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                StoreGet { st: il.st; appId: row.modelData.id; anchors.verticalCenter: parent.verticalCenter }
                Rectangle {
                    visible: !il.upd && row.modelData.scope !== "system"
                    anchors.verticalCenter: parent.verticalCenter
                    width: 78; height: 28; radius: 14
                    readonly property bool busyNow: il.st && il.st.stateOf(row.modelData.id) !== "installed" && il.st.stateOf(row.modelData.id) !== "update"
                    opacity: busyNow ? 0.4 : 1
                    color: rmv.containsMouse ? Qt.rgba(1, 0.27, 0.23, 0.22) : Theme.hover
                    Text { anchors.centerIn: parent; text: "Remove"; color: Theme.danger; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold }
                    MouseArea {
                        id: rmv; anchors.fill: parent; hoverEnabled: true
                        onClicked: if (!parent.busyNow) il.view.askRemove(row.modelData.id, row.modelData.name)
                    }
                }
            }
        }
    }
    Text {
        visible: il.rows.length === 0 && !(il.upd && il.st && il.st.checkingUpdates)
        anchors.centerIn: parent
        text: il.upd ? "Everything is up to date" : "No apps installed from the Store yet"
        color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tTitle3
    }
}
