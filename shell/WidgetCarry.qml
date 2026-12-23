import QtQuick

Item {
    id: cr
    required property var wg
    property var backdrop: null
    property real baseX: 0
    property real baseY: 0
    readonly property var r: wg.galRect
    visible: r !== null
    x: r ? r.x - baseX : 0
    y: r ? r.y - baseY : 0
    width: r ? r.w : 160
    height: r ? r.h : 160
    scale: r ? r.k : 1
    Loader {
        anchors.fill: parent
        active: cr.r !== null
        sourceComponent: WidgetCard {
            w: cr.wg; kind: cr.wg.galDrag ? cr.wg.galDrag.id : ""
            faceW: width; faceH: height
            lensSource: cr.backdrop
            lensX: cr.x + cr.baseX; lensY: cr.y + cr.baseY
            shadow: 0.30
        }
    }
}
