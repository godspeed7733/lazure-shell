import datetime, glob, json, os, re, subprocess, unicodedata, urllib.parse, urllib.request

HOME = os.path.expanduser("~")
STATE = os.path.join(HOME, ".local/state/lazure-settings")

class Result:
    def __init__(self, text, lang, speak=None):
        self.text = text
        self.lang = lang
        self.speak = text if speak is None else speak

TX = {
    "yes?":        {"hu": "Igen?", "en": "Yes?", "de": "Ja?"},
    "ok":          {"hu": "Rendben.", "en": "Okay.", "de": "Okay."},
    "error":       {"hu": "Hoppá, ez nem sikerült.", "en": "Sorry, that didn't work.", "de": "Das hat leider nicht geklappt."},
    "unknown":     {"hu": "Ezt még nem tudom.", "en": "I can't do that yet.", "de": "Das kann ich noch nicht."},
    "opening":     {"hu": "Megnyitom: {0}.", "en": "Opening {0}.", "de": "Ich öffne {0}."},
    "noapp":       {"hu": "Nem találom ezt az appot: {0}.", "en": "I couldn't find {0}.", "de": "Ich finde {0} nicht."},
    "volume":      {"hu": "Hangerő: {0}%.", "en": "Volume {0} percent.", "de": "Lautstärke {0} Prozent."},
    "muted":       {"hu": "Lenémítva.", "en": "Muted.", "de": "Stummgeschaltet."},
    "unmuted":     {"hu": "Hang visszakapcsolva.", "en": "Sound is back on.", "de": "Ton ist wieder an."},
    "bright":      {"hu": "Fényerő: {0}%.", "en": "Brightness {0} percent.", "de": "Helligkeit {0} Prozent."},
    "wifi_on":     {"hu": "Wi-Fi bekapcsolva.", "en": "Wi-Fi is on.", "de": "WLAN ist an."},
    "wifi_off":    {"hu": "Wi-Fi kikapcsolva.", "en": "Wi-Fi is off.", "de": "WLAN ist aus."},
    "bt_on":       {"hu": "Bluetooth bekapcsolva.", "en": "Bluetooth is on.", "de": "Bluetooth ist an."},
    "bt_off":      {"hu": "Bluetooth kikapcsolva.", "en": "Bluetooth is off.", "de": "Bluetooth ist aus."},
    "dnd_on":      {"hu": "Ne zavarjanak bekapcsolva.", "en": "Do Not Disturb is on.", "de": "Nicht stören ist an."},
    "dnd_off":     {"hu": "Ne zavarjanak kikapcsolva.", "en": "Do Not Disturb is off.", "de": "Nicht stören ist aus."},
    "dark":        {"hu": "Sötét mód.", "en": "Dark mode.", "de": "Dunkelmodus."},
    "light":       {"hu": "Világos mód.", "en": "Light mode.", "de": "Heller Modus."},
    "time":        {"hu": "{0} óra {1} perc van.", "en": "It's {0}:{1:02d}.", "de": "Es ist {0} Uhr {1}."},
    "date":        {"hu": "Ma {0} van.", "en": "Today is {0}.", "de": "Heute ist {0}."},
    "battery":     {"hu": "Az akkumulátor {0}%-on áll{1}.", "en": "The battery is at {0} percent{1}.", "de": "Der Akku ist bei {0} Prozent{1}."},
    "charging":    {"hu": ", és tölt", "en": " and charging", "de": " und lädt"},
    "timer":       {"hu": "Időzítő: {0}.", "en": "Timer set for {0}.", "de": "Timer auf {0} gestellt."},
    "timer_done":  {"hu": "Lejárt az időzítő", "en": "Your timer is done", "de": "Der Timer ist abgelaufen"},
    "search":      {"hu": "Rákeresek: {0}.", "en": "Searching for {0}.", "de": "Ich suche nach {0}."},
    "locked":      {"hu": "Zárolom a gépet.", "en": "Locking.", "de": "Ich sperre den Bildschirm."},
    "shot":        {"hu": "Képernyőkép kész.", "en": "Screenshot taken.", "de": "Bildschirmfoto erstellt."},
    "closed":      {"hu": "Bezártam.", "en": "Closed.", "de": "Geschlossen."},
    "weather":     {"hu": "{0}: most {1} fok, {2}. Ma {3} és {4} fok között.", "en": "{0}: {1} degrees now, {2}. Today between {3} and {4}.",
                    "de": "{0}: jetzt {1} Grad, {2}. Heute zwischen {3} und {4} Grad."},
    "playing":     {"hu": "Most szól: {0}.", "en": "Now playing: {0}.", "de": "Gerade läuft: {0}."},
    "nothing":     {"hu": "Most nem szól semmi.", "en": "Nothing is playing.", "de": "Gerade läuft nichts."},
    "note":        {"hu": "Felírtam.", "en": "Noted.", "de": "Notiert."},
    "hello":       {"hu": "Szia! Miben segíthetek?", "en": "Hi! How can I help?", "de": "Hallo! Wie kann ich helfen?"},
    "thanks":      {"hu": "Szívesen!", "en": "You're welcome!", "de": "Gern geschehen!"},
    "hidden":      {"hu": "Elrejtettem.", "en": "Hidden.", "de": "Versteckt."},
    "hidother":    {"hu": "A többit elrejtettem.", "en": "Hid the others.", "de": "Die anderen sind versteckt."},
    "unhidden":    {"hu": "Visszahoztam.", "en": "Brought them back.", "de": "Wieder da."},
    "night":       {"hu": "Éjszakai mód átkapcsolva.", "en": "Night Shift toggled.", "de": "Night Shift umgeschaltet."},
    "newnote":     {"hu": "Új jegyzet.", "en": "New note.", "de": "Neue Notiz."},
    "newevent":    {"hu": "Új esemény.", "en": "New event.", "de": "Neuer Termin."},
    "asking":      {"hu": "Megerősítést kérek a képernyőn.", "en": "Please confirm on screen.", "de": "Bitte am Bildschirm bestätigen."},
}
WMO = {
    "hu": {0: "derült", 1: "többnyire derült", 2: "részben felhős", 3: "borult", 45: "köd", 48: "köd", 51: "szitálás", 53: "szitálás", 55: "szitálás",
           61: "eső", 63: "eső", 65: "erős eső", 71: "havazás", 73: "havazás", 75: "erős havazás", 80: "zápor", 81: "zápor", 82: "heves zápor", 95: "zivatar"},
    "en": {0: "clear", 1: "mostly clear", 2: "partly cloudy", 3: "overcast", 45: "fog", 48: "fog", 51: "drizzle", 53: "drizzle", 55: "drizzle",
           61: "rain", 63: "rain", 65: "heavy rain", 71: "snow", 73: "snow", 75: "heavy snow", 80: "showers", 81: "showers", 82: "heavy showers", 95: "thunderstorm"},
    "de": {0: "klar", 1: "überwiegend klar", 2: "teils bewölkt", 3: "bedeckt", 45: "Nebel", 48: "Nebel", 51: "Nieselregen", 53: "Nieselregen", 55: "Nieselregen",
           61: "Regen", 63: "Regen", 65: "starker Regen", 71: "Schnee", 73: "Schnee", 75: "starker Schnee", 80: "Schauer", 81: "Schauer", 82: "starke Schauer", 95: "Gewitter"},
}

