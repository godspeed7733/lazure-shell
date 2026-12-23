import QtQuick

Item {
    id: si
    property var app: null
    property string label: app ? app.n : ""
    property string path: app && app.i ? app.i : ""
    property string iconName: ""
    property real size: 56
    width: size; height: size

    readonly property string src: path !== "" ? "file://" + path : (iconName !== "" ? Theme.appIcon(iconName) : "")
    readonly property bool ready: img.status === Image.Ready
    readonly property real hue: {
        let h = 0
        const s = label !== "" ? label : "?"
        for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) % 360
        return h / 360
    }

    Rectangle {
        anchors.fill: parent
        radius: si.size * 0.23
        visible: !si.ready
        color: Qt.hsla(si.hue, 0.5, Theme.dark ? 0.36 : 0.6, 1)
        Text {
            anchors.centerIn: parent
            text: (si.label !== "" ? si.label : "?").charAt(0).toUpperCase()
            color: "white"
            font.family: Theme.font; font.pixelSize: si.size * 0.46; font.weight: Font.DemiBold
        }
    }
    Image {
        id: img
        anchors.fill: parent
        source: si.src
        sourceSize: Qt.size(si.size * 2, si.size * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true; smooth: true; mipmap: true
        opacity: si.ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
    }
}
