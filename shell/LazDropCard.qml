import QtQuick

Glass {
    id: card
    required property int index
    property var owner
    required property string sid
    required property string dir
    required property string phase
    required property string peer
    required property string files
    required property int count
    required property real total
    required property real done
    required property string paths
    required property string text
    required property string reason
    height: 78
    radius: 22
    hovered: cma.containsMouse

    property bool vis: false
    Component.onCompleted: vis = true
    x: vis ? 0 : 120
    opacity: vis ? 1 : 0
    Behavior on x { NumberAnimation { duration: Theme.dur(420); easing.type: Theme.ease(Easing.OutBack); easing.overshoot: 0.9 } }
    Behavior on opacity { NumberAnimation { duration: 220 } }

    readonly property bool finished: phase === "done" || phase === "failed"
    readonly property real frac: total > 0 ? Math.min(1, done / total) : 0
    Timer {
        running: (card.finished || card.phase === "text") && !cma.containsMouse
        interval: card.phase === "text" ? 15000 : (card.dir === "in" && card.phase === "done" ? 8000 : 4500)
        onTriggered: card.owner.drop(card.sid)
    }

    Rectangle {
        x: 14; anchors.verticalCenter: parent.verticalCenter
        width: 44; height: 44; radius: 22
        gradient: Gradient {
            GradientStop { position: 0; color: "#5ac8fa" }
            GradientStop { position: 1; color: Theme.blue }
        }
        Image { anchors.centerIn: parent; width: 30; height: 30; source: Qt.resolvedUrl("icons/lazdrop.svg"); sourceSize: Qt.size(60, 60); smooth: true }
    }

    Column {
        x: 70; width: parent.width - 70 - right.width - 22
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Text {
            width: parent.width; elide: Text.ElideRight
            text: "LazDrop"
            color: Theme.fg2
            font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium
        }
        Text {
            width: parent.width; elide: Text.ElideRight
            text: card.peer
            color: Theme.fg
            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold
        }
        Text {
            width: parent.width; elide: Text.ElideRight
            maximumLineCount: 1
            color: Theme.fg; opacity: 0.85
            font.family: Theme.font; font.pixelSize: Theme.tCallout
            text: {
                const f = card.files
                if (card.phase === "text") return card.text.replace(/\s+/g, " ")
                if (card.phase === "ask") return Tr.t("would like to share") + " " + f + " · " + card.owner.fmt(card.total)
                if (card.phase === "wait") return Tr.t("Waiting…")
                if (card.phase === "run") return (card.dir === "in" ? Tr.t("Receiving") : Tr.t("Sending")) + " " + f
                                                  + " · " + card.owner.fmt(card.done) + " / " + card.owner.fmt(card.total)
                if (card.phase === "done") return card.dir === "in" ? f + " " + Tr.t("saved to Downloads") : f + " " + Tr.t("sent")
                return ({ declined: Tr.t("Declined"), cancelled: Tr.t("Cancelled"), busy: Tr.t("The device is busy"),
                          unreachable: Tr.t("Couldn’t reach the device"), expired: Tr.t("Request expired"),
                          pin: Tr.t("The device requires a PIN"), gone: Tr.t("The device is no longer available") })[card.reason]
                       || Tr.t("Transfer failed")
            }
        }
    }

    MouseArea {
        id: cma
        anchors.fill: parent
        hoverEnabled: true
        onClicked: {
            if (card.phase === "done" && card.dir === "in") { card.owner.showInFiles(card.paths); card.owner.drop(card.sid) }
            else if (card.finished) card.owner.drop(card.sid)
        }
    }

    Item {
        id: right
        anchors.right: parent.right; anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        width: card.phase === "ask" ? 82 : (card.phase === "text" || (card.phase === "done" && card.dir === "in") ? 64 : 32)
        height: 60

        Column {
            visible: card.phase === "ask"
            anchors.centerIn: parent
            spacing: 6
            CardBtn { label: Tr.t("Accept"); primary: true; onClicked: card.owner.tell({ cmd: "accept", sid: card.sid }) }
            CardBtn { label: Tr.t("Decline"); onClicked: { card.owner.tell({ cmd: "decline", sid: card.sid }); card.owner.drop(card.sid) } }
        }

        ProgressRing {
            visible: card.phase === "wait" || card.phase === "run"
            anchors.centerIn: parent
            frac: card.frac
            spinning: card.phase === "wait"
            onClicked: card.owner.tell({ cmd: "cancel", sid: card.sid })
        }

        CardBtn {
            visible: card.phase === "done" && card.dir === "in"
            anchors.centerIn: parent
            label: Tr.t("Show")
            onClicked: { card.owner.showInFiles(card.paths); card.owner.drop(card.sid) }
        }
        CardBtn {
            visible: card.phase === "text"
            anchors.centerIn: parent
            label: Tr.t("Copy")
            onClicked: { Quickshell.execDetached(["wl-copy", card.text]); card.owner.drop(card.sid) }
        }
        Icon {
            visible: card.phase === "done" && card.dir === "out"
            anchors.centerIn: parent
            name: "check"; size: 18; color: Theme.green; reactive: false
        }
    }
}
