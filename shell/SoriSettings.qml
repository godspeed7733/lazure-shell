import QtQuick
import Quickshell
import Quickshell.Io

Column {
    id: ss
    property bool active: false
    spacing: 16

    readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/lazure-settings"
    readonly property string cfgPath: stateDir + "/sori.json"
    property var cfg: ({})
    property bool on: false
    property bool running: false
    property bool personal: false
    property bool keyShown: false

    function c(k, def) { return cfg[k] === undefined ? def : cfg[k] }
    function setC(k, v) {
        const o = Object.assign({}, cfg); o[k] = v; cfg = o
        saveT.restart()
    }
    Timer {
        id: saveT; interval: 400
        onTriggered: Quickshell.execDetached(["sh", "-c",
            'umask 077; mkdir -p "$1"; printf %s "$2" > "$3.tmp" && mv "$3.tmp" "$3"', "_", ss.stateDir, JSON.stringify(ss.cfg, null, 2), ss.cfgPath])
    }
    FileView {
        id: cfgFile
        path: ss.cfgPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { if (saveT.running) return; try { ss.cfg = JSON.parse(text()) } catch (e) {} }
    }

    function setOn(v) {
        on = v
        Quickshell.execDetached(["sh", "-c", v
            ? 'mkdir -p "$1"; touch "$1/sori-on"; systemctl --user start sori.service'
            : 'rm -f "$1/sori-on"; systemctl --user stop sori.service', "_", stateDir])
        pollT.restart()
    }

    readonly property string defaultModelDir: Quickshell.env("HOME") + "/.local/share/sori/models"
    readonly property string modelDir: c("modelDir", "") || defaultModelDir
    property string modelUse: ""
    property string modelFree: ""
    property bool moving: false
    property string moveErr: ""
    Process {
        id: duP
        command: ["sh", "-c", 'd="$1"; u=""; [ -d "$d" ] && u=$(du -shL "$d" 2>/dev/null | cut -f1); p="$d"; while [ ! -d "$p" ]; do p=$(dirname "$p"); done; echo "use=$u"; echo "free=$(df -h --output=avail "$p" | tail -1 | tr -d " ")"', "_", ss.modelDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const u = text.match(/^use=(.*)$/m), f = text.match(/^free=(.*)$/m)
                ss.modelUse = u ? u[1].trim() : ""; ss.modelFree = f ? f[1].trim() : ""
            }
        }
    }
    onModelDirChanged: if (active && !duP.running) duP.running = true
    function chooseModelDir() {
        Picker.open({ title: Tr.t("Choose a Folder for Sori's Models"), kind: "folder", dir: "/", key: "sori-models" }, p => {
            let target = p.replace(/\/+$/, "")
            if (!/sori-models$/.test(target)) target += "/sori-models"
            if (target === ss.modelDir) return
            ss.moveErr = ""
            ss.moving = true
            ss.moveTarget = target
            moveP.command = ["sh", "-c",
                'old="$1"; new="$2"; systemctl --user stop sori.service; mkdir -p "$new" || exit 2; ' +
                'if [ -d "$old" ] && [ -n "$(ls -A "$old" 2>/dev/null)" ]; then cp -r "$old"/. "$new"/ || exit 3; rm -rf "$old"; fi', "_", ss.modelDir, target]
            moveP.running = true
        })
    }
    property string moveTarget: ""
    Process {
        id: moveP
        onExited: code => {
            ss.moving = false
            if (code === 0) { ss.setC("modelDir", ss.moveTarget === ss.defaultModelDir ? "" : ss.moveTarget); startT.restart() }
            else ss.moveErr = code === 2 ? Tr.t("Can't write to that folder.") : Tr.t("Copying failed – is there enough free space?")
        }
    }
    Timer { id: startT; interval: 900; onTriggered: { Quickshell.execDetached(["systemctl", "--user", "start", "sori.service"]); duP.running = true } }

    Process {
        id: stP
        command: ["sh", "-c", 'systemctl --user is-active -q sori.service && echo R; test -e "$HOME/.local/share/sori/personal-wake.npz" && echo P; test -e "$1/sori-on" && echo O; true', "_", ss.stateDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text
                ss.running = t.indexOf("R") >= 0
                ss.personal = t.indexOf("P") >= 0
                ss.on = t.indexOf("O") >= 0
            }
        }
    }
    Timer { id: pollT; interval: 2500; repeat: true; triggeredOnStart: true; running: ss.active; onTriggered: if (!stP.running) stP.running = true }
    onActiveChanged: if (active && !duP.running) duP.running = true

    Rectangle {
        width: parent.width; height: 96; radius: 12
        color: Theme.card
        Item {
            id: orb
            x: 18; anchors.verticalCenter: parent.verticalCenter
            width: 56; height: 56
            property real a: 0
            NumberAnimation on a { from: 0; to: 360; duration: Theme.dur(6000); loops: Animation.Infinite; running: ss.active && ss.running }
            Rectangle { anchors.fill: parent; radius: width / 2; color: Theme.dark ? "#16161c" : "#f2f1f7"; border.width: 1; border.color: Theme.stroke }
            Repeater {
                model: [["#2ee6c8", 0], ["#8a5cff", 120], ["#ff7a59", 240]]
                delegate: Rectangle {
                    required property var modelData
                    readonly property real ang: (orb.a + modelData[1]) * Math.PI / 180
                    width: 30; height: 30; radius: 15
                    x: orb.width / 2 - 15 + Math.cos(ang) * 8
                    y: orb.height / 2 - 15 + Math.sin(ang) * 8
                    color: modelData[0]; opacity: ss.on ? 0.8 : 0.3
                }
            }
        }
        Column {
            x: 92; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 92 - 70
            spacing: 3
            Row {
                spacing: 8
                Text { text: "Sori"; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: expT.implicitWidth + 12; height: 18; radius: 9
                    color: Qt.rgba(1, 0.62, 0.04, 0.18)
                    border.width: 1; border.color: Qt.rgba(1, 0.62, 0.04, 0.5)
                    Text { id: expT; anchors.centerIn: parent; text: Tr.t("Experimental"); color: Theme.orange; font.family: Theme.font; font.pixelSize: Theme.tCaption; font.weight: Font.DemiBold }
                }
            }
            Text {
                width: parent.width; wrapMode: Text.Wrap
                text: !ss.on ? Tr.t("Voice assistant in English, Hungarian and German. Speech is recognised on this computer.")
                     : ss.running ? (ss.c("listen", true) ? Tr.t("Listening for “Hey Sori”, “Szia Sori” or “Hallo Sori”.") : Tr.t("Press Super + S to talk to Sori."))
                     : Tr.t("Starting… (the first start downloads about 550 MB of voice models)")
                color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
            }
        }
        SettingsToggle {
            anchors.right: parent.right; anchors.rightMargin: 16; anchors.verticalCenter: parent.verticalCenter
            checked: ss.on
            onToggled: ss.setOn(!ss.on)
        }
    }

    SettingsGroup {
        title: Tr.t("Listening")
        opacity: ss.on ? 1 : 0.45
        enabled: ss.on
        SettingsRow {
            title: Tr.t("Listen for “Hey Sori”")
            subtitle: Tr.t("Also “Szia Sori” and “Hallo Sori”. A small on-device model listens; nothing leaves the computer until you speak to Sori.")
            SettingsToggle { checked: ss.c("listen", true); onToggled: ss.setC("listen", !ss.c("listen", true)) }
        }
        SettingsRow {
            title: Tr.t("Spoken Language")
            subtitle: Tr.t("Automatic understands Hungarian, English and German. Choosing one language is more accurate and uses less memory.")
            SettingsPopup {
                current: ss.c("lang", "auto")
                options: [{ k: "auto", t: Tr.t("Auto") }, { k: "hu", t: "Magyar" }, { k: "en", t: "English" }, { k: "de", t: "Deutsch" }]
                onPicked: k => ss.setC("lang", k)
            }
        }
        SettingsRow {
            title: Tr.t("Voice Isolation")
            subtitle: Tr.t("Uses the noise-filtered microphone when the system has one (e.g. RNNoise), so background noise doesn't confuse Sori.")
            SettingsToggle { checked: ss.c("voiceIsolation", true); onToggled: ss.setC("voiceIsolation", !ss.c("voiceIsolation", true)) }
        }
        SettingsRow {
            title: Tr.t("Sensitivity")
            subtitle: Tr.t("Higher wakes up more easily, but also more often by mistake.")
            SettingsSlider {
                width: 180
                from: 0; to: 1
                value: ss.c("sensitivity", 0.5)
                onMoved: v => ss.setC("sensitivity", Math.round(v * 20) / 20)
            }
        }
        SettingsRow {
            title: Tr.t("Train to My Voice")
            subtitle: ss.personal ? Tr.t("Sori is tuned to your voice. Record again if it misses you often.")
                                  : Tr.t("Say each wake phrase twice so Sori recognises your pronunciation better.")
            last: true
            Row {
                spacing: 8
                SettingsButton {
                    visible: ss.personal
                    text: Tr.t("Forget")
                    onClicked: { Quickshell.execDetached(["sh", "-c", 'rm -f "$HOME/.local/share/sori/personal-wake.npz"; systemctl --user restart sori.service']); ss.personal = false }
                }
                SettingsButton {
                    text: ss.personal ? Tr.t("Record Again…") : Tr.t("Record…")
                    primary: ss.running
                    opacity: ss.running ? 1 : 0.45
                    onClicked: if (ss.running) LocalIpc.run(["sori", "enroll"])
                }
            }
        }
    }

    SettingsGroup {
        title: Tr.t("Responses")
        opacity: ss.on ? 1 : 0.45
        enabled: ss.on
        SettingsRow {
            title: Tr.t("Voice Feedback")
            subtitle: Tr.t("Sori answers out loud. When off, answers only appear on screen.")
            SettingsToggle { checked: ss.c("voice", true); onToggled: ss.setC("voice", !ss.c("voice", true)) }
        }
        SettingsRow {
            title: Tr.t("Voice")
            subtitle: Tr.t("A new voice is downloaded the first time (about 180 MB for all three languages).")
            SettingsPopup {
                current: ss.c("voiceGender", "female")
                options: [{ k: "female", t: Tr.t("Female") }, { k: "male", t: Tr.t("Male") }]
                onPicked: k => ss.setC("voiceGender", k)
            }
        }
        SettingsRow {
            title: Tr.t("Keyboard Shortcut")
            subtitle: Tr.t("Talk to Sori without the wake phrase.")
            last: true
            Text { text: "Super + S"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody }
        }
    }

    SettingsGroup {
        title: Tr.t("Storage")
        SettingsRow {
            icon: "drive"; iconColor: Theme.gray; title: Tr.t("Voice Models")
            subtitle: (ss.moving ? Tr.t("Moving…") + " " : "") + ss.modelDir
                      + (ss.modelUse !== "" ? " · " + ss.modelUse : "") + (ss.modelFree !== "" ? " · " + ss.modelFree + " " + Tr.t("available") : "")
                      + (ss.moveErr !== "" ? "\n" + ss.moveErr : "")
            Row {
                spacing: 8
                SettingsButton {
                    visible: ss.c("modelDir", "") !== "" && !ss.moving
                    text: Tr.t("Default")
                    onClicked: {
                        ss.moving = true; ss.moveErr = ""
                        ss.moveTarget = ss.defaultModelDir
                        moveP.command = ["sh", "-c", 'old="$1"; new="$2"; systemctl --user stop sori.service; mkdir -p "$new" || exit 2; if [ -d "$old" ] && [ -n "$(ls -A "$old" 2>/dev/null)" ]; then cp -r "$old"/. "$new"/ || exit 3; rm -rf "$old"; fi', "_", ss.modelDir, ss.defaultModelDir]
                        moveP.running = true
                    }
                }
                SettingsButton { text: Tr.t("Change…"); opacity: ss.moving ? 0.45 : 1; onClicked: if (!ss.moving) ss.chooseModelDir() }
            }
        }
        SettingsRow {
            last: true
            title: Tr.t("About 550 MB, more with the other voice set.")
            subtitle: Tr.t("Existing models are moved, not downloaded again. If the drive isn't mounted, Sori waits instead of filling your system disk.")
        }
    }

    SettingsGroup {
        title: Tr.t("Conversation")
        opacity: ss.on ? 1 : 0.45
        enabled: ss.on
        SettingsRow {
            title: Tr.t("Claude API Key")
            subtitle: Tr.t("Simple commands work offline. With a key, Sori understands longer requests, can do several things at once and can chat. Only what you say to Sori is sent to Anthropic. The key is stored only on this computer.")
            last: true
        }
    }
    Row {
        width: parent.width
        spacing: 8
        opacity: ss.on ? 1 : 0.45
        enabled: ss.on
        MacField {
            id: keyIn
            width: parent.width - showBtn.width - saveBtn.width - 16
            placeholder: "sk-ant-…"
            input.echoMode: ss.keyShown ? TextInput.Normal : TextInput.Password
            text: ss.c("apiKey", "")
            onAccepted: ss.setC("apiKey", text.trim())
        }
        SettingsButton { id: showBtn; text: ss.keyShown ? Tr.t("Hide") : Tr.t("Show"); onClicked: ss.keyShown = !ss.keyShown }
        SettingsButton {
            id: saveBtn
            text: Tr.t("Save")
            primary: keyIn.text.trim() !== ss.c("apiKey", "")
            onClicked: ss.setC("apiKey", keyIn.text.trim())
        }
    }

    Row {
        spacing: 8
        visible: ss.on
        SettingsButton {
            text: Tr.t("Try Sori")
            opacity: ss.running ? 1 : 0.45
            onClicked: if (ss.running) LocalIpc.run(["sori", "talk"])
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Tr.t("Try: “What's the weather?”, “Turn the volume to 30”, „Nyisd meg a Firefoxot”, „Wie spät ist es?”")
            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
        }
    }
}