def T(key, lang, *a):
    d = TX.get(key, {})
    return (d.get(lang) or d.get("en") or key).format(*a)

DRY = False

def run(*cmd, shell=False):
    if DRY:
        print("RUN", cmd if not shell else cmd[0], flush=True)
        return ""
    try:
        if shell:
            return subprocess.run(cmd[0], shell=True, capture_output=True, text=True, timeout=10).stdout
        return subprocess.run(list(cmd), capture_output=True, text=True, timeout=10).stdout
    except Exception:
        return ""

def norm(s):
    s = s.lower().strip()
    s = re.sub(r"[\"'’„”“.,!?;:()]", " ", s)
    return re.sub(r"\s+", " ", s).strip()

def fold(s):
    return "".join(c for c in unicodedata.normalize("NFD", s.lower()) if unicodedata.category(c) != "Mn")

NUMW = {
    "egy": 1, "kettő": 2, "két": 2, "három": 3, "négy": 4, "öt": 5, "hat": 6, "hét": 7, "nyolc": 8, "kilenc": 9, "tíz": 10,
    "húsz": 20, "harminc": 30, "negyven": 40, "ötven": 50, "hatvan": 60, "hetven": 70, "nyolcvan": 80, "kilencven": 90, "száz": 100,
    "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "fifteen": 15,
    "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90, "hundred": 100,
    "eins": 1, "zwei": 2, "drei": 3, "vier": 4, "fünf": 5, "sechs": 6, "sieben": 7, "acht": 8, "neun": 9, "zehn": 10,
    "zwanzig": 20, "dreißig": 30, "vierzig": 40, "fünfzig": 50, "sechzig": 60, "siebzig": 70, "achtzig": 80, "neunzig": 90, "hundert": 100,
}

