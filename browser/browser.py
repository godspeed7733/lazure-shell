#!/usr/bin/env python3
import gi, os, re, shutil, sys, json, threading, urllib.parse, zlib
from datetime import datetime
gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("WebKit", "6.0")
from gi.repository import Gtk, Gdk, Gio, GLib, GObject, WebKit
from glass import Canvas, Glass, Icon

HERE = os.path.dirname(os.path.abspath(__file__))
APP_ID = "dev.lazure.Browser"
HOME = os.path.expanduser("~")
DATA = os.path.join(GLib.get_user_data_dir(), "lazure-browser")
CACHE = os.path.join(GLib.get_user_cache_dir(), "lazure-browser")
STATE = os.path.join(HOME, ".local/state/lazure-settings")
SEARCH = "https://duckduckgo.com/?q="
os.makedirs(DATA, exist_ok=True)
os.makedirs(CACHE, exist_ok=True)

def load_json(name, default):
    try:
        with open(os.path.join(DATA, name)) as f:
            return json.load(f)
    except Exception:
        return default

def save_json(name, obj):
    try:
        with open(os.path.join(DATA, name), "w") as f:
            json.dump(obj, f)
    except Exception:
        pass

def is_dark():
    try:
        with open(os.path.join(STATE, "appearance")) as f:
            t = f.read()
        m = re.search(r"mode\s*[=:]\s*\"?(\w+)", t)
        mode = m.group(1) if m else "dark"
    except Exception:
        mode = "dark"
    if mode == "light":
        return False
    if mode == "auto":
        h = datetime.now().hour
        return h >= 19 or h < 7
    return True

def to_url(text):
    t = text.strip()
    if not t:
        return ""
    if re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*://", t) or t.startswith(("about:", "file:", "data:")):
        return t
    if " " not in t and ("." in t or t.startswith("localhost")) :
        return "https://" + t
    return SEARCH + urllib.parse.quote(t)

def host_of(uri):
    try:
        h = urllib.parse.urlparse(uri).hostname or ""
        return h[4:] if h.startswith("www.") else h
    except Exception:
        return ""

CSS = """
window.mb { background: none; box-shadow: none; color: @fg@; font-size: 13px; }
.mb button, .mb entry, .mb entry > text, .mb list, .mb row, .mb scrolledwindow, .mb scrolledwindow > viewport, .mbpop button { all: unset; }
.mb button, .mbpop button { transition: background 160ms ease, opacity 160ms ease, transform 160ms cubic-bezier(.2,.9,.3,1.3); }
.bar { padding: 10px 14px; }
.lights { margin: 0 8px 0 4px; }
.mb .lights button { min-width: 13px; min-height: 13px; border-radius: 99px; margin-right: 8px; color: transparent; }
.mb .lights button.close { background: #ff5f57; box-shadow: inset 0 0 0 .5px #e0443e; }
.mb .lights button.min { background: #febc2e; box-shadow: inset 0 0 0 .5px #dea123; }
.mb .lights button.max { background: #28c840; box-shadow: inset 0 0 0 .5px #1aab29; }
.mb .lights:hover button { color: rgba(0,0,0,.6); }
.mb.off .lights:not(:hover) button { background: rgba(140,140,145,.5); box-shadow: none; }
.mb .tool, .mb .tool > button { min-width: 36px; min-height: 36px; border-radius: 99px; }
.mb .tool:hover, .mb .tool > button:hover { background: @hover@; }
.mb .tool:active, .mb .tool > button:active { background: @press@; }
.mb .tool:disabled { opacity: .35; background: none; }
.mb .tool:checked { background: @press@; }
.mb entry { min-height: 36px; font-size: 14px; font-weight: 500; caret-color: #0a84ff; }
.mb entry > text > placeholder { color: @fg@; opacity: .6; }
.mb entry > text > selection { background: rgba(10,132,255,.45); }
.address { padding: 0 2px 0 12px; }
.mb progressbar, .mb progressbar > trough, .mb progressbar > trough > progress { all: unset; min-height: 2px; }
.mb progressbar { margin: 0 16px; }
.mb progressbar > trough > progress { background: #0a84ff; border-radius: 2px; }
.favbar { padding: 0 16px 8px 16px; }
.mb .fav { border-radius: 9px; padding: 4px 10px; font-weight: 500; }
.mb .fav:hover { background: @hover@; }
.tabbar { padding: 0 14px 10px 14px; }
.tabs { padding: 3px; }
.tab { border-radius: 99px; min-height: 28px; padding: 0 8px; opacity: .75; }
.tab:hover { background: @hover@; opacity: 1; }
.tab.active { background: none; opacity: 1; font-weight: 600; }
.tab.drop { box-shadow: inset 0 0 0 2px rgba(10,132,255,.7); }
.mb .tabclose { min-width: 18px; min-height: 18px; border-radius: 9px; opacity: 0; }
.tab:hover .tabclose { opacity: 1; }
.mb .tabclose:hover { background: @press@; }
.side { padding: 10px; }
.seg { padding: 3px; border-radius: 10px; background: @hover@; }
.mb .seg button { border-radius: 8px; padding: 4px 10px; font-size: 12px; font-weight: 600; }
.mb .seg button.on { background: @press@; }
.mb row { border-radius: 10px; padding: 8px 10px; }
.mb row:hover { background: @hover@; }
.h1 { font-size: 22px; font-weight: 700; }
.onpaper { color: white; text-shadow: 0 1px 4px rgba(0,0,0,.55); }
.mb .tile { font-size: 26px; font-weight: 700; }
.mb .tile:hover { background: @hover@; border-radius: 20px; }
.tilename { font-size: 12px; font-weight: 500; }
.dim { opacity: .7; }
.mbpop, .mbpop > arrow { background: none; border: none; box-shadow: none; }
.mbpop > contents { background: @pop@; color: @fg@; border: 1px solid @edge@; border-radius: 14px; padding: 6px; box-shadow: 0 6px 22px rgba(0,0,0,.28); }
.mbpop button { border-radius: 8px; padding: 6px 10px; font-size: 13px; min-width: 190px; }
.mbpop button:hover { background: #0a84ff; color: white; }
.mbpop separator { background: @hover@; min-height: 1px; margin: 5px 8px; }
"""
DARK = {"fg": "#f5f5f7", "hover": "rgba(255,255,255,.12)", "press": "rgba(255,255,255,.22)", "pop": "rgba(40,40,43,.94)", "edge": "rgba(255,255,255,.16)"}
LIGHT = {"fg": "#1d1d1f", "hover": "rgba(0,0,0,.07)", "press": "rgba(0,0,0,.13)", "pop": "rgba(250,250,252,.95)", "edge": "rgba(0,0,0,.10)"}

