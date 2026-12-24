import QtQuick

Item {
    id: mm
    property color txt: Theme.fg
    property color txt2: Theme.fg2
    property int year: 2026
    property int month: 0
    property var selected: null
    property bool showTitle: true
    property real cell: 26
    property int weekStart: 1
    property real titleSize: 13
    signal dayClicked(var date)
    signal titleClicked()

    readonly property var first: new Date(year, month, 1)
    readonly property int offset: (first.getDay() - weekStart + 7) % 7
    readonly property int dim: new Date(year, month + 1, 0).getDate()
    readonly property var today: new Date()
    readonly property bool curMonth: today.getFullYear() === year && today.getMonth() === month
    readonly property real titleH: showTitle ? 26 : 0

    implicitWidth: cell * 7
    implicitHeight: titleH + cell * 7

    Text {
        visible: mm.showTitle
        x: 2; y: 0; height: mm.titleH
        verticalAlignment: Text.AlignVCenter
        text: Tr.loc.monthName(mm.month, Locale.LongFormat)
        color: mm.curMonth ? Theme.red : mm.txt
        font.family: Theme.font; font.pixelSize: mm.titleSize; font.weight: Font.Bold
        MouseArea { anchors.fill: parent; onClicked: mm.titleClicked() }
    }

    Row {
        y: mm.titleH
        Repeater {
            model: 7
            delegate: Text {
                required property int index
                width: mm.cell; height: mm.cell
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                text: "SMTWTFS"[(index + mm.weekStart) % 7]
                color: mm.txt2
                font.family: Theme.font; font.pixelSize: Math.max(9, mm.cell * 0.4); font.weight: Font.DemiBold
            }
        }
    }

    Grid {
        y: mm.titleH + mm.cell
        columns: 7
        Repeater {
            model: 42
            delegate: Item {
                id: c
                required property int index
                readonly property int day: index - mm.offset + 1
                readonly property bool inMonth: day >= 1 && day <= mm.dim
                readonly property bool isToday: inMonth && mm.curMonth && day === mm.today.getDate()
                readonly property bool isSel: inMonth && mm.selected !== null
                    && mm.selected.getFullYear() === mm.year && mm.selected.getMonth() === mm.month && mm.selected.getDate() === day
                width: mm.cell; height: mm.cell
                visible: index - mm.offset < mm.dim
                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(parent.width, parent.height) - 2; height: width; radius: width / 2
                    visible: c.inMonth && (c.isToday || c.isSel)
                    color: c.isToday ? Theme.red : Theme.off
                }
                Text {
                    anchors.centerIn: parent
                    visible: c.inMonth
                    text: c.day
                    color: c.isToday ? "white" : mm.txt
                    font.family: Theme.font; font.pixelSize: Math.max(10, mm.cell * 0.44)
                    font.weight: c.isToday ? Font.Bold : Font.Normal
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: c.inMonth
                    onClicked: mm.dayClicked(new Date(mm.year, mm.month, c.day))
                }
            }
        }
    }
}
