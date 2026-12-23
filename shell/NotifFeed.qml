pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: nf
    property var unseen: []
    property double seenAt: 0
    function markSeen() { seenAt = Date.now(); unseen = [] }

    function plain(s) {
        return ("" + (s || "")).replace(/<br\s*\/?>/gi, " ").replace(/<[^>]*>/g, "").replace(/&nbsp;/g, " ").replace(/&lt;/g, "<")
            .replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&#39;|&apos;/g, "'").replace(/&amp;/g, "&").replace(/\s+/g, " ").trim()
    }
    function ago(at) {
        const m = Math.floor((Date.now() - at) / 60000)
        if (m < 1) return Tr.t("now")
        if (m < 60) return m + " " + Tr.t("min")
        return Qt.formatTime(new Date(at), "HH:mm")
    }
}
