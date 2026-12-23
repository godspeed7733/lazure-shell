import QtQuick

Rectangle {
    id: f
    property alias text: inp.text
    property string placeholder: ""
    property alias input: inp
    property real fontSize: 13
    signal accepted()
    signal edited()
    implicitHeight: 32
    radius: height / 2
    color: Theme.hover
    border.width: 1; border.color: inp.activeFocus ? Theme.accent : Theme.stroke
    Text {
        x: 12; anchors.verticalCenter: parent.verticalCenter
        visible: inp.text === ""
        text: f.placeholder; color: Theme.fg2
        font.family: Theme.font; font.pixelSize: f.fontSize
    }
    TextInput {
        id: inp
        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.fg; selectionColor: Theme.highlight
        font.family: Theme.font; font.pixelSize: f.fontSize
        clip: true
        onAccepted: f.accepted()
        onTextEdited: f.edited()
    }
}
