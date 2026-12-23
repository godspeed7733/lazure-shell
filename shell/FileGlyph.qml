import QtQuick
import "fmt.js" as Fmt

Item {
    id: g
    property var entry: null
    property real size: 18
    property bool thumb: false
    property bool onAccent: false
    width: size; height: size

    readonly property bool isDir: !!entry && entry.dir
    readonly property string ex: entry && !entry.dir ? Fmt.ext(entry.n) : ""
    readonly property bool isImg: !!entry && !entry.dir && Fmt.isImage(entry.n)
    readonly property bool isVid: !!entry && !entry.dir && Fmt.isVideo(entry.n)
    readonly property color badge: ex === "pdf" ? "#e5484d" : isVid ? "#8e4ec6" : isImg ? "#30a46c"
                                 : (["zip", "tar", "gz", "xz", "zst", "7z"].indexOf(ex) >= 0 ? "#ad7f58" : "#6e7c8c")

    Item {
        visible: g.isDir
        anchors.fill: parent
        Rectangle {
            visible: g.onAccent
            x: g.size * 0.06; y: g.size * 0.14; width: g.size * 0.42; height: g.size * 0.2; radius: g.size * 0.07
            color: Qt.rgba(1, 1, 1, 0.75)
        }
        Rectangle {
            visible: g.onAccent
            x: g.size * 0.04; y: g.size * 0.22; width: g.size * 0.92; height: g.size * 0.64; radius: g.size * 0.1
            color: Qt.rgba(1, 1, 1, 0.9)
        }
        FolderIcon { visible: !g.onAccent; x: g.size * 0.04; y: g.size * 0.04; size: g.size * 0.92 }
    }
    Item {
        visible: !g.isDir && !(g.thumb && g.isImg && th.status === Image.Ready)
        anchors.fill: parent
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: g.size * 0.74; height: g.size * 0.94; y: g.size * 0.03
            radius: g.size * 0.1
            color: g.onAccent ? Qt.rgba(1, 1, 1, 0.92) : (Theme.dark ? "#e9e9ee" : "#ffffff")
            border.width: Math.max(1, g.size * 0.02); border.color: Qt.rgba(0, 0, 0, 0.12)
            Rectangle {
                visible: g.size >= 30 && g.ex !== ""
                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: g.size * 0.12
                width: Math.min(parent.width - 6, el.implicitWidth + 8); height: el.implicitHeight + 2; radius: 3
                color: g.badge
                Text { id: el; anchors.centerIn: parent; text: g.ex.toUpperCase().slice(0, 4); color: "white"; font.family: Theme.font; font.pixelSize: Math.max(8, g.size * 0.15); font.weight: Font.Bold }
            }
            Rectangle {
                visible: g.size < 30
                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 3
                width: parent.width * 0.6; height: 2; radius: 1; color: g.badge
            }
        }
    }
    Image {
        id: th
        anchors.centerIn: parent
        width: g.size; height: g.size
        visible: status === Image.Ready
        source: g.thumb && g.isImg ? "file://" + g.entry.p : ""
        sourceSize: Qt.size(g.size * 2, g.size * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true; cache: false
    }
}
