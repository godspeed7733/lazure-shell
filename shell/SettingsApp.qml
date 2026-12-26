import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import "fmt.js" as Fmt
import "lockfonts.js" as LockFonts

Scope {
    id: st
    property bool shown: false
    property string page: "general"
    Connections {
        target: st
        function onPageChanged() { if (st.page === "update") { st.page = "general"; LocalIpc.run(["update", "open"]) } }
    }

    property var s: ({})
    function btState(o) {
        const a = Bluetooth.defaultAdapter
        o.bt = a && a.enabled ? "yes" : "no"
        let n = ""
        const ds = Bluetooth.devices.values
        for (let i = 0; i < ds.length; i++) if (ds[i].connected) { n = ds[i].deviceName || ds[i].name || ""; break }
        o.btdev = n
        return o
    }
    property real brightness: 0.5
    property int dockSize: 40
    property int dockMargin: 6
        component SliderCell: Item {
            id: sc
            property string title: ""
            property string lo: ""
            property string mid: ""
            property real midAt: 0.1
            property string hi: ""
            property real from: 0
            property real to: 1
            property real step: 0
            property real value: 0
            signal moved(real v)
            implicitHeight: 84
            Text {
                x: 10; y: 12
                text: sc.title
                color: Theme.fg
                font.family: Theme.font; font.pixelSize: Theme.tBody
            }
            SettingsSlider {
                id: scSl
                x: 10; y: 34
                width: Math.max(80, sc.width - 28)
                from: sc.from; to: sc.to; step: sc.step
                value: sc.value
                onMoved: v => sc.moved(v)
            }
            Text {
                x: 10; y: 60
                text: sc.lo
                color: Theme.fg2
                font.family: Theme.font; font.pixelSize: Theme.tSubhead
            }
            Text {
                visible: sc.mid !== ""
                x: 10 + sc.midAt * scSl.width
                y: 60
                text: sc.mid
                color: Theme.fg2
                font.family: Theme.font; font.pixelSize: Theme.tSubhead
            }
            Text {
                x: sc.width - 18 - width; y: 60
                text: sc.hi
                color: Theme.fg2
                font.family: Theme.font; font.pixelSize: Theme.tSubhead
            }
        }
        component RangeRow: SettingsRow {
            id: rr
            property string lo: ""
            property string hi: ""
            property real from: 0
            property real to: 1
            property real step: 0
            property real value: 0
            signal moved(real v)
            Text {
                text: rr.lo; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                anchors.verticalCenter: parent.verticalCenter
            }
            SettingsSlider {
                width: 190
                from: rr.from; to: rr.to; step: rr.step
                value: rr.value
                onMoved: v => rr.moved(v)
            }
            Text {
                text: rr.hi; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    property bool dockMagnify: true
    property real dockMag: 1.55
    property var dockOpts: ({ divider: true, dots: true, bounce: true })
    function saveDockOpts() {
        const o = dockOpts
        const t = "mag=" + dockMag.toFixed(2) + " divider=" + (o.divider ? "on" : "off") + " dots=" + (o.dots ? "on" : "off") + " bounce=" + (o.bounce ? "on" : "off") + "\n"
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$2")" && printf "%s" "$1" > "$2"', "_", t, st.stateDir + "/dock-opts"])
    }
    function setDockOpt(k, v) { const o = Object.assign({}, dockOpts); o[k] = v; dockOpts = o; saveDockOpts() }
    Timer { id: dockOptsSave; interval: 120; onTriggered: st.saveDockOpts() }
    FileView {
        path: st.stateDir + "/dock-opts"
        printErrors: false
        onLoaded: {
            const t = text()
            const g = k => { const m = t.match(new RegExp("\\b" + k + "=(\\S+)")); return m ? m[1] : "" }
            const mag = parseFloat(g("mag"))
            if (!isNaN(mag)) st.dockMag = Math.max(1.1, Math.min(2.2, mag))
            st.dockOpts = { divider: g("divider") !== "off", dots: g("dots") !== "off", bounce: g("bounce") !== "off" }
        }
    }
    property string dockHide: "off"
    property var inp: ({})
    property string wallpaper: ""
    property var customWalls: []
    property var defaultWalls: []
    property var wallGroups: []
    property var info: ({})

    readonly property string home: Quickshell.env("HOME")
    readonly property string stateDir: home + "/.local/state/lazure-settings"
    readonly property string cfg: home + "/.config/quickshell/lazure"

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: sink ? sink.audio : null
    PwObjectTracker { objects: st.sink ? [st.sink] : [] }

    readonly property var pages: allPages.filter(x => (x.id !== "backups" || Backups.featureOn) && (x.id !== "sori" || st.soriFeature))

    property bool soriFeature: false
    FileView {
        id: soriFeatFile
        path: st.stateDir + "/sori-feature"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: st.soriFeature = true
        onLoadFailed: st.soriFeature = soriOnFile.loaded
    }
    FileView {
        id: soriOnFile
        property bool loaded: false
        path: st.stateDir + "/sori-on"
        printErrors: false
        onLoaded: { loaded = true; st.soriFeature = true }
    }
    function setSoriFeature(on) {
        soriFeature = on
        run(on ? 'mkdir -p "' + stateDir + '" && touch "' + stateDir + '/sori-feature"'
               : 'rm -f "' + stateDir + '/sori-feature" "' + stateDir + '/sori-on"; systemctl --user stop sori.service')
        if (!on && page === "sori") page = "about"
    }
    readonly property var allPages: [
        { id: "wifi",       title: "Wi-Fi",                      icon: "set/wifi",       color: "#3b86f7" },
        { id: "bluetooth",  title: "Bluetooth",                  icon: "set/bluetooth",  color: "#3b86f7" },
        { id: "network",    title: Tr.t("Network"),              icon: "set/globe",      color: "#3b86f7" },
        { id: "battery",    title: Tr.t("Battery"),              icon: "set/battery",    color: "#5cc45f" },
        { id: "general",    title: Tr.t("General"),              icon: "set/gear",       color: "#8f8f94", gap: true },
        { id: "access",     title: Tr.t("Accessibility"),        icon: "set/access",     color: "#3b86f7" },
        { id: "appearance", title: Tr.t("Appearance"),           icon: "set/appearance", color: "#050506", top: "#38383a" },
        { id: "sori",       title: "Sori",                       icon: "sori",           color: "#a45cf0", top: "#f28a5c" },
        { id: "dock",       title: Tr.t("Desktop & Dock"),       icon: "set/dock",       color: "#050506", top: "#38383a" },
        { id: "display",    title: Tr.t("Displays"),             icon: "set/display",    color: "#3b86f7" },
        { id: "notch",      title: "Notch",                      icon: "set/notch",      color: "#8f8f94" },
        { id: "wallpaper",  title: Tr.t("Wallpaper"),            icon: "set/wallpaper",  color: "#52b9e0" },
        { id: "notifications", title: Tr.t("Notifications"),     icon: "set/bell",       color: "#eb4c47", gap: true },
        { id: "sound",      title: Tr.t("Sound"),                icon: "set/sound",      color: "#f0405e" },
        { id: "focus",      title: Tr.t("Focus"),                icon: "set/focus",      color: "#5a50dc" },
        { id: "screentime", title: Tr.t("Screen Time"),          icon: "set/hourglass",  color: "#5a50dc" },
        { id: "lock",       title: Tr.tc("settings", "Lock Screen"), icon: "set/lock",   color: "#050506", top: "#38383a", gap: true },
        { id: "keyboard",   title: Tr.t("Keyboard"),             icon: "set/keyboard",   color: "#8f8f94", gap: true },
        { id: "input",      title: "Trackpad",                   icon: "set/trackpad",   color: "#8f8f94" },
        { id: "mouse",      title: Tr.t("Mouse"),                icon: "set/mouse",      color: "#8f8f94" },
        { id: "about",      title: Tr.t("About"),                icon: "set/about",      color: "#8f8f94", parent: "general" },
        { id: "update",     title: Tr.t("Software Update"),      icon: "download",       color: "#8f8f94", parent: "general" },
        { id: "datetime",   title: Tr.t("Date & Time"),          icon: "set/clock",      color: "#3b86f7", parent: "general" },
        { id: "language",   title: Tr.t("Language & Region"),    icon: "set/language",   color: "#3b86f7", parent: "general" },
        { id: "backups", title: "Backups",              icon: "set/backups", color: "#30a585", parent: "general" },
        { id: "widgets",    title: Tr.t("Widgets"),              icon: "set/widgets",    color: "#f08c1e", parent: "dock" },
        { id: "sidecar",    title: Tr.t("Sidecar (iPad)"),       icon: "set/ipad",       color: "#3b86f7", parent: "display" }
    ]
    readonly property var pageInfo: allPages.find(p => p.id === page) || null
    readonly property string pageTitle: page === "account" ? Tr.t("Users & Groups") : pageInfo ? pageInfo.title : ""
    readonly property string sideSel: query.trim() === "" && pageInfo && pageInfo.parent ? pageInfo.parent : page
    property string query: ""
    readonly property var shownPages: query.trim() === "" ? pages.filter(p => !p.parent) : pages.filter(p => p.title.toLowerCase().indexOf(query.trim().toLowerCase()) >= 0)
    property var hist: []
    property int hi: -1
    property bool navving: false
    function goBack() { if (hi > 0) { navving = true; hi--; page = hist[hi]; navving = false } }
    function goFwd() { if (hi < hist.length - 1) { navving = true; hi++; page = hist[hi]; navving = false } }
    Component.onCompleted: { hist = [page]; hi = 0 }
    readonly property string userName: Quickshell.env("USER")

    property string gecosName: ""
    property string fullName: ""
    property bool isAdmin: false
    property int faceRev: 0
    property bool hasFace: false
    readonly property string facePath: Quickshell.env("HOME") + "/.face"
    readonly property string shownName: fullName !== "" ? fullName : (gecosName !== "" ? gecosName : userName)
    FileView {
        id: nameFile
        path: Quickshell.env("HOME") + "/.local/state/lazure-settings/account-name"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: st.fullName = text().trim()
        onLoadFailed: st.fullName = ""
    }
    Process {
        id: acctProc
        running: true
        command: ["sh", "-c", 'echo "name=$(getent passwd "$USER" | cut -d: -f5 | cut -d, -f1)"; ' +
                              'echo "admin=$(id -nG | tr " " "\\n" | grep -qx wheel && echo yes || echo no)"; ' +
                              '[ -s "$HOME/.face" ] && echo face=yes || echo face=no']
        stdout: StdioCollector {
            onStreamFinished: {
                for (const l of text.split("\n")) {
                    if (l.indexOf("name=") === 0) st.gecosName = l.slice(5).trim()
                    else if (l === "admin=yes") st.isAdmin = true
                    else if (l.indexOf("face=") === 0) st.hasFace = l === "face=yes"
                }
            }
        }
    }
    function setFullName(n) {
        n = n.trim()
        fullName = n
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")"; printf "%s\n" "$2" > "$1"', "_", nameFile.path, n])
    }
    function chooseFace() {
        Picker.open({ title: Tr.t("Choose Picture"), kind: "file", dir: Quickshell.env("HOME") + "/Pictures",
                      filters: [{ name: Tr.t("Images"), exts: ["png", "jpg", "jpeg", "webp", "heic"] }] }, r => {
            let f = Array.isArray(r) ? r[0] : r
            if (!f) return
            f = String(f).replace(/^file:\/\//, "")
            Quickshell.execDetached(["sh", "-c",
                '(command -v magick >/dev/null && magick "$1" -auto-orient -resize 512x512^ -gravity center -extent 512x512 "png:$2.tmp" || cp "$1" "$2.tmp") && mv "$2.tmp" "$2"',
                "_", f, st.facePath])
            faceT.restart()
        })
    }
    function removeFace() { Quickshell.execDetached(["rm", "-f", facePath]); hasFace = false; faceRev++ }
    Timer { id: faceT; interval: 700; onTriggered: { st.hasFace = true; st.faceRev++ } }

    component Avatar: Item {
        id: av
        property real size: 42
        property string name: ""
        property string src: ""
        width: size; height: size
        Rectangle {
            anchors.fill: parent; radius: width / 2
            gradient: Gradient {
                GradientStop { position: 0; color: "#a0a0a8" }
                GradientStop { position: 1; color: "#6b6b72" }
            }
            visible: avImg.status !== Image.Ready
            Text {
                anchors.centerIn: parent
                text: av.name.length > 0 ? av.name.charAt(0).toUpperCase() : "?"
                color: "white"; font.family: Theme.font; font.pixelSize: av.size * 0.45; font.weight: Font.DemiBold
            }
        }
        Image {
            id: avImg
            anchors.fill: parent
            visible: false
            source: av.src
            sourceSize: Qt.size(av.size * 2, av.size * 2)
            fillMode: Image.PreserveAspectCrop
            cache: false
            asynchronous: true
        }
        Rectangle { id: avMask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
        MultiEffect {
            anchors.fill: parent
            visible: avImg.status === Image.Ready
            source: avImg
            maskEnabled: true
            maskSource: avMask
        }
    }

    function flag(k) { return s[k] === "yes" }
    function setFlag(k, v) { const o = Object.assign({}, s); o[k] = v ? "yes" : "no"; s = o }
    function setLanguage(code) { Tr.lang = code; run("lazure-language " + code) }
    function setKbd(i) { const o = Object.assign({}, s); o.kbd = String(i); s = o }
    function run(cmd) {
        if (/^lazure-ipc [A-Za-z0-9 _.-]+$/.test(cmd)) LocalIpc.run(cmd.split(" ").slice(1))
        else Quickshell.execDetached(["sh", "-c", cmd])
        repoll.restart()
    }
    function openCC(fn) { Quickshell.execDetached(["qs", "-p", cfg, "ipc", "call", "controlcenter", fn]) }

    function parseKV(t) {
        const o = {}
        for (const l of t.split("\n")) {
            const i = l.indexOf("=")
            if (i > 0) o[l.slice(0, i)] = l.slice(i + 1).trim()
        }
        return o
    }

    onShownChanged: if (shown) { poll.running = true; loadAbout() }
    onPageChanged: {
        loadAbout(); loadTz()
        if (!navving && hist.length > 0 && hist[hi] !== page) { hist = hist.slice(0, hi + 1).concat([page]); hi = hist.length - 1 }
    }
    function loadAbout() { if (shown && page === "about" && !aboutProc.running) aboutProc.running = true }

    IpcHandler {
        target: "settings"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { st.shown = !st.shown }
        function open(): void { st.shown = true }
        function close(): void { st.shown = false }
        function openPage(p: string): void { st.page = p === "desktop" ? "dock" : p; st.shown = true }
    }

    Process {
        id: poll
        command: ["sh", "-c", `
echo "wifi=$(nmcli radio wifi | grep -q enabled && echo yes || echo no)"
S=$(nmcli -t -f ACTIVE,SSID dev wifi list --rescan no 2>/dev/null | sed -n 's/^yes://p' | head -n1)
[ -n "$S" ] || S=$(nmcli -t -f TYPE,STATE,CONNECTION dev 2>/dev/null | sed -n 's/^wifi:connected://p' | head -n1)
echo "ssid=$S"
echo "eth=$(nmcli -t -f TYPE,STATE dev 2>/dev/null | grep -q '^ethernet:connected' && echo yes || echo no)"
echo "night=$(pidof wlsunset >/dev/null && echo yes || echo no)"
echo "side=$(pgrep -x wayvnc >/dev/null && echo yes || echo no)"
echo "game=$([ -f $HOME/.local/state/lazure-settings/gaming ] && echo yes || echo no)"
echo "tiling=$(grep -q tiling $HOME/.local/state/lazure-settings/layout 2>/dev/null && echo yes || echo no)"
echo "deskicons=$(grep -q off $HOME/.local/state/lazure-settings/desktop-icons 2>/dev/null && echo no || echo yes)"
echo "reveal=$(grep -q off $HOME/.local/state/lazure-settings/reveal-desktop 2>/dev/null && echo no || echo yes)"
echo "deskstacks=$(grep -q on $HOME/.local/state/lazure-settings/desktop-stacks 2>/dev/null && echo yes || echo no)"
echo "dynwall=$(grep -q on $HOME/.local/state/lazure-settings/dynamic-wallpaper 2>/dev/null && echo yes || echo no)"
echo "bright=$(brightnessctl -c backlight -m 2>/dev/null | cut -d, -f4 | tr -d %)"
echo "kbd=$(hyprctl devices -j 2>/dev/null | jq -r '(.keyboards | (map(select(.main))[0] // .[0])) | .active_layout_index' 2>/dev/null)"
echo "dnd=$([ -f $HOME/.local/state/lazure-settings/dnd ] && echo yes || echo no)"
echo "bat=$(cat /sys/class/power_supply/BAT*/capacity 2>/dev/null | head -n1)"
echo "batstat=$(cat /sys/class/power_supply/BAT*/status 2>/dev/null | head -n1)"
echo "profile=$(powerprofilesctl get 2>/dev/null)"
echo "ntp=$(timedatectl show -p NTP --value 2>/dev/null | grep -qx yes && echo yes || echo no)"
echo "tz=$(timedatectl show -p Timezone --value 2>/dev/null)"
echo "clock24=$([ "$(cat $HOME/.local/state/lazure-settings/clock24 2>/dev/null)" = off ] && echo no || echo yes)"
echo "clocksec=$([ "$(cat $HOME/.local/state/lazure-settings/clock-seconds 2>/dev/null)" = on ] && echo yes || echo no)"
I=$HOME/.local/state/lazure-settings/idle
g() { v=$(sed -n "s/^$1=//p" "$I" 2>/dev/null | head -n1); echo "\${v:-$2}"; }
echo "idle_enabled=$([ "$(g enabled on)" = off ] && echo no || echo yes)"
echo "idle_sleeplock=$([ "$(g sleeplock on)" = off ] && echo no || echo yes)"
echo "idle_dim=$(g dim 5)"
echo "idle_lock=$(g lock 8)"
echo "idle_off=$(g off 10)"
echo "idle_sleep=$(g sleep 30)"
`]
        stdout: StdioCollector {
            onStreamFinished: {
                const o = st.btState(st.parseKV(text))
                st.s = o
                if (!bTimer.running && !brightSl.pressed && o.bright) st.brightness = parseInt(o.bright) / 100
            }
        }
    }
    Timer {
        interval: 2000; repeat: true; running: st.shown
        onTriggered: if (!poll.running) poll.running = true
    }
    Timer { id: repoll; interval: 500; onTriggered: if (!poll.running) poll.running = true }
    Timer {
        id: bTimer; interval: 60
        onTriggered: Quickshell.execDetached(["brightnessctl", "-c", "backlight", "-q", "set", Math.round(st.brightness * 100) + "%"])
    }

    Process {
        id: aboutProc
        command: ["sh", "-c", `
echo "os=$(grep '^PRETTY_NAME=' /etc/os-release | cut -d= -f2- | tr -d '"')"
echo "kernel=$(uname -r)"
echo "host=$(uname -n)"
echo "wm=Hyprland $(hyprctl version -j 2>/dev/null | jq -r '.tag' 2>/dev/null)"
echo "cpu=$(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/^ *//')"
echo "mem=$(free -h | awk '/Mem:/{print $2}')"
echo "uptime=$(uptime -p | sed 's/^up //')"
`]
        stdout: StdioCollector { onStreamFinished: st.info = st.parseKV(text) }
    }

    property string scUser: "ipad"
    property string scPass: ""
    property string scRes: "2388x1668@60"
    property string scIp: ""
    Process {
        id: scIpProc
        command: ["sh", "-c", "ip -4 route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \\([0-9.]*\\).*/\\1/p' | head -n1; hostname -I 2>/dev/null | tr ' ' '\\n' | grep -E '^[0-9]+\\.' | head -n1"]
        stdout: StdioCollector {
            onStreamFinished: { const l = text.split("\n").map(x => x.trim()).filter(x => x !== ""); st.scIp = l.length > 0 ? l[0] : "" }
        }
    }
    Timer {
        interval: 4000; repeat: true; triggeredOnStart: true
        running: st.page === "sidecar"
        onTriggered: if (!scIpProc.running) scIpProc.running = true
    }
    property string scQuality: "balanced"
    readonly property var scQualityList: [
        { k: "sharp", t: Tr.t("Sharp"), d: Tr.t("Native resolution, 30 fps") },
        { k: "balanced", t: Tr.t("Balanced"), d: Tr.t("Half resolution, 60 fps") },
        { k: "smooth", t: Tr.t("Smooth"), d: Tr.t("Lower resolution, 60 fps – least lag") }
    ]
    FileView {
        id: scQFile
        path: st.stateDir + "/sidecar-quality"
        printErrors: false
        onLoaded: { const t = scQFile.text().trim(); if (t !== "") st.scQuality = t }
    }
    function setSidecarQuality(k) {
        scQuality = k
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$2"; printf "%s" "$1" > "$2/sidecar-quality"; pgrep -x wayvnc >/dev/null && { lazure-sidecar off; sleep 0.5; lazure-sidecar on; } || true', "_", k, stateDir])
        scMsg = "Applied" + (flag("side") ? " – Sidecar restarted" : " next time Sidecar is turned on")
    }
    property bool scShow: false
    property string scMsg: ""
    readonly property var scResList: [
        { k: "2388x1668@60", t: "iPad 11\"" }, { k: "2360x1640@60", t: "iPad Air 10.9\"" },
        { k: "2732x2048@60", t: "iPad Pro 12.9\"" }, { k: "2224x1668@60", t: "iPad Pro 10.5\"" }
    ]
    FileView {
        id: scCfg
        path: st.home + "/.config/wayvnc/config"
        printErrors: false
        onLoaded: {
            const o = st.parseKV(scCfg.text())
            if (o.username) st.scUser = o.username
            if (o.password !== undefined) st.scPass = o.password
        }
    }
    FileView {
        id: scResFile
        path: st.stateDir + "/sidecar-res"
        printErrors: false
        onLoaded: { const t = scResFile.text().trim(); if (t !== "") st.scRes = t }
    }
    function saveSidecar(user, pass) {
        user = user.trim()
        if (!/^[A-Za-z0-9._-]{1,32}$/.test(user)) { scMsg = "Username: letters, numbers . _ - only"; return }
        if (pass.length < 6 || !/^[\x21-\x7e]+$/.test(pass)) { scMsg = "Password: at least 6 characters, no spaces"; return }
        Quickshell.execDetached(["sh", "-c",
            'D="$HOME/.config/wayvnc"; mkdir -p "$D"; ' +
            'printf "address=0.0.0.0\\nenable_auth=true\\nusername=%s\\npassword=%s\\nrsa_private_key_file=%s\\n" "$1" "$2" "$D/rsa.pem" > "$D/config"; ' +
            'chmod 600 "$D/config"; pgrep -x wayvnc >/dev/null && { lazure-sidecar off; sleep 0.5; lazure-sidecar on; } || true',
            "_", user, pass])
        scUser = user; scPass = pass
        scMsg = "Saved" + (flag("side") ? " – Sidecar restarted" : "")
        scReload.restart()
    }
    Timer { id: scReload; interval: 800; onTriggered: scCfg.reload() }
    function setSidecarRes(k) {
        scRes = k
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$2"; printf "%s" "$1" > "$2/sidecar-res"', "_", k, stateDir])
        scMsg = "Applies next time Sidecar is turned on"
    }

    FileView {
        id: wpFile
        path: st.stateDir + "/wallpaper"
        watchChanges: true
        printErrors: false
        onFileChanged: wpFile.reload()
        onLoaded: st.wallpaper = wpFile.text().trim()
    }
    FileView {
        id: customFile
        path: st.stateDir + "/custom_wallpapers.json"
        watchChanges: true
        printErrors: false
        onFileChanged: customFile.reload()
        onLoaded: {
            try {
                const o = JSON.parse(customFile.text())
                const a = Array.isArray(o) ? o : o.wallpapers
                if (Array.isArray(a)) st.customWalls = a.filter(x => typeof x === "string")
            } catch (e) {}
        }
    }
    Process {
        id: defaults
        running: true
        command: ["sh", "-c", `
for d in "$HOME/Pictures/Wallpapers" /run/current-system/sw/share/backgrounds /run/current-system/sw/share/backgrounds/gnome /run/current-system/sw/share/wallpapers "$HOME/.nix-profile/share/backgrounds/gnome"; do
  [ -d "$d" ] || continue
  find -L "$d" -maxdepth 2 -type f 2>/dev/null | grep -iE '[.](png|jpe?g|webp)$' |
    awk -v d="$d" '{ p = $0; sub(/\\/[^\\/]*$/, "", p); if (p == d) print "|" $0; else { n = split(p, a, "/"); print a[n] "|" $0 } }'
done | sort -u
`]
        stdout: StdioCollector {
            onStreamFinished: {
                const byCat = ({})
                for (const r of text.split("\n")) {
                    if (r === "") continue
                    const i = r.indexOf("|")
                    if (i < 0) continue
                    const cat = r.slice(0, i)
                    if (byCat[cat] === undefined) byCat[cat] = []
                    byCat[cat].push(r.slice(i + 1))
                }
                st.defaultWalls = byCat[""] !== undefined ? byCat[""] : []
                const order = ["Cheetah & Puma", "Jaguar", "Panther", "Tiger", "Leopard", "Snow Leopard",
                               "Lion", "Mountain Lion", "Mavericks", "Yosemite", "El Capitan", "Sierra",
                               "High Sierra", "Mojave", "Catalina", "Big Sur", "Monterey", "Ventura",
                               "Sonoma", "Sequoia", "Tahoe"]
                const cats = Object.keys(byCat).filter(c => c !== "")
                cats.sort((a, b) => {
                    const ia = order.indexOf(a), ib = order.indexOf(b)
                    if (ia >= 0 && ib >= 0) return ia - ib
                    if (ia >= 0) return -1
                    if (ib >= 0) return 1
                    return a < b ? -1 : (a > b ? 1 : 0)
                })
                st.wallGroups = cats.map(c => ({ title: c, items: byCat[c] }))
            }
        }
    }
    function pickWallpaper() {
        Picker.open({ title: Tr.t("Select Wallpaper"), key: "wallpaper", dir: "~/Pictures",
                      filters: [{ name: Tr.t("Images"), exts: ["png", "jpg", "jpeg", "webp"] }] },
                    p => { st.addCustom(p); st.setWallpaper(p) })
    }

    function setWallpaper(p) {
        wallpaper = p
        Quickshell.execDetached(["lazure-set-wallpaper", p])
    }
    function saveCustom(list) {
        customWalls = list
        Quickshell.execDetached(["sh", "-c",
            'mkdir -p "$2" && printf "%s" "$1" > "$2/custom_wallpapers.json"',
            "_", JSON.stringify({ wallpapers: list }), stateDir])
    }
    function addCustom(p) { if (customWalls.indexOf(p) < 0) saveCustom(customWalls.concat([p])) }
    function removeCustom(p) { saveCustom(customWalls.filter(x => x !== p)) }

    readonly property var dockPresets: [32, 40, 56]
    function snapDock(n) {
        let b = dockPresets[0]
        for (const p of dockPresets) if (Math.abs(p - n) < Math.abs(b - n)) b = p
        return b
    }
    FileView {
        id: sizeFile
        path: st.stateDir + "/dock"
        watchChanges: true
        printErrors: false
        onFileChanged: sizeFile.reload()
        onLoaded: {
            if (dockApply.running) return
            const t = sizeFile.text()
            const a = t.match(/ICON_SIZE=(\d+)/)
            if (a) st.dockSize = Math.max(32, Math.min(96, parseInt(a[1])))
            const m = t.match(/MARGIN=(\d+)/)
            if (m) st.dockMargin = Math.max(0, Math.min(40, parseInt(m[1])))
        }
    }
    FileView {
        id: hoverFile
        path: st.stateDir + "/dock-hover"
        watchChanges: true
        printErrors: false
        onFileChanged: hoverFile.reload()
        onLoaded: st.dockMagnify = hoverFile.text().trim() !== "off"
    }
    FileView {
        id: hideFile
        path: st.stateDir + "/dock-autohide"
        watchChanges: true
        printErrors: false
        onFileChanged: hideFile.reload()
        onLoaded: {
            const t = hideFile.text().trim()
            st.dockHide = (t === "always" || t === "smart") ? t : "off"
        }
    }
    property string winAnim: "pop"
    readonly property var winAnimList: [
        { k: "pop", t: "Pop", d: Tr.t("The window shrinks slightly and fades out") },
        { k: "slide", t: Tr.t("Slide"), d: Tr.t("The window slides away") },
        { k: "genie", t: "Genie", d: Tr.t("The window squeezes together and vanishes (Hyprland “gnomed” style)") },
        { k: "funnel", t: Tr.t("Funnel"), d: "The window pours into the Dock like a funnel. Applies to ⌘Q / lazure-close-window only, not the window's own ✕" }
    ]
    FileView {
        id: winAnimFile
        path: st.stateDir + "/window-close-anim"
        printErrors: false
        onLoaded: { const t = winAnimFile.text().trim(); if (t === "slide" || t === "genie" || t === "funnel") st.winAnim = t; else st.winAnim = "pop" }
    }
    function setWinAnim(k) { winAnim = k; Quickshell.execDetached(["lazure-window-anim", k]) }
    property string fontMsg: ""
    property bool fontErr: false
    property string fontAct: ""
    property string fontField: ""
    function fontTr(m) {
        const q = /^"(.+)" (is not installed\..*)$/.exec(m)
        if (q) return "\"" + q[1] + "\" " + Tr.t(q[2])
        const i = m.indexOf(": ")
        if (i > 0) return m.slice(0, i + 2) + Tr.t(m.slice(i + 2))
        return Tr.t(m)
    }
    function fontRun(act, args) {
        if (fontProc.running) return
        if (act === "add" && args.length === 0) return
        fontAct = act
        fontProc.command = ["lazure-font", act].concat(args)
        fontProc.running = true
    }
    Process {
        id: fontProc
        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.trim().split("\n").pop() || ""
                const t = line.split("\t")
                if (t[0] === "OK") {
                    st.fontErr = false
                    if (st.fontAct === "add") {
                        st.fontMsg = Tr.t("Font added:") + " " + t[1]
                        st.fontField = t[1]
                        fontChain.fam = t[1]; fontChain.restart()
                    } else st.fontMsg = Tr.t("System font:") + " " + (t[1] || "Inter")
                } else {
                    st.fontErr = true
                    st.fontMsg = t[0] === "ERR" ? st.fontTr(t[1] || "") : Tr.t("The font helper (lazure-font) is not available. Rebuild the system first.")
                    Theme.sound("error")
                }
            }
        }
    }
    Timer { id: fontChain; property string fam: ""; interval: 600; onTriggered: st.fontRun("set", [fam]) }

    function setAppearance(k, v) {
        if (k === "mode") { Quickshell.execDetached(["lazure-appearance", v]); return }
        if (k === "accent") { Quickshell.execDetached(["lazure-appearance", "accent", v]); return }
        if (k === "refract") { Quickshell.execDetached(["lazure-appearance", "refract", v]); return }
        Quickshell.execDetached(["sh", "-c",
            'd="$1"; f="$d/appearance"; mkdir -p "$d"; t="$f.$$"; { grep -v "^$2=" "$f" 2>/dev/null; echo "$2=$3"; } > "$t" && mv "$t" "$f"',
            "_", stateDir, k, v])
    }
    function setS(k, v) { const o = Object.assign({}, s); o[k] = v; s = o }
    function setProfile(p) { setS("profile", p); run("powerprofilesctl set " + p) }

    function idleMin(k, d) { const v = parseInt(s["idle_" + k]); return isNaN(v) ? d : v }
    function setIdle(k, v) {
        setS("idle_" + k, String(v))
        run("lazure-idle-set " + k + " " + v)
    }

    property string clockStyle: "digital"
    property string lockClock: "classic"
    property string lockNotifs: "show"
    property string clockCity: ""
    readonly property var clockStyles: [
        { k: "digital", t: Tr.t("Digital"), w: 240, h: 112 },
        { k: "ticks",   t: Tr.t("Ticks"),   w: 160, h: 160 },
        { k: "bold",    t: Tr.t("Bold"),    w: 112, h: 112 },
        { k: "world",   t: Tr.t("World"),   w: 240, h: 112 },
        { k: "analog",  t: Tr.t("Analog"),  w: 130, h: 130 },
        { k: "city",    t: Tr.t("City"),    w: 160, h: 160 },
        { k: "quad",    t: "Quad",    w: 130, h: 130 },
        { k: "dials",   t: Tr.t("Dials"),   w: 340, h: 130 },
        { k: "batons",  t: Tr.t("Batons"),  w: 160, h: 160 },
        { k: "square",  t: Tr.t("Square"),  w: 160, h: 160 }
    ]
    readonly property var cities: [
        { c: "London", z: "Europe/London", a: "LON", o: 0 }, { c: "Budapest", z: "Europe/Budapest", a: "BUD", o: 60 },
        { c: "Paris", z: "Europe/Paris", a: "PAR", o: 60 }, { c: "New York", z: "America/New_York", a: "NYC", o: -300 },
        { c: "Los Angeles", z: "America/Los_Angeles", a: "LAX", o: -480 }, { c: "Cupertino", z: "America/Los_Angeles", a: "CUP", o: -480 },
        { c: "Tokyo", z: "Asia/Tokyo", a: "TYO", o: 540 }, { c: "Sydney", z: "Australia/Sydney", a: "SYD", o: 600 },
        { c: "Dubai", z: "Asia/Dubai", a: "DXB", o: 240 }, { c: "Riyadh", z: "Asia/Riyadh", a: "RUH", o: 180 },
        { c: "Singapore", z: "Asia/Singapore", a: "SIN", o: 480 }, { c: "Kolkata", z: "Asia/Kolkata", a: "KOL", o: 330 },
        { c: "Cape Town", z: "Africa/Johannesburg", a: "CT", o: 120 }
    ]
    property var zoneSel: []
    readonly property var previewZones: {
        const src = zoneSel.length > 0 ? zoneSel : [cities[0], cities[3], cities[6], cities[7]]
        return src.slice(0, 4).map(x => ({ city: x.c, abbr: x.a, off: x.o }))
    }
    FileView {
        id: clockZonesF
        path: st.stateDir + "/clock-zones"
        watchChanges: true
        printErrors: false
        onFileChanged: clockZonesF.reload()
        onLoaded: {
            const out = []
            for (const l of clockZonesF.text().split("\n")) {
                const p = l.trim().split("|")
                if (p.length < 2) continue
                const known = st.cities.find(x => x.c === p[0])
                if (known) out.push(known)
            }
            st.zoneSel = out.slice(0, 4)
        }
    }
    function toggleZone(city) {
        let sel = zoneSel.slice()
        const i = sel.findIndex(x => x.c === city.c)
        if (i >= 0) sel.splice(i, 1)
        else if (sel.length < 4) sel.push(city)
        else return
        zoneSel = sel
        setWidgetPref("clock-zones", sel.map(x => x.c + "|" + x.z + "|" + x.a).join("\n"))
        if (sel.length > 0) { clockCity = sel[0].c; setWidgetPref("clock-tz", sel[0].c + "|" + sel[0].z) }
    }
    FileView {
        id: clockStyleF
        path: st.stateDir + "/clock-style"
        watchChanges: true
        printErrors: false
        onFileChanged: clockStyleF.reload()
        onLoaded: st.clockStyle = clockStyleF.text().trim() || "digital"
    }
    FileView {
        id: lockClockF
        path: st.stateDir + "/lock-clock"
        watchChanges: true
        printErrors: false
        onFileChanged: lockClockF.reload()
        onLoaded: st.lockClock = lockClockF.text().trim() || "classic"
    }
    FileView {
        id: lockNotifF
        path: st.stateDir + "/lock-notifs"
        watchChanges: true
        printErrors: false
        onFileChanged: lockNotifF.reload()
        onLoaded: st.lockNotifs = lockNotifF.text().trim() || "show"
    }
    FileView {
        id: clockTzF
        path: st.stateDir + "/clock-tz"
        watchChanges: true
        printErrors: false
        onFileChanged: clockTzF.reload()
        onLoaded: st.clockCity = clockTzF.text().trim().split("|")[0]
    }
    property bool notchOn: true
    property bool notchPeek: true
    property var notchFlags: ({ "notch-hud": true, "notch-focus": true, "notch-audio": true, "notch-charge": true, "notch-lyrics": true, "notch-shelf": true, "notch-live": true })
    function notchFlag(k) { return notchFlags[k] !== false }
    function setNotchFlag(k, on) { const o = Object.assign({}, notchFlags); o[k] = on; notchFlags = o; setWidgetPref(k, on ? "on" : "off") }
    Instantiator {
        model: ["notch-hud", "notch-focus", "notch-audio", "notch-charge", "notch-lyrics", "notch-shelf", "notch-live"]
        delegate: FileView {
            required property string modelData
            path: st.stateDir + "/" + modelData
            printErrors: false
            watchChanges: true
            onFileChanged: reload()
            onLoaded: { const o = Object.assign({}, st.notchFlags); o[modelData] = text().trim() !== "off"; st.notchFlags = o }
        }
    }
    FileView {
        id: notchF
        path: st.stateDir + "/notch"
        watchChanges: true
        printErrors: false
        onFileChanged: notchF.reload()
        onLoaded: st.notchOn = notchF.text().trim() !== "off"
    }
    FileView {
        id: notchPeekF
        path: st.stateDir + "/notch-peek"
        watchChanges: true
        printErrors: false
        onFileChanged: notchPeekF.reload()
        onLoaded: st.notchPeek = notchPeekF.text().trim() !== "off"
    }
    function setWidgetPref(file, v) {
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1"; printf %s "$3" > "$1/$2"', "_", stateDir, file, v])
    }

    component Stepper: SettingsPopup {
        id: stp
        property int value: 0
        readonly property var mins: [0, 1, 2, 3, 5, 10, 15, 30, 60, 120]
        function label(v) { return v === 0 ? Tr.t("Never") : (v < 60 ? v + " " + Tr.tc("settings", "min") : (v / 60) + " h") }
        options: (mins.indexOf(value) < 0 ? mins.concat([value]).sort((a, b) => a - b) : mins).map(m => ({ k: m, t: label(m) }))
        current: value
    }

    property var tzAll: []
    property string tzFilter: ""
    readonly property var tzShown: {
        const f = tzFilter.trim().toLowerCase().replace(/ /g, "_")
        const out = []
        for (const z of tzAll) {
            if (f === "" || z.toLowerCase().indexOf(f) >= 0) out.push(z)
            if (out.length >= 80) break
        }
        return out
    }
    Process {
        id: tzProc
        command: ["sh", "-c", "timedatectl list-timezones 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: st.tzAll = text.split("\n").filter(x => x !== "")
        }
    }
    function loadTz() { if (page === "datetime" && tzAll.length === 0 && !tzProc.running) tzProc.running = true }
    function setTimezone(z) { setS("tz", z); run("timedatectl set-timezone " + z + "") }
    function setClock(k, on) {
        setS(k === "24h" ? "clock24" : "clocksec", on ? "yes" : "no")
        Quickshell.execDetached(["lazure-clock-set", k, on ? "on" : "off"])
    }

    FileView {
        id: inputFile
        path: st.stateDir + "/input"
        watchChanges: true
        printErrors: false
        onFileChanged: inputFile.reload()
        onLoaded: {
            if (scrollSl.pressed || speedSl.pressed) return
            const o = {}
            for (const l of inputFile.text().split("\n")) {
                const i = l.indexOf("=")
                if (i > 0) o[l.slice(0, i)] = l.slice(i + 1).trim()
            }
            st.inp = o
        }
    }
    function inpBool(k, def) { return inp[k] === undefined ? def : inp[k] === "true" }
    function inpNum(k, def) { const v = parseFloat(inp[k]); return isNaN(v) ? def : v }
    function setInputLocal(k, v) { const o = Object.assign({}, inp); o[k] = String(v); inp = o }
    function applyInput(k) { Quickshell.execDetached(["lazure-input-set", k, String(inp[k])]) }
    function setInputNow(k, v) { setInputLocal(k, v); applyInput(k) }
    property bool cursorShake: true
    FileView {
        path: st.stateDir + "/cursor-shake"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: st.cursorShake = text().trim() !== "off"
    }
    function setCursorShake(on) { cursorShake = on; Quickshell.execDetached(["lazure-cursor-shake", on ? "on" : "off"]) }
    Timer { id: scrollT; interval: 90; onTriggered: st.applyInput("input:touchpad:scroll_factor") }
    Timer { id: speedT; interval: 90; onTriggered: st.applyInput("input:sensitivity") }

    function setDockHide(m) {
        dockHide = m
        Quickshell.execDetached(["lazure-dock-set-autohide", m])
    }
    Timer {
        id: dockApply
        interval: 60
        onTriggered: Quickshell.execDetached(["lazure-dock-set", String(st.dockSize), String(st.dockMargin)])
    }

    FloatingWindow {
        id: win
        property bool closing: false
        visible: st.shown || closing
        title: "System Settings"
        implicitWidth: 760
        implicitHeight: 680
        color: "transparent"
        onVisibleChanged: if (!visible) st.shown = false
        Connections {
            target: st
            function onShownChanged() {
                if (!st.shown) { WinCap.closeOwn(); win.closing = true; closeT.restart() }
                else if (win.closing) { win.closing = false; closeT.stop() }
            }
        }
        Timer { id: closeT; interval: WinCap.holdMs; onTriggered: win.closing = false }

        Item {
            id: root
            anchors.fill: parent
            readonly property color ground: Theme.reduceTransparency ? (Theme.dark ? "#1f2123" : "#ffffff")
                                          : (Theme.dark ? Qt.rgba(0.15, 0.16, 0.17, 0.93) : Qt.rgba(1, 1, 1, 0.97))

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1; fillColor: root.ground; fillRule: ShapePath.OddEvenFill
                    PathRectangle { width: root.width; height: root.height }
                    PathRectangle { x: side.x + 1; y: side.y + 1; width: side.width - 2; height: side.height - 2; radius: side.radius - 1 }
                }
            }
            RectangularShadow {
                visible: !Theme.dark
                anchors.fill: side; radius: side.radius
                blur: 22; offset.y: 3; color: Qt.rgba(0, 0, 0, 0.10)
            }

            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: st.shown = false
            }

            Rectangle {
                id: side
                x: 8; y: 8; width: 216; height: parent.height - 16
                radius: 18
                color: Theme.reduceTransparency ? (Theme.dark ? "#2a2c2f" : "#f6f6f7")
                                                : (Theme.dark ? Qt.rgba(0.115, 0.125, 0.145, 0.80) : Qt.rgba(0.98, 0.98, 0.985, 0.94))
                border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.05)

                TrafficLights { x: 11; y: 11; onClose: st.shown = false }

                Rectangle {
                    id: sbox
                    x: 10; y: 48; width: parent.width - 20; height: 28; radius: 14
                    color: Theme.dark ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0, 0, 0, 0.075)
                    border.width: sIn.activeFocus ? 2 : 0; border.color: Qt.alpha(Theme.accent, 0.6)
                    Icon { x: 9; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 13; color: Theme.fg2; reactive: false }
                    Text {
                        x: 28; anchors.verticalCenter: parent.verticalCenter
                        visible: sIn.text === ""
                        text: Tr.t("Search"); color: Theme.fg2
                        font.family: Theme.font; font.pixelSize: Theme.tBody
                    }
                    TextInput {
                        id: sIn
                        anchors.fill: parent; anchors.leftMargin: 28; anchors.rightMargin: 26
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.fg; selectionColor: Theme.highlight
                        font.family: Theme.font; font.pixelSize: Theme.tBody
                        clip: true
                        onTextChanged: st.query = text
                        Keys.onReturnPressed: if (st.shownPages.length > 0) st.page = st.shownPages[0].id
                    }
                    Rectangle {
                        visible: sIn.text !== ""
                        anchors.right: parent.right; anchors.rightMargin: 7; anchors.verticalCenter: parent.verticalCenter
                        width: 14; height: 14; radius: 7; color: Theme.fg2
                        Icon { anchors.centerIn: parent; name: "close"; size: 8; color: Theme.dark ? "#222" : "white"; reactive: false }
                        MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: sIn.text = "" }
                    }
                }

                Flickable {
                    id: sideFl
                    x: 0; y: 84
                    width: parent.width; height: parent.height - y - 1
                    contentHeight: lst.height + 10
                    clip: true
                    boundsBehavior: Theme.bounce
                    function reveal() {
                        for (let i = 0; i < sideRep.count; i++) {
                            const r = sideRep.itemAt(i)
                            if (!r || !r.sel) continue
                            const top = r.y, bot = r.y + r.height + 10
                            if (top < contentY) contentY = Math.max(0, top - 10)
                            else if (bot > contentY + height) contentY = bot - height
                        }
                    }
                    Connections { target: st; function onSideSelChanged() { Qt.callLater(sideFl.reveal) } }
                    Component.onCompleted: Qt.callLater(reveal)
                    Column {
                        id: lst
                        x: 10; width: parent.width - 20

                        Rectangle {
                            visible: st.query.trim() === ""
                            width: parent.width; height: 50; radius: 9
                            color: st.page === "account" ? Theme.accent : "transparent"
                            Avatar {
                                id: avatar
                                x: 6; anchors.verticalCenter: parent.verticalCenter
                                name: st.shownName; src: st.hasFace ? "file://" + st.facePath + "?" + st.faceRev : ""; size: 38
                            }
                            Column {
                                anchors.left: avatar.right; anchors.leftMargin: 8
                                anchors.right: parent.right; anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1
                                Text { width: parent.width; elide: Text.ElideRight; text: st.shownName; color: st.page === "account" ? "white" : Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody; font.weight: Font.DemiBold }
                                Text { text: Tr.t("Local Account"); color: st.page === "account" ? Qt.rgba(1, 1, 1, 0.8) : Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead }
                            }
                            MouseArea { anchors.fill: parent; onClicked: st.page = "account" }
                        }
                        Item { visible: st.query.trim() === ""; width: 1; height: 10 }

                        Repeater {
                            id: sideRep
                            model: st.shownPages
                            delegate: Item {
                                id: it
                                required property int index
                                required property var modelData
                                readonly property bool sel: st.sideSel === modelData.id
                                readonly property int gapH: modelData.gap === true && st.query.trim() === "" ? 12 : 0
                                width: lst.width; height: 32 + gapH

                                Rectangle {
                                    y: it.gapH
                                    width: parent.width; height: 32; radius: 9
                                    color: it.sel ? Theme.accent : "transparent"
                                    SettingsBadge {
                                        id: ibadge
                                        x: 6; anchors.verticalCenter: parent.verticalCenter
                                        name: it.modelData.icon; color: it.modelData.color
                                        topColor: it.modelData.top || Qt.lighter(it.modelData.color, 1.18)
                                    }
                                    Text {
                                        anchors.left: ibadge.right; anchors.leftMargin: 6
                                        anchors.right: parent.right; anchors.rightMargin: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        elide: Text.ElideRight
                                        text: it.modelData.title
                                        color: it.sel ? "white" : Theme.fg
                                        font.family: Theme.font; font.pixelSize: Theme.tBody
                                    }
                                    MouseArea { anchors.fill: parent; onClicked: st.page = it.modelData.id }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: navPill
                z: 5
                x: side.x + side.width + 8; y: 8; width: 72; height: 35; radius: height / 2
                color: Theme.dark ? Qt.rgba(0.20, 0.21, 0.22, 0.92) : Qt.rgba(1, 1, 1, 0.96)
                border.width: Theme.dark ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.09)
                RectangularShadow { z: -1; anchors.fill: parent; radius: parent.radius; blur: 16; offset.y: 2; color: Qt.rgba(0, 0, 0, Theme.dark ? 0.22 : 0.13) }
                Repeater {
                    model: [{ i: "back", on: st.hi > 0 }, { i: "chevron", on: st.hi < st.hist.length - 1 }]
                    delegate: Item {
                        id: nb
                        required property var modelData
                        required property int index
                        x: index * 36; width: 36; height: 35
                        Icon { anchors.centerIn: parent; name: nb.modelData.i; size: 14; color: Theme.fg; opacity: nb.modelData.on ? 0.9 : 0.28; reactive: false }
                        MouseArea { anchors.fill: parent; onClicked: nb.index === 0 ? st.goBack() : st.goFwd() }
                    }
                }
                Rectangle { x: 36; y: 9; width: 1; height: 17; color: Theme.sep }
            }
            Text {
                z: 5
                anchors.left: navPill.right; anchors.leftMargin: 12
                anchors.right: parent.right; anchors.rightMargin: 20
                anchors.verticalCenter: navPill.verticalCenter
                elide: Text.ElideRight
                text: st.pageTitle
                color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold
            }

            Item {
                id: content
                x: side.x + side.width
                y: 0
                width: parent.width - x
                height: parent.height

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "bluetooth" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                    BluetoothSettings {
                        width: parent.width
                        active: st.shown && st.page === "bluetooth"
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "sori" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                    SoriSettings {
                        width: parent.width
                        active: st.shown && st.page === "sori"
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "wifi" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    WifiSettings {
                        width: parent.width
                        active: st.shown && st.page === "wifi"
                        powered: st.flag("wifi")
                        onTogglePower: { const on = !st.flag("wifi"); st.setFlag("wifi", on); st.run(on ? "nmcli radio wifi on" : "nmcli radio wifi off") }
                        onChanged: repoll.restart()
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "network" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        SettingsRow {
                            visible: st.flag("eth")
                            icon: "set/ethernet"; iconColor: "#5cc45f"; title: "Ethernet"
                            subtitle: Tr.t("Connected")
                        }
                        SettingsRow {
                            icon: "set/wifi"; iconColor: "#3b86f7"; title: "Wi-Fi"; nav: true
                            subtitle: st.flag("wifi") ? (st.s.ssid || (st.flag("eth") ? Tr.t("Using Ethernet") : Tr.t("Not Connected"))) : Tr.t("Off")
                            onClicked: st.page = "wifi"
                        }
                        SettingsRow {
                            icon: "set/bluetooth"; iconColor: "#3b86f7"; title: "Bluetooth"; last: true; nav: true
                            subtitle: st.flag("bt") ? (st.s.btdev || Tr.t("On")) : Tr.t("Off")
                            onClicked: st.page = "bluetooth"
                        }
                    }
                    SettingsGroup {
                        title: Tr.t("Advanced")
                        SettingsRow {
                            title: Tr.t("Network Settings…")
                            SettingsButton { text: Tr.t("Open"); onClicked: st.run("nm-connection-editor") }
                        }
                        SettingsRow {
                            title: Tr.t("Bluetooth Manager…"); last: true
                            SettingsButton { text: Tr.t("Open"); onClicked: st.run("blueman-manager") }
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "sound" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        SettingsRow {
                            title: Tr.t("Output Volume")
                            subtitle: st.sink ? (st.sink.description || st.sink.name || "") : Tr.t("No output device")
                            SettingsSlider {
                                width: 200
                                value: st.audio ? st.audio.volume : 0
                                onMoved: v => { if (st.audio) { st.audio.muted = false; st.audio.volume = v } }
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Mute")
                            SettingsToggle {
                                checked: st.audio ? st.audio.muted : false
                                onToggled: { if (st.audio) st.audio.muted = !st.audio.muted }
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Play user interface sound effects"); last: true
                            subtitle: Tr.t("Screenshot, emptying the Trash, connecting the charger, errors")
                            SettingsToggle {
                                checked: Theme.sounds
                                onToggled: { st.setAppearance("sounds", Theme.sounds ? "off" : "on"); if (!Theme.sounds) Quickshell.execDetached(["lazure-sound", "pop"]) }
                            }
                        }
                    }
                    SettingsGroup {
                        SettingsRow {
                            title: Tr.t("Sound Manager…"); last: true
                            SettingsButton { text: Tr.t("Open"); onClicked: st.run("lazure-sound-manager") }
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "general" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        SettingsHero {
                            icon: "set/gear"; iconColor: "#8f8f94"; title: Tr.t("General")
                            text: Tr.t("Manage your overall setup and preferences, such as date, language, backups and system information.")
                        }
                    }
                    SettingsGroup {
                        Repeater {
                            model: st.pages.filter(p => p.parent === "general")
                            delegate: SettingsRow {
                                required property var modelData
                                required property int index
                                icon: modelData.icon; iconColor: modelData.color; title: modelData.title
                                nav: true; last: index === st.pages.filter(p => p.parent === "general").length - 1
                                onClicked: st.page = modelData.id
                            }
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "display" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        SettingsRow {
                            title: Tr.t("Brightness")
                            SettingsSlider {
                                id: brightSl
                                width: 240
                                from: 0.03; to: 1
                                value: st.brightness
                                onMoved: v => { st.brightness = v; bTimer.restart() }
                            }
                        }
                        SettingsRow {
                            title: "Night Shift"; last: true
                            subtitle: Tr.t("Warmer colors until you turn it off")
                            SettingsToggle {
                                checked: st.flag("night")
                                onToggled: { st.setFlag("night", !st.flag("night")); st.run("lazure-night-toggle") }
                            }
                        }
                    }
                    SettingsGroup {
                        SettingsRow { icon: "set/ipad"; iconColor: "#3b86f7"; title: Tr.t("Sidecar (iPad)"); nav: true; last: true; onClicked: st.page = "sidecar" }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "appearance" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        Item {
                            width: parent.width; height: 92
                            Text {
                                x: 10; y: 14
                                text: Tr.t("Appearance")
                                color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody
                            }
                            Row {
                                anchors.right: parent.right; anchors.rightMargin: 10; y: 12
                                spacing: 12
                                Repeater {
                                    model: [{ k: "auto", t: Tr.t("Auto") }, { k: "light", t: Tr.t("Light") }, { k: "dark", t: Tr.t("Dark") }]
                                    delegate: Column {
                                        id: apc
                                        required property var modelData
                                        readonly property bool sel: Theme.mode === modelData.k
                                        spacing: 5
                                        Rectangle {
                                            width: 68; height: 46; radius: 9
                                            color: "transparent"
                                            border.width: apc.sel ? 2.5 : 1
                                            border.color: apc.sel ? Theme.accent : Theme.stroke
                                            Item {
                                                anchors.fill: parent; anchors.margins: apc.sel ? 3 : 2
                                                clip: true
                                                Rectangle { anchors.fill: parent; radius: 6; color: apc.modelData.k === "dark" ? "#1f2a44" : "#9cc4f0" }
                                                Repeater {
                                                    model: apc.modelData.k === "auto" ? [0, 1] : [apc.modelData.k === "dark" ? 1 : 0]
                                                    delegate: Item {
                                                        required property int modelData
                                                        readonly property bool dk: modelData === 1
                                                        anchors.fill: parent
                                                        clip: true
                                                        Item {
                                                            x: apc.modelData.k === "auto" && dk ? parent.width / 2 : 0
                                                            width: apc.modelData.k === "auto" ? parent.width / 2 : parent.width; height: parent.height
                                                            clip: true
                                                            Rectangle { x: -parent.x; width: 64; height: parent.height; radius: 6; color: dk ? "#26304a" : "#a9d0f7" }
                                                            Rectangle {
                                                                x: 6 - parent.x; y: 7; width: 44; height: 29; radius: 4
                                                                color: dk ? "#2c2c2e" : "#f5f5f7"
                                                                Rectangle { x: 0; y: 0; width: 13; height: parent.height; radius: 4; color: dk ? "#3a3a3c" : "#e3e3e8" }
                                                                Row {
                                                                    x: 3; y: 3; spacing: 2
                                                                    Repeater { model: ["#ff5f57", "#febc2e", "#28c840"]; delegate: Rectangle { required property string modelData; width: 3; height: 3; radius: 1.5; color: modelData } }
                                                                }
                                                                Rectangle { x: 17; y: 6; width: 20; height: 3; radius: 1.5; color: Theme.accent }
                                                                Rectangle { x: 17; y: 12; width: 23; height: 2; radius: 1; color: dk ? "#5a5a5e" : "#cfcfd4" }
                                                                Rectangle { x: 17; y: 17; width: 16; height: 2; radius: 1; color: dk ? "#5a5a5e" : "#cfcfd4" }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: st.setAppearance("mode", apc.modelData.k) }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: apc.modelData.t
                                            color: apc.sel ? Theme.fg : Theme.fg2
                                            font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: apc.sel ? Font.DemiBold : Font.Normal
                                        }
                                    }
                                }
                            }
                        }
                        Rectangle { x: 10; width: parent.width - 20; height: 1; color: Theme.sep }
                        Item {
                            width: parent.width; height: 92
                            Column {
                                x: 10; y: 14; width: parent.width - 200; spacing: 1
                                Text { text: "Lazure Glass"; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody }
                                Text {
                                    width: parent.width; wrapMode: Text.WordWrap
                                    text: Tr.t("Choose your preferred look for Lazure Glass.")
                                    color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                                }
                            }
                            Row {
                                anchors.right: parent.right; anchors.rightMargin: 10; y: 12
                                spacing: 12
                                Repeater {
                                    model: [{ k: "clear", t: Tr.t("Clear") }, { k: "tinted", t: Tr.t("Tinted") }]
                                    delegate: Column {
                                        id: lgc
                                        required property var modelData
                                        readonly property bool sel: Theme.glassStyle === modelData.k
                                        spacing: 5
                                        Rectangle {
                                            width: 68; height: 46; radius: 9
                                            color: "transparent"
                                            border.width: lgc.sel ? 2.5 : 0; border.color: Theme.accent
                                            Rectangle {
                                                anchors.fill: parent; anchors.margins: lgc.sel ? 4 : 1
                                                radius: lgc.sel ? 6 : 8
                                                gradient: Gradient {
                                                    orientation: Gradient.Horizontal
                                                    GradientStop { position: 0; color: "#e6d9bd" }
                                                    GradientStop { position: 0.45; color: "#8fb6df" }
                                                    GradientStop { position: 1; color: "#3f86d8" }
                                                }
                                                Rectangle {
                                                    anchors.centerIn: parent; width: parent.width * 0.78; height: parent.height * 0.58; radius: height / 2
                                                    color: Qt.rgba(1, 1, 1, lgc.modelData.k === "clear" ? 0.30 : 0.68)
                                                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.55)
                                                }
                                            }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: st.setAppearance("glass", lgc.modelData.k) }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: lgc.modelData.t
                                            color: lgc.sel ? Theme.fg : Theme.fg2
                                            font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: lgc.sel ? Font.DemiBold : Font.Normal
                                        }
                                    }
                                }
                            }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Theme")
                        Item {
                            width: parent.width; height: 62
                            Text { x: 10; y: 14; text: Tr.t("Colour"); color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody }
                            Row {
                                anchors.right: parent.right; anchors.rightMargin: 10; y: 10
                                spacing: 9
                                Repeater {
                                    model: ["multicolor", "blue", "purple", "pink", "red", "orange", "yellow", "green", "graphite"]
                                    delegate: Column {
                                        id: acc
                                        required property string modelData
                                        readonly property bool sel: Theme.accentKey === modelData
                                        spacing: 3
                                        Item {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 24; height: 24
                                            Rectangle {
                                                anchors.fill: parent; radius: 12
                                                color: "transparent"; border.width: acc.sel ? 2 : 0; border.color: Theme.fg2
                                            }
                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: acc.sel ? 16 : 20; height: width; radius: width / 2
                                                color: Theme.accents[acc.modelData][Theme.dark ? 0 : 1]
                                                Canvas {
                                                    visible: acc.modelData === "multicolor"
                                                    anchors.fill: parent
                                                    onPaint: {
                                                        const ctx = getContext("2d"), r = width / 2
                                                        const cols = ["#ff453a", "#ff9f0a", "#ffd60a", "#30d158", "#0a84ff", "#bf5af2"]
                                                        for (let i = 0; i < 6; i++) {
                                                            ctx.beginPath(); ctx.moveTo(r, r)
                                                            ctx.arc(r, r, r, i * Math.PI / 3 - Math.PI / 2, (i + 1) * Math.PI / 3 - Math.PI / 2)
                                                            ctx.closePath(); ctx.fillStyle = cols[i]; ctx.fill()
                                                        }
                                                    }
                                                    onWidthChanged: requestPaint()
                                                }
                                                scale: accMa.containsMouse ? 1.1 : 1
                                                Behavior on scale { NumberAnimation { duration: 110 } }
                                                Behavior on width { NumberAnimation { duration: 110 } }
                                            }
                                            MouseArea { id: accMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: st.setAppearance("accent", acc.modelData) }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            visible: acc.sel
                                            text: acc.modelData === "multicolor" ? Tr.t("Multicolour") : Tr.t(acc.modelData.charAt(0).toUpperCase() + acc.modelData.slice(1))
                                            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCaption
                                        }
                                    }
                                }
                            }
                        }
                        Rectangle { x: 10; width: parent.width - 20; height: 1; color: Theme.sep }
                        Repeater {
                            model: [{ k: "highlight", t: Tr.t("Text highlight colour"), cur: Theme.highlightKey },
                                    { k: "folder", t: Tr.t("Folder colour"), cur: Theme.folderKey }]
                            delegate: SettingsRow {
                                id: pickC
                                required property var modelData
                                title: modelData.t
                                SettingsPopup {
                                    current: pickC.modelData.cur
                                    options: ["auto", "blue", "purple", "pink", "red", "orange", "yellow", "green", "graphite"].map(k => ({
                                        k: k, t: k === "auto" ? Tr.t("Automatic") : Tr.t(k.charAt(0).toUpperCase() + k.slice(1)),
                                        color: k === "auto" ? Theme.accent : Theme.accents[k][Theme.dark ? 0 : 1] }))
                                    onPicked: k => st.setAppearance(pickC.modelData.k, k)
                                }
                            }
                        }
                        Item {
                            width: parent.width; height: 84
                            Text { x: 10; y: 14; text: Tr.t("Icon & widget style"); color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tBody }
                            Row {
                                anchors.right: parent.right; anchors.rightMargin: 10; y: 10
                                spacing: 12
                                Repeater {
                                    model: [{ k: "default", t: Tr.t("Default"), m: 0 }, { k: "dark", t: Tr.t("Dark"), m: 1 },
                                            { k: "clear", t: Tr.t("Clear"), m: 3 }, { k: "tinted", t: Tr.t("Tinted"), m: 2 }]
                                    delegate: Column {
                                        id: isc
                                        required property var modelData
                                        readonly property bool sel: Theme.iconStyle === modelData.k
                                        spacing: 5
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 44; height: 44; radius: 12
                                            color: isc.modelData.k === "clear" || isc.modelData.k === "tinted" ? (Theme.dark ? "#3a4a6a" : "#9fbfe6") : "transparent"
                                            border.width: isc.sel ? 2.5 : 0; border.color: Theme.accent
                                            Image {
                                                anchors.centerIn: parent
                                                width: 36; height: 36
                                                source: Theme.appIcon("lazure-weather")
                                                sourceSize: Qt.size(72, 72)
                                                layer.enabled: isc.modelData.m > 0
                                                layer.effect: IconTint { mode: isc.modelData.m; strength: isc.modelData.k === Theme.iconStyle ? Theme.iconStrength : 1 }
                                            }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: st.setAppearance("icons", isc.modelData.k) }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: isc.modelData.t
                                            color: isc.sel ? Theme.fg : Theme.fg2
                                            font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: isc.sel ? Font.DemiBold : Font.Normal
                                        }
                                    }
                                }
                            }
                        }
                        Column {
                            id: tintTune
                            visible: Theme.iconStyle === "tinted" || Theme.iconStyle === "dark"
                            width: parent.width - 20; x: 10
                            bottomPadding: 12
                            spacing: 10
                            readonly property real curHue: Theme.iconTint.hsvHue < 0 ? 0 : Theme.iconTint.hsvHue
                            readonly property real curSat: Theme.iconTint.hsvSaturation
                            readonly property real curVal: Theme.iconTint.hsvValue
                            function tintHex(h, sa, va) {
                                const c = Qt.hsva(h, Math.max(0, Math.min(1, sa)), Math.max(0.05, Math.min(1, va)), 1)
                                const f = x => Math.round(x * 255).toString(16).padStart(2, "0")
                                return "#" + f(c.r) + f(c.g) + f(c.b)
                            }
                            Row {
                                visible: Theme.iconStyle === "tinted"
                                spacing: 10
                                Repeater {
                                    model: ["#0a84ff", "#5e5ce6", "#bf5af2", "#ff375f", "#ff453a", "#ff9f0a", "#ffd60a", "#30d158", "#64d2ff", "#8e8e93", "#1c1c1e"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: 24; height: 24; radius: 12
                                        color: modelData
                                        border.width: Theme.iconTint.toString().toLowerCase() === modelData ? 3 : 1
                                        border.color: Theme.iconTint.toString().toLowerCase() === modelData ? Theme.fg : Qt.rgba(0, 0, 0, 0.25)
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: st.setAppearance("icon_tint", modelData) }
                                    }
                                }
                            }
                            Row {
                                visible: Theme.iconStyle === "tinted"
                                spacing: 12
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Tr.t("Hue")
                                    color: Theme.fg2
                                    font.family: Theme.font; font.pixelSize: Theme.tCallout
                                }
                                HueSlider {
                                    id: hueSl
                                    width: 200
                                    property real pend: -1
                                    hue: pend >= 0 ? pend : tintTune.curHue
                                    sat: tintTune.curSat < 0.08 ? 0.9 : tintTune.curSat
                                    val: tintTune.curVal < 0.35 ? 1.0 : tintTune.curVal
                                    onMoved: h => { hueSl.pend = h; hueT.restart() }
                                    Timer {
                                        id: hueT
                                        interval: 200
                                        onTriggered: {
                                            st.setAppearance("icon_tint", tintTune.tintHex(hueSl.pend, hueSl.sat, hueSl.val))
                                            hueClr.restart()
                                        }
                                    }
                                    Timer { id: hueClr; interval: 600; onTriggered: hueSl.pend = -1 }
                                }
                            }
                            Row {
                                visible: Theme.iconTinted
                                spacing: 12
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Theme.iconStyle === "tinted" ? Tr.t("Saturation") : Tr.t("Strength")
                                    color: Theme.fg2
                                    font.family: Theme.font; font.pixelSize: Theme.tCallout
                                }
                                SettingsSlider {
                                    id: strSl
                                    width: 200
                                    property real pend: -1
                                    value: pend >= 0 ? pend
                                         : (Theme.iconStyle === "tinted" ? tintTune.curSat : Theme.iconStrength)
                                    onMoved: v => { strSl.pend = v; strT.restart() }
                                    Timer {
                                        id: strT
                                        interval: 200
                                        onTriggered: {
                                            if (Theme.iconStyle === "tinted")
                                                st.setAppearance("icon_tint",
                                                                 tintTune.tintHex(tintTune.curHue, strSl.pend, hueSl.val))
                                            else
                                                st.setAppearance("icon_strength", String(Math.round(strSl.pend * 100)))
                                            clrT.restart()
                                        }
                                    }
                                    Timer { id: clrT; interval: 600; onTriggered: strSl.pend = -1 }
                                }
                            }
                            Row {
                                visible: Theme.iconStyle === "tinted"
                                spacing: 12
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Tr.t("Brightness")
                                    color: Theme.fg2
                                    font.family: Theme.font; font.pixelSize: Theme.tCallout
                                }
                                SettingsSlider {
                                    id: brSl
                                    width: 200
                                    property real pend: -1
                                    value: pend >= 0 ? pend : tintTune.curVal
                                    onMoved: v => { brSl.pend = Math.max(0.2, v); brT.restart() }
                                    Timer {
                                        id: brT
                                        interval: 200
                                        onTriggered: {
                                            st.setAppearance("icon_tint",
                                                             tintTune.tintHex(tintTune.curHue, hueSl.sat, brSl.pend))
                                            brClr.restart()
                                        }
                                    }
                                    Timer { id: brClr; interval: 600; onTriggered: brSl.pend = -1 }
                                }
                            }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Glass Style")
                        SettingsRow {
                            title: Tr.t("Legibility over bright wallpapers")
                            subtitle: Theme.glassLegibility < 0.05
                                      ? Tr.t("Off: the glass shows the wallpaper at its own brightness. White text can become hard to read over bright pictures.")
                                      : Tr.t("The glass dims bright backgrounds behind it so the text stays readable. Dark wallpapers are left untouched.")
                            SettingsSlider {
                                id: glSl
                                width: 150
                                from: 0; to: 1.5; step: 0.05
                                value: Theme.glassLegibility
                                onMoved: v => { Theme.glassLegibility = v; glT.restart() }
                                Timer { id: glT; interval: 320; onTriggered: st.setAppearance("glass_legibility", String(Math.round(glSl.value * 100))) }
                            }
                            Text { anchors.verticalCenter: parent.verticalCenter; width: 34; horizontalAlignment: Text.AlignRight; text: Math.round(Theme.glassLegibility * 100) + "%"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead }
                        }
                        SettingsRow {
                            title: Tr.t("Surface gloss"); last: true
                            subtitle: Tr.t("How strongly light catches the surface of the glass: the sweep across the top and the depth at the edges.")
                            SettingsSlider {
                                id: ggSl
                                width: 150
                                from: 0; to: 4; step: 0.1
                                value: Theme.glassGloss
                                onMoved: v => { Theme.glassGloss = v; ggT.restart() }
                                Timer { id: ggT; interval: 320; onTriggered: st.setAppearance("glass_gloss", String(Math.round(ggSl.value * 100))) }
                            }
                            Text { anchors.verticalCenter: parent.verticalCenter; width: 34; horizontalAlignment: Text.AlignRight; text: Theme.glassGloss.toFixed(1) + "x"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("System Font")
                        SettingsRow {
                            title: Theme.font
                            subtitle: Tr.t("Used by the shell and by apps. The terminal keeps its own font.")
                            Row {
                                spacing: 8
                                MacField {
                                    id: fontIn
                                    width: 130; implicitHeight: 24; radius: 7
                                    placeholder: "Inter"
                                    onAccepted: st.fontRun("set", [text.trim()])
                                    Component.onCompleted: text = Theme.fontPref
                                }
                                Connections { target: st; function onFontFieldChanged() { fontIn.text = st.fontField } }
                                SettingsButton { text: Tr.t("Apply"); onClicked: st.fontRun("set", [fontIn.text.trim()]) }
                                SettingsButton { text: Tr.t("Reset"); onClicked: { fontIn.text = ""; st.fontRun("set", [""]) } }
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Add Font File…")
                            subtitle: Tr.t("Supported: .ttf, .otf, .ttc. Add every style of the family (Regular, Bold, Italic…). Unpack .zip archives first.")
                            SettingsButton {
                                text: Tr.t("Choose…")
                                onClicked: Picker.open({ title: Tr.t("Add Font File…"), key: "font", dir: "~/Downloads", multiple: true,
                                                         filters: [{ name: Tr.t("Fonts"), exts: ["ttf", "otf", "ttc", "otc"] }, { name: Tr.t("All Files"), exts: [] }] },
                                                       p => st.fontRun("add", Array.isArray(p) ? p : String(p).split("\n").filter(x => x !== "")))
                            }
                        }
                        SettingsRow {
                            last: true
                            visible: st.fontMsg !== ""
                            title: st.fontErr ? Tr.t("Could not change the font") : Tr.t("Done")
                            subtitle: st.fontMsg
                        }
                    }

                    SettingsGroup {
                        SettingsRow {
                            title: Tr.t("Widget Style"); last: true
                            subtitle: Theme.widgetStyle === "tinted" ? Tr.t("Desktop widgets get a colored layer (e.g. the weather gradient) for easier reading")
                                                                     : Tr.t("Desktop widgets are plain glass: only the wallpaper shows through")
                            SettingsPopup {
                                current: Theme.widgetStyle
                                options: [{ k: "clear", t: Tr.t("Clear Glass") }, { k: "tinted", t: Tr.t("Tinted Glass") }]
                                onPicked: k => st.setAppearance("widgets", k)
                            }
                        }
                    }

                    SettingsGroup {
                        title: "Lazure Glass"
                        SettingsRow {
                            last: !Theme.refraction
                            title: Tr.t("Edge Refraction")
                            subtitle: Tr.t("Bends the wallpaper at the edges of glass panels")
                            SettingsToggle {
                                checked: Theme.refraction
                                onToggled: st.setAppearance("refract", Theme.refraction ? "off" : "on")
                            }
                        }
                        SettingsRow {
                            visible: Theme.refraction
                            title: Tr.t("Refract the Whole Surface")
                            subtitle: Tr.t("Tiles and panels bend the wallpaper across their whole surface, not only at the edges. Windows behind them do not show through.")
                            SettingsToggle {
                                checked: Theme.refractFull
                                onToggled: st.setAppearance("refract_full", Theme.refractFull ? "off" : "on")
                            }
                        }
                        SettingsRow {
                            visible: Theme.refraction
                            last: true
                            title: Tr.t("Refract Windows (experimental)")
                            subtitle: "Control Center and Notification Center also bend the windows behind them. Uses more GPU. "
                                      + "Warning: with this on, the shell restarts every time a window closes"
                            SettingsToggle {
                                checked: Theme.refractWin
                                onToggled: st.setAppearance("refract_win", Theme.refractWin ? "off" : "on")
                            }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Window Closing Animation")
                        Column {
                            width: parent.width - 28; x: 14
                            topPadding: 12; bottomPadding: 12
                            spacing: 8
                            Flow {
                                width: parent.width
                                spacing: 8
                                Repeater {
                                    model: st.winAnimList
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool sel: st.winAnim === modelData.k
                                        width: wl.implicitWidth + 28; height: 32; radius: 16
                                        color: sel ? Theme.accent : Theme.hover
                                        Text {
                                            id: wl
                                            anchors.centerIn: parent
                                            text: modelData.t
                                            color: sel ? "white" : Theme.fg
                                            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                                        }
                                        MouseArea { anchors.fill: parent; onClicked: st.setWinAnim(modelData.k) }
                                    }
                                }
                            }
                            Text {
                                width: parent.width
                                wrapMode: Text.WordWrap
                                text: { for (const q of st.winAnimList) if (q.k === st.winAnim) return q.d; return "" }
                                color: Theme.fg2
                                font.family: Theme.font; font.pixelSize: Theme.tSubhead
                            }
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "wallpaper" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        Item {
                            width: parent.width; height: 214
                            WallThumb {
                                x: 14; y: 14
                                width: parent.width - 28; height: 186
                                radius: 12
                                source: st.wallpaper
                            }
                        }
                        SettingsRow {
                            last: true
                            title: Tr.t("Dynamic Wallpaper"); subtitle: Tr.t("Changes with the time of day")
                            SettingsToggle {
                                checked: st.flag("dynwall")
                                onToggled: { const on = !st.flag("dynwall"); st.setFlag("dynwall", on); st.run("lazure-set-wallpaper --dynamic " + (on ? "on" : "off")) }
                            }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Your Photos")
                        SettingsRow {
                            title: Tr.t("Add Photo…")
                            last: st.customWalls.length === 0
                            clickable: true
                            onClicked: st.pickWallpaper()
                        }
                        Flow {
                            visible: st.customWalls.length > 0
                            width: parent.width
                            padding: 14; spacing: 12
                            bottomPadding: 14
                            Repeater {
                                model: st.customWalls
                                delegate: WallThumb {
                                    required property string modelData
                                    width: 148; height: 93
                                    source: modelData
                                    selected: st.wallpaper === modelData
                                    onClicked: st.setWallpaper(modelData)
                                    onRightClicked: st.removeCustom(modelData)
                                }
                            }
                        }
                    }
                    Text {
                        visible: st.customWalls.length > 0
                        leftPadding: 10; rightPadding: 10
                        text: Tr.t("Right-click a photo to remove it from the list.")
                        color: Theme.fg2
                        font.family: Theme.font; font.pixelSize: Theme.tSubhead
                    }

                    SettingsGroup {
                        title: Tr.t("Default Wallpapers")
                        Flow {
                            visible: st.defaultWalls.length > 0
                            width: parent.width
                            padding: 14; spacing: 12
                            bottomPadding: 14
                            Repeater {
                                model: st.defaultWalls
                                delegate: WallThumb {
                                    required property string modelData
                                    width: 148; height: 93
                                    source: modelData
                                    selected: st.wallpaper === modelData
                                    onClicked: st.setWallpaper(modelData)
                                }
                            }
                        }
                        SettingsRow {
                            visible: st.defaultWalls.length === 0 && st.wallGroups.length === 0
                            title: Tr.t("No wallpapers found")
                            subtitle: Tr.t("Put images into ~/Pictures/Wallpapers")
                            last: true
                        }
                    }

                    Repeater {
                        model: st.wallGroups
                        delegate: SettingsGroup {
                            id: grp
                            required property var modelData
                            title: grp.modelData.title
                            Flow {
                                width: parent.width
                                padding: 14; spacing: 12
                                bottomPadding: 14
                                Repeater {
                                    model: grp.modelData.items
                                    delegate: WallThumb {
                                        required property string modelData
                                        width: 148; height: 93
                                        source: modelData
                                        selected: st.wallpaper === modelData
                                        onClicked: st.setWallpaper(modelData)
                                    }
                                }
                            }
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "notifications" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        SettingsRow {
                            icon: Focus.icon; iconColor: Focus.color; title: Tr.t("Focus"); last: true
                            subtitle: Focus.active ? Focus.name + " · " + Focus.untilText() : Tr.t("Off")
                            nav: true
                            onClicked: st.page = "focus"
                        }
                    }
                    SettingsGroup {
                        title: Tr.t("Notification Center")
                        SettingsRow {
                            title: Tr.t("Open Notification Center")
                            clickable: true
                            onClicked: { st.shown = false; st.run("lazure-ipc notifcenter open") }
                        }
                        SettingsRow {
                            title: Tr.t("Clear All Notifications"); last: true
                            clickable: true
                            onClicked: st.run("lazure-ipc notifcenter clear")
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "focus" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    Text {
                        leftPadding: 10; rightPadding: 10
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: Tr.t("Focus silences notification banners. Apps you allow still show, and critical alerts always do. Silenced notifications wait in Notification Center.")
                        color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                    }

                    Repeater {
                        model: Focus.modes
                        delegate: SettingsGroup {
                            id: fg
                            required property var modelData
                            readonly property var sch: Focus.schedule(modelData.id)
                            readonly property var dayOrder: [1, 2, 3, 4, 5, 6, 0]
                            title: Focus.label(modelData)
                            width: parent ? parent.width : 0

                            SettingsRow {
                                icon: fg.modelData.icon; iconColor: fg.modelData.color; title: Focus.label(fg.modelData)
                                subtitle: Focus.mode === fg.modelData.id ? Focus.untilText() + (Focus.by === "schedule" ? " · " + Tr.t("Scheduled") : "") : Tr.t("Off")
                                SettingsToggle { checked: Focus.mode === fg.modelData.id; onColor: fg.modelData.color; onToggled: Focus.toggleMode(fg.modelData.id) }
                            }
                            SettingsRow {
                                title: Tr.t("Allowed Apps")
                                subtitle: Tr.t("Comma separated, e.g. discord, signal")
                                Rectangle {
                                    width: 200; height: 24; radius: 7
                                    color: Theme.hover
                                    border.width: 1; border.color: alIn.activeFocus ? Theme.accent : Theme.stroke
                                    Text {
                                        x: 10; anchors.verticalCenter: parent.verticalCenter
                                        visible: alIn.text === "" && !alIn.activeFocus
                                        text: Tr.t("None"); color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody
                                    }
                                    TextInput {
                                        id: alIn
                                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.fg; selectionColor: Theme.highlight
                                        font.family: Theme.font; font.pixelSize: Theme.tBody
                                        clip: true
                                        text: Focus.allowList(fg.modelData.id).join(", ")
                                        function commit() {
                                            Focus.setAllow(fg.modelData.id, text.split(",").map(x => x.trim()).filter(x => x !== ""))
                                            text = Qt.binding(() => Focus.allowList(fg.modelData.id).join(", "))
                                        }
                                        onAccepted: { commit(); focus = false }
                                        onActiveFocusChanged: if (!activeFocus) commit()
                                    }
                                }
                            }
                            SettingsRow {
                                title: Tr.t("Schedule")
                                subtitle: fg.sch.on ? fg.sch.from + " – " + fg.sch.to : Tr.t("Off")
                                last: !fg.sch.on
                                SettingsToggle { checked: fg.sch.on; onColor: fg.modelData.color; onToggled: Focus.setSchedule(fg.modelData.id, { on: !fg.sch.on }) }
                            }
                            SettingsRow {
                                visible: fg.sch.on
                                title: Tr.t("From – To")
                                Row {
                                    spacing: 6
                                    Repeater {
                                        model: ["from", "to"]
                                        delegate: Rectangle {
                                            id: tf
                                            required property string modelData
                                            width: 64; height: 24; radius: 7
                                            color: Theme.hover
                                            border.width: 1; border.color: tIn.activeFocus ? Theme.accent : Theme.stroke
                                            TextInput {
                                                id: tIn
                                                anchors.fill: parent
                                                horizontalAlignment: TextInput.AlignHCenter; verticalAlignment: TextInput.AlignVCenter
                                                color: acceptableInput ? Theme.fg : Theme.danger; selectionColor: Theme.highlight
                                                font.family: Theme.font; font.pixelSize: Theme.tBody
                                                inputMask: "99:99"
                                                validator: RegularExpressionValidator { regularExpression: /([01]\d|2[0-3]):[0-5]\d/ }
                                                text: fg.sch[tf.modelData]
                                                function commit() {
                                                    if (acceptableInput && text !== fg.sch[tf.modelData]) { const o = {}; o[tf.modelData] = text; Focus.setSchedule(fg.modelData.id, o) }
                                                    text = Qt.binding(() => fg.sch[tf.modelData])
                                                }
                                                onAccepted: { commit(); focus = false }
                                                onActiveFocusChanged: if (!activeFocus) commit()
                                            }
                                        }
                                    }
                                }
                            }
                            SettingsRow {
                                visible: fg.sch.on
                                title: Tr.t("Days"); last: true
                                Row {
                                    spacing: 4
                                    Repeater {
                                        model: fg.dayOrder
                                        delegate: Rectangle {
                                            id: dc
                                            required property int modelData
                                            readonly property bool on: (fg.sch.days || []).indexOf(modelData) >= 0
                                            width: 22; height: 22; radius: 11
                                            color: on ? fg.modelData.color : Theme.hover
                                            border.width: on ? 0 : 1; border.color: Theme.stroke
                                            Text {
                                                anchors.centerIn: parent
                                                text: Tr.loc.dayName(dc.modelData, Locale.NarrowFormat)
                                                color: dc.on ? "white" : Theme.fg
                                                font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                onClicked: {
                                                    const d = (fg.sch.days || []).slice(), i = d.indexOf(dc.modelData)
                                                    if (i >= 0) d.splice(i, 1); else d.push(dc.modelData)
                                                    Focus.setSchedule(fg.modelData.id, { days: d })
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "backups" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                    onVisibleChanged: if (visible) { Backups.refresh(); Backups.loadDisks(); excFile.reload() }

                    Rectangle {
                        width: parent.width; height: 88; radius: 12
                        color: Theme.card
                        Image {
                            x: 10; anchors.verticalCenter: parent.verticalCenter
                            width: 60; height: 60; sourceSize: Qt.size(120, 120)
                            source: Qt.resolvedUrl("icons/apps/lazure-backups.svg")
                            RotationAnimation on rotation { running: Backups.running; from: 0; to: -360; duration: Theme.dur(2400); loops: Animation.Infinite }
                            onVisibleChanged: rotation = 0
                        }
                        Column {
                            x: 92; anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 92 - tmBtns.width - 24
                            spacing: 3
                            Text { text: "Backups"; color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold }
                            Text {
                                width: parent.width; elide: Text.ElideRight
                                text: Backups.statusText
                                color: Backups.failed || (!Backups.destOk && Backups.dest !== "") ? Theme.danger : Theme.fg2
                                font.family: Theme.font; font.pixelSize: Theme.tCallout
                            }
                            Rectangle {
                                visible: Backups.running
                                width: parent.width; height: 5; radius: 2.5
                                color: Theme.track
                                Rectangle { width: parent.width * Backups.pct / 100; height: parent.height; radius: 2.5; color: Theme.accent }
                            }
                            Text {
                                visible: Backups.destOk && !Backups.running
                                text: (Backups.count > 0 ? Backups.count + " " + Tr.t("backups") + " · " : "") + Backups.size(Backups.free) + " " + Tr.t("available")
                                color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tSubhead
                            }
                        }
                        Row {
                            id: tmBtns
                            anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                            spacing: 8
                            SettingsButton { visible: !Backups.running; text: Tr.t("Back Up Now"); primary: Backups.destOk; opacity: Backups.destOk ? 1 : 0.45; onClicked: if (Backups.destOk) Backups.backupNow() }
                            SettingsButton { visible: Backups.running; text: Tr.t("Stop Backup"); onClicked: Backups.stop() }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Backup Disk")
                        SettingsRow {
                            icon: "drive"; iconColor: Theme.gray
                            title: Backups.dest !== "" ? Fmt.base(Backups.dest) : Tr.t("No backup disk selected")
                            subtitle: Backups.dest !== "" ? Backups.dest + (Backups.total > 0 ? " · " + Backups.size(Backups.total) : "") : Tr.t("Choose an external disk (ext4, btrfs or xfs)")
                            last: Backups.disks.length === 0
                            SettingsButton {
                                text: Tr.t("Other Folder…")
                                onClicked: Picker.open({ title: Tr.t("Choose Backup Folder"), kind: "folder", dir: "/run/media", key: "backups" }, p => Backups.setDest(p))
                            }
                        }
                        Repeater {
                            model: Backups.disks
                            delegate: SettingsRow {
                                required property var modelData
                                required property int index
                                readonly property bool cur: Backups.dest === modelData.path
                                icon: "drive"; iconColor: cur ? "#30b48c" : "#636366"
                                title: Fmt.base(modelData.path)
                                subtitle: modelData.fs + " · " + Backups.size(modelData.free) + " " + Tr.t("available") + " / " + Backups.size(modelData.size)
                                         + (["ext4", "btrfs", "xfs", "ext3", "f2fs", "zfs"].indexOf(modelData.fs) < 0 ? " · " + Tr.t("not supported") : "")
                                last: index === Backups.disks.length - 1
                                clickable: !cur
                                onClicked: Backups.setDest(modelData.path)
                                Icon { visible: cur; name: "check"; size: 13; color: Theme.accent; reactive: false }
                            }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Options")
                        SettingsRow {
                            title: Tr.t("Back Up Automatically")
                            subtitle: Tr.t("Every hour while the disk is connected. Keeps hourly backups for 24 hours, daily for a month, then weekly until the disk is full.")
                            SettingsToggle { checked: Backups.auto; onToggled: Backups.setAuto(!Backups.auto) }
                        }
                        SettingsRow {
                            title: Tr.t("Show Backups in Menu Bar")
                            SettingsToggle { checked: Backups.showMenu; onToggled: Backups.setShowMenu(!Backups.showMenu) }
                        }
                        SettingsRow {
                            title: Tr.t("Browse Backups…"); last: true
                            nav: true
                            onClicked: { st.shown = false; st.run("lazure-ipc backups open") }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Excluded Items")
                        SettingsRow {
                            title: Tr.t("Exclude from backups"); last: true
                            subtitle: Tr.t("One rsync pattern per line, / = your home folder")
                        }
                    }
                    Rectangle {
                        width: parent.width; height: 150; radius: 12
                        color: Theme.hover
                        border.width: 1; border.color: excIn.activeFocus ? Theme.accent : Theme.stroke
                        Flickable {
                            id: excFl
                            anchors.fill: parent; anchors.margins: 10
                            contentHeight: excIn.paintedHeight; clip: true
                            boundsBehavior: Theme.bounce
                            TextEdit {
                                id: excIn
                                width: excFl.width
                                color: Theme.fg; selectionColor: Theme.highlight
                                font.family: "monospace"; font.pixelSize: Theme.tCallout
                                wrapMode: TextEdit.NoWrap
                                onActiveFocusChanged: if (!activeFocus && text !== excFile.text()) excFile.setText(text.endsWith("\n") ? text : text + "\n")
                            }
                        }
                        FileView {
                            id: excFile
                            path: Quickshell.env("HOME") + "/.local/state/lazure-settings/backup-exclude"
                            printErrors: false
                            onLoaded: excIn.text = excFile.text()
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "screentime" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                    onVisibleChanged: if (visible) ScreenTime.loadWeek()

                    SettingsGroup {
                        SettingsRow {
                            title: Tr.t("Screen Time"); last: true
                            subtitle: Tr.t("Tracks how long each app is in front. Stays on this computer.")
                            SettingsToggle { checked: ScreenTime.on; onToggled: ScreenTime.setOn(!ScreenTime.on) }
                        }
                    }
                    ScreenTimeView {
                        width: parent.width
                        visible: ScreenTime.on
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "battery" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        title: Tr.t("Status")
                        SettingsRow {
                            last: true
                            title: st.s.bat ? (st.s.bat + "%") : Tr.t("No battery")
                            subtitle: st.s.batstat ? st.s.batstat : Tr.t("Running on AC power")
                            Icon { visible: st.s.batstat === "Charging"; name: "bolt"; size: 14; color: Theme.green }
                        }
                    }
                    SettingsGroup {
                        title: Tr.t("Power Mode")
                        Repeater {
                            model: [
                                { k: "power-saver", t: Tr.t("Low Power"),  sub: Tr.t("Longer battery life") },
                                { k: "balanced",    t: Tr.t("Automatic"),  sub: Tr.t("Balanced performance") },
                                { k: "performance", t: Tr.t("High Power"), sub: Tr.t("Maximum performance") }
                            ]
                            delegate: SettingsRow {
                                required property var modelData
                                required property int index
                                title: modelData.t; subtitle: modelData.sub
                                last: index === 2
                                clickable: true
                                onClicked: st.setProfile(modelData.k)
                                Icon { visible: st.s.profile === modelData.k; name: "check"; size: 14; color: Theme.accent }
                            }
                        }
                    }
                    Text {
                        visible: !st.s.profile
                        leftPadding: 10; rightPadding: 10
                        text: "Power modes need power-profiles-daemon (services.power-profiles-daemon.enable)."
                        color: Theme.fg2
                        font.family: Theme.font; font.pixelSize: Theme.tSubhead
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "access" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        title: Tr.t("Display")
                        SettingsRow {
                            title: Tr.t("Reduce Transparency")
                            subtitle: Tr.t("Panels and menus become solid instead of translucent")
                            SettingsToggle {
                                checked: Theme.reduceTransparency
                                onToggled: st.setAppearance("reduce_transparency", Theme.reduceTransparency ? "off" : "on")
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Increase Contrast")
                            subtitle: Tr.t("Stronger text, borders and background dimming")
                            SettingsToggle {
                                checked: Theme.increaseContrast
                                onToggled: st.setAppearance("increase_contrast", Theme.increaseContrast ? "off" : "on")
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Reduce Motion"); last: true
                            subtitle: Tr.t("No overshoot or bounce; long transitions become short cross-fades")
                            SettingsToggle {
                                checked: Theme.reduceMotion
                                onToggled: st.setAppearance("reduce_motion", Theme.reduceMotion ? "off" : "on")
                            }
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "input" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        SettingsRow {
                            title: Tr.t("Tap to Click")
                            SettingsToggle {
                                checked: st.inpBool("input:touchpad:tap-to-click", true)
                                onToggled: st.setInputNow("input:touchpad:tap-to-click", !st.inpBool("input:touchpad:tap-to-click", true))
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Natural Scrolling")
                            subtitle: Tr.t("Content tracks finger movement")
                            SettingsToggle {
                                checked: st.inpBool("input:touchpad:natural_scroll", true)
                                onToggled: st.setInputNow("input:touchpad:natural_scroll", !st.inpBool("input:touchpad:natural_scroll", true))
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Secondary Click")
                            SettingsPopup {
                                current: Trackpad.prefs.rightclick === "corner" ? "corner" : "two"
                                options: [{ k: "two", t: Tr.t("Click with Two Fingers") }, { k: "corner", t: Tr.t("Click in Bottom-Right Corner") }]
                                onPicked: k => Trackpad.set("rightclick", k)
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Scrolling Speed"); last: true
                            SettingsSlider {
                                id: scrollSl
                                width: 200
                                from: 0.2; to: 3
                                value: st.inpNum("input:touchpad:scroll_factor", 1)
                                onMoved: v => { st.setInputLocal("input:touchpad:scroll_factor", v.toFixed(2)); scrollT.restart() }
                            }
                        }
                    }
                    SettingsGroup {
                        id: tpG
                        readonly property bool four: Trackpad.fingers === 4
                        title: Tr.t("Gestures")
                        SettingsRow {
                            title: Tr.t("Mission Control")
                            subtitle: Tr.t(tpG.four ? "Swipe up with four fingers" : "Swipe up with three fingers")
                            SettingsToggle { checked: Trackpad.on("mission"); onToggled: Trackpad.set("mission", Trackpad.on("mission") ? "off" : "on") }
                        }
                        SettingsRow {
                            title: Tr.t("App Exposé")
                            subtitle: Tr.t(tpG.four ? "Swipe down with four fingers" : "Swipe down with three fingers")
                            SettingsToggle { checked: Trackpad.on("expose"); onToggled: Trackpad.set("expose", Trackpad.on("expose") ? "off" : "on") }
                        }
                        SettingsRow {
                            title: Tr.t("Swipe Between Desktops")
                            subtitle: Tr.t(tpG.four ? "Swipe left or right with four fingers" : "Swipe left or right with three fingers")
                            SettingsToggle { checked: Trackpad.on("spaces"); onToggled: Trackpad.set("spaces", Trackpad.on("spaces") ? "off" : "on") }
                        }
                        SettingsRow {
                            title: Tr.t("Notification Center")
                            subtitle: Tr.t("Swipe left from the right edge with two fingers")
                            SettingsToggle { checked: Trackpad.on("notifications"); onToggled: Trackpad.set("notifications", Trackpad.on("notifications") ? "off" : "on") }
                        }
                        SettingsRow {
                            title: Tr.t("Swipe Between Folders")
                            subtitle: Tr.t("Scroll left or right with two fingers in Files")
                            SettingsToggle { checked: Trackpad.on("pages"); onToggled: Trackpad.set("pages", Trackpad.on("pages") ? "off" : "on") }
                        }
                        SettingsRow {
                            title: Tr.t("Launchpad")
                            subtitle: Tr.t("Pinch with thumb and three fingers")
                            SettingsToggle { checked: Trackpad.on("launchpad"); onToggled: Trackpad.set("launchpad", Trackpad.on("launchpad") ? "off" : "on") }
                        }
                        SettingsRow {
                            title: Tr.t("Show Desktop")
                            subtitle: Tr.t("Spread with thumb and three fingers")
                            SettingsToggle { checked: Trackpad.on("desktop"); onToggled: Trackpad.set("desktop", Trackpad.on("desktop") ? "off" : "on") }
                        }
                        SettingsRow {
                            title: Tr.t("Zoom Screen"); last: true
                            subtitle: Trackpad.drag3 ? Tr.t("Not available with three-finger drag") : Tr.t("Pinch with three fingers")
                            SettingsToggle {
                                opacity: Trackpad.drag3 ? 0.4 : 1; enabled: !Trackpad.drag3
                                checked: Trackpad.on("zoom") && !Trackpad.drag3
                                onToggled: Trackpad.set("zoom", Trackpad.on("zoom") ? "off" : "on")
                            }
                        }
                    }
                    SettingsGroup {
                        SettingsRow {
                            title: Tr.t("Fingers for Swiping")
                            subtitle: Trackpad.drag3 ? Tr.t("Four, because three fingers drag") : ""
                            SettingsPopup {
                                opacity: Trackpad.drag3 ? 0.4 : 1; enabled: !Trackpad.drag3
                                current: String(Trackpad.fingers)
                                options: [{ k: "3", t: Tr.t("Three Fingers") }, { k: "4", t: Tr.t("Four Fingers") }]
                                onPicked: k => Trackpad.set("fingers", k)
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Three-Finger Drag"); last: true
                            subtitle: Tr.t("Move windows and select text without pressing the trackpad")
                            SettingsToggle { checked: Trackpad.drag3; onToggled: Trackpad.set("drag3", Trackpad.drag3 ? "off" : "on") }
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "mouse" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        SettingsRow {
                            title: Tr.t("Natural Scrolling")
                            SettingsToggle {
                                checked: st.inpBool("input:natural_scroll", false)
                                onToggled: st.setInputNow("input:natural_scroll", !st.inpBool("input:natural_scroll", false))
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Shake mouse pointer to locate")
                            subtitle: Tr.t("Quickly moving the pointer back and forth makes it bigger for a moment")
                            SettingsToggle {
                                checked: st.cursorShake
                                onToggled: st.setCursorShake(!st.cursorShake)
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Tracking Speed"); last: true
                            SettingsSlider {
                                id: speedSl
                                width: 200
                                from: -1; to: 1
                                value: st.inpNum("input:sensitivity", 0)
                                onMoved: v => { st.setInputLocal("input:sensitivity", v.toFixed(2)); speedT.restart() }
                            }
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "dock" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        Item {
                            width: parent.width
                            height: 84
                            SliderCell {
                                x: 0; width: parent.width / 2; height: parent.height
                                title: Tr.t("Size")
                                lo: Tr.t("Small"); hi: Tr.t("Large")
                                from: 32; to: 96; step: 1
                                value: st.dockSize
                                onMoved: v => { st.dockSize = Math.round(v); dockApply.restart() }
                            }
                            Rectangle {
                                x: parent.width / 2 - 5; y: 14
                                width: 1; height: parent.height - 28
                                color: Theme.sep
                            }
                            SliderCell {
                                x: parent.width / 2; width: parent.width / 2; height: parent.height
                                title: Tr.t("Magnification")
                                lo: Tr.t("Off"); mid: Tr.t("Small"); midAt: 0.09; hi: Tr.t("Large")
                                from: 1.0; to: 2.2; step: 0
                                value: st.dockMagnify ? st.dockMag : 1.0
                                onMoved: v => {
                                    const on = v >= 1.08
                                    if (on !== st.dockMagnify) {
                                        st.dockMagnify = on
                                        Quickshell.execDetached(["lazure-dock-set-hover", on ? "on" : "off"])
                                    }
                                    if (on) { st.dockMag = v; dockOptsSave.restart() }
                                }
                            }
                        }
                    }

                    SettingsGroup {
                        SettingsRow {
                            title: Tr.t("Minimise Windows Using")
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Tr.t("Genie Effect")
                                color: Theme.fg2
                                font.family: Theme.font; font.pixelSize: Theme.tBody
                            }
                        }
                        RangeRow {
                            title: Tr.t("Distance from Bottom"); last: true
                            lo: "0"; hi: "40 px"
                            from: 0; to: 40; step: 1
                            value: st.dockMargin
                            onMoved: v => { st.dockMargin = Math.round(v); dockApply.restart() }
                        }
                    }

                    SettingsGroup {
                        SettingsRow {
                            title: Tr.t("Automatically Hide and Show the Dock")
                            SettingsToggle {
                                checked: st.dockHide !== "off"
                                onToggled: st.setDockHide(st.dockHide === "off" ? "smart" : "off")
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Only When a Window Overlaps")
                            subtitle: Tr.t("Otherwise the Dock is always hidden")
                            visible: st.dockHide !== "off"
                            SettingsToggle {
                                checked: st.dockHide === "smart"
                                onToggled: st.setDockHide(st.dockHide === "smart" ? "always" : "smart")
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Animate Opening Applications")
                            SettingsToggle { checked: st.dockOpts.bounce; onToggled: st.setDockOpt("bounce", !st.dockOpts.bounce) }
                        }
                        SettingsRow {
                            title: Tr.t("Show Indicators for Open Applications")
                            SettingsToggle { checked: st.dockOpts.dots; onToggled: st.setDockOpt("dots", !st.dockOpts.dots) }
                        }
                        SettingsRow {
                            title: Tr.t("Separate Open Applications"); last: true
                            subtitle: Tr.t("A thin line between kept and open apps")
                            SettingsToggle { checked: st.dockOpts.divider; onToggled: st.setDockOpt("divider", !st.dockOpts.divider) }
                        }
                    }
                    SettingsGroup {
                        title: Tr.t("Desktop")
                        SettingsRow {
                            title: Tr.t("Show Desktop Items"); subtitle: Tr.t("Files in your Desktop folder")
                            SettingsToggle { checked: st.flag("deskicons"); onToggled: { const on = !st.flag("deskicons"); st.setFlag("deskicons", on); st.run("mkdir -p ~/.local/state/lazure-settings; echo " + (on ? "on" : "off") + " > ~/.local/state/lazure-settings/desktop-icons") } }
                        }
                        SettingsRow {
                            title: Tr.t("Use Stacks"); subtitle: Tr.t("Group files on the desktop by kind")
                            SettingsToggle { checked: st.flag("deskstacks"); onToggled: { const on = !st.flag("deskstacks"); st.setFlag("deskstacks", on); st.run("mkdir -p ~/.local/state/lazure-settings; echo " + (on ? "on" : "off") + " > ~/.local/state/lazure-settings/desktop-stacks") } }
                        }
                        SettingsRow {
                            title: Tr.t("Click Wallpaper to Reveal Desktop"); subtitle: Tr.t("Windows slide aside; click again to bring them back"); last: true
                            SettingsToggle { checked: st.flag("reveal"); onToggled: { const on = !st.flag("reveal"); st.setFlag("reveal", on); st.run("mkdir -p ~/.local/state/lazure-settings; echo " + (on ? "on" : "off") + " > ~/.local/state/lazure-settings/reveal-desktop") } }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Windows")
                        SettingsRow {
                            title: Tr.t("Tiling")
                            subtitle: Tr.t("Arrange windows automatically")
                            SettingsToggle {
                                checked: st.flag("tiling")
                                onToggled: { st.setFlag("tiling", !st.flag("tiling")); st.run("lazure-layout-toggle") }
                            }
                        }
                        SettingsRow {
                            title: "Stage Manager"
                            subtitle: Tr.t("One app in the centre, the others on the left (⌃⌘E)")
                            SettingsToggle {
                                checked: Stage.on
                                onToggled: Stage.setOn(!Stage.on)
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Game Mode"); last: true
                            subtitle: Tr.t("Disables animations and blur")
                            SettingsToggle {
                                checked: st.flag("game")
                                onToggled: { st.setFlag("game", !st.flag("game")); st.run("lazure-gaming-toggle") }
                            }
                        }
                    }
                    SettingsGroup {
                        title: Tr.t("Widgets")
                        SettingsRow { icon: "set/widgets"; iconColor: "#f08c1e"; title: Tr.t("Clock Style") + ", " + Tr.t("Desktop Widgets"); nav: true; last: true; onClicked: st.page = "widgets" }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "language" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        title: Tr.t("Language")
                        SettingsRow {
                            title: "English (UK)"; subtitle: "English (UK)"
                            clickable: true
                            onClicked: st.setLanguage("en_GB")
                            Icon { visible: Tr.lang === "en_GB"; name: "check"; size: 14; color: Theme.accent }
                        }
                        SettingsRow {
                            title: "Deutsch"; subtitle: "German"
                            clickable: true
                            onClicked: st.setLanguage("de_DE")
                            Icon { visible: Tr.lang === "de_DE"; name: "check"; size: 14; color: Theme.accent }
                        }
                        SettingsRow {
                            title: "Français"; subtitle: "French"
                            clickable: true
                            onClicked: st.setLanguage("fr_FR")
                            Icon { visible: Tr.lang === "fr_FR"; name: "check"; size: 14; color: Theme.accent }
                        }
                        SettingsRow {
                            title: "Magyar"; subtitle: "Hungarian"
                            clickable: true
                            onClicked: st.setLanguage("hu_HU")
                            Icon { visible: Tr.lang === "hu_HU"; name: "check"; size: 14; color: Theme.accent }
                        }
                        SettingsRow {
                            last: true
                            title: Tr.t("Log Out Now"); subtitle: Tr.t("Log out to apply the language to all apps")
                            clickable: true
                            onClicked: st.run("hyprctl dispatch exit")
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "keyboard" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        title: Tr.t("Input Source")
                        SettingsRow {
                            title: "Hungarian"; subtitle: "HU"
                            clickable: true
                            onClicked: { st.setKbd(0); st.run("hyprctl switchxkblayout all 0") }
                            Icon { visible: st.s.kbd === "0"; name: "check"; size: 14; color: Theme.accent }
                        }
                        SettingsRow {
                            last: true
                            title: "English"; subtitle: "US"
                            clickable: true
                            onClicked: { st.setKbd(1); st.run("hyprctl switchxkblayout all 1") }
                            Icon { visible: st.s.kbd === "1"; name: "check"; size: 14; color: Theme.accent }
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "datetime" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        title: Tr.t("Clock")
                        SettingsRow {
                            title: Tr.t("24-Hour Time")
                            SettingsToggle {
                                checked: st.flag("clock24")
                                onToggled: st.setClock("24h", !st.flag("clock24"))
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Show Seconds"); last: true
                            SettingsToggle {
                                checked: st.flag("clocksec")
                                onToggled: st.setClock("seconds", !st.flag("clocksec"))
                            }
                        }
                    }
                    SettingsGroup {
                        title: Tr.t("Time Zone")
                        SettingsRow {
                            title: Tr.t("Set Time Automatically")
                            subtitle: Tr.t("Network time (NTP)")
                            SettingsToggle {
                                checked: st.flag("ntp")
                                onToggled: {
                                    const on = !st.flag("ntp")
                                    st.setFlag("ntp", on)
                                    st.run("timedatectl set-ntp " + (on ? "true" : "false"))
                                }
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Current Time Zone"); last: true
                            Text { text: st.s.tz || "…"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody }
                        }
                    }

                    Rectangle {
                        width: parent.width; height: 28; radius: 14
                        color: Theme.hover
                        border.width: 1; border.color: tzIn.activeFocus ? Theme.accent : Theme.stroke
                        Text {
                            x: 12; anchors.verticalCenter: parent.verticalCenter
                            visible: tzIn.text === ""
                            text: Tr.t("Search time zones…")
                            color: Theme.fg2
                            font.family: Theme.font; font.pixelSize: Theme.tBody
                        }
                        TextInput {
                            id: tzIn
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.fg
                            selectionColor: Theme.highlight
                            font.family: Theme.font; font.pixelSize: Theme.tBody
                            clip: true
                            onTextChanged: st.tzFilter = text
                        }
                    }
                    Rectangle {
                        width: parent.width; height: 240; radius: 12
                        color: Theme.card
                        clip: true
                        ListView {
                            anchors.fill: parent; anchors.margins: 4
                            clip: true
                            boundsBehavior: Theme.bounce
                            model: st.tzShown
                            delegate: Item {
                                id: zr
                                required property string modelData
                                width: ListView.view.width; height: 32
                                Rectangle {
                                    anchors.fill: parent; radius: 9
                                    color: Theme.hover
                                    opacity: zma.containsMouse ? 1 : 0
                                }
                                Text {
                                    x: 10; anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 40
                                    elide: Text.ElideRight
                                    text: zr.modelData.replace(/_/g, " ")
                                    color: Theme.fg
                                    font.family: Theme.font; font.pixelSize: Theme.tBody
                                }
                                Icon {
                                    visible: st.s.tz === zr.modelData
                                    anchors.right: parent.right; anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "check"; size: 13; color: Theme.accent
                                }
                                MouseArea {
                                    id: zma
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: st.setTimezone(zr.modelData)
                                }
                            }
                        }
                    }
                    Text {
                        leftPadding: 10; rightPadding: 10
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: "Changing the time zone or NTP needs polkit permission (an authentication prompt may appear). If NixOS sets time.timeZone declaratively, it is read-only."
                        color: Theme.fg2
                        font.family: Theme.font; font.pixelSize: Theme.tSubhead
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "notch" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        SettingsRow {
                            title: Tr.t("Show Notch")
                            subtitle: Tr.t("A black island at the top of the screen; hover it for the calendar and music")
                            SettingsToggle {
                                checked: st.notchOn
                                onToggled: { st.notchOn = !st.notchOn; st.setWidgetPref("notch", st.notchOn ? "on" : "off") }
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Peek on Track Change")
                            subtitle: Tr.t("Briefly expand when a new song starts")
                            SettingsToggle {
                                checked: st.notchPeek
                                onToggled: { st.notchPeek = !st.notchPeek; st.setWidgetPref("notch-peek", st.notchPeek ? "on" : "off") }
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Live Lyrics")
                            subtitle: Tr.t("Synced lyrics under the song, from LRCLIB (needs internet)")
                            SettingsToggle { checked: st.notchFlag("notch-lyrics"); onToggled: st.setNotchFlag("notch-lyrics", !st.notchFlag("notch-lyrics")) }
                        }
                        SettingsRow {
                            title: Tr.t("File Shelf"); last: true
                            subtitle: Tr.t("Drop files on the notch to keep them at hand, drag them out later")
                            SettingsToggle { checked: st.notchFlag("notch-shelf"); onToggled: st.setNotchFlag("notch-shelf", !st.notchFlag("notch-shelf")) }
                        }
                    }
                    SettingsGroup {
                        title: Tr.t("Live Activities")
                        opacity: st.notchOn ? 1 : 0.45
                        enabled: st.notchOn
                        SettingsRow {
                            title: Tr.t("Timer & Screen Recording")
                            subtitle: Tr.t("Keep the running time in the notch until it ends")
                            SettingsToggle { checked: st.notchFlag("notch-live"); onToggled: st.setNotchFlag("notch-live", !st.notchFlag("notch-live")) }
                        }
                        SettingsRow {
                            title: Tr.t("Volume & Brightness")
                            subtitle: Tr.t("Show the level in the notch instead of the pop-up at the bottom")
                            SettingsToggle { checked: st.notchFlag("notch-hud"); onToggled: st.setNotchFlag("notch-hud", !st.notchFlag("notch-hud")) }
                        }
                        SettingsRow {
                            title: Tr.t("Focus")
                            subtitle: Tr.t("Animate Focus changes and keep a small icon while one is on")
                            SettingsToggle { checked: st.notchFlag("notch-focus"); onToggled: st.setNotchFlag("notch-focus", !st.notchFlag("notch-focus")) }
                        }
                        SettingsRow {
                            title: Tr.t("Headphones")
                            subtitle: Tr.t("Name and battery when AirPods or headphones connect")
                            SettingsToggle { checked: st.notchFlag("notch-audio"); onToggled: st.setNotchFlag("notch-audio", !st.notchFlag("notch-audio")) }
                        }
                        SettingsRow {
                            title: Tr.t("Charging"); last: true
                            subtitle: Tr.t("When the charger is plugged in or removed")
                            SettingsToggle { checked: st.notchFlag("notch-charge"); onToggled: st.setNotchFlag("notch-charge", !st.notchFlag("notch-charge")) }
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "widgets" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        title: Tr.t("Clock Style")
                        Item {
                            id: styleBox
                            width: parent.width; height: 14 + Math.ceil(st.clockStyles.length / 4) * 124 + 4
                            SystemClock { id: pvClock; precision: st.page === "widgets" ? SystemClock.Seconds : SystemClock.Minutes }
                            Grid {
                                x: 14; y: 14
                                columns: 4
                                spacing: 10
                                Repeater {
                                    model: st.clockStyles
                                    delegate: Item {
                                        id: sc
                                        required property var modelData
                                        readonly property bool sel: st.clockStyle === modelData.k
                                        width: (styleBox.width - 28 - 30) / 4; height: 114
                                        Rectangle {
                                            anchors.fill: parent; radius: 14
                                            color: Theme.hover
                                            border.width: sc.sel ? 2 : 0
                                            border.color: Theme.accent
                                            scale: scMa.containsMouse ? 1.02 : 1
                                            Behavior on scale { NumberAnimation { duration: 120 } }
                                        }
                                        Item {
                                            id: pv
                                            width: sc.modelData.w; height: sc.modelData.h
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: 45 - height / 2
                                            scale: Math.min((sc.width - 16) / width, 78 / height)
                                            transformOrigin: Item.Center
                                            ClockFace {
                                                anchors.fill: parent
                                                style: sc.modelData.k
                                                date: pvClock.date
                                                zones: st.previewZones
                                                city: st.clockCity !== "" ? st.clockCity : "London"
                                                worldTime: Tr.loc.toString(pvClock.date, "HH:mm")
                                                worldRel: "Today, +0HR"
                                            }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            anchors.bottom: parent.bottom; anchors.bottomMargin: 8
                                            text: sc.modelData.t
                                            color: sc.sel ? Theme.accent : Theme.fg
                                            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                                        }
                                        MouseArea {
                                            id: scMa
                                            anchors.fill: parent; hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: { st.clockStyle = sc.modelData.k; st.setWidgetPref("clock-style", sc.modelData.k) }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Cities (pick up to 4, in order)")
                        Item {
                            width: parent.width
                            height: cityFlow.height + 28
                            Flow {
                                id: cityFlow
                                x: 14; y: 14
                                width: parent.width - 28
                                spacing: 8
                                Repeater {
                                    model: st.cities
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool sel: st.zoneSel.some(x => x.c === modelData.c)
                                        width: ct.implicitWidth + 24; height: 30; radius: 15
                                        color: sel ? Theme.accent : (cma.containsMouse ? Theme.hover : Theme.off)
                                        Text {
                                            id: ct
                                            anchors.centerIn: parent
                                            text: modelData.c
                                            color: parent.sel ? "white" : Theme.fg
                                            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.Medium
                                        }
                                        MouseArea {
                                            id: cma
                                            anchors.fill: parent; hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: st.toggleZone(modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Desktop Widgets")
                        SettingsRow {
                            title: Tr.t("Edit Widgets…")
                            subtitle: Tr.t("Add, move and remove widgets on the desktop")
                            clickable: true
                            onClicked: { st.shown = false; LocalIpc.run(["widgets", "edit"]) }
                        }
                        SettingsRow {
                            title: Tr.t("Remove All Widgets"); last: true
                            clickable: true
                            onClicked: LocalIpc.run(["widgets", "reset"])
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "sidecar" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                    onVisibleChanged: if (visible) { scCfg.reload(); scResFile.reload(); scQFile.reload() }

                    SettingsGroup {
                        title: Tr.t("Use iPad as a Second Display")
                        SettingsRow {
                            last: true
                            title: "Sidecar"
                            subtitle: st.flag("side") ? Tr.t("Running on port 5900") : Tr.t("Off")
                            SettingsToggle {
                                checked: st.flag("side")
                                onToggled: {
                                    const on = !st.flag("side")
                                    st.setFlag("side", on)
                                    st.run("lazure-sidecar " + (on ? "on" : "off"))
                                }
                            }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Login (for the VNC app on the iPad)")
                        SettingsRow {
                            title: Tr.t("Username")
                            Rectangle {
                                width: 190; height: 24; radius: 7
                                color: Theme.hover
                                border.width: 1; border.color: userIn.activeFocus ? Theme.accent : Theme.stroke
                                TextInput {
                                    id: userIn
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.fg; selectionColor: Theme.highlight
                                    font.family: Theme.font; font.pixelSize: Theme.tBody
                                    clip: true
                                    text: st.scUser
                                    onActiveFocusChanged: if (!activeFocus) text = Qt.binding(() => st.scUser)
                                }
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Password"); last: true
                            Row {
                                spacing: 8
                                Rectangle {
                                    width: 190; height: 24; radius: 7
                                    color: Theme.hover
                                    border.width: 1; border.color: passIn.activeFocus ? Theme.accent : Theme.stroke
                                    TextInput {
                                        id: passIn
                                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.fg; selectionColor: Theme.highlight
                                        font.family: Theme.font; font.pixelSize: Theme.tBody
                                        clip: true
                                        echoMode: st.scShow ? TextInput.Normal : TextInput.Password
                                        text: st.scPass
                                        onActiveFocusChanged: if (!activeFocus) text = Qt.binding(() => st.scPass)
                                    }
                                }
                                Rectangle {
                                    width: 30; height: 24; radius: 7
                                    color: st.scShow ? Theme.accent : Theme.hover
                                    Icon { anchors.centerIn: parent; name: "info"; size: 14; color: st.scShow ? "white" : Theme.fg }
                                    MouseArea { anchors.fill: parent; onClicked: st.scShow = !st.scShow }
                                }
                            }
                        }
                    }

                    Row {
                        spacing: 8
                        SettingsButton { primary: true; text: Tr.t("Save"); onClicked: st.saveSidecar(userIn.text, passIn.text) }
                        SettingsButton {
                            text: Tr.t("Random Password")
                            onClicked: {
                                const c = "abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"
                                let p = ""
                                for (let i = 0; i < 10; i++) p += c[Math.floor(Math.random() * c.length)]
                                passIn.text = p
                                st.scShow = true
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: st.scMsg
                            color: st.scMsg.indexOf("Saved") === 0 || st.scMsg.indexOf("Applies") === 0 ? Theme.fg2 : Theme.danger
                            font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                    }

                    SettingsGroup {
                        SettingsRow {
                            title: Tr.t("iPad Screen")
                            SettingsPopup {
                                current: st.scRes
                                options: st.scResList.map(m => ({ k: m.k, t: m.t + "  " + m.k.split("@")[0] }))
                                onPicked: k => st.setSidecarRes(k)
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Quality"); last: true
                            subtitle: { for (const q of st.scQualityList) if (q.k === st.scQuality) return q.d; return "" }
                            SettingsPopup { current: st.scQuality; options: st.scQualityList; onPicked: k => st.setSidecarQuality(k) }
                        }
                    }
                    SettingsGroup {
                        title: Tr.t("Connect")
                        Item {
                            width: parent.width; height: 56
                            Column {
                                x: 14; anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                Text {
                                    text: st.scIp !== "" ? st.scIp + ":5900" : Tr.t("No network connection")
                                    color: Theme.fg
                                    font.family: Theme.font; font.pixelSize: Theme.tTitle2; font.weight: Font.DemiBold
                                }
                                Text {
                                    text: st.flag("side") ? Tr.t("Sidecar is on – enter this address in your VNC app") : Tr.t("Turn Sidecar on, then enter this address in your VNC app")
                                    color: st.flag("side") ? Theme.green : Theme.fg2
                                    font.family: Theme.font; font.pixelSize: Theme.tSubhead
                                }
                            }
                            SettingsButton {
                                visible: st.scIp !== ""
                                anchors.right: parent.right; anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                property bool copied: false
                                text: copied ? Tr.t("Copied") : Tr.t("Copy")
                                onClicked: { Quickshell.execDetached(["wl-copy", st.scIp + ":5900"]); copied = true; cpReset.restart() }
                                Timer { id: cpReset; interval: 1500; onTriggered: parent.copied = false }
                            }
                        }
                    }
                    Text {
                        leftPadding: 10; rightPadding: 10
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: "Connect with a VNC app (e.g. RealVNC Viewer) to <this computer's IP>:5900. Keep Sidecar off on untrusted networks."
                        color: Theme.fg2
                        font.family: Theme.font; font.pixelSize: Theme.tSubhead
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "lock" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    SettingsGroup {
                        title: Tr.t("Inactivity")
                        SettingsRow {
                            last: !st.flag("idle_enabled")
                            title: Tr.t("Dim, Lock and Sleep Automatically")
                            subtitle: Tr.t("When you stop using the computer")
                            SettingsToggle {
                                checked: st.flag("idle_enabled")
                                onToggled: {
                                    const on = !st.flag("idle_enabled")
                                    st.setFlag("idle_enabled", on)
                                    st.run("lazure-idle-set enabled " + (on ? "on" : "off"))
                                }
                            }
                        }
                        SettingsRow {
                            visible: st.flag("idle_enabled")
                            title: Tr.t("Dim Display After")
                            Stepper { value: st.idleMin("dim", 5); onPicked: v => st.setIdle("dim", v) }
                        }
                        SettingsRow {
                            visible: st.flag("idle_enabled")
                            title: Tr.t("Lock Screen After")
                            Stepper { value: st.idleMin("lock", 8); onPicked: v => st.setIdle("lock", v) }
                        }
                        SettingsRow {
                            visible: st.flag("idle_enabled")
                            title: Tr.t("Turn Display Off After")
                            Stepper { value: st.idleMin("off", 10); onPicked: v => st.setIdle("off", v) }
                        }
                        SettingsRow {
                            visible: st.flag("idle_enabled")
                            title: Tr.t("Put Computer to Sleep After"); last: true
                            subtitle: Tr.t("Videos and calls keep the computer awake")
                            Stepper { value: st.idleMin("sleep", 30); onPicked: v => st.setIdle("sleep", v) }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Clock Style")
                        Item {
                            id: lkBox
                            width: parent.width; height: 14 + Math.ceil(LockFonts.styles.length / 4) * 114 + 4
                            readonly property real cw: (width - 28 - 30) / 4
                            readonly property real ch: 78
                            SystemClock { id: lkClock; precision: SystemClock.Minutes }
                            Backdrop { id: lkBack; always: true; active: st.page === "lock"; screenW: Math.round(lkBox.cw * 2); screenH: Math.round(lkBox.ch * 2) }
                            Grid {
                                x: 14; y: 14
                                columns: 4; spacing: 10
                                Repeater {
                                    model: LockFonts.styles
                                    delegate: Item {
                                        id: lct
                                        required property var modelData
                                        readonly property bool sel: st.lockClock === modelData.k
                                        width: lkBox.cw; height: 104
                                        Item {
                                            id: lctPic
                                            width: parent.width; height: lkBox.ch
                                            scale: lctMa.containsMouse ? 1.02 : 1
                                            Behavior on scale { NumberAnimation { duration: 120 } }
                                            Image {
                                                anchors.fill: parent
                                                source: "file://" + Theme.wallpaperPath
                                                sourceSize: Qt.size(lkBox.cw * 2, lkBox.ch * 2); fillMode: Image.PreserveAspectCrop; asynchronous: true
                                                layer.enabled: true
                                                layer.effect: MultiEffect { maskEnabled: true; maskSource: lctMask }
                                            }
                                            Rectangle { id: lctMask; anchors.fill: parent; radius: 14; visible: false; layer.enabled: true }
                                            LockClock {
                                                x: Math.round((parent.width - width) / 2); y: Math.round((parent.height - height) / 2) + 2
                                                style: lct.modelData.k; date: lkClock.date; h24: st.flag("clock24")
                                                size: Math.round(lkBox.cw * 0.29); showDate: false
                                                back: lkBack; ready: lkBack.status === Image.Ready
                                                originX: x; originY: y; backW: parent.width; backH: parent.height
                                            }
                                            Rectangle { anchors.fill: parent; radius: 14; color: "transparent"; border.width: lct.sel ? 2.5 : 0; border.color: Theme.accent }
                                        }
                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter; y: lkBox.ch + 6
                                            text: Tr.t(lct.modelData.t)
                                            color: lct.sel ? Theme.accent : Theme.fg
                                            font.family: Theme.font; font.pixelSize: Theme.tCallout; font.weight: Font.DemiBold
                                        }
                                        MouseArea {
                                            id: lctMa
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { st.lockClock = lct.modelData.k; st.setWidgetPref("lock-clock", lct.modelData.k) }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Lock Screen")
                        SettingsRow {
                            title: Tr.t("Notifications")
                            subtitle: Tr.t("The ones you haven't seen yet")
                            SettingsPopup {
                                current: st.lockNotifs
                                options: [{ k: "show", t: Tr.t("Show") }, { k: "hidden", t: Tr.t("Hide Content") }, { k: "off", t: Tr.t("Off") }]
                                onPicked: k => { st.lockNotifs = k; st.setWidgetPref("lock-notifs", k) }
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Lock When Going to Sleep")
                            subtitle: Tr.t("Also when you close the lid")
                            SettingsToggle {
                                checked: st.flag("idle_sleeplock")
                                onToggled: {
                                    const on = !st.flag("idle_sleeplock")
                                    st.setFlag("idle_sleeplock", on)
                                    st.run("lazure-idle-set sleeplock " + (on ? "on" : "off"))
                                }
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Lock Screen Now"); last: true
                            subtitle: Tr.t("Same as Super + L")
                            clickable: true
                            onClicked: { st.shown = false; Quickshell.execDetached(["lazure-lock"]) }
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "account" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    Item {
                        width: parent.width; height: 196
                        Avatar {
                            id: bigAv
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 0; name: st.shownName; src: st.hasFace ? "file://" + st.facePath + "?" + st.faceRev : ""; size: 96
                        }
                        Rectangle {
                            anchors.horizontalCenter: bigAv.horizontalCenter
                            y: bigAv.y + bigAv.height - 22
                            width: 54; height: 20; radius: 10
                            color: Qt.rgba(0, 0, 0, 0.55)
                            opacity: faceMa.containsMouse ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 120 } }
                            Text { anchors.centerIn: parent; text: Tr.t("Edit"); color: "white"; font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.Medium }
                        }
                        MouseArea { id: faceMa; anchors.fill: bigAv; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: st.chooseFace() }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 110
                            text: st.shownName
                            color: Theme.fg; font.family: Theme.font; font.pixelSize: Theme.tTitle1; font.weight: Font.Bold
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 142
                            text: st.userName + " · " + (st.isAdmin ? Tr.t("Admin") : Tr.t("Standard")) + " · " + Tr.t("Local Account")
                            color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tCallout
                        }
                    }

                    SettingsGroup {
                        SettingsRow {
                            title: Tr.t("Name")
                            MacField {
                                id: nameF
                                width: 200; implicitHeight: 24; radius: 7
                                placeholder: st.gecosName !== "" ? st.gecosName : st.userName
                                Component.onCompleted: text = st.fullName
                                onAccepted: { st.setFullName(text); input.focus = false }
                                Connections {
                                    target: nameF.input
                                    function onActiveFocusChanged() { if (!nameF.input.activeFocus && nameF.text.trim() !== st.fullName) st.setFullName(nameF.text) }
                                }
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Picture"); subtitle: Tr.t("Also shown on the Lock Screen")
                            Row {
                                spacing: 8
                                SettingsButton { text: Tr.t("Remove"); visible: st.hasFace; onClicked: st.removeFace() }
                                SettingsButton { text: Tr.t("Choose…"); onClicked: st.chooseFace() }
                            }
                        }
                        SettingsRow {
                            title: Tr.t("Password"); last: true
                            SettingsButton {
                                text: Tr.t("Change Password…")
                                onClicked: Quickshell.execDetached(["kitty", "--class", "lazure-passwd", "--title", Tr.t("Change Password"), "-o", "initial_window_width=60c", "-o", "initial_window_height=10c", "passwd"])
                            }
                        }
                    }

                    SettingsGroup {
                        title: Tr.t("Details")
                        SettingsRow {
                            title: Tr.t("Account Name")
                            Text { text: st.userName; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody }
                        }
                        SettingsRow {
                            title: Tr.t("Home folder"); last: true
                            Text { width: Math.min(implicitWidth, 320); elide: Text.ElideMiddle; text: Quickshell.env("HOME"); color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody }
                        }
                    }
                }

                SettingsPage {
                    anchors.fill: parent
                    opacity: st.page === "about" ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 140 } }

                    Item {
                        width: parent.width; height: 130
                        Image {
                            id: logo
                            readonly property string src: Quickshell.iconPath("nix-snowflake", true)
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 0; width: 72; height: 72
                            visible: src !== ""
                            source: src !== "" ? src : ""
                            sourceSize: Qt.size(144, 144)
                            fillMode: Image.PreserveAspectFit
                        }
                        Text {
                            visible: !logo.visible
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 0
                            text: "\uf313"
                            color: Theme.fg
                            font.family: Theme.iconFont; font.pixelSize: 64; font.letterSpacing: Theme.tracking(64)
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 84
                            text: "NixOS"
                            color: Theme.fg
                            font.family: Theme.font; font.pixelSize: 20; font.weight: Font.Bold
                        }
                    }

                    SettingsGroup {
                        SettingsRow { title: Tr.t("Operating System"); Text { text: st.info.os || "…"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody } }
                        SettingsRow { title: Tr.t("Kernel");            Text { text: st.info.kernel || "…"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody } }
                        SettingsRow { title: Tr.t("Hostname");          Text { text: st.info.host || "…"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody } }
                        SettingsRow { title: Tr.t("Window Manager");    Text { text: st.info.wm || "…"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody } }
                        SettingsRow { title: Tr.t("Processor");         Text { text: st.info.cpu || "…"; color: Theme.fg2; elide: Text.ElideRight; width: Math.min(implicitWidth, 300); font.family: Theme.font; font.pixelSize: Theme.tBody } }
                        SettingsRow { title: Tr.t("Memory");            Text { text: st.info.mem || "…"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody } }
                        SettingsRow { title: Tr.t("Uptime"); last: true; Text { text: st.info.uptime || "…"; color: Theme.fg2; font.family: Theme.font; font.pixelSize: Theme.tBody } }
                    }

                    SettingsGroup {
                        title: Tr.t("Experimental Features")
                        SettingsRow {
                            title: Tr.t("Backups (experimental)")
                            subtitle: Tr.t("Hourly snapshots of your home folder to an external disk, with a browser to restore files")
                            SettingsToggle { checked: Backups.featureOn; onToggled: Backups.setEnabled(!Backups.featureOn) }
                        }
                        SettingsRow {
                            last: true
                            title: Tr.t("Sori Voice Assistant (experimental)")
                            subtitle: Tr.t("Adds the Sori page to Settings. Wake-word and speech recognition are still being tuned and may misunderstand you.")
                            SettingsToggle { checked: st.soriFeature; onToggled: st.setSoriFeature(!st.soriFeature) }
                        }
                    }

                    Item {
                        width: parent.width; height: 34
                        SettingsButton {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Tr.t("System Monitor…")
                            onClicked: st.run("gnome-system-monitor")
                        }
                    }
                }
            }

            FeatherBlur {
                z: 3
                x: content.x; y: content.y
                width: content.width; height: content.height
                target: content
                topHold: 38
                topDepth: 13
            }
        }
    }
}
