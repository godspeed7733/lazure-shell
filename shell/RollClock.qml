import QtQuick

Item {
    id: rc
    property string text: "00:00"
    property color color: "white"
    property int pixelSize: 128
    property int weight: Font.Bold
    property string family: Theme.font
    property int duration: Theme.dur(720)

    readonly property int maxSlots: 5
    readonly property int pad: Math.max(0, maxSlots - text.length)
    property real maxDigit: 0
    readonly property real digitW: Math.ceil(maxDigit)
    property var adv: ({})
    readonly property real colonW: Math.ceil(colM.advanceWidth)
    readonly property real lineH: Math.ceil(colM.height)

    Repeater {
        id: mets
        model: 10
        delegate: Text {
            required property int index
            visible: false
            text: String(index)
            font.family: rc.family; font.pixelSize: rc.pixelSize; font.weight: rc.weight
            function upd() { rc.maxDigit = Math.max(rc.maxDigit, contentWidth); const a = Object.assign({}, rc.adv); a[index] = contentWidth; rc.adv = a }
            onContentWidthChanged: upd()
            Component.onCompleted: upd()
        }
    }
    TextMetrics { id: colM; text: ":"; font.family: rc.family; font.pixelSize: rc.pixelSize; font.weight: rc.weight }

    implicitHeight: lineH
    implicitWidth: row.width
    width: implicitWidth; height: implicitHeight

    Row {
        id: row
        Repeater {
            model: rc.maxSlots
            delegate: Item {
                id: slot
                required property int index
                readonly property string ch: (index - rc.pad >= 0 && index - rc.pad < rc.text.length) ? rc.text.charAt(index - rc.pad) : ""
                property string cur: ch
                property string prev: ""
                property real t: 1
                readonly property real tw: ch === "" ? 0 : (ch === ":" ? rc.colonW : Math.ceil(rc.adv[ch] !== undefined ? rc.adv[ch] : rc.digitW))
                width: tw
                Behavior on width { NumberAnimation { duration: Theme.dur(300); easing.type: Easing.OutCubic } }
                height: rc.lineH
                clip: true

                onChChanged: {
                    if (ch === cur) return
                    prev = cur; cur = ch
                    if (prev === "" || ch === "" || ch === ":" || prev === ":") { t = 1; return }
                    anim.restart()
                }
                NumberAnimation on t {
                    id: anim
                    running: false
                    from: 0; to: 1
                    duration: rc.duration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.50, 0.0, 0.20, 1.18, 1, 1]
                }

                Text {
                    visible: slot.t < 1
                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                    y: -slot.t * rc.lineH
                    opacity: Math.max(0, 1 - slot.t * 1.6)
                    text: slot.prev
                    color: rc.color
                    font.family: rc.family; font.pixelSize: rc.pixelSize; font.weight: rc.weight
                }
                Text {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                    y: (1 - slot.t) * rc.lineH
                    opacity: Math.min(1, slot.t * 2.2)
                    text: slot.cur
                    color: rc.color
                    font.family: rc.family; font.pixelSize: rc.pixelSize; font.weight: rc.weight
                }
            }
        }
    }
}
