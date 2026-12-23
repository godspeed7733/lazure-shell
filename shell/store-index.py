#!/usr/bin/env python3
import gzip
import json
import os
import platform
import re
import sys
import time
import urllib.request
import xml.etree.ElementTree as ET

LANG = "{http://www.w3.org/XML/1998/namespace}lang"
HOME = os.path.expanduser("~")
ARCH = {"x86_64": "x86_64", "amd64": "x86_64", "aarch64": "aarch64", "arm64": "aarch64"}.get(platform.machine(), platform.machine())

GROUPS = [
    ("games", {"Game", "ArcadeGame", "ActionGame", "AdventureGame", "BlocksGame", "BoardGame", "CardGame", "EmulationGame",
               "LogicGame", "RolePlaying", "Shooter", "SportsGame", "StrategyGame", "Simulation", "KidsGame"}),
    ("dev", {"Development", "IDE", "Debugger", "GUIDesigner", "Profiling", "RevisionControl", "WebDevelopment",
             "Building"}),
    ("creative", {"Graphics", "2DGraphics", "3DGraphics", "RasterGraphics", "VectorGraphics", "Photography",
                  "Publishing", "Scanning", "OCR", "Viewer", "AudioVideoEditing", "Midi", "Sequencer", "Recorder"}),
    ("media", {"AudioVideo", "Audio", "Video", "Music", "Player", "Mixer", "Tuner", "TV", "DiscBurning", "Radio"}),
    ("chat", {"Chat", "InstantMessaging", "IRCClient", "VideoConference", "Telephony", "TelephonyTools", "Email"}),
    ("internet", {"Network", "WebBrowser", "FileTransfer", "P2P", "RemoteAccess", "News", "Feed", "HamRadio"}),
    ("work", {"Office", "Calendar", "ContactManagement", "Database", "Dictionary", "Chart", "Finance", "FlowChart",
              "PDA", "Presentation", "ProjectManagement", "Spreadsheet", "WordProcessor", "Documentation"}),
    ("learn", {"Education", "Science", "Math", "NumericalAnalysis", "Astronomy", "Biology", "Chemistry", "Geography",
               "Geology", "Physics", "Languages", "Literature", "Art", "ArtificialIntelligence", "DataVisualization",
               "Electronics", "Engineering", "Robotics", "Construction", "Maps", "Spirituality", "History"}),
    ("utils", {"Utility", "System", "TerminalEmulator", "FileManager", "Archiving", "Compression", "TextEditor",
               "Settings", "Monitor", "Security", "PackageManager", "Accessibility", "Calculator", "Clock",
               "TextTools", "FileTools", "Filesystem", "DesktopSettings", "HardwareSettings"}),
]

FEATURED = [
    "org.mozilla.firefox", "org.videolan.VLC", "com.spotify.Client", "com.discordapp.Discord", "org.telegram.desktop",
    "org.signal.Signal", "com.obsproject.Studio", "org.gimp.GIMP", "org.inkscape.Inkscape", "org.blender.Blender",
    "org.kde.krita", "org.libreoffice.LibreOffice", "org.kde.kdenlive", "com.visualstudio.code",
    "com.valvesoftware.Steam", "net.lutris.Lutris", "org.prismlauncher.PrismLauncher", "com.heroicgameslauncher.hgl",
    "org.mozilla.Thunderbird", "org.audacityteam.Audacity", "md.obsidian.Obsidian", "com.bitwarden.desktop",
    "org.qbittorrent.qBittorrent", "com.github.tchx84.Flatseal", "org.zotero.Zotero", "com.brave.Browser",
    "org.chromium.Chromium", "com.google.Chrome", "app.zen_browser.zen", "io.gitlab.librewolf-community",
    "net.ankiweb.Anki", "org.kde.okular", "org.gnome.Evince", "io.github.celluloid_player.Celluloid",
    "fr.handbrake.ghb", "com.usebottles.bottles", "net.davidotek.pupgui2", "org.godotengine.Godot",
    "org.libretro.RetroArch", "org.ppsspp.PPSSPP", "org.DolphinEmu.dolphin-emu", "net.pcsx2.PCSX2",
    "com.slack.Slack", "us.zoom.Zoom", "com.vivaldi.Vivaldi", "com.logseq.Logseq", "im.riot.Riot",
    "org.localsend.localsend_app", "org.onlyoffice.desktopeditors", "org.darktable.Darktable", "org.shotcut.Shotcut",
    "org.freecad.FreeCAD", "org.kicad.KiCad", "com.getpostman.Postman", "org.gnome.Boxes", "com.github.wwmm.easyeffects",
]

POPULAR_URLS = [
    "https://flathub.org/api/v2/collection/popular",
    "https://flathub.org/api/v2/collection/trending",
]
ID_RE = re.compile(r"^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)+$")

def find_appstream():
    cands = [
        os.path.join(HOME, ".local/share/flatpak/appstream/flathub", ARCH, "active"),
        os.path.join("/var/lib/flatpak/appstream/flathub", ARCH, "active"),
    ]
    best, best_m = None, -1
    for d in cands:
        f = os.path.join(d, "appstream.xml.gz")
        if os.path.exists(f):
            m = os.path.getmtime(os.path.realpath(f))
            if m > best_m:
                best, best_m = d, m
    return best

def own(el, tag):
    for c in el.findall(tag):
        if c.get(LANG) is None:
            return c
    return None

def text_of(el):
    return " ".join("".join(el.itertext()).split()) if el is not None else ""

