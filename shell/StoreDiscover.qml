import QtQuick

Flickable {
    id: d
    property var st: null
    property var view: null
    contentWidth: width
    contentHeight: col.height + 40
    clip: true
    boundsBehavior: Theme.bounce
    flickableDirection: Flickable.VerticalFlick

    readonly property real side: 28
    readonly property real inner: width - side * 2
    readonly property var featured: st ? st.topApps(3) : []
    readonly property var popular: st ? st.topApps(9).slice(3) : []

    readonly property var sections: {
        const out = []
        if (!st) return out
        for (const g of st.groups) {
            const items = st.rankedIn(g.k, true)
            if (items.length >= 4) out.push({ k: g.k, t: g.t, items: items.slice(0, 6) })
        }
        return out
    }

    Column {
        id: col
        x: d.side; y: 4
        width: d.inner
        spacing: 26

        Row {
            id: hero
            visible: d.featured.length > 0
            width: parent.width
            spacing: 14
            Repeater {
                model: d.featured
                delegate: Item {
                    id: hc
                    required property var modelData
                    required property int index
                    width: (hero.width - hero.spacing * 2) / 3
                    height: 196
                    readonly property real hue: {
                        let h = 0
                        const s = modelData.n
                        for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) % 360
                        return h / 360
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: 22
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.hsla(hc.hue, 0.55, Theme.dark ? 0.30 : 0.66, 1) }
                            GradientStop { position: 1; color: Qt.hsla((hc.hue + 0.08) % 1, 0.6, Theme.dark ? 0.18 : 0.52, 1) }
                        }
                    }
                    Rectangle { anchors.fill: parent; radius: 22; color: hma.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent" }
                    MouseArea { id: hma; anchors.fill: parent; hoverEnabled: true; onClicked: d.view.openApp(hc.modelData.id) }
                    StoreIcon { id: hi; app: hc.modelData; size: 68; x: 18; y: 18 }
                    Text {
                        x: 18; y: 100; width: parent.width - 36
                        text: hc.modelData.n; color: "white"; elide: Text.ElideRight
                        font.family: Theme.font; font.pixelSize: 19; font.weight: Font.Bold
                    }
                    Text {
                        x: 18; y: 126; width: parent.width - 36
                        text: hc.modelData.s; color: Qt.rgba(1, 1, 1, 0.8)
                        elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.WordWrap
                        font.family: Theme.font; font.pixelSize: Theme.tCallout
                    }
                    StoreGet {
                        st: d.st; appId: hc.modelData.id; onColor: true
                        x: parent.width - width - 16; y: 22
                    }
                }
            }
        }

        Column {
            visible: d.popular.length > 0
            width: parent.width
            spacing: 12
            Text { text: "Popular"; color: Theme.fg; font.family: Theme.font; font.pixelSize: 20; font.weight: Font.Bold }
            Grid {
                columns: 2; spacing: 12
                width: parent.width
                Repeater {
                    model: d.popular
                    delegate: StoreTile {
                        required property var modelData
                        width: (parent.width - 12) / 2
                        st: d.st; view: d.view; app: modelData
                    }
                }
            }
        }

        Repeater {
            model: d.sections
            delegate: Column {
                id: sec
                required property var modelData
                width: col.width
                spacing: 12
                Item {
                    width: parent.width; height: 28
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: sec.modelData.t; color: Theme.fg
                        font.family: Theme.font; font.pixelSize: 20; font.weight: Font.Bold
                    }
                    Text {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: "See all"; color: Theme.accent
                        font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                        MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: d.view.go("group", sec.modelData.k) }
                    }
                }
                Grid {
                    columns: 2; spacing: 12
                    width: parent.width
                    Repeater {
                        model: sec.modelData.items
                        delegate: StoreTile {
                            required property var modelData
                            width: (col.width - 12) / 2
                            st: d.st; view: d.view; app: modelData
                        }
                    }
                }
            }
        }
    }
}
