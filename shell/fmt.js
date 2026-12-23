.pragma library

var _t = function (x) { return x }
var _loc = null
function setI18n(t, loc) { _t = t; _loc = loc }

const MON = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const MON3 = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

function size(b) {
    if (b === undefined || b === null || b < 0) return "--"
    if (b < 1000) return b + " bytes"
    const u = ["KB", "MB", "GB", "TB"]
    let v = b / 1000, i = 0
    while (v >= 1000 && i < u.length - 1) { v /= 1000; i++ }
    return (v < 10 ? v.toFixed(1) : Math.round(v)) + " " + u[i]
}
function pad(n) { return n < 10 ? "0" + n : "" + n }
function time(d) { return pad(d.getHours()) + ":" + pad(d.getMinutes()) }
function date(sec) {
    if (!sec) return "--"
    const d = new Date(sec * 1000), now = new Date()
    const day = 86400000
    const d0 = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
    const n0 = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
    if (d0 === n0) return _t("Today at ") + time(d)
    if (n0 - d0 === day) return _t("Yesterday at ") + time(d)
    const mon = _loc ? _loc.monthName(d.getMonth(), 1) : MON3[d.getMonth()]
    return d.getDate() + " " + mon + " " + d.getFullYear() + _t(" at ") + time(d)
}
function longDate(sec) {
    if (!sec) return ""
    const d = new Date(sec * 1000)
    return d.toLocaleDateString(_loc || Qt.locale("en_US"), "dddd, d MMMM yyyy") + " · " + time(d)
}
function monthTitle(sec) {
    const d = new Date(sec * 1000)
    const m = _loc ? _loc.standaloneMonthName(d.getMonth()) : MON[d.getMonth()]
    return m.charAt(0).toUpperCase() + m.slice(1) + " " + d.getFullYear()
}
function monthKey(sec) { const d = new Date(sec * 1000); return d.getFullYear() * 100 + d.getMonth() }
function year(sec) { return new Date(sec * 1000).getFullYear() }
function duration(s) {
    if (!(s > 0)) return "0:00"
    s = Math.round(s)
    const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), x = s % 60
    return (h > 0 ? h + ":" + pad(m) : m) + ":" + pad(x)
}
function base(p) { const i = p.lastIndexOf("/"); return i >= 0 ? p.slice(i + 1) : p }
function dir(p) { const i = p.lastIndexOf("/"); return i > 0 ? p.slice(0, i) : "/" }
function ext(p) { const b = base(p); const i = b.lastIndexOf("."); return i > 0 ? b.slice(i + 1).toLowerCase() : "" }

const IMG = ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "avif", "tif", "tiff", "heic", "heif", "jxl"]
const VID = ["mp4", "mkv", "webm", "mov", "avi", "m4v", "ogv", "3gp", "wmv"]
function isImage(p) { return IMG.indexOf(ext(p)) >= 0 }
function isVideo(p) { return VID.indexOf(ext(p)) >= 0 }
function isPdf(p) { return ext(p) === "pdf" }
function kind(name, isDir) {
    if (isDir) return _t("Folder")
    const e = ext(name)
    if (e === "") return _t("Document")
    if (e === "pdf") return _t("PDF document")
    if (IMG.indexOf(e) >= 0) return e.toUpperCase() + _t(" image")
    if (VID.indexOf(e) >= 0) return e.toUpperCase() + _t(" video")
    if (["mp3", "flac", "ogg", "opus", "wav", "m4a", "aac"].indexOf(e) >= 0) return e.toUpperCase() + _t(" audio")
    if (["txt", "md", "log"].indexOf(e) >= 0) return _t("Plain text")
    if (["zip", "tar", "gz", "xz", "zst", "7z", "rar"].indexOf(e) >= 0) return _t("Archive")
    return e.toUpperCase() + _t(" file")
}
