import QtQuick
import Quickshell

Scope {
    id: hc

    property var topLeft:     ["mission", "toggle"]
    property var topRight:    []
    property var bottomLeft:  []
    property var bottomRight: ["launchpad", "toggle"]

    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen
            required property var modelData

            CornerZone { screen: perScreen.modelData; corner: "tl"; action: hc.topLeft }
            CornerZone { screen: perScreen.modelData; corner: "tr"; action: hc.topRight }
            CornerZone { screen: perScreen.modelData; corner: "bl"; action: hc.bottomLeft }
            CornerZone { screen: perScreen.modelData; corner: "br"; action: hc.bottomRight }
        }
    }
}
