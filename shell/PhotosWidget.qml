// Adapted from liquidglass-kde-widgets (https://github.com/jaxparrow07/liquidglass-kde-widgets)
// Copyright (c) jaxparrow07, GPL-3.0. Modified for Lazure Shell.
import QtQuick
import QtQuick.Effects
import Quickshell

Item {
    id: pw

    readonly property string cur: PhotoLib.current
    property bool frontIsA: true
    onCurChanged: frontIsA = !frontIsA

    Timer {
        interval: 10 * 60 * 1000
        repeat: true
        running: PhotoLib.pinned === "" && PhotoLib.pics.length > 1 && pw.visible
        onTriggered: PhotoLib.next()
    }

    Item {
        id: content
        anchors.fill: parent
        visible: false
        layer.enabled: true

        Image {
            id: imgA
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true; cache: false
            sourceSize.width: 672
            source: pw.frontIsA && pw.cur !== "" ? "file://" + pw.cur : imgA.source
            opacity: pw.frontIsA ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.dur(700) } }
            onStatusChanged: if (status === Image.Error && pw.frontIsA) PhotoLib.fail(pw.cur)
        }
        Image {
            id: imgB
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true; cache: false
            sourceSize.width: 672
            source: !pw.frontIsA && pw.cur !== "" ? "file://" + pw.cur : imgB.source
            opacity: pw.frontIsA ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.dur(700) } }
            onStatusChanged: if (status === Image.Error && !pw.frontIsA) PhotoLib.fail(pw.cur)
        }
    }
    Item {
        id: mask
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Rectangle { anchors.fill: parent; radius: Theme.widgetRadius; color: "white" }
    }
    MultiEffect {
        anchors.fill: parent
        source: content
        maskEnabled: true
        maskSource: mask
        visible: pw.cur !== ""
    }

    Rectangle {
        visible: PhotoLib.pinned !== "" && pma.containsMouse
        anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 10
        width: 22; height: 22; radius: 11
        color: Qt.rgba(0, 0, 0, 0.45)
        Icon { anchors.centerIn: parent; name: "star"; size: 11; color: "white"; reactive: false }
    }

    Column {
        visible: pw.cur === ""
        anchors.centerIn: parent
        spacing: 8
        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            name: "image"; size: 28; color: Theme.glassFg2; reactive: false
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: pw.width - 28
            horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
            text: Tr.t("No Photos")
            color: Theme.glassFg2
            font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
        }
    }

    MouseArea {
        id: pma
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        onClicked: PhotoLib.next()
        onDoubleClicked: LocalIpc.run(["photos", "open"])
    }
}
