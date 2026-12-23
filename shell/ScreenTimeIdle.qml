import QtQuick
import Quickshell
import Quickshell.Wayland

IdleMonitor {
    timeout: 120
    respectInhibitors: true
    onIsIdleChanged: ScreenTime.idle = isIdle
}