def num(s):
    m = re.search(r"(\d+)", s)
    if m:
        return int(m.group(1))
    best = None
    for w, v in NUMW.items():
        if re.search(r"\b" + w, s) and (best is None or len(w) > len(best[0])):
            best = (w, v)
    return best[1] if best else None

RULES = []

def rule(*pats):
    def deco(fn):
        RULES.append(([re.compile(p, re.I | re.U) for p in pats], fn))
        return fn
    return deco

def desktop_entries():
    dirs = [os.path.join(HOME, ".local/share/applications")]
    for d in (os.environ.get("XDG_DATA_DIRS") or "/run/current-system/sw/share:/etc/profiles/per-user/%s/share" % os.environ.get("USER", "")).split(":"):
        dirs.append(os.path.join(d, "applications"))
    dirs.append(os.path.join(HOME, ".nix-profile/share/applications"))
    out, seen = [], set()
    for d in dirs:
        for f in glob.glob(os.path.join(d, "*.desktop")):
            b = os.path.basename(f)
            if b in seen:
                continue
            seen.add(b)
            name, nodisp, typ = "", False, ""
            try:
                with open(f, encoding="utf-8", errors="ignore") as fh:
                    sect = ""
                    for line in fh:
                        line = line.strip()
                        if line.startswith("["):
                            sect = line
                        elif sect == "[Desktop Entry]":
                            if line.startswith("Name=") and not name:
                                name = line[5:]
                            elif line.startswith("NoDisplay=") and line[10:].lower() == "true":
                                nodisp = True
                            elif line.startswith("Type="):
                                typ = line[5:]
            except OSError:
                continue
            if name and not nodisp and typ in ("Application", ""):
                out.append((name, f))
    return out

HU_SUFFIX = re.compile(r"(?:-?(?:ot|et|öt|at|t|ra|re|ba|be|on|en|ön|n))$")

ALIASES = {
    "jegyzet": "Notes", "notiz": "Notes", "naptar": "Calendar", "kalender": "Calendar", "beallitas": "Settings", "einstellung": "Settings",
    "rendszerbeallitas": "Settings", "fajl": "Files", "datei": "Files", "fajlkezelo": "Files", "foto": "Photos", "kep": "Photos", "bilder": "Photos",
    "idojaras": "Weather", "wetter": "Weather", "szamologep": "Calculator", "taschenrechner": "Calculator", "rechner": "Calculator",
    "ora": "Clock", "uhr": "Clock", "emlekezteto": "Reminders", "erinnerung": "Reminders", "terminal": "kitty", "kitty": "kitty",
    "bongeszo": "Firefox", "browser": "Firefox", "zene": "Spotify", "musik": "Spotify", "aruhaz": "Store", "appstore": "Store",
    "tevekenyseg": "Activity Monitor", "aktivitas": "Activity Monitor", "elonezet": "Preview", "vorschau": "Preview",
    "uzenet": "Messages", "nachricht": "Messages",
    "kreta": "Firka Napló", "e-kreta": "Firka Napló", "kretanaplo": "Firka Napló", "firka": "Firka Napló",
    "finder": "Files",
}