def is_plain():
    try:
        with open(os.path.join(STATE, "appearance")) as f: return "reduce_transparency=on" in f.read()
    except OSError: return False

def button(icon, fn, tip=None, cls="tool", **kw):
    b = Gtk.Button(valign=Gtk.Align.CENTER, focus_on_click=False)
    b.icon = Icon(icon, **kw)
    b.set_child(b.icon)
    b.add_css_class(cls)
    if tip: b.set_tooltip_text(tip)
    b.connect("clicked", lambda *_: fn())
    return b

def text(s, cls=None, **kw):
    l = Gtk.Label(label=s, **kw)
    for c in (cls or "").split(): l.add_css_class(c)
    return l

def clear(box):
    while (c := box.get_first_child()) is not None: box.remove(c)

def name_of(it): return it["title"] or host_of(it["url"]) or it["url"]

class Address(Glass):
    __gtype_name__ = "MbAddress"

    def do_measure(self, orientation, for_size):
        m = Gtk.Box.do_measure(self, orientation, for_size)
        return (180, 560, -1, -1) if orientation == Gtk.Orientation.HORIZONTAL else m

class Tab:
    def __init__(self, win, uri=None, title=None):
        self.win, self.view, self.uri = win, None, uri
        self.box = Gtk.Box(spacing=6, hexpand=True)
        self.box.add_css_class("tab")
        self.box.connect("map", lambda *_: win.canvas.kick())
        self.icon = Gtk.Image(pixel_size=14, visible=False)
        self.label = Gtk.Label(hexpand=True, ellipsize=3, width_chars=4, max_width_chars=24)
        self.set_title(title)
        self.box.append(button("close", lambda: win.close_tab(self), cls="tabclose", size=10))
        mid = Gtk.Box(spacing=6, halign=Gtk.Align.CENTER, hexpand=True)
        mid.append(self.icon); mid.append(self.label)
        self.box.append(mid)
        pad = Gtk.Box(); pad.set_size_request(18, -1)
        self.box.append(pad)
        g = Gtk.GestureClick(button=0)
        g.connect("pressed", lambda g, *_: g.get_current_button() == 1 and win.select_tab(self))
        g.connect("released", lambda g, *_: g.get_current_button() == 2 and win.close_tab(self))
        self.box.add_controller(g)
        self.revealer = Gtk.Revealer(transition_type=Gtk.RevealerTransitionType.CROSSFADE, transition_duration=140, reveal_child=False,
                                     hexpand=True, child=self.box)
        drag = Gtk.DragSource(actions=Gdk.DragAction.MOVE)
        drag.connect("prepare", lambda *_: Gdk.ContentProvider.new_for_value(GObject.Value(GObject.TYPE_PYOBJECT, self)))
        drag.connect("drag-begin", lambda *_: self.box.set_opacity(0.4))
        drag.connect("drag-end", lambda *_: self.box.set_opacity(1.0))
        self.box.add_controller(drag)
        drop = Gtk.DropTarget.new(GObject.TYPE_PYOBJECT, Gdk.DragAction.MOVE)
        drop.connect("enter", lambda *_: (self.box.add_css_class("drop"), Gdk.DragAction.MOVE)[1])
        drop.connect("leave", lambda *_: self.box.remove_css_class("drop"))
        def on_drop(_t, src, _x, _y):
            self.box.remove_css_class("drop")
            if not isinstance(src, Tab) or src is self or src.win is not win: return False
            win.reorder_tab(src, self)
            return True
        drop.connect("drop", on_drop)
        self.box.add_controller(drop)

    def set_title(self, t):
        self.title = t or host_of(self.uri or "") or urllib.parse.unquote((self.uri or "").rsplit("/", 1)[-1]) or "Start Page"
        self.label.set_label(self.title)

