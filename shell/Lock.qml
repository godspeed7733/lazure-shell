import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Services.Mpris

Scope {
    id: lk

    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/lazure-settings"
    readonly property string userName: Quickshell.env("USER") || "user"
    property bool h24: true
    property string password: ""
    property bool busy: false
    property bool helpShown: false
    property bool failed: false
    property string info: ""
    property int shakes: 0
    property bool fpDead: false
    property double fpT0: 0
    property bool playerOpen: false
    readonly property var mpPlayer: {
        const l = Mpris.players.values
        for (let i = 0; i < l.length; i++) if (l[i].isPlaying) return l[i]
        return l.length > 0 ? l[0] : null
    }
    property bool unlocking: false

    property int bat: -1
    property string bstat: ""
    property string link: "none"
    property int sig: 0
    property bool wifiOn: true
    property string kbName: ""
    property bool caps: false
    Process {
        id: capsPoll
        command: ["sh", "-c", "c=$(hyprctl -j devices 2>/dev/null | jq -r '[.keyboards[] | select(.main == true)][0].capsLock // false' 2>/dev/null); if [ \"$c\" = true ] || grep -qs 1 /sys/class/leds/*capslock/brightness; then echo true; else echo false; fi"]
        stdout: StdioCollector { onStreamFinished: { lk.caps = text.trim() === "true"; console.log("Lock: caps lock = " + lk.caps) } }
    }
    Timer { id: capsT; interval: 120; onTriggered: { if (!capsPoll.running) capsPoll.running = true; else capsT.restart(); capsT2.restart() } }
    Timer { id: capsT2; interval: 450; onTriggered: if (!capsPoll.running) capsPoll.running = true }
    function kbShort(n) {
        if (!n) return ""
        if (/\(US\)|^us\b/i.test(n) || /^english$/i.test(n)) return "U.S."
        if (/\(UK\)|british/i.test(n)) return "U.K."
        const m = { hungarian: "HU", german: "DE", french: "FR", spanish: "ES", italian: "IT", polish: "PL", czech: "CS", slovak: "SK",
                    romanian: "RO", russian: "RU", portuguese: "PT", dutch: "NL", swedish: "SV", finnish: "FI", danish: "DA", norwegian: "NO",
                    turkish: "TR", croatian: "HR", serbian: "SR", slovenian: "SL", ukrainian: "UK", greek: "EL", japanese: "JA", korean: "KO" }
        const k = n.split(/[ (]/)[0].toLowerCase()
        return m[k] || n.slice(0, 2).toUpperCase()
    }
    readonly property string wifiIcon: !wifiOn || link !== "wifi" ? "wifi" : (sig > 75 ? "wifi4" : sig > 50 ? "wifi3" : sig > 25 ? "wifi2" : "wifi1")
    Connections {
        target: Hyprland
        enabled: sess.locked
        function onRawEvent(e) {
            if (e.name === "activelayout") { const p = e.data.indexOf(","); if (p >= 0) lk.kbName = e.data.slice(p + 1).trim() }
        }
    }

    property string clockCol: "#f5f5f7"
    property string clockStyle: "classic"
    property string notifMode: "show"
    property string statusCol: "#f5f5f7"
    property real wallBlur: 0.16
    readonly property bool clockDark: Qt.color(clockCol).hslLightness < 0.5
    readonly property bool coverBg: playerOpen && mpPlayer !== null && ("" + (mpPlayer.trackArtUrl || "")) !== ""
    readonly property color statusInk: coverBg ? "#f5f5f7" : statusCol
    FileView {
        id: lcFile
        path: lk.stateDir + "/lock-colors"
        watchChanges: true
        printErrors: false
        onFileChanged: lcFile.reload()
        onLoaded: {
            const t = lcFile.text()
            const c = t.match(/^clock=(#[0-9a-fA-F]{6})/m)
            const s = t.match(/^status=(#[0-9a-fA-F]{6})/m)
            if (c) lk.clockCol = c[1]
            if (s) lk.statusCol = s[1]
        }
    }
    FileView {
        id: lcStyle
        path: lk.stateDir + "/lock-clock"
        watchChanges: true
        printErrors: false
        onFileChanged: lcStyle.reload()
        onLoaded: lk.clockStyle = lcStyle.text().trim() || "classic"
    }
    FileView {
        id: lcNotif
        path: lk.stateDir + "/lock-notifs"
        watchChanges: true
        printErrors: false
        onFileChanged: lcNotif.reload()
        onLoaded: lk.notifMode = lcNotif.text().trim() || "show"
    }
    FileView {
        id: c24
        path: lk.stateDir + "/clock24"
        watchChanges: true
        printErrors: false
        onFileChanged: c24.reload()
        onLoaded: lk.h24 = c24.text().trim() !== "off"
    }

    Binding { target: ScreenTime; property: "locked"; value: sess.locked }

    IpcHandler {
        target: "lock"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function lock(): void { lk.start() }
    }

    function start() {
        if (sess.locked) return
        password = ""; failed = false; busy = false; info = ""; unlocking = false; fpDead = false
        playerOpen = false
        sess.locked = true
        capsT.restart()
        fpStart.restart()
    }

    function submit() {
        if (busy || password === "") return
        busy = true
        failed = false
        info = ""
        pam.start()
    }

    Timer { id: unlockT; interval: 380; onTriggered: { sess.locked = false; if (lk.notifMode !== "off") NotifFeed.markSeen() } }
    function finishUnlock() {
        if (unlocking) return
        unlocking = true
        if (fp.active) fp.abort()
        unlockT.start()
    }

    Timer { id: fpStart; interval: 700; onTriggered: lk.startFp() }
    Timer { id: fpRetry; interval: 1200; onTriggered: lk.startFp() }
    function startFp() {
        if (!sess.locked || unlocking || fpDead || fp.active) return
        fpT0 = Date.now()
        fp.start()
    }
    PamContext {
        id: fp
        config: "quickshell-fprint"
        onCompleted: result => {
            if (result === PamResult.Success) { lk.finishUnlock(); return }
            if (Date.now() - lk.fpT0 < 800) { lk.fpDead = true; return }
            lk.info = "Fingerprint not recognized"
            lk.shakes++
            fpRetry.restart()
        }
        onError: lk.fpDead = true
    }

    PamContext {
        id: pam
        config: "quickshell-lock"

        onPamMessage: {
            if (pam.responseRequired) pam.respond(lk.password)
        }
        onCompleted: result => {
            lk.busy = false
            if (result === PamResult.Success) {
                lk.password = ""
                lk.finishUnlock()
            } else {
                lk.password = ""
                lk.failed = true
                lk.info = result === PamResult.MaxTries ? Tr.t("Too many attempts, try again later") : Tr.t("Incorrect password")
                lk.shakes++
            }
        }
        onError: {
            lk.busy = false
            lk.password = ""
            lk.failed = true
            lk.info = "Authentication unavailable"
            lk.shakes++
        }
    }

    WlSessionLock {
        id: sess
        locked: false

        WlSessionLockSurface {
            id: surf
            color: "black"

            Item {
                id: root
                anchors.fill: parent
                transformOrigin: Item.Center

                property real intro: 0
                function seg(a, b) {
                    const x = Math.max(0, Math.min(1, (intro - a) / (b - a)))
                    return 1 - Math.pow(1 - x, 3)
                }
                Component.onCompleted: { introAnim.start(); focusT.start(); console.log("Lock: surface created") }
                NumberAnimation { id: introAnim; target: root; property: "intro"; from: 0; to: 1; duration: Theme.dur(1200) }

                ParallelAnimation {
                    id: outro
                    NumberAnimation { target: root; property: "opacity"; to: 0; duration: Theme.dur(340); easing.type: Easing.InCubic }
                    NumberAnimation { target: root; property: "scale"; to: 1.05; duration: Theme.dur(340); easing.type: Easing.InCubic }
                }
                Connections {
                    target: lk
                    function onUnlockingChanged() { if (lk.unlocking) outro.start() }
                }
                Timer { id: focusT; interval: 80; onTriggered: input.forceActiveFocus() }

                function kv(text) {
                    const o = {}
                    for (const l of text.split("\n")) {
                        const i = l.indexOf("=")
                        if (i > 0) o[l.slice(0, i)] = l.slice(i + 1).trim()
                    }
                    return o
                }
                Process {
                    id: batPoll
                    command: ["sh", "-c", "echo bat=$(cat /sys/class/power_supply/BAT*/capacity 2>/dev/null | head -n1); echo bstat=$(cat /sys/class/power_supply/BAT*/status 2>/dev/null | head -n1)"]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            const o = root.kv(text)
                            lk.bat = o.bat !== undefined && o.bat !== "" ? parseInt(o.bat) : -1
                            lk.bstat = o.bstat || ""
                            console.log("Lock: battery " + lk.bat + "% (" + lk.bstat + ")")
                        }
                    }
                }
                Process {
                    id: netPoll
                    command: ["sh", "-c", "echo wifi=$(timeout 3 nmcli radio wifi 2>/dev/null); " +
                        "echo sig=$(timeout 3 nmcli -t -f IN-USE,SIGNAL dev wifi list --rescan no 2>/dev/null | sed -n 's/^[*]://p' | head -n1); " +
                        "D=$(timeout 3 nmcli -t -f TYPE,STATE dev 2>/dev/null); L=none; " +
                        "echo \"$D\" | grep -q '^wifi:connected' && L=wifi; echo \"$D\" | grep -q '^ethernet:connected' && L=eth; echo link=$L"]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            const o = root.kv(text)
                            lk.wifiOn = o.wifi !== "disabled"
                            lk.sig = parseInt(o.sig) || 0
                            lk.link = o.link || "none"
                            console.log("Lock: network link=" + lk.link + " sig=" + lk.sig)
                        }
                    }
                }
                Process {
                    id: kbPoll
                    command: ["sh", "-c", "timeout 3 hyprctl -j devices 2>/dev/null | jq -r '[.keyboards[] | select(.main == true)][0].active_keymap // empty' 2>/dev/null"]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            lk.kbName = text.trim()
                            console.log("Lock: keyboard layout '" + lk.kbName + "'")
                        }
                    }
                }
                Timer {
                    interval: 10000; repeat: true; running: true; triggeredOnStart: true
                    onTriggered: {
                        if (!batPoll.running) batPoll.running = true
                        if (!netPoll.running) netPoll.running = true
                        if (!kbPoll.running) kbPoll.running = true
                    }
                }
                SystemClock { id: clock; precision: SystemClock.Minutes }

                Item {
                    id: scene
                    anchors.fill: parent
                    Rectangle { anchors.fill: parent; color: "#1c1c1e" }
                    Image {
                        id: wall
                        anchors.fill: parent
                        source: "file://" + lk.stateDir + "/current-wallpaper"
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(surf.width > 0 ? surf.width : 1920, surf.height > 0 ? surf.height : 1080)
                        asynchronous: true
                        cache: false
                        opacity: 0.6 + 0.4 * root.seg(0, 0.6)
                        scale: lk.wallBlur > 0 ? 1.04 : 1.0
                        layer.enabled: lk.wallBlur > 0
                        layer.smooth: true
                        layer.effect: MultiEffect {
                            blurEnabled: true
                            blur: lk.wallBlur * root.seg(0, 0.8)
                            blurMax: 32
                            autoPaddingEnabled: false
                        }
                    }
                    Rectangle {
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                        height: parent.height * 0.34
                        opacity: wall.status === Image.Ready ? root.seg(0, 0.8) * (lk.clockDark ? 0 : 1) : 0
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.22) }
                            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.0) }
                        }
                    }
                    Rectangle {
                        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                        height: parent.height * 0.36
                        opacity: wall.status === Image.Ready ? root.seg(0, 0.8) : 0
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
                            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.30) }
                        }
                    }
                    LockPlayerBg { id: albumBg; p: lk.mpPlayer; open: lk.playerOpen }
                }
                ShaderEffectSource {
                    id: lbd
                    readonly property real screenW: root.width
                    readonly property real screenH: root.height
                    readonly property real shrink: albumBg.opacity >= 1 ? 0.5 : 1.0
                    readonly property int status: wall.status
                    x: -4; y: -4; width: 1; height: 1
                    sourceItem: scene
                    mipmap: true
                    textureSize: Qt.size(Math.max(2, Math.round(screenW * shrink)), Math.max(2, Math.round(screenH * shrink)))
                }

                MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }

                Row {
                    id: stRow
                    anchors.top: parent.top; anchors.topMargin: 10
                    anchors.right: parent.right; anchors.rightMargin: 22
                    height: 22
                    spacing: 16
                    opacity: root.seg(0.10, 0.65)

                    Row {
                        height: parent.height
                        spacing: 5
                        visible: Focus.active
                        Item {
                            width: 16; height: parent.height
                            Icon { anchors.centerIn: parent; name: Focus.icon; size: 14; color: Qt.alpha(lk.statusInk, 0.92); reactive: false }
                        }
                        Text {
                            height: parent.height; verticalAlignment: Text.AlignVCenter
                            text: Focus.name
                            color: Qt.alpha(lk.statusInk, 0.92)
                            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                        }
                    }

                    Row {
                        height: parent.height
                        spacing: 5
                        visible: lk.kbName !== ""
                        Text {
                            height: parent.height; verticalAlignment: Text.AlignVCenter
                            text: lk.kbShort(lk.kbName)
                            color: Qt.alpha(lk.statusInk, 0.92)
                            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                        }
                        Item {
                            width: 18; height: parent.height
                            Icon { anchors.centerIn: parent; name: "keyboard"; size: 17; color: Qt.alpha(lk.statusInk, 0.92); reactive: false }
                        }
                    }

                    Row {
                        height: parent.height
                        spacing: 6
                        visible: lk.bat >= 0
                        Text {
                            height: parent.height; verticalAlignment: Text.AlignVCenter
                            text: lk.bat + "%"
                            color: lk.bat <= 15 && lk.bstat !== "Charging" ? Theme.red : Qt.alpha(lk.statusInk, 0.92)
                            font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.Medium
                        }
                        Item {
                            width: 27; height: parent.height
                            Item {
                                id: lbat
                                width: 27; height: 13
                                anchors.verticalCenter: parent.verticalCenter
                                readonly property bool low: lk.bat <= 15 && lk.bstat !== "Charging"
                                Rectangle {
                                    width: 24; height: 13; radius: 3.8
                                    color: "transparent"
                                    border.width: 1; border.color: Qt.alpha(lk.statusInk, 0.55)
                                    Rectangle {
                                        x: 2; y: 2
                                        width: Math.max(2, (parent.width - 4) * Math.max(0, lk.bat) / 100)
                                        height: parent.height - 4; radius: 2
                                        color: lk.bstat === "Charging" ? Theme.green : (lbat.low ? Theme.red : lk.statusInk)
                                    }
                                }
                                Rectangle { x: 24.5; y: 4.5; width: 1.8; height: 4; radius: 0.9; color: Qt.alpha(lk.statusInk, 0.55) }
                                Icon {
                                    x: 6; anchors.verticalCenter: parent.verticalCenter
                                    name: "bolt"; size: 9; reactive: false
                                    color: "#000000"
                                    opacity: lk.bstat === "Charging" ? 0.9 : 0
                                }
                            }
                        }
                    }

                    Item {
                        width: 19; height: parent.height
                        opacity: lk.link === "none" ? 0.45 : 1
                        Icon {
                            anchors.centerIn: parent
                            name: lk.link === "eth" ? "ethernet" : lk.wifiIcon
                            size: 17; color: Qt.alpha(lk.statusInk, 0.92); reactive: false
                        }
                    }
                }

                LockClock {
                    id: lockClock
                    readonly property real t: root.seg(0.10, 0.65)
                    x: Math.round((parent.width - width) / 2)
                    y: Math.round(parent.height * 0.098 - 26 * (1 - t))
                    opacity: t
                    style: lk.clockStyle
                    date: clock.date; h24: lk.h24
                    dark: lk.clockDark && !lk.coverBg
                    size: Math.max(96, root.height * 0.14)
                    back: lbd; ready: lbd.status === Image.Ready
                    originX: x; originY: y
                    backW: root.width; backH: root.height
                }

                LockNotifs {
                    id: lockNotifs
                    readonly property real t: root.seg(0.30, 0.90)
                    readonly property bool player: lk.mpPlayer !== null && ((lk.mpPlayer.trackTitle || "") !== "" || lk.mpPlayer.isPlaying)
                    mode: lk.notifMode
                    lensImg: lbd
                    x: Math.round((parent.width - width) / 2)
                    y: Math.round(parent.height * 0.075 + 214 + (player ? 184 + 12 : 0) + 20 * (1 - t))
                    maxHeight: Math.max(74, box.y - 24 - (parent.height * 0.075 + 214 + (player ? 196 : 0)))
                    opacity: t * (lk.playerOpen && lk.mpPlayer ? 0 : 1)
                    enabled: opacity > 0.5
                    Behavior on y { enabled: lockNotifs.t >= 1; NumberAnimation { duration: Theme.dur(380); easing.type: Easing.OutCubic } }
                }

                LockPlayer { p: lk.mpPlayer; open: lk.playerOpen; intro: root.seg(0.35, 0.95); lensImg: lbd; onSetOpen: o => lk.playerOpen = o }

                Column {
                    id: box
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.min(parent.height * 0.845, parent.height - box.height - 24) + 34 * (1 - root.seg(0.35, 0.95))
                    opacity: root.seg(0.35, 0.95) * (lk.playerOpen && lk.mpPlayer ? 0 : 1)
                    Behavior on opacity { NumberAnimation { duration: Theme.dur(300) } }
                    spacing: 9

                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 48; height: 48
                        Rectangle {
                            anchors.fill: parent; radius: width / 2
                            color: Qt.rgba(1, 1, 1, 0.22)
                            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.45)
                            Text {
                                anchors.centerIn: parent
                                visible: face.status !== Image.Ready
                                text: lk.userName.charAt(0).toUpperCase()
                                color: "white"
                                font.family: Theme.font; font.pixelSize: Theme.tTitle1; font.weight: Font.DemiBold
                            }
                        }
                        Image {
                            id: face
                            anchors.fill: parent
                            source: "file://" + Quickshell.env("HOME") + "/.face"
                            sourceSize: Qt.size(96, 96)
                            fillMode: Image.PreserveAspectCrop
                            visible: status === Image.Ready
                            layer.enabled: visible
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: faceMask
                            }
                        }
                        Rectangle {
                            id: faceMask
                            width: 48; height: 48; radius: 24
                            visible: false
                            layer.enabled: true
                        }
                    }

                    Item {
                        id: field
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 180; height: 28
                        property real offset: 0
                        transform: Translate { x: field.offset }

                        SequentialAnimation {
                            id: shakeAnim
                            NumberAnimation { target: field; property: "offset"; to: -14; duration: 60 }
                            NumberAnimation { target: field; property: "offset"; to: 12;  duration: 70 }
                            NumberAnimation { target: field; property: "offset"; to: -8;  duration: 60 }
                            NumberAnimation { target: field; property: "offset"; to: 5;   duration: 50 }
                            NumberAnimation { target: field; property: "offset"; to: 0;   duration: 50 }
                        }
                        Connections {
                            target: lk
                            function onShakesChanged() { shakeAnim.restart(); input.text = "" }
                        }

                        Glass {
                            anchors.fill: parent
                            radius: 14
                            rim: 0.6
                        }

                        TextInput {
                            id: input
                            anchors.left: parent.left; anchors.leftMargin: 12
                            anchors.right: go.left; anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            echoMode: TextInput.Password
                            passwordCharacter: "•"
                            color: "white"
                            font.family: Theme.font; font.pixelSize: Theme.tBody
                            clip: true
                            enabled: !lk.busy
                            focus: true
                            onTextChanged: { lk.password = text; if (text !== "") lk.playerOpen = false }
                            Keys.onPressed: e => { if (e.key === Qt.Key_CapsLock) capsT.restart() }
                            Keys.onReturnPressed: lk.submit()
                            Keys.onEnterPressed: lk.submit()
                            Keys.onEscapePressed: { if (lk.playerOpen) lk.playerOpen = false; else input.text = "" }
                            Connections {
                                target: lk
                                function onPasswordChanged() { if (input.text !== lk.password) input.text = lk.password }
                            }
                        }
                        Text {
                            anchors.left: input.left; anchors.verticalCenter: parent.verticalCenter
                            visible: input.text === ""
                            text: lk.busy ? Tr.t("Checking…") : Tr.t("Enter Password")
                            color: Qt.rgba(1, 1, 1, 0.62)
                            font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                        Rectangle {
                            x: parent.width + 40
                            anchors.verticalCenter: parent.verticalCenter
                            width: 30; height: 22; radius: 11
                            color: Theme.blue
                            opacity: lk.caps ? 1 : 0
                            scale: lk.caps ? 1 : 0.6
                            Behavior on opacity { NumberAnimation { duration: 160 } }
                            Behavior on scale { NumberAnimation { duration: 200; easing.type: Theme.ease(Easing.OutBack) } }
                            Icon { anchors.centerIn: parent; name: "capslock"; size: 14; color: "white"; reactive: false }
                        }
                        Rectangle {
                            id: go
                            anchors.right: parent.right; anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22; height: 22; radius: 11
                            color: Qt.rgba(1, 1, 1, 0.28)
                            opacity: input.text !== "" ? 1 : 0
                            scale: input.text !== "" ? 1 : 0.7
                            Behavior on opacity { NumberAnimation { duration: 140 } }
                            Behavior on scale { NumberAnimation { duration: 160; easing.type: Theme.ease(Easing.OutBack) } }
                            Icon { anchors.centerIn: parent; name: "chevron"; size: 11; color: "white" }
                            MouseArea { anchors.fill: parent; onClicked: lk.submit() }
                        }
                        Rectangle {
                            x: parent.width + 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22; height: 22; radius: 11
                            color: hq.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : "transparent"
                            border.width: 1.2; border.color: Qt.rgba(1, 1, 1, 0.7)
                            Text { anchors.centerIn: parent; text: "?"; color: "white"; font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold }
                            MouseArea { id: hq; anchors.fill: parent; hoverEnabled: true; onClicked: lk.helpShown = !lk.helpShown }
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        height: 18
                        text: lk.info !== "" ? lk.info
                            : lk.helpShown ? lk.userName + Tr.t(" · press Enter to unlock")
                            : (fp.active && !lk.fpDead ? Tr.t("Fingerprint or Enter Password") : Tr.t("Enter Password"))
                        opacity: text !== "" ? 1 : 0
                        color: Qt.rgba(1, 1, 1, 0.92)
                        font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                    }
                }
            }
        }
    }
}