PANELS = {
    "spotlight":        ("spotlight", "toggle", "Spotlight"),
    "launchpad":        ("launchpad", "toggle", "Launchpad"),
    "programindito":    ("launchpad", "toggle", "Launchpad"),
    "mission control":  ("mission", "toggle", "Mission Control"),
    "missioncontrol":   ("mission", "toggle", "Mission Control"),
    "ablakattekinto":   ("mission", "toggle", "Mission Control"),
    "vezerlokozpont":   ("controlcenter", "toggle", "Control Center"),
    "control center":   ("controlcenter", "toggle", "Control Center"),
    "controlcenter":    ("controlcenter", "toggle", "Control Center"),
    "kontrollkozpont":  ("controlcenter", "toggle", "Control Center"),
    "ertesitesek":      ("notifcenter", "toggle", "Notification Center"),
    "ertesitesi kozpont": ("notifcenter", "toggle", "Notification Center"),
    "notification center": ("notifcenter", "toggle", "Notification Center"),
    "mitteilungszentrale": ("notifcenter", "toggle", "Notification Center"),
    "emoji":            ("emoji", "toggle", "Emoji"),
    "emojik":           ("emoji", "toggle", "Emoji"),
    "hangulatjel":      ("emoji", "toggle", "Emoji"),
    "stage manager":    ("stage", "toggle", "Stage Manager"),
    "stagemanager":     ("stage", "toggle", "Stage Manager"),
}

def panel_for(q):
    q0 = fold(q).strip()
    for c in (q0, HU_SUFFIX.sub("", q0), q0.replace("-", " "), q0.replace(" ", "")):
        if c in PANELS:
            return PANELS[c]
    return None

def ipc(*a):
    run("lazure-ipc", *a)

@rule(r"^(?:(?:nyisd\s*meg|nyisd|nyizd\s*meg|nyisz\s*meg|nincs\s*meg|nyiss\s*meg|mutasd\s*meg|mutasd|indítsd\s*el|indítsd|"
     r"open|show|launch|start|öffne|zeige?|starte)\s+(?:a |az |the |den |die |das )?)?(.{3,24}?)\s*$")
def open_panel(m, lang):
    p = panel_for(m.group(1))
    if not p:
        return None
    ipc(p[0], p[1])
    return Result(T("opening", lang, p[2]), lang)

def find_app(q):
    q0 = fold(q).strip()
    for stem, name in ALIASES.items():
        if q0.startswith(stem):
            q0 = fold(name)
            break
    cands = {q0, HU_SUFFIX.sub("", q0)}
    best, score = None, 0
    for name, path in desktop_entries():
        n = fold(name)
        for c in cands:
            if not c:
                continue
            s = 0
            if n == c:
                s = 100
            elif n.startswith(c) or c.startswith(n):
                s = 80 - abs(len(n) - len(c))
            elif c in n.split() or any(w.startswith(c) for w in n.split()):
                s = 60
            else:
                common = len(set(c) & set(n)) / max(len(set(c) | set(n)), 1)
                s = int(common * 50) if common > 0.7 else 0
            if s > score:
                best, score = (name, path), s
    return best if score >= 40 else None

@rule(r"^(?:nyisd\s*meg|nyisd|nyizd\s*meg|nyisz\s*meg|nincs\s*meg|indítsd\s*el|indítsd(?!\s*újra)|nyiss\s*meg|open|launch|start|run|öffne|starte|mach)\s+(?:a |az |the |den |die |das )?(?:app(?:ot)? |appot |programot )?(.+?)(?:\s+(?:appot|alkalmazást|programot|app|auf|bitte))?$")
def open_app(m, lang):
    q = m.group(1).strip()
    hit = find_app(q)
    if not hit:
        return Result(T("noapp", lang, q), lang)
    run("gio", "launch", hit[1])
    return Result(T("opening", lang, hit[0]), lang)

_WIN = r"(?:\s+(?:ezt|azt|az|a|aktuális|jelenlegi|this|that|the|current|active|das|dieses|aktuelle|es))*(?:\s+(?:ablakot|ablak|appot|alkalmazást|programot|window|app|fenster|programm))?"
@rule(r"^(?:zárd\s*be|zárj\s*be|zárjad\s*be|csukd\s*be|csukd\s*le|lépj\s*ki|close|quit|schließe?|schliess|mach)" + _WIN + r"(?:\s+(?:be|zu))?$")
def close_win(m, lang):
    run("hyprctl", "dispatch", "killactive")
    return Result(T("closed", lang), lang, "")