class StartPage(Gtk.ScrolledWindow):
    __gtype_name__ = "MbStart"

    def __init__(self, win):
        super().__init__(hscrollbar_policy=Gtk.PolicyType.NEVER)
        self.win = win
        self.col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16, halign=Gtk.Align.CENTER, margin_top=56, margin_bottom=40)
        self.col.set_size_request(640, -1)
        self.set_child(self.col)
        self.get_vadjustment().connect("value-changed", lambda *_: win.canvas.queue_draw())
        self.fill()

    def fill(self):
        clear(self.col)
        w = self.win
        if w.private:
            self.col.append(text("Private Browsing", "h1 onpaper", xalign=0))
            self.col.append(text("History, cookies and tabs of this window are forgotten when you close it.", "onpaper", xalign=0, wrap=True))
        self.col.append(text("Favourites", "h1 onpaper", xalign=0))
        if w.bookmarks:
            grid = Gtk.FlowBox(selection_mode=Gtk.SelectionMode.NONE, min_children_per_line=6, max_children_per_line=6, homogeneous=True, row_spacing=16)
            for bm in w.bookmarks[:18]: grid.append(self.tile(bm))
            self.col.append(grid)
        else:
            self.col.append(text("Press the star on a page to keep it here.", "onpaper", xalign=0))
        if w.reading:
            self.col.append(text("Reading List", "h1 onpaper", xalign=0, margin_top=14))
            card = Glass(18, orientation=Gtk.Orientation.VERTICAL); card.within = self
            lst = Gtk.ListBox(selection_mode=Gtk.SelectionMode.NONE, margin_top=6, margin_bottom=6, margin_start=6, margin_end=6)
            for it in w.reading[-6:][::-1]: lst.append(w.link_row(it))
            lst.connect("row-activated", w.on_link_row)
            card.append(lst); self.col.append(card)

    def tile(self, bm):
        g = Glass(20, halign=Gtk.Align.CENTER); g.within = self
        b = Gtk.Button(); b.add_css_class("tile"); b.set_size_request(68, 68)
        b.set_child(text((host_of(bm["url"]) or name_of(bm))[:1].upper()))
        self.win.favicon(bm["url"], lambda tex: b.set_child(Gtk.Image(paintable=tex, pixel_size=32)))
        b.connect("clicked", lambda *_: self.win.load(bm["url"]))
        g.append(b)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        box.append(g); box.append(text(name_of(bm), "tilename onpaper", ellipsize=3, max_width_chars=12))
        return box

