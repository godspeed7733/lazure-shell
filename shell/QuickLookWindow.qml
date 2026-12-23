import QtQuick
import Quickshell
import "fmt.js" as Fmt

Scope {
    LazyLoader {
        active: QuickLook.shown
        AppWin {
            open: QuickLook.shown
            title: "Quick Look"
            implicitWidth: 900
            implicitHeight: 640
            tint: Theme.dark ? Qt.rgba(0.11, 0.11, 0.12, 0.90) : Qt.rgba(0.96, 0.96, 0.97, 0.92)
            onCloseRequested: if (QuickLook.shown) QuickLook.close()

            Item {
                id: v
                anchors.fill: parent
                focus: true
                Component.onCompleted: forceActiveFocus()
                Keys.onPressed: e => {
                    if (e.key === Qt.Key_Space || e.key === Qt.Key_Escape) QuickLook.close()
                    else if (e.key === Qt.Key_Right || e.key === Qt.Key_Down) QuickLook.step(1)
                    else if (e.key === Qt.Key_Left || e.key === Qt.Key_Up) QuickLook.step(-1)
                    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) QuickLook.openFull()
                    else return
                    e.accepted = true
                }
                readonly property var cur: QuickLook.cur
                readonly property var glyphEntry: cur ? { n: cur.name, p: cur.path, dir: cur.dir } : null

                Item {
                    id: bar
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 12; rightMargin: 12; topMargin: 10 }
                    height: 40
                    Capsule {
                        id: closeC
                        anchors.verticalCenter: parent.verticalCenter
                        IconBtn { icon: "close"; onClicked: QuickLook.close() }
                        IconBtn { icon: "sendfile"; visible: Phone.connected; tip: Phone.sendLabel; onClicked: Phone.share([QuickLook.path]) }
                    }
                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 2 * Math.max(closeC.width, openB.width) - 40
                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle
                            text: v.cur ? v.cur.name : ""
                            color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
                        }
                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                            text: !v.cur ? "" : (v.cur.dir ? "" : Fmt.size(v.cur.size) + "  ·  ") + Fmt.date(v.cur.mtime)
                                  + (QuickLook.items.length > 1 ? "  ·  " + (QuickLook.idx + 1) + " / " + QuickLook.items.length : "")
                            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                        }
                    }
                    MacBtn {
                        id: openB
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: QuickLook.openLabel
                        onClicked: QuickLook.openFull()
                    }
                }

                Item {
                    id: stage
                    anchors { left: parent.left; right: parent.right; top: bar.bottom; bottom: parent.bottom; margins: 12; topMargin: 8 }
                    clip: true

                    Image {
                        anchors.fill: parent
                        visible: QuickLook.kind === "image"
                        source: visible ? "file://" + QuickLook.path : ""
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true; autoTransform: true; mipmap: true; smooth: true
                        sourceSize.width: 2560; sourceSize.height: 2560
                    }
                    FileGlyph {
                        visible: QuickLook.kind === "audio"
                        anchors.centerIn: parent; anchors.verticalCenterOffset: -30
                        size: 160; entry: v.glyphEntry
                    }
                    Loader {
                        anchors.fill: parent
                        active: QuickLook.kind === "video" || QuickLook.kind === "audio"
                        source: "VideoView.qml"
                        onLoaded: item.path = Qt.binding(() => QuickLook.kind === "video" || QuickLook.kind === "audio" ? QuickLook.path : "")
                    }
                    ListView {
                        id: pdfList
                        anchors.fill: parent
                        visible: QuickLook.kind === "pdf"
                        clip: true
                        spacing: 12
                        boundsBehavior: Flickable.StopAtBounds
                        model: visible ? QuickLook.pdfPages : []
                        readonly property real maxW: {
                            let m = 0
                            for (const p of QuickLook.pdfPages) m = Math.max(m, p.w)
                            return m || 612
                        }
                        delegate: Item {
                            id: pd
                            required property var modelData
                            required property int index
                            width: pdfList.width; height: pp.height
                            PdfPage {
                                id: pp
                                x: (pdfList.width - width) / 2
                                pv: QuickLook.pdf; page: pd.index + 1; size: pd.modelData
                                zoomF: Math.min(1.6, (pdfList.width - 40) / pdfList.maxW)
                                showHits: false
                            }
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: QuickLook.kind === "text" && QuickLook.text !== ""
                        radius: 10
                        color: Theme.dark ? Qt.rgba(0, 0, 0, 0.25) : Qt.rgba(1, 1, 1, 0.8)
                        border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.06)
                        Flickable {
                            id: tf
                            anchors.fill: parent; anchors.margins: 14
                            clip: true
                            contentWidth: width; contentHeight: te.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds
                            TextEdit {
                                id: te
                                width: tf.width
                                readOnly: true; selectByMouse: true
                                wrapMode: TextEdit.WrapAnywhere
                                text: QuickLook.text + (QuickLook.textCut ? "\n\n…" : "")
                                color: Theme.fg; selectionColor: Theme.highlight
                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: Theme.tCallout
                            }
                        }
                    }
                    Column {
                        anchors.centerIn: parent
                        visible: QuickLook.kind === "folder" || QuickLook.kind === "other" || (QuickLook.kind === "text" && QuickLook.textLoaded && QuickLook.text === "")
                        spacing: 10
                        FileGlyph { anchors.horizontalCenter: parent.horizontalCenter; size: 180; entry: v.glyphEntry }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: v.cur ? v.cur.name : ""
                            color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tTitle2; font.weight: Font.DemiBold
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: v.cur ? Fmt.kind(v.cur.name, v.cur.dir) + (v.cur.dir ? "" : "  ·  " + Fmt.size(v.cur.size)) : ""
                            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: v.cur ? Tr.t("Modified") + " " + Fmt.date(v.cur.mtime) : ""
                            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                    }
                }
            }
        }
    }
}