@rule(r"^(?:zárd\s*be|zárj\s*be|lépj\s*ki|close|quit|schließe?|beende)\s+(?:a |az |the |das |die |den )?(.+)$")
def close_app(m, lang):
    q = m.group(1).strip()
    q0 = fold(q)
    for stem, name in ALIASES.items():
        if q0.startswith(stem):
            q0 = fold(name)
            break
    cands = [c for c in {q0, HU_SUFFIX.sub("", q0)} if len(c) >= 3]
    try:
        cl = json.loads(subprocess.run(["hyprctl", "-j", "clients"], capture_output=True, text=True, timeout=3).stdout or "[]")
    except Exception:
        cl = []
    hits = [c for c in cl if any(x in fold(c.get("class", "") + " " + c.get("initialClass", "") + " " + c.get("title", "")) for x in cands)]
    if not hits:
        return Result(T("noapp", lang, q), lang)
    for c in hits:
        run("hyprctl", "dispatch", "closewindow", "address:" + c["address"])
    return Result(T("closed", lang), lang, "")

@rule(r"^(?:rejtsd el|rejts el|tüntesd el|bújtasd el|hide|verstecke|ausblenden)"
      + r"(?:\s+(?:a |az |the |den |die |das ))?(?:\s*(?:többit|többi ablakot|others|other windows|die anderen|anderen))?\s*$")
def hide_app(m, lang):
    others = bool(re.search(r"(?:többi|others|other|anderen)", m.string))
    run("lazure-ipc", "genie", "hideOthers" if others else "hideApp")
    return Result(T("hidother" if others else "hidden", lang), lang, "")

@rule(r"^(?:hozd vissza|mutasd (?:újra|megint)|ne rejtsd|vedd elő|unhide|show (?:all|them|again)|wieder (?:anzeigen|einblenden)|einblenden)")
def unhide_app(m, lang):
    run("lazure-ipc", "genie", "restoreAll")
    return Result(T("unhidden", lang), lang, "")

@rule(r"^(?:(?:tedd|rakd|küldd|tegyed)" + _WIN + r"\s+(?:le|kis méretre|a dockba)|kis méretre|minimalizáld|minimize|minimise|minimiere)")
def minimize(m, lang):
    run("lazure-ipc", "genie", "minimize")
    return Result(T("ok", lang), lang, "")

@rule(r"(?:teljes képernyő|teljes méret|maximize|maximalisiere|full ?screen|vollbild)")
def fullscreen(m, lang):
    run("hyprctl", "dispatch", "fullscreen", "1")
    return Result(T("ok", lang), lang, "")

@rule(r"(?:h?anger[őűöüou]t?|volume|lautstärke).*?(\d+|\b(?:" + "|".join(NUMW) + r"))")
def volume_set(m, lang):
    v = max(0, min(100, num(m.string) or 50))
    run("wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0")
    run("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{v / 100:.2f}")
    return Result(T("volume", lang, v), lang)

@rule(r"(?:hangosabb|hangosíts|feljebb a hang|volume up|louder|turn it up|lauter)")
def volume_up(m, lang):
    run("wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", "10%+")
    return Result(T("ok", lang), lang, "")

