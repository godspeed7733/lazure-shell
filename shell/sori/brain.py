import datetime, json, os, subprocess, time, urllib.request

import intents
from intents import T, run

API = "https://api.anthropic.com/v1/messages"

class FM:
    def __init__(self, *groups, string=""):
        self.g, self.string = groups, string

    def group(self, i=0):
        return self.string if i == 0 else (self.g[i - 1] if i - 1 < len(self.g) else None)

def _tool(name, desc, props=None, req=None):
    return {"name": name, "description": desc,
            "input_schema": {"type": "object", "properties": props or {}, "required": req or []}}

TOOLS = [
    _tool("open_app", "Open/launch an application installed on the computer by name (English or local name).",
          {"name": {"type": "string"}}, ["name"]),
    _tool("window", "Act on the currently focused window.",
          {"action": {"type": "string", "enum": ["close", "minimize", "fullscreen"]}}, ["action"]),
    _tool("set_volume", "Set output volume in percent (0-100).", {"percent": {"type": "integer"}}, ["percent"]),
    _tool("adjust_volume", "Turn volume up or down a step, or mute/unmute.",
          {"action": {"type": "string", "enum": ["up", "down", "mute", "unmute"]}}, ["action"]),
    _tool("set_brightness", "Set display brightness in percent (1-100).", {"percent": {"type": "integer"}}, ["percent"]),
    _tool("switch", "Turn a system setting on or off.",
          {"setting": {"type": "string", "enum": ["wifi", "bluetooth", "do_not_disturb"]}, "on": {"type": "boolean"}}, ["setting", "on"]),
    _tool("set_appearance", "Switch the desktop between dark and light mode.",
          {"mode": {"type": "string", "enum": ["dark", "light"]}}, ["mode"]),
    _tool("lock_screen", "Lock the screen."),
    _tool("screenshot", "Take a screenshot of the whole screen (saved to the screenshots folder)."),
    _tool("media", "Control the current media player or ask what is playing.",
          {"action": {"type": "string", "enum": ["play", "pause", "next", "previous", "now_playing"]}}, ["action"]),
    _tool("get_info", "Get the battery state or the current weather at the user's location.",
          {"what": {"type": "string", "enum": ["battery", "weather"]}}, ["what"]),
    _tool("set_timer", "Start a countdown timer that notifies the user when done.",
          {"seconds": {"type": "integer"}, "label": {"type": "string"}}, ["seconds"]),
    _tool("web_search", "Open a web search for the query in the browser.", {"query": {"type": "string"}}, ["query"]),
    _tool("open_url", "Open a URL in the default browser.", {"url": {"type": "string"}}, ["url"]),
    _tool("add_note", "Append a short note to the user's Sori notes.", {"text": {"type": "string"}}, ["text"]),
    _tool("read_notes", "Read the most recent Sori notes."),
    _tool("get_clipboard", "Read the current clipboard text."),
    _tool("set_clipboard", "Copy text to the clipboard.", {"text": {"type": "string"}}, ["text"]),
]

def active_window():
    try:
        o = json.loads(subprocess.run(["hyprctl", "-j", "activewindow"], capture_output=True, text=True, timeout=3).stdout or "{}")
        return o.get("class", ""), o.get("title", "")
    except Exception:
        return "", ""

