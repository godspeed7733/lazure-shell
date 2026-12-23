import QtQuick

Item {
    id: f
    property real size: 64
    property string tone: "none"
    property bool locked: false
    width: size; height: size

    readonly property var files: ({
        blue: "blue", none: "blue",
        red: "red", orange: "orange", yellow: "yellow",
        green: "green", teal: "teal", purple: "purple",
        pink: "red",
        gray: "gray", graphite: "graphite"
    })
    readonly property string key: {
        const t = tone === "none" ? Theme.folderTone : tone
        return files[t] !== undefined ? files[t] : "blue"
    }

    Image {
        anchors.fill: parent
        source: Qt.resolvedUrl("icons/folders/" + f.key + ".svg")
        sourceSize: Qt.size(Math.min(256, Math.ceil(f.size * 2)), Math.min(256, Math.ceil(f.size * 2)))
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: f.size < 128
        asynchronous: true
    }

    Rectangle {
        visible: f.locked
        width: f.size * 0.42; height: width; radius: width / 2
        x: f.size - width * 0.85; y: f.size - width * 0.95
        color: Qt.rgba(0.12, 0.12, 0.14, 0.92)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.35)
        Text {
            anchors.centerIn: parent
            text: ""; color: "white"
            font.family: Theme.iconFont; font.pixelSize: parent.width * 0.55
        }
    }
}