def describe(el):
    d = own(el, "description")
    if d is None:
        return ""
    out = []
    for c in d:
        if c.get(LANG) is not None:
            continue
        if c.tag == "p":
            t = text_of(c)
            if t:
                out.append(t)
        elif c.tag in ("ul", "ol"):
            items = ["• " + text_of(li) for li in c.findall("li") if text_of(li)]
            if items:
                out.append("\n".join(items))
    s = "\n\n".join(out)
    return s[:1100].rsplit(" ", 1)[0] + "…" if len(s) > 1100 else s

def group_of(cats):
    have = set(cats)
    found = [k for k, names in GROUPS if have & names]
    return found or ["utils"]

def pick_icon(el, icon_dir):
    best = ""
    best_w = -1
    for ic in el.findall("icon"):
        if ic.get("type") != "cached" or not ic.text:
            continue
        w = int(ic.get("width") or 0)
        p = os.path.join(icon_dir, "%dx%d" % (w, w), ic.text.strip())
        if w > best_w and os.path.exists(p):
            best, best_w = p, w
    return best

def pick_shots(el, limit=4):
    out = []
    shots = el.find("screenshots")
    if shots is None:
        return out
    for s in shots.findall("screenshot"):
        thumbs = []
        src = ""
        for im in s.findall("image"):
            u = (im.text or "").strip()
            if not u:
                continue
            if im.get("type") == "thumbnail":
                thumbs.append((int(im.get("width") or 0), u))
            else:
                src = u
        thumbs = [t for t in thumbs if t[0] <= 800]
        u = max(thumbs)[1] if thumbs else src
        if u:
            out.append(u)
        if len(out) >= limit:
            break
    return out

def parse(path, icon_dir):
    apps = {}
    with gzip.open(path, "rb") as f:
        for _ev, el in ET.iterparse(f, events=("end",)):
            if el.tag != "component":
                continue
            try:
                if el.get("type") in ("desktop-application", "desktop"):
                    idel = own(el, "id")
                    if idel is None:
                        idel = el.find("id")
                    cid = idel.text.strip()
                    if cid.endswith(".desktop"):
                        cid = cid[:-8]
                    name = text_of(own(el, "name"))
                    if cid and name and cid not in apps:
                        cats = [c.text.strip() for c in el.findall("categories/category") if c.text]
                        dev = text_of(own(el, "developer_name"))
                        if not dev and el.find("developer") is not None:
                            dev = text_of(own(el.find("developer"), "name"))
                        kws = " ".join((k.text or "").strip().lower() for k in el.findall("keywords/keyword") if k.get(LANG) is None)
                        verified = any(v.get("key") == "flathub::verification::verified" and (v.text or "").strip() == "true"
                                       for v in el.findall("custom/value"))
                        home = ""
                        for u in el.findall("url"):
                            if u.get("type") == "homepage" and u.text:
                                home = u.text.strip()
                        rel = el.find("releases/release")
                        apps[cid] = {
                            "id": cid,
                            "n": name,
                            "s": text_of(own(el, "summary")),
                            "c": group_of(cats),
                            "i": pick_icon(el, icon_dir),
                            "d": dev,
                            "l": text_of(el.find("project_license")),
                            "h": home,
                            "k": kws[:120],
                            "v": 1 if verified else 0,
                            "rv": (rel.get("version") if rel is not None else "") or "",
                            "sc": pick_shots(el),
                            "ds": describe(el),
                        }
            except Exception as e:
                print("skip:", e, file=sys.stderr)
            finally:
                el.clear()
    return list(apps.values())

def collect_ids(obj, out):
    if isinstance(obj, dict):
        for k in ("app_id", "flatpakAppId", "id"):
            v = obj.get(k)
            if isinstance(v, str) and ID_RE.match(v) and v not in out:
                out.append(v)
                break
        for v in obj.values():
            if isinstance(v, (list, dict)):
                collect_ids(v, out)
    elif isinstance(obj, list):
        for v in obj:
            collect_ids(v, out)

def fetch_popular():
    for url in POPULAR_URLS:
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "lazure-store-index", "Accept": "application/json"})
            with urllib.request.urlopen(req, timeout=8) as r:
                data = json.loads(r.read().decode("utf-8"))
            ids = []
            collect_ids(data, ids)
            if len(ids) >= 10:
                return ids[:200]
        except Exception as e:
            print("popular:", url, "->", e, file=sys.stderr)
    return []

def main(argv):
    no_net = "--no-net" in argv
    out = os.path.join(HOME, ".cache/lazure-store/catalog.json")
    if "--out" in argv:
        out = argv[argv.index("--out") + 1]
    src = find_appstream()
    if not src:
        print("nincs helyi flathub appstream (flatpak update --appstream)", file=sys.stderr)
        return 2
    apps = parse(os.path.join(src, "appstream.xml.gz"), os.path.join(src, "icons"))
    if not apps:
        print("empty catalogue", file=sys.stderr)
        return 3
    have = {a["id"] for a in apps}
    doc = {
        "built": int(time.time()),
        "arch": ARCH,
        "popular": [] if no_net else [i for i in fetch_popular() if i in have],
        "featured": [i for i in FEATURED if i in have],
        "apps": sorted(apps, key=lambda a: a["n"].lower()),
    }
    os.makedirs(os.path.dirname(out), exist_ok=True)
    tmp = out + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(doc, f, ensure_ascii=False, separators=(",", ":"))
    os.replace(tmp, out)
    print("ok %d" % len(apps))
    return 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
