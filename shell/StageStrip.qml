import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: ss

    LazyLoader {
        active: Stage.on
        PanelWindow {
            id: strip
            readonly property var mon: Hyprland.focusedMonitor
            screen: {
                const n = mon ? mon.name : ""
                for (const s of Quickshell.screens) if (s.name === n) return s
                return Quickshell.screens[0]
            }
            anchors { top: true; bottom: true; left: true }
            implicitWidth: 196
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "stage-strip"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region { item: cards }

            property var views: ({})
            function setView(a, v) { const m = Object.assign({}, views); if (v) m[a] = v; else delete m[a]; views = m }
            function tlFor(a) {
                const want = String(a).replace(/^0x/, "")
                for (const t of Hyprland.toplevels.values) if (String(t.address).replace(/^0x/, "") === want) return t.wayland
                return null
            }
            Repeater {
                model: ScriptModel { values: Stage.knownAddrs }
                ScreencopyView {
                    required property string modelData
                    visible: false
                    width: 360; height: 240
                    captureSource: strip.tlFor(modelData)
                    live: false
                    Component.onCompleted: strip.setView(modelData, this)
                    Component.onDestruction: strip.setView(modelData, null)
                }
            }
            Connections {
                target: Stage
                function onWillHide(addrs) { for (const a of addrs) { const v = strip.views[a]; if (v) v.captureFrame() } }
            }

            function iconFor(cls) {
                const e = DesktopEntries.heuristicLookup(cls)
                return Theme.appIcon(e && e.icon ? e.icon : String(cls).toLowerCase())
            }

            Column {
                id: cards
                x: 22
                anchors.verticalCenter: parent.verticalCenter
                spacing: 26

                Repeater {
                    model: Stage.stripGroups
                    delegate: Item {
                        id: card
                        required property var modelData
                        readonly property var addrs: modelData.addrs.slice(0, 3)
                        width: 150; height: 104
                        opacity: 0
                        Component.onCompleted: opacity = 1
                        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                        HoverHandler { id: hov }
                        TapHandler { onTapped: Stage.activate(card.modelData.id) }

                        transform: [
                            Rotation {
                                origin.x: 0; origin.y: card.height / 2
                                axis { x: 0; y: 1; z: 0 }
                                angle: hov.hovered ? 0 : 20
                                Behavior on angle { SpringAnimation { spring: 4; damping: 0.32 } }
                            },
                            Scale {
                                origin.x: 0; origin.y: card.height / 2
                                xScale: hov.hovered ? 1.06 : 1; yScale: xScale
                                Behavior on xScale { SpringAnimation { spring: 4; damping: 0.32 } }
                            }
                        ]

                        Repeater {
                            model: card.addrs.slice().reverse()
                            delegate: Item {
                                id: th
                                required property string modelData
                                required property int index
                                readonly property int depth: card.addrs.length - 1 - index
                                readonly property var c: Stage.clients[modelData]
                                readonly property real ar: c && c.h > 0 ? c.w / c.h : 1.5
                                readonly property real bw: 132 - depth * 10
                                readonly property real bh: 86 - depth * 8
                                width: ar > bw / bh ? bw : bh * ar
                                height: ar > bw / bh ? bw / ar : bh
                                x: 4 + depth * 14
                                y: (card.height - height) / 2 - depth * 9
                                opacity: 1 - depth * 0.18

                                readonly property var view: strip.views[modelData] || null
                                Rectangle {
                                    id: msk
                                    anchors.fill: parent; radius: 8
                                    visible: false; layer.enabled: true
                                }
                                Rectangle {
                                    anchors.fill: parent; radius: 8
                                    visible: !th.view || !th.view.hasContent
                                    color: Qt.rgba(1, 1, 1, 0.16)
                                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.25)
                                    Image {
                                        anchors.centerIn: parent
                                        width: 34; height: 34
                                        source: th.c ? strip.iconFor(th.c.cls) : ""
                                        sourceSize: Qt.size(68, 68)
                                    }
                                }
                                MultiEffect {
                                    anchors.fill: parent
                                    visible: !!th.view && th.view.hasContent
                                    source: th.view
                                    maskEnabled: true
                                    maskSource: msk
                                    shadowEnabled: true
                                    shadowColor: Qt.rgba(0, 0, 0, 0.45)
                                    shadowBlur: 0.8
                                    shadowVerticalOffset: 4
                                    autoPaddingEnabled: true
                                }
                            }
                        }

                        Image {
                            readonly property var c0: Stage.clients[card.addrs[0]]
                            x: -8; y: card.height - 30
                            width: 36; height: 36
                            source: c0 ? strip.iconFor(c0.cls) : ""
                            sourceSize: Qt.size(72, 72)
                            smooth: true
                        }
                    }
                }
            }
        }
    }
}