class Window(Gtk.ApplicationWindow):
    def __init__(self, app, private=False):
        super().__init__(application=app, decorated=False)
        self.private, self.tabs, self.current, self.spare = private, [], None, None
        self.add_css_class("mb")
        self.set_default_size(1280, 820)
        self.bookmarks, self.reading = load_json("bookmarks.json", []), load_json("reading.json", [])
        self.session = app.session(private)
        self.session.connect("download-started", self.on_download)

        self.canvas = Canvas()
        self.canvas.set_look(is_dark(), is_plain())
        left = Gtk.Box(spacing=10)
        left.append(self.build_lights())
        side = Glass(18)
        self.sidebar_btn = Gtk.ToggleButton(child=Icon("sidebar"), tooltip_text="Sidebar"); self.sidebar_btn.add_css_class("tool")
        side.append(self.sidebar_btn); left.append(side)
        nav = Glass(18)
        self.back_btn = button("back", lambda: self.view and self.view.go_back(), "Back")
        self.fwd_btn = button("forward", lambda: self.view and self.view.go_forward(), "Forward")
        nav.append(self.back_btn); nav.append(self.fwd_btn); left.append(nav)

        self.address = Address(18, orientation=Gtk.Orientation.VERTICAL, margin_start=10, margin_end=10)
        line = Gtk.Box(spacing=6, vexpand=True); line.add_css_class("address")
        self.lock = Icon("search", size=13)
        self.entry = Gtk.Entry(placeholder_text="Search or enter website name", hexpand=True, width_chars=8)
        self.entry.set_alignment(0.5)
        self.reload_btn = button("reload", self.reload_or_stop, size=14)
        for w in (self.lock, self.entry, self.reload_btn): line.append(w)
        self.progress = Gtk.ProgressBar(opacity=0, valign=Gtk.Align.END, can_target=False)
        over = Gtk.Overlay(child=line, vexpand=True); over.add_overlay(self.progress)
        self.address.append(over)
        self.entry.connect("activate", self.on_entry_activate)
        self.entry_focus = False
        fc = Gtk.EventControllerFocus()
        fc.connect("enter", self.on_entry_focus_in); fc.connect("leave", self.on_entry_focus_out)
        self.entry.add_controller(fc)
        esc = Gtk.EventControllerKey()
        esc.connect("key-pressed", lambda _c, k, *_: k == Gdk.KEY_Escape and (self.leave_entry(), True)[1])
        self.entry.add_controller(esc)

        right = Gtk.Box(spacing=10)
        acts = Glass(18)
        self.star_btn = button("star", self.toggle_bookmark, "Add to Favourites")
        acts.append(self.star_btn)
        acts.append(self.menu_button("share", "Share", self.share_menu))
        acts.append(button("plus", lambda: self.new_tab(focus_entry=True), "New Tab"))
        more = Glass(18)
        more.append(self.menu_button("tabs", "Tabs", self.tabs_menu))
        more.append(self.menu_button("more", "Menu", self.main_menu, weight=2.2))
        right.append(acts); right.append(more)

        row = Gtk.CenterBox(start_widget=left, center_widget=self.address, end_widget=right, shrink_center_last=False)
        row.add_css_class("bar")
        self.favbox = Gtk.Box(spacing=2, halign=Gtk.Align.CENTER)
        self.favbar = Gtk.ScrolledWindow(vscrollbar_policy=Gtk.PolicyType.NEVER, hscrollbar_policy=Gtk.PolicyType.EXTERNAL, child=self.favbox)
        self.favbar.add_css_class("favbar")
        self.tabs_box = Gtk.Box(homogeneous=True, hexpand=True)
        track = Glass(17); track.add_css_class("tabs"); track.append(self.tabs_box)
        tabbar = Gtk.Box(); tabbar.add_css_class("tabbar"); tabbar.append(track); track.set_hexpand(True)
        self.tabbar_rev = Gtk.Revealer(transition_type=Gtk.RevealerTransitionType.SLIDE_DOWN, transition_duration=180, child=tabbar)
        top = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        for w in (row, self.favbar, self.tabbar_rev): top.append(w)
        self.canvas.bar = Gtk.WindowHandle(child=top)
        self.canvas.append(self.canvas.bar)

        body = Gtk.Box(vexpand=True)
        self.side_rev = Gtk.Revealer(transition_type=Gtk.RevealerTransitionType.SLIDE_RIGHT, transition_duration=200, reveal_child=False,
                                     hexpand=False)
        self.sidebar_btn.connect("toggled", self.on_sidebar)
        self.side_list = None
        self.stack = Gtk.Stack(vexpand=True, hexpand=True)
        body.append(self.side_rev); body.append(self.stack)
        self.canvas.append(body)
        self.start = StartPage(self)
        self.stack.add_child(self.start)
        self.set_child(self.canvas)
        self.refresh_favs()
        app.wallpaper(self.canvas.set_paper)
        self.connect("notify::is-active", lambda *_: (self.remove_css_class if self.is_active() else self.add_css_class)("off"))

        sc = Gtk.ShortcutController(scope=Gtk.ShortcutScope.GLOBAL)
        def add(trig, fn):
            sc.add_shortcut(Gtk.Shortcut.new(Gtk.ShortcutTrigger.parse_string(trig), Gtk.CallbackAction.new(lambda *_: (fn(), True)[1])))
        add("<Control>t", lambda: self.new_tab(focus_entry=True))
        add("<Control>w", lambda: self.current and self.close_tab(self.current))
        add("<Control>l", self.entry.grab_focus)
        for t in ("<Control>r", "F5"): add(t, lambda: self.view and self.view.reload())
        add("<Control><Shift>r", lambda: self.view and self.view.reload_bypass_cache())
        add("<Alt>Left", lambda: self.view and self.view.go_back())
        add("<Alt>Right", lambda: self.view and self.view.go_forward())
        add("<Control>d", self.toggle_bookmark)
        add("<Control>b", lambda: self.sidebar_btn.set_active(not self.sidebar_btn.get_active()))
        for t in ("<Control>Tab", "<Control>Page_Down"): add(t, lambda: self.cycle(1))
        for t in ("<Control><Shift>Tab", "<Control><Shift>ISO_Left_Tab", "<Control>Page_Up"): add(t, lambda: self.cycle(-1))
        for t in ("<Control>plus", "<Control>equal"): add(t, lambda: self.zoom(0.1))
        add("<Control>minus", lambda: self.zoom(-0.1))
        add("<Control>0", lambda: self.view and self.view.set_zoom_level(1.0))
        add("<Control><Shift>n", lambda: app.new_window(private=True))
        add("<Control>n", lambda: app.new_window())
        add("<Control>q", self.quit)
        for i in range(1, 10): add("<Control>%d" % i, lambda i=i: self.goto_index(i))
        self.add_controller(sc)
        self.connect("close-request", self.on_close)

    def build_lights(self):
        box = Gtk.Box(valign=Gtk.Align.CENTER); box.add_css_class("lights")
        run = GLib.spawn_command_line_async
        for cls, ic, fn in (("close", "close", self.close), ("min", "minus", lambda: run("lazure-ipc genie minimize")), ("max", "plus", lambda: run("lazure-zoom"))):
            b = button(ic, fn, cls=cls, size=9, weight=2)
            b.set_overflow(Gtk.Overflow.HIDDEN)
            b.set_focusable(False)
            box.append(b)
        return box

    def menu_button(self, icon, tip, fill, **kw):
        b = Gtk.MenuButton(child=Icon(icon, **kw), tooltip_text=tip, valign=Gtk.Align.CENTER)
        b.add_css_class("tool")
        def make(_b):
            box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
            pop = Gtk.Popover(child=box, has_arrow=False); pop.add_css_class("mbpop")
            def item(label, fn, icon=None, image=None):
                r = Gtk.Box(spacing=10)
                r.append(Gtk.Image(paintable=image, pixel_size=16) if image else Icon(icon, size=15) if icon else Gtk.Box(width_request=15))
                r.append(text(label, xalign=0, ellipsize=3, max_width_chars=34))
                q = Gtk.Button(child=r)
                q.connect("clicked", lambda *_: (pop.popdown(), fn()))
                box.append(q)
            fill(item, lambda: box.append(Gtk.Separator()))
            GLib.timeout_add(60, lambda: (box.get_last_child().unset_state_flags(Gtk.StateFlags.PRELIGHT), False)[1])
            b.set_popover(pop)
        b.set_create_popup_func(make)
        return b

    def main_menu(self, item, sep):
        app = self.get_application()
        item("New Tab", lambda: self.new_tab(focus_entry=True), "plus")
        item("New Window", app.new_window)
        item("New Private Window", lambda: app.new_window(private=True))
        sep()
        item("Add to Reading List", self.add_reading)
        item("Copy Link", self.copy_link, "link")
        sep()
        item("Zoom In", lambda: self.zoom(0.1))
        item("Zoom Out", lambda: self.zoom(-0.1))
        item("Actual Size", lambda: self.view and self.view.set_zoom_level(1.0))
        sep()
        item("Block Ads and Trackers", app.toggle_blocking, "check" if app.blocking else None)
        item("Quit", self.quit)

    def share_menu(self, item, sep):
        item("LazDrop", self.lazdrop_share, "share")
        item("Copy Link", self.copy_link, "link")
        item("Add to Reading List", self.add_reading, "plus")

    def tabs_menu(self, item, sep):
        for t in self.tabs:
            item(t.title, lambda t=t: self.select_tab(t), "check" if t is self.current else "globe", t.view.get_favicon() if t.view and t is not self.current else None)
        sep()
        item("New Tab", lambda: self.new_tab(focus_entry=True), "plus")

    def quit(self):
        self.on_close()
        self.get_application().quit()

    def lazdrop_share(self):
        u = self.cur_uri()
        if not u: return
        safe = re.sub(r"[^A-Za-z0-9 _.-]", "", self.current.title or host_of(u))[:60].strip(" -") or "link"
        path = os.path.join(CACHE, "%s.txt" % safe)
        try:
            with open(path, "w") as f: f.write(u + "\n")
            GLib.spawn_command_line_async("lazure-lazdrop-ctl send %s" % GLib.shell_quote(path))
        except Exception:
            pass

    def favicon(self, uri, done):
        db = self.session.get_website_data_manager().get_favicon_database()
        if db is None: return
        def got(d, res):
            try: tex = d.get_favicon_finish(res)
            except GLib.Error: return
            if tex is not None: done(tex)
        db.get_favicon(uri, None, got)

    def refresh_favs(self):
        clear(self.favbox)
        for bm in self.bookmarks:
            r = Gtk.Box(spacing=6)
            img = Gtk.Image(pixel_size=14, visible=False)
            self.favicon(bm["url"], lambda tex, img=img: (img.set_from_paintable(tex), img.set_visible(True)))
            r.append(img); r.append(text(name_of(bm), ellipsize=3, max_width_chars=18))
            b = Gtk.Button(child=r, tooltip_text=bm["url"] + "\n(right-click to remove)"); b.add_css_class("fav")
            b.connect("clicked", lambda _b, u=bm["url"]: self.load(u))
            rc = Gtk.GestureClick(button=3)
            rc.connect("released", lambda *_a, bm=bm: self.set_bookmarks([x for x in self.bookmarks if x is not bm]))
            b.add_controller(rc)
            self.favbox.append(b)
        self.show_favbar()

    def show_favbar(self): self.favbar.set_visible(bool(self.bookmarks) and bool(self.current and self.current.uri))

    def set_bookmarks(self, items):
        self.bookmarks = items
        save_json("bookmarks.json", items)
        self.refresh_favs(); self.start.fill(); self.fill_side(); self.refresh_star()

    def toggle_bookmark(self):
        u = self.cur_uri()
        if not u: return
        rest = [b for b in self.bookmarks if b["url"] != u]
        self.set_bookmarks(rest if len(rest) < len(self.bookmarks) else rest + [{"title": self.current.title, "url": u}])

    def add_reading(self):
        u = self.cur_uri()
        if u and not any(r["url"] == u for r in self.reading):
            self.reading.append({"title": self.current.title, "url": u})
            save_json("reading.json", self.reading)
            self.start.fill(); self.fill_side()

    def refresh_star(self):
        u = self.cur_uri()
        self.star_btn.icon.set_name("star", bool(u) and any(b["url"] == u for b in self.bookmarks))
        self.star_btn.set_sensitive(bool(u))

    def copy_link(self):
        if self.cur_uri(): self.get_clipboard().set(self.cur_uri())

    def link_row(self, it):
        row = Gtk.ListBoxRow(activatable=bool(it.get("url"))); row.url = it.get("url")
        r = Gtk.Box(spacing=10)
        r.append(text(name_of(it), xalign=0, ellipsize=3, hexpand=True))
        if it.get("url"): r.append(text(host_of(it["url"]), "dim", ellipsize=3, max_width_chars=16))
        row.set_child(r)
        return row

    def on_link_row(self, _l, row):
        if row.url: self.load(row.url)

    def on_sidebar(self, b):
        if self.side_list is None:
            self.side_mode = "bookmarks"
            pane = Glass(18, orientation=Gtk.Orientation.VERTICAL, spacing=10, margin_start=10, margin_end=10, margin_bottom=12)
            pane.add_css_class("side"); pane.set_size_request(250, -1)
            seg = Gtk.Box(homogeneous=True); seg.add_css_class("seg")
            self.seg = {}
            for key, label in (("bookmarks", "Bookmarks"), ("reading", "Reading List")):
                q = self.seg[key] = Gtk.Button(child=text(label), hexpand=True)
                q.connect("clicked", lambda _b, k=key: (setattr(self, "side_mode", k), self.fill_side()))
                seg.append(q)
            self.side_list = Gtk.ListBox(selection_mode=Gtk.SelectionMode.NONE)
            self.side_list.connect("row-activated", self.on_link_row)
            pane.append(seg); pane.append(Gtk.ScrolledWindow(vexpand=True, hscrollbar_policy=Gtk.PolicyType.NEVER, child=self.side_list))
            self.side_rev.set_child(pane)
            self.fill_side()
        self.side_rev.set_reveal_child(b.get_active())

    def fill_side(self):
        if self.side_list is None: return
        for k, q in self.seg.items(): (q.add_css_class if k == self.side_mode else q.remove_css_class)("on")
        clear(self.side_list)
        for it in getattr(self, self.side_mode) or [{"title": "Nothing here yet", "url": ""}]:
            self.side_list.append(self.link_row(it))

    @property
    def view(self): return self.current.view if self.current else None

    def cur_uri(self): return self.current.uri if self.current else None

    def make_view(self, related=None):
        app = self.get_application()
        if related is None and self.spare is not None:
            v, self.spare = self.spare, None
            return v
        kw = {"related_view": related} if related is not None else {"network_session": self.session, "user_content_manager": app.content}
        v = WebKit.WebView(**kw)
        s = v.get_settings()
        s.set_enable_developer_extras(True)
        s.set_enable_smooth_scrolling(True)
        s.set_enable_page_cache(True)
        s.set_enable_back_forward_navigation_gestures(True)
        v.set_background_color(self.page_bg())
        return v

    def page_bg(self):
        c = Gdk.RGBA(); c.parse("#1c1c1e" if self.canvas.dark else "#ffffff")
        return c

    def warm_up(self):
        if self.spare is None and self.view is None and self.get_mapped():
            v = self.make_view()
            v.load_uri("about:blank")
            self.spare = v
        return False

    def attach(self, tab, view):
        tab.view = view
        self.stack.add_child(view)
        view.connect("notify::title", lambda *_: self.on_title(tab))
        view.connect("notify::uri", lambda *_: self.on_uri(tab))
        view.connect("notify::estimated-load-progress", lambda *_: self.on_progress(tab))
        view.connect("notify::favicon", lambda *_: self.on_favicon(tab))
        view.connect("notify::is-loading", lambda *_: self.on_loading(tab))
        view.connect("create", lambda v, _nav: self.new_tab(related=v).view)
        view.connect("close", lambda *_: self.close_tab(tab))
        view.connect("enter-fullscreen", lambda *_: (self.canvas.bar.set_visible(False), self.fullscreen(), False)[2])
        view.connect("leave-fullscreen", lambda *_: (self.canvas.bar.set_visible(True), self.unfullscreen(), False)[2])

    def new_tab(self, uri=None, title=None, related=None, focus_entry=False, select=True):
        tab = Tab(self, uri, title)
        self.tabs.append(tab)
        self.tabs_box.append(tab.revealer)
        GLib.idle_add(lambda: (tab.revealer.set_reveal_child(True), False)[1])
        if related is not None: self.attach(tab, self.make_view(related))
        self.tabbar_rev.set_reveal_child(len(self.tabs) > 1)
        if select: self.select_tab(tab)
        if focus_entry: self.entry.grab_focus()
        return tab

    def select_tab(self, tab):
        self.current = tab
        if tab.view is None and tab.uri:
            u = tab.uri
            self.attach(tab, self.make_view())
            tab.view.load_uri(u)
        for t in self.tabs: (t.box.add_css_class if t is tab else t.box.remove_css_class)("active")
        self.stack.set_visible_child(tab.view or self.start)
        self.canvas.set_page(tab.view)
        self.canvas.set_active(tab.box)
        self.refresh_all()
        self.leave_entry()
        if tab.view is None: GLib.timeout_add(500, self.warm_up)

    def close_tab(self, tab):
        if tab not in self.tabs: return
        i = self.tabs.index(tab)
        self.tabs.remove(tab)
        if not self.tabs:
            self.tabs.append(tab)
            self.close()
            return
        if tab is self.current: self.select_tab(self.tabs[min(i, len(self.tabs) - 1)])
        if tab.view is not None:
            self.stack.remove(tab.view)
            tab.view.terminate_web_process()
        self.tabbar_rev.set_reveal_child(len(self.tabs) > 1)
        tab.revealer.connect("notify::child-revealed", lambda r, _p: r.get_child_revealed() or r.get_parent() and self.tabs_box.remove(r))
        tab.revealer.set_reveal_child(False)

    def reorder_tab(self, src, target):
        a, b = self.tabs.index(src), self.tabs.index(target)
        self.tabs.insert(b, self.tabs.pop(a))
        prev = None
        for t in self.tabs:
            self.tabs_box.reorder_child_after(t.revealer, prev)
            prev = t.revealer
        self.canvas.kick()

    def cycle(self, d): self.select_tab(self.tabs[(self.tabs.index(self.current) + d) % len(self.tabs)])
    def goto_index(self, i): self.select_tab(self.tabs[-1] if i == 9 else self.tabs[min(i, len(self.tabs)) - 1])

    def zoom(self, d):
        if self.view: self.view.set_zoom_level(max(0.3, min(5.0, self.view.get_zoom_level() + d)))

    def load(self, what):
        u, t = to_url(what), self.current
        if not u: return
        if t.view is not None: t.view.load_uri(u); return
        t.uri = u
        t.set_title(None)
        self.select_tab(t)

    def reload_or_stop(self):
        if self.view: self.view.stop_loading() if self.view.is_loading() else self.view.reload()

    def on_title(self, tab):
        tab.set_title(tab.view.get_title())
        if tab is self.current: self.set_title(tab.title)

    def on_uri(self, tab):
        u = tab.view.get_uri()
        if u and not u.startswith("about:"): tab.uri = u
        if tab is self.current: self.refresh_entry(); self.refresh_nav(); self.refresh_star()

    def on_progress(self, tab):
        if tab is not self.current: return
        p = tab.view.get_estimated_load_progress() if tab.view else 0
        self.progress.set_fraction(p)
        self.progress.set_opacity(1 if 0 < p < 1 else 0)

    def on_loading(self, tab):
        if tab is not self.current: return
        self.reload_btn.icon.set_name("close" if tab.view and tab.view.is_loading() else "reload")
        self.refresh_nav()

    def on_favicon(self, tab):
        tex = tab.view.get_favicon()
        tab.icon.set_visible(tex is not None)
        if tex is not None: tab.icon.set_from_paintable(tex)

    def refresh_all(self):
        self.refresh_entry(); self.refresh_star(); self.show_favbar(); self.on_progress(self.current); self.on_loading(self.current)
        self.set_title(self.current.title)

    def refresh_nav(self):
        v = self.view
        self.back_btn.set_sensitive(bool(v) and v.can_go_back())
        self.fwd_btn.set_sensitive(bool(v) and v.can_go_forward())
        self.reload_btn.set_visible(bool(v))

    def refresh_entry(self):
        if self.entry_focus: return
        u = self.cur_uri() or ""
        self.entry.set_text(host_of(u) or u)
        self.lock.set_name("search" if not u else "lock" if u.startswith("https://") else "globe" if u.startswith("file:") else "warn")

    def on_entry_focus_in(self, *_):
        self.entry_focus = True
        self.entry.set_alignment(0)
        self.entry.set_text(self.cur_uri() or "")
        GLib.idle_add(lambda: (self.entry.select_region(0, -1), False)[1])

    def on_entry_focus_out(self, *_):
        self.entry_focus = False
        self.entry.set_alignment(0.5)
        self.refresh_entry()

    def leave_entry(self): self.view.grab_focus() if self.view else self.set_focus(None)

    def on_entry_activate(self, entry):
        self.load(entry.get_text())
        if self.view: self.view.grab_focus()

    def on_download(self, session, download):
        def dest(dl, suggested):
            d = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_DOWNLOAD) or os.path.join(HOME, "Downloads")
            os.makedirs(d, exist_ok=True)
            name = suggested or "download"
            base, ext = os.path.splitext(name)
            path, n = os.path.join(d, name), 1
            while os.path.exists(path):
                path = os.path.join(d, "%s (%d)%s" % (base, n, ext)); n += 1
            dl.set_destination(path)
            return True
        download.connect("decide-destination", dest)
        download.connect("finished", lambda dl: GLib.spawn_command_line_async(
            "notify-send -i folder-download Downloads %s" % GLib.shell_quote(os.path.basename(dl.get_destination() or "Download finished"))))

    def on_close(self, *_):
        if not self.private and len([w for w in self.get_application().get_windows() if not w.private]) <= 1:
            save_json("session.json", [{"url": t.uri, "title": t.title} for t in self.tabs if t.uri])
        return False