@rule(r"(?:halkabb|halkíts|lejjebb a hang|volume down|quieter|turn it down|leiser)")
def volume_down(m, lang):
    run("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "10%-")
    return Result(T("ok", lang), lang, "")

@rule(r"^(?:némítsd|némíts|némítás|mute|stummschalten|ton aus)")
def mute(m, lang):
    run("wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "1")
    return Result(T("muted", lang), lang, "")

@rule(r"(?:némítás feloldása|kapcsold vissza a hangot|unmute|ton an)")
def unmute(m, lang):
    run("wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0")
    return Result(T("unmuted", lang), lang)

@rule(r"(?:fényerő|fényerőt|brightness|helligkeit).*?(\d+)")
def bright(m, lang):
    v = max(1, min(100, int(m.group(1))))
    run("brightnessctl", "-q", "set", f"{v}%")
    return Result(T("bright", lang, v), lang)

@rule(r"(?:világosabb|brighter|heller)")
def bright_up(m, lang):
    run("lazure-brightness", "up"); run("lazure-brightness", "up")
    return Result(T("ok", lang), lang, "")

@rule(r"(?:sötétebb képernyő|halványabb|dimmer|darker screen|dunkler)")
def bright_down(m, lang):
    run("lazure-brightness", "down"); run("lazure-brightness", "down")
    return Result(T("ok", lang), lang, "")

def onoff(s):
    if re.search(r"\b(?:ki|kikapcsol\w*|off|aus|ausschalten|deaktiviere\w*|disable)\b", s):
        return False
    if re.search(r"\b(?:be|bekapcsol\w*|on|an|einschalten|aktiviere\w*|enable)\b", s):
        return True
    return None

@rule(r"(?:wi-?fi|wlan|wifit)")
def wifi(m, lang):
    v = onoff(m.string)
    if v is None:
        return None
    run("nmcli", "radio", "wifi", "on" if v else "off")
    return Result(T("wifi_on" if v else "wifi_off", lang), lang)

@rule(r"(?:bluetooth|blútúsz|blutut)")
def bt(m, lang):
    v = onoff(m.string)
    if v is None:
        return None
    run("bluetoothctl", "power", "on" if v else "off")
    return Result(T("bt_on" if v else "bt_off", lang), lang)

@rule(r"(?:ne zavarjanak|ne zavarj|do not disturb|nicht stören|fókusz|focus)")
def dnd(m, lang):
    v = onoff(m.string)
    if v is None:
        v = True
    run("lazure-ipc", "focus", "set", "dnd", "0") if v else run("lazure-ipc", "focus", "off")
    return Result(T("dnd_on" if v else "dnd_off", lang), lang)

@rule(r"(?:sötét mód|dark mode|dunkelmodus|dunkler modus)")
def dark(m, lang):
    set_appearance("dark")
    return Result(T("dark", lang), lang)

@rule(r"(?:világos mód|light mode|heller modus|hellmodus)")
def light(m, lang):
    set_appearance("light")
    return Result(T("light", lang), lang)

def set_appearance(mode):
    f = os.path.join(STATE, "appearance")
    run(f"mkdir -p '{STATE}'; touch '{f}'; grep -q '^mode=' '{f}' && sed -i 's/^mode=.*/mode={mode}/' '{f}' || echo 'mode={mode}' >> '{f}'; lazure-appearance", shell=True)

@rule(r"^(?:zárold|zárd le|lock|sperre?)\b")
def lock(m, lang):
    run("lazure-ipc", "lock", "lock")
    return Result(T("locked", lang), lang, "")

@rule(r"(?:képernyőkép|képernyőfotó|screenshot|bildschirmfoto)")
def shot(m, lang):
    what = "full"
    if re.search(r"(?:kijelöl|kivágás|részlet|region|selection|bereich|auswahl)", m.string):
        what = "region"
    elif re.search(r"(?:ablakr[óo]l|az ablakot|window|fenster)", m.string):
        what = "window"
    run("lazure-ipc", "screenshot", what)
    return Result(T("shot", lang), lang, "")

@rule(r"(?:éjszakai mód|éjjeli mód|night ?shift|nachtmodus)")
def nightshift(m, lang):
    run("lazure-night-toggle")
    return Result(T("night", lang), lang, "")

@rule(r"^(?:új jegyzet|new note|neue notiz)")
def new_note(m, lang):
    run("lazure-ipc", "notes", "newNote")
    return Result(T("newnote", lang), lang, "")

@rule(r"^(?:új esemény|új program|new event|neuer termin)")
def new_event(m, lang):
    run("lazure-ipc", "calendar", "newEvent")
    return Result(T("newevent", lang), lang, "")

@rule(r"^(?:jelentkezz ki|kijelentkezés|log ?out|sign out|abmelden)")
def logout(m, lang):
    run("lazure-ipc", "power", "ask", "logout")
    return Result(T("asking", lang), lang, "")

@rule(r"^(?:indítsd újra a gépet|indítsd újra|újraindítás|restart|reboot|neu ?starten)")
def reboot(m, lang):
    run("lazure-ipc", "power", "ask", "reboot")
    return Result(T("asking", lang), lang, "")

@rule(r"^(?:állítsd le a gépet|állítsd le|kapcsold ki a gépet|leállítás|shut ?down|power off|herunterfahren|ausschalten)")
def poweroff(m, lang):
    run("lazure-ipc", "power", "ask", "poweroff")
    return Result(T("asking", lang), lang, "")

@rule(r"^(?:szünet|állítsd meg|pause|stop|halt|anhalten)\b")
def pause(m, lang):
    run("playerctl", "pause")
    return Result(T("ok", lang), lang, "")

@rule(r"^(?:folytasd|lejátszás|játszd|play|resume|weiter|abspielen)\b")
def play(m, lang):
    run("playerctl", "play")
    return Result(T("ok", lang), lang, "")

@rule(r"(?:következő|kövi|next|skip|nächste)")
def nxt(m, lang):
    run("playerctl", "next")
    return Result(T("ok", lang), lang, "")

@rule(r"(?:előző|previous|vorherige|zurück)")
def prev(m, lang):
    run("playerctl", "previous")
    return Result(T("ok", lang), lang, "")

@rule(r"(?:mi (?:ez a|szól)|milyen (?:zene|szám)|what(?:'s|\s+s| is) (?:this song|playing)|was läuft|welches lied)")
def nowplaying(m, lang):
    t = run("playerctl", "metadata", "--format", "{{artist}} – {{title}}").strip()
    return Result(T("playing", lang, t) if t else T("nothing", lang), lang)

DAYS = {"hu": ["hétfő", "kedd", "szerda", "csütörtök", "péntek", "szombat", "vasárnap"],
        "de": ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"],
        "en": ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]}
MONTHS = {"hu": ["január", "február", "március", "április", "május", "június", "július", "augusztus", "szeptember", "október", "november", "december"],
          "de": ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"],
          "en": ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]}

