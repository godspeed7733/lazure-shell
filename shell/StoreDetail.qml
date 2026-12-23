import QtQuick
import QtQuick.Effects
import Quickshell

Flickable {
    id: dt
    property var st: null
    property var view: null
    property string appId: ""
    readonly property var app: st ? st.entry(appId) : null
    readonly property var inst: st && st.installed[appId] !== undefined ? st.installed[appId] : null
    readonly property string title: app ? app.n : (inst ? inst.name : appId)
    readonly property var sizes: st && st.info[appId] !== undefined ? st.info[appId] : null
    readonly property real side: 28

    contentWidth: width
    contentHeight: col.height + 60
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick
    Component.onCompleted: if (st && app) st.loadInfo(appId)

    component Fact: Item {
        id: fa
        property string k
        property string v
        property bool link: false
        width: parent ? parent.width : 100
        height: visible ? Math.max(30, vt.implicitHeight + 14) : 0
        visible: v !== ""
        Text { x: 0; width: 120; anchors.verticalCenter: parent.verticalCenter; text: fa.k; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody }
        Text {
            id: vt
            x: 130; width: parent.width - 130; anchors.verticalCenter: parent.verticalCenter
            text: fa.v; wrapMode: Text.WrapAnywhere
            color: fa.link ? Theme.accent : Theme.fg
            font.family: Theme.font; font.pixelSize: Theme.tBody
            MouseArea { anchors.fill: parent; enabled: fa.link; cursorShape: Qt.PointingHandCursor; onClicked: Quickshell.execDetached(["xdg-open", fa.v]) }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.07) }
    }

    component Shot: Item {
        id: sh
        property url source
        width: 420; height: 236
        Rectangle { anchors.fill: parent; radius: 12; color: Theme.dark ? "#2c2c30" : "#e4e4e8"; visible: im.status !== Image.Ready }
        Image {
            id: im
            anchors.fill: parent; source: sh.source
            sourceSize.height: 472
            fillMode: Image.PreserveAspectCrop; asynchronous: true
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 250 } }
            layer.enabled: true
            layer.effect: MultiEffect { maskEnabled: true; maskSource: smask }
        }
        Rectangle { id: smask; anchors.fill: parent; radius: 12; visible: false; layer.enabled: true }
    }

    Column {
        id: col
        x: dt.side; y: 4
        width: dt.width - dt.side * 2
        spacing: 22

        Item {
            width: parent.width; height: 112
            StoreIcon { id: bi; app: dt.app; label: dt.title; iconName: dt.appId; size: 104 }
            Column {
                x: bi.width + 20; y: 4
                width: parent.width - x - getBox.width - 16
                spacing: 4
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: dt.title; color: Theme.fg
                    font.family: Theme.font; font.pixelSize: 28; font.letterSpacing: Theme.tracking(28); font.weight: Font.Bold
                }
                Row {
                    spacing: 8
                    Text {
                        visible: !!(dt.app && dt.app.d)
                        text: dt.app ? dt.app.d : ""; color: Theme.fg2
                        font.family: Theme.font; font.pixelSize: 14
                    }
                    Rectangle {
                        visible: !!(dt.app && dt.app.v)
                        anchors.verticalCenter: parent.verticalCenter
                        width: vtxt.implicitWidth + 14; height: 18; radius: 9
                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.2)
                        Text { id: vtxt; anchors.centerIn: parent; text: "Verified"; color: Theme.accent; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold }
                    }
                }
                Text {
                    width: parent.width
                    text: dt.app ? dt.app.s : ""; color: Theme.fg2
                    wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                    font.family: Theme.font; font.pixelSize: 14
                }
            }
            Row {
                id: getBox
                anchors.right: parent.right; y: 6
                spacing: 8
                StoreGet { st: dt.st; appId: dt.appId; big: true }
                Rectangle {
                    visible: dt.inst !== null && dt.inst.scope !== "system"
                    width: 34; height: 34; radius: 17
                    color: rm.containsMouse ? Qt.rgba(1, 0.27, 0.23, 0.22) : Theme.hover
                    Icon { anchors.centerIn: parent; name: "close"; size: 15; reactive: false; color: Theme.danger }
                    MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; onClicked: dt.view.askRemove(dt.appId, dt.title) }
                }
            }
        }

        Flickable {
            id: shots
            visible: !!(dt.app && dt.app.sc && dt.app.sc.length > 0)
            width: parent.width; height: visible ? 236 : 0
            contentWidth: shotRow.width
            contentHeight: 236
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.HorizontalFlick
            Row {
                id: shotRow
                spacing: 12
                Repeater {
                    model: dt.app && dt.app.sc ? dt.app.sc : []
                    delegate: Shot { required property string modelData; source: modelData }
                }
            }
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse
                onWheel: e => { shots.contentX = Math.max(0, Math.min(shots.contentWidth - shots.width, shots.contentX - e.angleDelta.y)) }
            }
        }

        Text {
            visible: !!(dt.app && dt.app.ds)
            width: parent.width
            text: dt.app ? dt.app.ds : ""
            color: Theme.fg; wrapMode: Text.WordWrap; lineHeight: 1.25
            font.family: Theme.font; font.pixelSize: 14
        }

        Column {
            width: parent.width
            Fact { k: "Developer"; v: dt.app ? (dt.app.d || "") : "" }
            Fact { k: "Version"; v: dt.inst && dt.inst.version !== "" ? dt.inst.version : (dt.app ? (dt.app.rv || "") : "") }
            Fact { k: "License"; v: dt.app ? (dt.app.l || "") : "" }
            Fact { k: "Download size"; v: dt.sizes ? dt.sizes.dl : "" }
            Fact { k: "Installed size"; v: dt.sizes ? dt.sizes.inst : "" }
            Fact { k: "Category"; v: dt.app && dt.st ? dt.st.groupTitle(dt.app.c[0]) : "" }
            Fact { k: "Website"; v: dt.app ? (dt.app.h || "") : ""; link: true }
            Fact { k: "Flatpak ID"; v: dt.appId }
        }
    }
}