class App(Gtk.Application):
    def __init__(self):
        super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.HANDLES_OPEN)
        self.set_inactivity_timeout(600000)

    def session(self, private):
        if private: s = WebKit.NetworkSession.new_ephemeral()
        elif self._session is not None: return self._session
        else:
            s = self._session = WebKit.NetworkSession.new(os.path.join(DATA, "data"), CACHE)
            s.get_cookie_manager().set_persistent_storage(os.path.join(DATA, "cookies.sqlite"), WebKit.CookiePersistentStorage.SQLITE)
            s.get_website_data_manager().set_favicons_enabled(True)
        s.set_itp_enabled(True)
        return s

    def new_window(self, private=False, tabs=None):
        win = Window(self, private=private)
        for t in tabs or []:
            t = t if isinstance(t, dict) else {"url": t, "title": None}
            win.new_tab(t["url"], t.get("title"), select=False)
        if win.tabs: win.select_tab(win.tabs[-1])
        else: win.new_tab(focus_entry=True)
        win.present()
        if win.view: win.view.grab_focus()
        return win

    def do_startup(self):
        Gtk.Application.do_startup(self)
        GLib.set_application_name("Browser")
        self._look = self._session = self._filter = None
        self._paper, self._paper_wait = None, []
        self.blocking = load_json("settings.json", {}).get("block", True)
        self.content = WebKit.UserContentManager()
        self.css = Gtk.CssProvider()
        Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), self.css, Gtk.STYLE_PROVIDER_PRIORITY_USER)
        self.apply_theme()
        st = Gtk.Settings.get_default()
        if st.props.gtk_xft_dpi <= 0: st.props.gtk_xft_dpi = 96 * 1024
        self._mon = Gio.File.new_for_path(os.path.join(STATE, "appearance")).monitor_file(Gio.FileMonitorFlags.NONE, None)
        self._mon.connect("changed", lambda *_: self.apply_theme())
        GLib.timeout_add_seconds(60, lambda: (self.apply_theme(), True)[1])
        if self.blocking: self.load_filter()

    def apply_theme(self):
        look = dark, plain = is_dark(), is_plain()
        if look == self._look: return
        self._look = look
        Gtk.Settings.get_default().props.gtk_application_prefer_dark_theme = dark
        self.css.load_from_string(re.sub(r"@(\w+)@", lambda m: (DARK if dark else LIGHT)[m[1]], CSS))
        for w in self.get_windows(): w.canvas.set_look(dark, plain)

    def load_filter(self):
        with open(os.path.join(HERE, "trackers.txt")) as f: raw = f.read()
        name = "block-%08x" % zlib.crc32(raw.encode())
        store = self._store = WebKit.UserContentFilterStore.new(os.path.join(CACHE, "filters"))
        def ready(fn, res):
            self._filter = fn(res)
            if self.blocking: self.content.add_filter(self._filter)
        def loaded(st, res):
            try: ready(st.load_finish, res)
            except GLib.Error:
                hosts = " ".join(l for l in raw.split("\n") if not l.startswith("#")).split()
                rules = [{"trigger": {"url-filter": r"^https?://([^/]+\.)?%s[:/]" % h.replace(".", r"\."), "load-type": ["third-party"]}, "action": {"type": "block"}} for h in hosts]
                st.save(name, GLib.Bytes.new(json.dumps(rules).encode()), None, lambda st, r: ready(st.save_finish, r))
        store.load(name, None, loaded)

    def toggle_blocking(self):
        self.blocking = not self.blocking
        save_json("settings.json", {"block": self.blocking})
        if not self.blocking: self.content.remove_all_filters()
        elif self._filter is None: self.load_filter()
        else: self.content.add_filter(self._filter)
        for w in self.get_windows(): w.view and w.view.reload()

    def wallpaper(self, done):
        if self._paper is not None: done(self._paper); return
        self._paper_wait.append(done)
        if len(self._paper_wait) > 1: return
        def work():
            tex = None
            try:
                src = os.path.join(STATE, "current-wallpaper")
                st = os.stat(src)
                small = os.path.join(CACHE, "wallpaper-%d-%d.jpg" % (st.st_mtime, st.st_size))
                if not os.path.exists(small):
                    from gi.repository import GdkPixbuf
                    for f in os.listdir(CACHE):
                        if f.startswith("wallpaper-"): os.unlink(os.path.join(CACHE, f))
                    GdkPixbuf.Pixbuf.new_from_file_at_scale(src, 1600, 1600, True).savev(small, "jpeg", ["quality"], ["92"])
                tex = Gdk.Texture.new_from_filename(small)
            except Exception:
                pass
            GLib.idle_add(finish, tex)
        def finish(tex):
            self._paper = tex
            for fn in self._paper_wait: fn(tex)
            self._paper_wait = []
            return False
        threading.Thread(target=work, daemon=True).start()

    def leave_if_old(self):
        new = shutil.which("lazure-browser")
        if new and HERE.startswith("/nix/store/") and not self.get_windows() and not HERE.startswith(os.path.dirname(os.path.dirname(os.path.realpath(new))) + "/"):
            os._exit(0)

    def do_activate(self):
        self.leave_if_old()
        if self.get_windows(): self.get_windows()[0].present()
        else: self.new_window(tabs=load_json("session.json", []))

    def do_open(self, files, n, hint):
        self.leave_if_old()
        uris = [f.get_uri() for f in files]
        wins = [w for w in self.get_windows() if not w.private]
        if not wins: self.new_window(tabs=uris); return
        for u in uris: wins[0].new_tab(u)
        wins[0].present()

def main(): return App().run(sys.argv)

if __name__ == "__main__":
    sys.exit(main())