@rule(r"(?:hány óra|mennyi az idő|what time|wie spät|wie viel uhr)")
def time_now(m, lang):
    n = datetime.datetime.now()
    return Result(T("time", lang, n.hour, n.minute), lang)

@rule(r"(?:hányadika|milyen nap van|mi a dátum|what(?:'s|\s+s| is) the date|what day|welcher tag|welches datum|den wievielten)")
def date_now(m, lang):
    n = datetime.date.today()
    if lang == "hu":
        s = f"{n.year}. {MONTHS['hu'][n.month - 1]} {n.day}., {DAYS['hu'][n.weekday()]}"
    elif lang == "de":
        s = f"{DAYS['de'][n.weekday()]}, der {n.day}. {MONTHS['de'][n.month - 1]}"
    else:
        s = f"{DAYS['en'][n.weekday()]}, {MONTHS['en'][n.month - 1]} {n.day}"
    return Result(T("date", lang, s), lang)

@rule(r"(?:akku|akkumulátor|töltöttség|battery|akkustand)")
def battery(m, lang):
    b = sorted(glob.glob("/sys/class/power_supply/BAT*"))
    if not b:
        return None
    try:
        cap = int(open(b[0] + "/capacity").read().strip())
        st = open(b[0] + "/status").read().strip()
    except OSError:
        return None
    return Result(T("battery", lang, cap, T("charging", lang) if st == "Charging" else ""), lang)

@rule(r"(?:időjárás|milyen idő|hány fok|weather|wetter|wie warm|temperature)")
def weather(m, lang):
    place = {"name": "London", "lat": 51.5074, "lon": -0.1278}
    try:
        with open(os.path.join(HOME, ".local/share/lazure-weather/places.json")) as f:
            o = json.load(f)
            if o.get("places"):
                place = o["places"][0]
    except Exception:
        pass
    url = ("https://api.open-meteo.com/v1/forecast?latitude=%s&longitude=%s&current=temperature_2m,weather_code"
           "&daily=temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=1") % (place["lat"], place["lon"])
    try:
        with urllib.request.urlopen(url, timeout=8) as r:
            o = json.load(r)
        cur = round(o["current"]["temperature_2m"]); code = o["current"]["weather_code"]
        hi = round(o["daily"]["temperature_2m_max"][0]); lo = round(o["daily"]["temperature_2m_min"][0])
        desc = WMO.get(lang, WMO["en"]).get(code, "")
        return Result(T("weather", lang, place.get("name", ""), cur, desc, lo, hi), lang)
    except Exception:
        return Result(T("error", lang), lang)

