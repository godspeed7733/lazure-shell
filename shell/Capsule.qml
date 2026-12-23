import QtQuick

Item {
    id: c
    default property alias content: row.data
    property real pad: 4
    property alias spacing: row.spacing
    implicitWidth: row.implicitWidth + pad * 2
    implicitHeight: 40
    width: implicitWidth; height: implicitHeight
    Glass { anchors.fill: parent; radius: height / 2 }
    Row { id: row; anchors.centerIn: parent; spacing: 0 }
}
