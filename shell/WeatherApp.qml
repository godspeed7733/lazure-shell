import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: wx
    property bool shown: false
    property var places: [ { name: "London", lat: 51.5074, lon: -0.1278 } ]
    property int cur: 0
    property var data: ({})
    property string status: ""
    property var results: []
    readonly property string dataPath: Quickshell.env("HOME") + "/.local/share/lazure-weather/places.json"
    readonly property var d: data[cur] !== undefined ? data[cur] : null

    IpcHandler {
        target: "weather"
        Component.onCompleted: LocalIpc.reg(target, this)
        Component.onDestruction: LocalIpc.unreg(target, this)
        function toggle(): void { wx.shown = !wx.shown }
        function open(): void { wx.shown = true }
        function close(): void { wx.shown = false }
    }

    FileView {
        id: dataFile
        path: wx.dataPath
        printErrors: false
        onLoaded: {
            try {
                const o = JSON.parse(dataFile.text())
                if (Array.isArray(o.places) && o.places.length > 0) wx.places = o.places
            } catch (e) {}
            wx.fetchAll()
        }
    }
    property string pendingJson: ""
    Process {
        id: saver
        stdinEnabled: true
        command: ["sh", "-c", 'mkdir -p "$(dirname "$1")"; cat > "$1"', "_", wx.dataPath]
        onStarted: { saver.write(wx.pendingJson); saver.stdinEnabled = false }
        onExited: saver.stdinEnabled = true
    }
    function save() {
        pendingJson = JSON.stringify({ places: places })
        saver.running = true
    }

    property int fetchIdx: 0
    Process {
        id: fetcher
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const o = JSON.parse(text)
                    if (o.current) { const m = Object.assign({}, wx.data); m[wx.fetchIdx] = o; wx.data = m; wx.status = "" }
                    else wx.status = "No data"
                } catch (e) { wx.status = "Offline" }
            }
        }
    }
    function fetchPlace(i) {
        if (fetcher.running || i >= places.length) return
        fetchIdx = i
        const p = places[i]
        const u = "https://api.open-meteo.com/v1/forecast?latitude=" + p.lat + "&longitude=" + p.lon
                + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day"
                + "&hourly=temperature_2m,weather_code&daily=weather_code,temperature_2m_max,temperature_2m_min"
                + "&timezone=auto&forecast_days=7"
        fetcher.command = ["curl", "-s", "--max-time", "12", u]
        fetcher.running = true
    }
    function fetchAll() { fetchPlace(cur) }
    onCurChanged: if (data[cur] === undefined) fetchPlace(cur)
    Timer { interval: 900000; repeat: true; running: wx.shown; onTriggered: wx.fetchPlace(wx.cur) }
    onShownChanged: if (shown) fetchPlace(cur)

    Process {
        id: geo
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const o = JSON.parse(text)
                    wx.results = (o.results || []).map(r => ({ name: r.name + (r.admin1 ? ", " + r.admin1 : "") + (r.country_code ? " (" + r.country_code + ")" : ""),
                                                              lat: r.latitude, lon: r.longitude, short: r.name }))
                } catch (e) { wx.results = [] }
            }
        }
    }
    function search(q) {
        q = q.trim()
        if (q === "") { results = []; return }
        geo.command = ["curl", "-s", "--max-time", "10", "-G", "--data-urlencode", "name=" + q, "-d", "count=6", "-d", "language=en",
                       "https://geocoding-api.open-meteo.com/v1/search"]
        geo.running = true
    }
    function addPlace(r) {
        places = places.concat([{ name: r.short, lat: r.lat, lon: r.lon }])
        cur = places.length - 1
        results = []
        save()
        fetchPlace(cur)
    }
    function removePlace(i) {
        if (places.length <= 1) return
        places = places.filter((p, j) => j !== i)
        data = ({})
        cur = 0
        save()
        fetchPlace(0)
    }

    function icon(code, day) {
        if (code === 0) return day ? "☀️" : "🌙"
        if (code === 1 || code === 2) return day ? "⛅" : "☁️"
        if (code === 3) return "☁️"
        if (code === 45 || code === 48) return "🌫️"
        if (code >= 51 && code <= 57) return "🌦️"
        if (code >= 61 && code <= 67) return "🌧️"
        if (code >= 71 && code <= 77) return "🌨️"
        if (code >= 80 && code <= 82) return "🌦️"
        if (code === 85 || code === 86) return "🌨️"
        if (code >= 95) return "⛈️"
        return "☁️"
    }
    function label(code) {
        if (code === 0) return "Clear"
        if (code === 1) return "Mostly Clear"
        if (code === 2) return "Partly Cloudy"
        if (code === 3) return "Cloudy"
        if (code === 45 || code === 48) return "Fog"
        if (code >= 51 && code <= 57) return "Drizzle"
        if (code >= 61 && code <= 67) return "Rain"
        if (code >= 71 && code <= 77) return "Snow"
        if (code >= 80 && code <= 82) return "Showers"
        if (code === 85 || code === 86) return "Snow Showers"
        if (code >= 95) return "Thunderstorm"
        return "Cloudy"
    }
    function grad(code, day) {
        if (code >= 95) return ["#2b2b45", "#4a4a6a"]
        if (code >= 71 && code <= 77) return day ? ["#7d93ad", "#b9c8d8"] : ["#2a3550", "#4a5a78"]
        if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) return day ? ["#4a5a70", "#7d8fa5"] : ["#1e2838", "#38475c"]
        if (code === 3 || code === 45 || code === 48) return day ? ["#6c7b8f", "#a3afbf"] : ["#232b3a", "#3d485a"]
        return day ? ["#2f7de0", "#8cc6ff"] : ["#0d1633", "#2b3f78"]
    }
    function t(v) { return Math.round(v) + "°" }
    readonly property bool day: d ? d.current.is_day === 1 : true
    readonly property var g: d ? grad(d.current.weather_code, day) : ["#2f7de0", "#8cc6ff"]
    readonly property int hourStart: {
        if (!d) return 0
        const k = d.current.time.slice(0, 13)
        const i = d.hourly.time.findIndex(x => x.slice(0, 13) === k)
        return i < 0 ? 0 : i
    }
    function dayName(s, i) { return i === 0 ? "Today" : Tr.loc.toString(new Date(s + "T12:00:00"), "ddd") }

    AppWin {
        id: win
        open: wx.shown
        title: "Weather"
        implicitWidth: 860
        implicitHeight: 640
        onCloseRequested: wx.shown = false

        Item {
            id: side
            width: 250; height: parent.height
            Rectangle { anchors.fill: parent; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0, 0, 0, 0.03) }
            Rectangle { x: parent.width - 1; width: 1; height: parent.height; color: Theme.stroke }
            TrafficLights { x: 18; y: 16; z: 5; onClose: wx.shown = false }
            MacField {
                id: q
                x: 14; y: 44; width: parent.width - 28
                placeholder: "Search for a city"
                onAccepted: wx.search(text)
            }
            Column {
                x: 14; y: 86; width: parent.width - 28; spacing: 4
                visible: wx.results.length > 0
                Repeater {
                    model: wx.results
                    delegate: Rectangle {
                        required property var modelData
                        width: parent.width; height: 34; radius: 10
                        color: rma.containsMouse ? Theme.hover : "transparent"
                        Text { x: 10; width: parent.width - 20; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight
                            text: "＋ " + modelData.name; color: Theme.accent; font.family: Theme.font; font.pixelSize: Theme.tCallout }
                        MouseArea { id: rma; anchors.fill: parent; hoverEnabled: true; onClicked: { wx.addPlace(modelData); q.text = "" } }
                    }
                }
            }
            ListView {
                x: 8; y: wx.results.length > 0 ? 86 + wx.results.length * 38 + 8 : 88
                width: parent.width - 16; height: parent.height - y - 8
                clip: true; spacing: 6
                model: wx.places
                delegate: Item {
                    id: pr
                    required property int index
                    required property var modelData
                    readonly property var pd: wx.data[index]
                    readonly property bool sel: wx.cur === index
                    width: ListView.view.width; height: 72
                    Rectangle {
                        anchors.fill: parent; radius: 16
                        gradient: Gradient {
                            GradientStop { position: 0; color: pr.pd ? wx.grad(pr.pd.current.weather_code, pr.pd.current.is_day === 1)[0] : "#2f7de0" }
                            GradientStop { position: 1; color: pr.pd ? wx.grad(pr.pd.current.weather_code, pr.pd.current.is_day === 1)[1] : "#8cc6ff" }
                        }
                        border.width: pr.sel ? 2 : 0; border.color: "white"
                    }
                    Text { x: 14; y: 10; text: pr.modelData.name; color: "white"; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Bold }
                    Text { x: 14; y: 44; text: pr.pd ? wx.label(pr.pd.current.weather_code) : "…"; color: Qt.rgba(1, 1, 1, 0.85); font.family: Theme.font; font.pixelSize: Theme.tCallout }
                    Text {
                        anchors.right: parent.right; anchors.rightMargin: 14; y: 8
                        text: pr.pd ? wx.t(pr.pd.current.temperature_2m) : ""; color: "white"; font.family: Theme.font; font.pixelSize: 30; font.letterSpacing: Theme.tracking(30); font.weight: Font.Light
                    }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: m => { if (m.button === Qt.RightButton) wx.removePlace(pr.index); else { wx.cur = pr.index; if (!pr.pd) wx.fetchPlace(pr.index) } }
                    }
                }
            }
        }

        Item {
            id: main
            x: side.width; width: parent.width - side.width; height: parent.height
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: wx.g[0]; Behavior on color { ColorAnimation { duration: Theme.dur(400) } } }
                    GradientStop { position: 1; color: wx.g[1]; Behavior on color { ColorAnimation { duration: Theme.dur(400) } } }
                }
            }
            Text {
                visible: !wx.d
                anchors.centerIn: parent
                text: wx.status !== "" ? wx.status + " – check your connection" : "Loading…"
                color: "white"; font.family: Theme.font; font.pixelSize: Theme.tTitle3
            }
            Flickable {
                visible: wx.d !== null
                anchors.fill: parent
                contentHeight: col.height + 40
                clip: true
                boundsBehavior: Theme.bounce
                Column {
                    id: col
                    x: 28; y: 20; width: parent.width - 56; spacing: 18
                    Column {
                        width: parent.width; spacing: 2
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: wx.places[wx.cur] ? wx.places[wx.cur].name : ""; color: "white"; font.family: Theme.font; font.pixelSize: 30; font.letterSpacing: Theme.tracking(30); font.weight: Font.Medium }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: wx.d ? wx.t(wx.d.current.temperature_2m) : ""; color: "white"; font.family: Theme.font; font.pixelSize: 92; font.letterSpacing: Theme.tracking(92); font.weight: Font.Thin }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: wx.d ? wx.icon(wx.d.current.weather_code, wx.day) + "  " + wx.label(wx.d.current.weather_code) : ""; color: "white"; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.Medium }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: wx.d ? "H:" + wx.t(wx.d.daily.temperature_2m_max[0]) + "  L:" + wx.t(wx.d.daily.temperature_2m_min[0]) : ""; color: Qt.rgba(1, 1, 1, 0.9); font.family: Theme.font; font.pixelSize: Theme.tTitle3 }
                    }
                    Rectangle {
                        width: parent.width; height: 118; radius: 20; color: Qt.rgba(0, 0, 0, 0.22)
                        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                        Text { x: 14; y: 8; text: "HOURLY FORECAST"; color: Qt.rgba(1, 1, 1, 0.7); font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold }
                        ListView {
                            x: 6; y: 28; width: parent.width - 12; height: 86
                            orientation: ListView.Horizontal; clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            model: wx.d ? 24 : 0
                            delegate: Item {
                                required property int index
                                width: 58; height: 86
                                readonly property int hi: wx.hourStart + index
                                readonly property int hr: parseInt(wx.d.hourly.time[hi].slice(11, 13))
                                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 4; text: index === 0 ? "Now" : hr; color: "white"; font.family: Theme.font; font.pixelSize: Theme.tBody }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 26; text: wx.icon(wx.d.hourly.weather_code[hi], hr >= 6 && hr < 20); font.pixelSize: Theme.tTitle1 }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 60; text: wx.t(wx.d.hourly.temperature_2m[hi]); color: "white"; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Medium }
                            }
                        }
                    }
                    Rectangle {
                        width: parent.width; height: 34 + 7 * 40; radius: 20; color: Qt.rgba(0, 0, 0, 0.22)
                        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                        Text { x: 14; y: 8; text: "7-DAY FORECAST"; color: Qt.rgba(1, 1, 1, 0.7); font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold }
                        Repeater {
                            model: wx.d ? 7 : 0
                            delegate: Item {
                                required property int index
                                x: 14; y: 30 + index * 40; width: parent.width - 28; height: 40
                                readonly property real lo: wx.d.daily.temperature_2m_min[index]
                                readonly property real hi: wx.d.daily.temperature_2m_max[index]
                                readonly property real gmin: Math.min.apply(null, wx.d.daily.temperature_2m_min)
                                readonly property real gmax: Math.max.apply(null, wx.d.daily.temperature_2m_max)
                                Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.15) }
                                Text { y: 11; width: 70; text: wx.dayName(wx.d.daily.time[index], index); color: "white"; font.family: Theme.font; font.pixelSize: Theme.tTitle3; font.weight: Font.Medium }
                                Text { x: 80; y: 8; text: wx.icon(wx.d.daily.weather_code[index], true); font.pixelSize: 20 }
                                Text { x: 130; y: 11; width: 40; text: wx.t(lo); color: Qt.rgba(1, 1, 1, 0.7); font.family: Theme.font; font.pixelSize: Theme.tTitle3; horizontalAlignment: Text.AlignRight }
                                Rectangle {
                                    x: 182; y: 18; width: parent.width - 182 - 54; height: 5; radius: 2.5; color: Qt.rgba(1, 1, 1, 0.25)
                                    Rectangle {
                                        x: parent.width * (lo - gmin) / Math.max(1, gmax - gmin)
                                        width: Math.max(8, parent.width * (hi - lo) / Math.max(1, gmax - gmin))
                                        height: parent.height; radius: 2.5; color: Theme.yellow
                                    }
                                }
                                Text { anchors.right: parent.right; y: 11; text: wx.t(hi); color: "white"; font.family: Theme.font; font.pixelSize: Theme.tTitle3 }
                            }
                        }
                    }
                    Row {
                        width: parent.width; spacing: 12
                        Repeater {
                            model: wx.d ? [ { t: "FEELS LIKE", v: wx.t(wx.d.current.apparent_temperature) },
                                            { t: "HUMIDITY", v: Math.round(wx.d.current.relative_humidity_2m) + "%" },
                                            { t: "WIND", v: Math.round(wx.d.current.wind_speed_10m) + " km/h" } ] : []
                            delegate: Rectangle {
                                required property var modelData
                                width: (col.width - 24) / 3; height: 92; radius: 20; color: Qt.rgba(0, 0, 0, 0.22)
                                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                                Text { x: 14; y: 10; text: modelData.t; color: Qt.rgba(1, 1, 1, 0.7); font.family: Theme.font; font.pixelSize: Theme.tSubhead; font.weight: Font.DemiBold }
                                Text { x: 14; y: 36; text: modelData.v; color: "white"; font.family: Theme.font; font.pixelSize: 28; font.letterSpacing: Theme.tracking(28); font.weight: Font.Light }
                            }
                        }
                    }
                    Text { text: "Right-click a place to remove it · Data: Open-Meteo"; color: Qt.rgba(1, 1, 1, 0.6); font.family: Theme.font; font.pixelSize: Theme.tSubhead }
                }
            }
        }
    }
}
