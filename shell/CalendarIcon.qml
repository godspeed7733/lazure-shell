import QtQuick

Item {
    id: ci
    property date now: new Date()

    Image {
        anchors.fill: parent
        source: Qt.resolvedUrl("icons/apps/lazure-calendar-blank.svg")
        sourceSize: Qt.size(192, 192)
        fillMode: Image.PreserveAspectFit
        smooth: true; mipmap: true; asynchronous: true
    }
    Text {
        y: ci.height * 0.09
        width: ci.width
        horizontalAlignment: Text.AlignHCenter
        text: Qt.formatDate(ci.now, "ddd")
        color: "#ff3b30"
        font.family: Theme.font
        font.pixelSize: Math.max(5, ci.height * 0.20)
        font.weight: Font.DemiBold
    }
    Text {
        y: ci.height * 0.23
        width: ci.width
        horizontalAlignment: Text.AlignHCenter
        text: Qt.formatDate(ci.now, "d")
        color: "#1c1c1e"
        font.family: Theme.font
        font.pixelSize: Math.max(10, ci.height * 0.62)
        font.weight: Font.Light
    }
    Timer {
        interval: 60000; repeat: true; running: true
        onTriggered: { const d = new Date(); if (d.getDate() !== ci.now.getDate()) ci.now = d }
    }
}