def exec_tool(name, a, lang):
    try:
        if name == "open_app":
            return intents.open_app(FM(a.get("name", "")), lang).text
        if name == "window":
            fn = {"close": intents.close_win, "minimize": intents.minimize, "fullscreen": intents.fullscreen}[a["action"]]
            fn(FM(), lang)
            return "done"
        if name == "set_volume":
            return intents.volume_set(FM(string=f"volume {int(a['percent'])}"), lang).text
        if name == "adjust_volume":
            fn = {"up": intents.volume_up, "down": intents.volume_down, "mute": intents.mute, "unmute": intents.unmute}[a["action"]]
            fn(FM(), lang)
            return "done"
        if name == "set_brightness":
            return intents.bright(FM(str(int(a["percent"]))), lang).text
        if name == "switch":
            fn = {"wifi": intents.wifi, "bluetooth": intents.bt, "do_not_disturb": intents.dnd}[a["setting"]]
            return fn(FM(string="on" if a.get("on") else "off"), lang).text
        if name == "set_appearance":
            intents.set_appearance("dark" if a.get("mode") == "dark" else "light")
            return "done"
        if name == "lock_screen":
            intents.lock(FM(), lang)
            return "locking"
        if name == "screenshot":
            intents.shot(FM(), lang)
            return "done"
        if name == "media":
            if a["action"] == "now_playing":
                return intents.nowplaying(FM(), lang).text
            run("playerctl", a["action"])
            return "done"
        if name == "get_info":
            r = intents.battery(FM(), lang) if a["what"] == "battery" else intents.weather(FM(), lang)
            return r.text if r else "unavailable"
        if name == "set_timer":
            s = max(1, int(a["seconds"]))
            unit, n = ("másodperc", s) if s < 60 or s % 60 else ("perc", s // 60)
            return intents.timer(FM(str(n), unit), lang).text
        if name == "web_search":
            return intents.search(FM(a["query"]), lang).text
        if name == "open_url":
            u = a["url"]
            if not u.startswith(("http://", "https://")):
                u = "https://" + u
            run("xdg-open", u)
            return "opened"
        if name == "add_note":
            return intents.note(FM(a["text"]), lang).text
        if name == "read_notes":
            try:
                with open(os.path.join(intents.HOME, ".local/share/sori/notes.md")) as f:
                    return "".join(f.readlines()[-15:]) or "(no notes)"
            except OSError:
                return "(no notes)"
        if name == "get_clipboard":
            return (subprocess.run(["wl-paste", "-n"], capture_output=True, text=True, timeout=3).stdout or "(empty)")[:4000]
        if name == "set_clipboard":
            if not intents.DRY:
                subprocess.run(["wl-copy"], input=a["text"], text=True, timeout=3)
            return "copied"
    except Exception as e:
        return f"error: {e}"
    return "unknown tool"

LANGN = {"hu": "Hungarian", "en": "English", "de": "German"}

class Brain:
    def __init__(self, cfg, log=print):
        self.cfg = cfg
        self.log = log
        self.msgs = []
        self.t = 0.0
        self.did_action = False

    def key(self):
        return (self.cfg.get("apiKey") or os.environ.get("ANTHROPIC_API_KEY") or "").strip()

    def _call(self, system, msgs):
        body = json.dumps({"model": self.cfg.get("model") or "claude-haiku-5-5", "max_tokens": 400,
                           "system": system, "tools": TOOLS, "messages": msgs}).encode()
        req = urllib.request.Request(API, data=body, headers={
            "x-api-key": self.key(), "anthropic-version": "2023-06-01", "content-type": "application/json"})
        with urllib.request.urlopen(req, timeout=25) as r:
            return json.load(r)

    def ask(self, text, lang):
        if not self.key():
            return None
        if time.time() - self.t > 180:
            self.msgs = []
        self.t = time.time()
        cls, title = active_window()
        now = datetime.datetime.now()
        system = (
            "You are Sori, the voice assistant of the user's Linux laptop (a macOS-like desktop on NixOS/Hyprland). "
            f"The user spoke {LANGN.get(lang, 'Hungarian')}; always answer in that language. "
            "Your reply is spoken aloud: 1-2 short natural sentences, no markdown, no lists, no emoji. "
            "Use the tools to actually do things; you may call several in a row. After acting, confirm briefly. "
            "If a request is ambiguous, pick the most likely meaning instead of asking, unless it is risky. "
            "The speech recognizer can mishear words - interpret generously. "
            f"Now: {now:%Y-%m-%d %A %H:%M}. Focused window: {cls or '-'} — {title[:120] or '-'}."
        )
        msgs = self.msgs[-10:] + [{"role": "user", "content": text}]
        while msgs and msgs[0]["role"] != "user" or (msgs and isinstance(msgs[0]["content"], list)):
            msgs = msgs[1:]
        self.did_action = False
        try:
            for _ in range(6):
                o = self._call(system, msgs)
                content = o.get("content", [])
                msgs.append({"role": "assistant", "content": content})
                uses = [b for b in content if b.get("type") == "tool_use"]
                if not uses:
                    ans = " ".join(b.get("text", "") for b in content if b.get("type") == "text").strip()
                    self.msgs = msgs
                    return ans or T("ok", lang)
                results = []
                for u in uses:
                    r = exec_tool(u["name"], u.get("input") or {}, lang)
                    self.did_action = True
                    self.log("tool", u["name"], json.dumps(u.get("input")), "->", r[:80])
                    results.append({"type": "tool_result", "tool_use_id": u["id"], "content": r})
                msgs.append({"role": "user", "content": results})
            self.msgs = msgs
            return T("ok", lang)
        except urllib.error.HTTPError as e:
            self.log("llm http", e.code, e.read()[:300])
        except Exception as e:
            self.log("llm error", e)
        return None