@rule(r"(?:időzítő|időzítőt|timer|stoppuhr|wecker).*?(\d+|\b(?:" + "|".join(NUMW) + r")\b)\s*(perc|másodperc|óra|minute|second|hour|sekunde|stunde)?",
      r"(?:szólj|ébressz|remind me|erinnere mich).*?(\d+)\s*(perc|másodperc|óra|minute|second|hour|sekunde|stunde)",
      r"(\d+|\b(?:" + "|".join(NUMW) + r")\b)\s*(perc|másodperc|óra|minute|second|hour|sekunde|stunde)\w*\s+(?:\w+\s+)?(?:időzítő|timer)")
def timer(m, lang):
    n = num(m.group(1)) or 5
    unit = (m.group(2) or "perc").lower()
    sec = n * (1 if unit.startswith(("másodperc", "second", "sekunde")) else 3600 if unit.startswith(("óra", "hour", "stunde")) else 60)
    k, v = (2, sec // 3600) if sec % 3600 == 0 else (1, sec // 60) if sec % 60 == 0 else (0, sec)
    label = {"hu": f"{v} {['másodperc', 'perc', 'óra'][k]}",
             "en": f"{v} {['seconds', 'minutes', 'hours'][k]}",
             "de": f"{v} {['Sekunden', 'Minuten', 'Stunden'][k]}"}[lang if lang in ("hu", "en", "de") else "en"]
    msg = T("timer_done", lang)
    run("systemd-run", "--user", f"--on-active={sec}", "--timer-property=AccuracySec=1s", "--unit", f"sori-timer-{os.getpid()}-{sec}-{int(datetime.datetime.now().timestamp())}",
        "sh", "-c", f'notify-send -u critical -a Sori "Sori" "{msg} ({label})"; for i in 1 2 3; do pw-play /run/current-system/sw/share/sounds/freedesktop/stereo/complete.oga 2>/dev/null; sleep 0.4; done')
    return Result(T("timer", lang, label), lang)

@rule(r"^(?:keress rá|keresd meg|keress|google|search(?: for)?|look up|suche(?: nach)?|google)\s+(?:arra |erre |for |nach )?(.+)$")
def search(m, lang):
    q = re.sub(r"^(?:a|az|the|die|der|das)\s+", "", m.group(1).strip())
    run("xdg-open", "https://duckduckgo.com/?q=" + urllib.parse.quote(q))
    return Result(T("search", lang, q), lang)

@rule(r"^(?:jegyezd fel|írd fel|jegyzet|note|take a note|notiere|schreib auf)[:,]?\s+(.+)$")
def note(m, lang):
    p = os.path.join(HOME, ".local/share/sori/notes.md")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    if not DRY:
        with open(p, "a") as f:
            f.write(f"- {datetime.datetime.now():%Y-%m-%d %H:%M} – {m.group(1).strip()}\n")
    return Result(T("note", lang) + " " + m.group(1).strip(), lang, T("note", lang))

@rule(r"^(?:szia|helló|hello|hi|hey|hallo|servus)$")
def hello(m, lang):
    return Result(T("hello", lang), lang)

@rule(r"^(?:köszönöm|köszi|kösz|thanks|thank you|danke)")
def thanks(m, lang):
    return Result(T("thanks", lang), lang)

def handle(cmd, lang, cfg, dry=False, ask=None):
    global DRY
    DRY = dry
    s = norm(cmd)
    complex_ = len(s.split()) > 7 or re.search(r"\b(?:és|meg|aztán|utána|majd|and|then|und|dann|danach|miért|hogyan|why|how|warum|wieso)\b", s)
    if ask and complex_:
        ans = ask(cmd, lang)
        if ans:
            return Result(ans, lang)
        ask = None
    for pats, fn in RULES:
        for p in pats:
            mt = p.search(s)
            if mt:
                r = fn(mt, lang)
                if r is not None:
                    return r
    if ask:
        ans = ask(cmd, lang)
        if ans:
            return Result(ans, lang)
    return Result(T("unknown", lang), lang)
