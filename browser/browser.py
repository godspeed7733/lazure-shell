#!/usr/bin/env python3
import gi, os, re, sys, json, urllib.parse
from datetime import datetime
gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("WebKit", "6.0")
from gi.repository import Gtk, Gdk, Gio, GLib, GObject, WebKit

LAZDROP_ICON = os.path.expanduser("~/.config/quickshell/lazure/icons/lazdrop.svg")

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

CSS_COMMON = """
window.macbrowser { background: transparent; box-shadow: none; }
.topbar { padding: 10px 12px 6px 12px; border-bottom: 1px solid rgba(127,127,127,0.18); }
.glassbar { }
.pill, .urlbar, .tab, .fav, .seg2 button, .menu-item, .tabclose, .favdot {
  transition: background 150ms ease, box-shadow 150ms ease, color 150ms ease, opacity 150ms ease;
}
.pill, .urlbar, .tab, .fav {
  background: rgba(120,120,122,0.30); color: #ffffff;
  border: 1px solid rgba(255,255,255,0.30);
}
.pill:hover, .tab:hover, .fav:hover { background: rgba(140,140,142,0.40); }
.pill { min-height: 38px; border-radius: 19px; padding: 0 14px; font-size: 14px; font-weight: 600; }
.pill.round { min-width: 38px; padding: 0; }
.pill.seg { padding: 0 4px; background: rgba(120,120,122,0.30); }
.pill.seg button { min-height: 30px; min-width: 30px; padding: 0; border-radius: 15px; background: transparent; border: none; box-shadow: none; }
.urlbar { min-height: 38px; border-radius: 19px; padding: 0 14px; font-size: 14px; font-weight: 500; }
.urlbar:focus-within { background: rgba(160,160,162,0.46); }
.favbar { padding: 0 14px 4px 14px; border-bottom: 1px solid rgba(127,127,127,0.18); }
.fav { border-radius: 14px; padding: 2px 10px; min-height: 26px; font-size: 13px; font-weight: 500; }
.favdot { min-width: 18px; min-height: 18px; border-radius: 9px; color: white; font-size: 10px; font-weight: 800; }
.tabbar { padding: 0 12px 6px 12px; border-bottom: 1px solid rgba(127,127,127,0.18); }
.tab { border-radius: 14px; padding: 0 10px; min-height: 28px; font-size: 12px; }
.tab.active { background: rgba(170,170,172,0.48); }
.tab.drop-hover { box-shadow: inset 0 0 0 2px rgba(255,255,255,0.55); }
.tabclose { opacity: 0; min-width: 18px; min-height: 18px; padding: 0; border-radius: 9px; background: transparent; border: none; box-shadow: none; }
.tabclose:hover { background: rgba(255,255,255,0.18); }
.tab:hover .tabclose, .tab.active .tabclose { opacity: 1; }
.sidebar { min-width: 250px; padding: 10px; }
.sidebar row { border-radius: 10px; padding: 6px 8px; transition: background 150ms ease; }
.seg2 button { border-radius: 9px; padding: 2px 12px; font-size: 12px; background: transparent; border: none; box-shadow: none; }
.menu-item { border-radius: 8px; padding: 4px 10px; background: transparent; border: none; box-shadow: none; }
.traffic { min-width: 12px; min-height: 12px; padding: 0; margin: 0 4px 0 0; border-radius: 6px; border: none; box-shadow: none; }
.traffic:hover { box-shadow: 0 0 0 2px rgba(255,255,255,0.28); }
.traffic.close { background: #ff5f57; }
.traffic.minimize { background: #febc2e; }
.traffic.maximize { background: #28c840; }
window.macbrowser:backdrop .traffic { background: rgba(128,128,128,0.45); box-shadow: none; }
"""
CSS_DARK = """
.topbar, .favbar, .tabbar, .sidebar { background: #1c1c1e; color: #f2f2f7; }
.pill, .urlbar, .tab, .fav { box-shadow: inset 0 1px 0 rgba(255,255,255,0.22), 0 1px 3px rgba(0,0,0,0.35); }
.tab.active, .urlbar:focus-within { box-shadow: inset 0 1px 0 rgba(255,255,255,0.3), 0 2px 8px rgba(0,0,0,0.45); }
.sidebar row:selected, .sidebar row:hover { background: rgba(255,255,255,0.10); }
.seg2 button.on { background: rgba(255,255,255,0.16); }
.menu-item:hover { background: rgba(255,255,255,0.10); }
"""
CSS_LIGHT = """
.topbar, .favbar, .tabbar, .sidebar { background: #f5f5f7; color: #1d1d1f; }
.pill, .urlbar, .tab, .fav { box-shadow: inset 0 1px 0 rgba(255,255,255,0.75), 0 1px 4px rgba(0,0,0,0.12); }
.tab.active, .urlbar:focus-within { box-shadow: inset 0 1px 0 rgba(255,255,255,0.9), 0 2px 8px rgba(0,0,0,0.16); }
.sidebar row:selected, .sidebar row:hover { background: rgba(0,0,0,0.07); }
.seg2 button.on { background: rgba(0,0,0,0.10); }
.menu-item:hover { background: rgba(0,0,0,0.07); }
"""

START_HTML = """<!doctype html><meta charset=utf-8><title>Browser</title>
<style>
:root{color-scheme:light dark;--bg:#f5f5f7;--fg:#1d1d1f;--fg2:#6e6e73;--card:#fff}
@media(prefers-color-scheme:dark){:root{--bg:#1c1c1e;--fg:#f5f5f7;--fg2:#98989d;--card:#2c2c2e}}
body{margin:0;background:var(--bg);color:var(--fg);font:15px system-ui,sans-serif;display:flex;justify-content:center}
main{width:min(760px,92vw);padding:12vh 0 40px}
h2{font-size:20px;margin:0 0 18px;font-weight:700}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(96px,1fr));gap:22px 14px}
a{color:inherit;text-decoration:none;text-align:center;display:block}
.tile{width:64px;height:64px;border-radius:15px;margin:0 auto 8px;display:flex;align-items:center;justify-content:center;
font-size:28px;font-weight:700;color:#fff;box-shadow:0 1px 4px rgba(0,0,0,.25)}
.name{font-size:12px;color:var(--fg2);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.empty{color:var(--fg2)}
</style><main><h2>Favorites</h2><div class=grid>%FAVS%</div></main>"""

def start_page(bookmarks):
    tiles = []
    for i, b in enumerate(bookmarks[:18]):
        h = (hash(host_of(b["url"])) % 360)
        letter = (host_of(b["url"]) or b["title"] or "?")[:1].upper()
        title = (b["title"] or host_of(b["url"])).replace("<", "&lt;")
        tiles.append('<a href="%s"><div class=tile style="background:hsl(%d 55%% 50%%)">%s</div><div class=name>%s</div></a>'
                     % (b["url"].replace('"', "%22"), h, letter, title))
    body = "".join(tiles) if tiles else '<div class=empty>Press Ctrl+D on a page to add it to your favorites.</div>'
    return START_HTML.replace("%FAVS%", body)

class Tab:
    def __init__(self, win, view):
        self.win, self.view = win, view
        self.title = "New Tab"
        self.box = Gtk.Box(spacing=6, hexpand=True)
        self.box.add_css_class("tab")
        self.icon = Gtk.Image.new_from_icon_name("text-html-symbolic")
        self.icon.set_pixel_size(14)
        self.label = Gtk.Label(label=self.title, xalign=0, hexpand=True, ellipsize=3, max_width_chars=22)
        self.close = Gtk.Button(icon_name="window-close-symbolic")
        self.close.add_css_class("flat"); self.close.add_css_class("tabclose")
        self.close.connect("clicked", lambda *_: win.close_tab(self))
        for w in (self.icon, self.label, self.close):
            self.box.append(w)
        g = Gtk.GestureClick()
        g.set_button(0)
        g.connect("released", self.on_click)
        self.box.add_controller(g)

        self.revealer = Gtk.Revealer(transition_type=Gtk.RevealerTransitionType.CROSSFADE,
                                      transition_duration=160, reveal_child=False, hexpand=True)
        self.revealer.set_child(self.box)

        drag = Gtk.DragSource(actions=Gdk.DragAction.MOVE)
        drag.connect("prepare", lambda *_: Gdk.ContentProvider.new_for_value(GObject.Value(GObject.TYPE_PYOBJECT, self)))
        drag.connect("drag-begin", lambda *_: self.box.set_opacity(0.4))
        drag.connect("drag-end", lambda *_a: self.box.set_opacity(1.0))
        self.box.add_controller(drag)
        drop = Gtk.DropTarget.new(GObject.TYPE_PYOBJECT, Gdk.DragAction.MOVE)
        drop.connect("enter", lambda *_a: (self.box.add_css_class("drop-hover"), Gdk.DragAction.MOVE)[1])
        drop.connect("leave", lambda *_: self.box.remove_css_class("drop-hover"))
        def on_drop(_dt, src, _x, _y):
            self.box.remove_css_class("drop-hover")
            if isinstance(src, Tab) and src is not self:
                win.reorder_tab(src, self)
                return True
            return False
        drop.connect("drop", on_drop)
        self.box.add_controller(drop)

    def on_click(self, gesture, n, x, y):
        b = gesture.get_current_button()
        if b == 2:
            self.win.close_tab(self)
        elif b == 1:
            self.win.select_tab(self)

    def set_active(self, on):
        (self.box.add_css_class if on else self.box.remove_css_class)("active")

class Window(Gtk.ApplicationWindow):
    def __init__(self, app, private=False):
        super().__init__(application=app)
        self.private = private
        self.add_css_class("macbrowser")
        self.set_default_size(1280, 820)
        self.tabs = []
        self.current = None
        self.bookmarks = load_json("bookmarks.json", [])
        self.reading = load_json("reading.json", [])

        if private:
            self.session = WebKit.NetworkSession.new_ephemeral()
        else:
            self.session = WebKit.NetworkSession.new(os.path.join(DATA, "data"), CACHE)
            try:
                self.session.get_cookie_manager().set_persistent_storage(os.path.join(DATA, "cookies.sqlite"),
                                                                         WebKit.CookiePersistentStorage.SQLITE)
            except Exception:
                pass
        try:
            self.session.set_itp_enabled(True)
        except Exception:
            pass
        self.session.connect("download-started", self.on_download)

        self.set_decorated(False)
        top = Gtk.Box(spacing=8)
        top.add_css_class("topbar")
        tl = self.build_traffic_lights()
        tl.set_valign(Gtk.Align.CENTER)
        top.append(tl)
        self.sidebar_btn = Gtk.ToggleButton(icon_name="sidebar-show-symbolic", valign=Gtk.Align.CENTER)
        self.sidebar_btn.add_css_class("pill"); self.sidebar_btn.add_css_class("round")
        top.append(self.sidebar_btn)

        nav = Gtk.Box(spacing=0, valign=Gtk.Align.CENTER); nav.add_css_class("pill"); nav.add_css_class("seg")
        self.back_btn = Gtk.Button(icon_name="go-previous-symbolic")
        self.fwd_btn = Gtk.Button(icon_name="go-next-symbolic")
        self.back_btn.connect("clicked", lambda *_: self.view and self.view.go_back())
        self.fwd_btn.connect("clicked", lambda *_: self.view and self.view.go_forward())
        nav.append(self.back_btn); nav.append(self.fwd_btn)
        top.append(nav)

        self.tabs_btn = Gtk.MenuButton(valign=Gtk.Align.CENTER)
        self.tabs_btn.add_css_class("pill")
        tb = Gtk.Box(spacing=6)
        self.tabs_label = Gtk.Label(label="Tabs")
        tb.append(self.tabs_label)
        tb.append(Gtk.Image.new_from_icon_name("pan-down-symbolic"))
        self.tabs_btn.set_child(tb)
        self.tabs_pop = Gtk.Popover()
        self.tabs_list = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        self.tabs_pop.set_child(self.tabs_list)
        self.tabs_btn.set_popover(self.tabs_pop)
        top.append(self.tabs_btn)

        self.entry = Gtk.Entry(placeholder_text="Search or enter website name", hexpand=True, valign=Gtk.Align.CENTER)
        self.entry.add_css_class("urlbar")
        self.entry.set_alignment(0.5)
        self.entry.set_icon_from_icon_name(Gtk.EntryIconPosition.SECONDARY, "view-refresh-symbolic")
        self.entry.connect("activate", self.on_entry_activate)
        self.entry.connect("icon-press", self.on_entry_icon)
        fc = Gtk.EventControllerFocus()
        self.entry_focus = False
        fc.connect("enter", self.on_entry_focus_in)
        fc.connect("leave", self.on_entry_focus_out)
        self.entry.add_controller(fc)
        top.append(self.entry)

        self.star_btn = Gtk.Button(icon_name="non-starred-symbolic", valign=Gtk.Align.CENTER)
        self.star_btn.add_css_class("pill"); self.star_btn.add_css_class("round")
        self.star_btn.connect("clicked", lambda *_: self.toggle_bookmark())
        top.append(self.star_btn)

        self.share_btn = Gtk.MenuButton(icon_name="send-to-symbolic", valign=Gtk.Align.CENTER)
        self.share_btn.add_css_class("pill"); self.share_btn.add_css_class("round")
        self.share_pop = Gtk.Popover()
        self.share_pop.set_child(self.build_share_menu())
        self.share_btn.set_popover(self.share_pop)
        top.append(self.share_btn)

        self.more_btn = Gtk.MenuButton(icon_name="view-more-symbolic", valign=Gtk.Align.CENTER)
        self.more_btn.add_css_class("pill"); self.more_btn.add_css_class("round")
        self.more_pop = Gtk.Popover()
        self.more_pop.set_child(self.build_menu())
        self.more_btn.set_popover(self.more_pop)
        top.append(self.more_btn)

        handle = Gtk.WindowHandle()
        handle.set_child(top)

        self.favbox = Gtk.Box(spacing=2)
        favscroll = Gtk.ScrolledWindow()
        favscroll.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.NEVER)
        favscroll.set_child(self.favbox)
        self.favbar = Gtk.Box()
        self.favbar.add_css_class("favbar")
        grid = Gtk.Image.new_from_icon_name("view-grid-symbolic")
        grid.set_margin_end(10); grid.set_opacity(0.6)
        self.favbar.append(grid)
        favscroll.set_hexpand(True)
        self.favbar.append(favscroll)

        outer = Gtk.Box()
        self.sidebar_rev = Gtk.Revealer(transition_type=Gtk.RevealerTransitionType.SLIDE_RIGHT, reveal_child=False)
        self.sidebar_btn.connect("toggled", lambda b: self.sidebar_rev.set_reveal_child(b.get_active()))
        self.sidebar_rev.set_child(self.build_sidebar())

        right = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, hexpand=True)
        right.append(handle)
        right.append(self.favbar)
        self.tabbar = Gtk.Box(spacing=6)
        self.tabbar.add_css_class("tabbar")
        self.tabs_box = Gtk.Box(spacing=6, homogeneous=True, hexpand=True)
        self.tabbar.append(self.tabs_box)
        tabbar_handle = Gtk.WindowHandle()
        tabbar_handle.set_child(self.tabbar)
        self.tabbar_rev = Gtk.Revealer(transition_type=Gtk.RevealerTransitionType.SLIDE_DOWN,
                                        transition_duration=180, reveal_child=False)
        self.tabbar_rev.set_child(tabbar_handle)
        right.append(self.tabbar_rev)
        self.stack = Gtk.Stack(vexpand=True, hexpand=True,
                                transition_type=Gtk.StackTransitionType.CROSSFADE, transition_duration=120)
        right.append(self.stack)
        outer.append(self.sidebar_rev)
        outer.append(right)
        self.set_child(outer)
        self.refresh_favs()

        sc = Gtk.ShortcutController()
        sc.set_scope(Gtk.ShortcutScope.GLOBAL)
        def add(trig, fn):
            sc.add_shortcut(Gtk.Shortcut.new(Gtk.ShortcutTrigger.parse_string(trig),
                                             Gtk.CallbackAction.new(lambda *_: (fn(), True)[1])))
        add("<Control>t", lambda: self.new_tab(None, focus_entry=True))
        add("<Control>w", lambda: self.current and self.close_tab(self.current))
        add("<Control>l", lambda: (self.entry.grab_focus()))
        add("<Control>r", lambda: self.view and self.view.reload())
        add("F5", lambda: self.view and self.view.reload())
        add("<Control><Shift>r", lambda: self.view and self.view.reload_bypass_cache())
        add("<Alt>Left", lambda: self.view and self.view.go_back())
        add("<Alt>Right", lambda: self.view and self.view.go_forward())
        add("<Control>d", self.toggle_bookmark)
        add("<Control>b", lambda: self.sidebar_btn.set_active(not self.sidebar_btn.get_active()))
        add("<Control>Tab", lambda: self.cycle(1))
        add("<Control>Page_Down", lambda: self.cycle(1))
        add("<Control><Shift>Tab", lambda: self.cycle(-1))
        add("<Control>Page_Up", lambda: self.cycle(-1))
        add("<Control>plus", lambda: self.zoom(0.1))
        add("<Control>equal", lambda: self.zoom(0.1))
        add("<Control>minus", lambda: self.zoom(-0.1))
        add("<Control>0", lambda: self.view and self.view.set_zoom_level(1.0))
        add("<Control><Shift>n", lambda: self.get_application().new_window(private=True))
        add("<Control>n", lambda: self.get_application().new_window())
        add("<Control>q", lambda: (self.on_close(), self.get_application().quit()))
        for i in range(1, 10):
            add("<Control>%d" % i, lambda i=i: self.goto_index(i))
        self.add_controller(sc)
        self.connect("close-request", self.on_close)

    def build_traffic_lights(self):
        box = Gtk.Box(spacing=0)
        def dot(cls, fn):
            b = Gtk.Button()
            b.add_css_class("traffic"); b.add_css_class(cls)
            b.set_size_request(12, 12)
            b.connect("clicked", lambda *_: fn())
            box.append(b)
        dot("close", lambda: self.close())
        dot("minimize", lambda: GLib.spawn_command_line_async("lazure-ipc genie minimize"))
        dot("maximize", lambda: self.unmaximize() if self.is_maximized() else self.maximize())
        return box

    def build_menu(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        def item(label, fn):
            b = Gtk.Button(label=label)
            b.add_css_class("menu-item")
            b.get_child().set_xalign(0)
            def go(*_):
                self.more_pop.popdown()
                fn()
            b.connect("clicked", go)
            box.append(b)
        item("New Tab", lambda: self.new_tab(None, focus_entry=True))
        item("New Private Window", lambda: self.get_application().new_window(private=True))
        item("Add to Favorites / Remove", self.toggle_bookmark)
        item("Add to Reading List", self.add_reading)
        item("Copy Link", self.copy_link)
        item("Zoom In", lambda: self.zoom(0.1))
        item("Zoom Out", lambda: self.zoom(-0.1))
        item("Actual Size", lambda: self.view and self.view.set_zoom_level(1.0))
        item("Quit", lambda: (self.on_close(), self.get_application().quit()))
        return box

    def build_share_menu(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        def item(label, fn, icon_path=None, icon_name="mail-send-symbolic"):
            row = Gtk.Box(spacing=8)
            img = Gtk.Image.new_from_file(icon_path) if (icon_path and os.path.exists(icon_path)) \
                else Gtk.Image.new_from_icon_name(icon_name)
            img.set_pixel_size(16)
            row.append(img)
            row.append(Gtk.Label(label=label, xalign=0))
            b = Gtk.Button(); b.add_css_class("menu-item"); b.set_child(row)
            def go(*_):
                self.share_pop.popdown()
                fn()
            b.connect("clicked", go)
            box.append(b)
        item("LazDrop", self.lazdrop_share, icon_path=LAZDROP_ICON, icon_name="send-to-symbolic")
        item("Copy Link", self.copy_link, icon_name="edit-copy-symbolic")
        item("Add to Reading List", self.add_reading, icon_name="bookmark-new-symbolic")
        return box

    def lazdrop_share(self):
        u = self.cur_uri()
        if not u:
            return
        title = (self.view.get_title() or host_of(u) or "link").strip()
        safe = re.sub(r"[^A-Za-z0-9 _.-]", "", title)[:60].strip() or "link"
        path = os.path.join(CACHE, "%s.txt" % safe)
        try:
            with open(path, "w") as f:
                f.write(u + "\n")
            GLib.spawn_command_line_async("lazure-lazdrop-ctl send %s" % GLib.shell_quote(path))
        except Exception:
            pass

    def refresh_favs(self):
        while (c := self.favbox.get_first_child()) is not None:
            self.favbox.remove(c)
        for bm in self.bookmarks:
            btn = Gtk.Button()
            btn.add_css_class("fav")
            row = Gtk.Box(spacing=6)
            dot = Gtk.Label(label=(host_of(bm["url"]) or "?")[:1].upper())
            dot.add_css_class("favdot")
            hue = sum(ord(ch) for ch in host_of(bm["url"])) % 360
            p = Gtk.CssProvider()
            p.load_from_string(".favdot { background: hsl(%d,55%%,48%%); }" % hue)
            dot.get_style_context().add_provider(p, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
            row.append(dot)
            row.append(Gtk.Label(label=(bm["title"] or host_of(bm["url"]))[:18]))
            btn.set_child(row)
            btn.connect("clicked", lambda _b, u=bm["url"]: self.load(u))
            rc = Gtk.GestureClick(); rc.set_button(3)
            rc.connect("released", lambda *_a, bm=bm: self.remove_bookmark(bm))
            btn.add_controller(rc)
            btn.set_tooltip_text(bm["url"] + "\n(right-click to remove)")
            self.favbox.append(btn)
        self.favbar.set_visible(bool(self.bookmarks))

    def remove_bookmark(self, bm):
        if bm in self.bookmarks:
            self.bookmarks.remove(bm)
            save_json("bookmarks.json", self.bookmarks)
            self.fill_side(); self.refresh_favs(); self.refresh_star()

    def refresh_tabs_ui(self):
        n = len(self.tabs)
        self.tabs_label.set_label("Tabs" if n <= 1 else "%d Tabs" % n)
        self.tabbar_rev.set_reveal_child(n > 1)
        while (c := self.tabs_list.get_first_child()) is not None:
            self.tabs_list.remove(c)
        for t in self.tabs:
            row = Gtk.Box(spacing=8)
            ic = Gtk.Image.new_from_icon_name("text-html-symbolic"); ic.set_pixel_size(14)
            tex = t.view.get_favicon()
            if tex is not None:
                ic.set_from_paintable(tex)
            lab = Gtk.Label(label=t.label.get_label(), xalign=0, hexpand=True, ellipsize=3, max_width_chars=28)
            row.append(ic); row.append(lab)
            b = Gtk.Button(); b.add_css_class("menu-item"); b.set_child(row)
            b.connect("clicked", lambda _b, t=t: (self.tabs_pop.popdown(), self.select_tab(t)))
            self.tabs_list.append(b)
        nb = Gtk.Button(label="New Tab"); nb.add_css_class("menu-item"); nb.get_child().set_xalign(0)
        nb.connect("clicked", lambda *_: (self.tabs_pop.popdown(), self.new_tab(None, focus_entry=True)))
        self.tabs_list.append(nb)

    def build_sidebar(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        box.add_css_class("sidebar")
        seg = Gtk.Box(spacing=2, homogeneous=True); seg.add_css_class("seg2")
        self.seg_bm = Gtk.Button(label="Bookmarks"); self.seg_rl = Gtk.Button(label="Reading List")
        for b in (self.seg_bm, self.seg_rl):
            b.add_css_class("flat"); seg.append(b)
        self.seg_bm.add_css_class("on")
        self.seg_bm.connect("clicked", lambda *_: self.set_side("bm"))
        self.seg_rl.connect("clicked", lambda *_: self.set_side("rl"))
        box.append(seg)
        self.side_mode = "bm"
        self.side_list = Gtk.ListBox()
        self.side_list.set_selection_mode(Gtk.SelectionMode.NONE)
        self.side_list.connect("row-activated", self.on_side_row)
        sw = Gtk.ScrolledWindow(vexpand=True); sw.set_child(self.side_list)
        box.append(sw)
        add_rl = Gtk.Button(label="Add to Reading List"); add_rl.add_css_class("flat")
        add_rl.connect("clicked", lambda *_: self.add_reading())
        box.append(add_rl)
        self.fill_side()
        return box

    def set_side(self, m):
        self.side_mode = m
        for b, k in ((self.seg_bm, "bm"), (self.seg_rl, "rl")):
            (b.add_css_class if k == m else b.remove_css_class)("on")
        self.fill_side()

    def fill_side(self):
        while (r := self.side_list.get_first_child()) is not None:
            self.side_list.remove(r)
        items = self.bookmarks if self.side_mode == "bm" else self.reading
        for it in items:
            row = Gtk.ListBoxRow()
            row.url = it["url"]
            lab = Gtk.Label(label=it["title"] or host_of(it["url"]), xalign=0, ellipsize=3)
            row.set_child(lab)
            self.side_list.append(row)
        if not items:
            row = Gtk.ListBoxRow(activatable=False)
            row.url = None
            row.set_child(Gtk.Label(label="Nothing here yet", xalign=0, opacity=0.6))
            self.side_list.append(row)

    def on_side_row(self, lb, row):
        if getattr(row, "url", None):
            self.load(row.url)

    def cur_uri(self):
        v = self.view
        u = v.get_uri() if v else None
        return u if u and not u.startswith("about:") else None

    def toggle_bookmark(self):
        u = self.cur_uri()
        if not u:
            return
        for b in self.bookmarks:
            if b["url"] == u:
                self.bookmarks.remove(b)
                break
        else:
            self.bookmarks.append({"title": self.view.get_title() or host_of(u), "url": u})
        save_json("bookmarks.json", self.bookmarks)
        self.fill_side(); self.refresh_favs(); self.refresh_star()

    def add_reading(self):
        u = self.cur_uri()
        if u and not any(r["url"] == u for r in self.reading):
            self.reading.append({"title": self.view.get_title() or host_of(u), "url": u})
            save_json("reading.json", self.reading)
            self.fill_side()

    def refresh_star(self):
        u = self.cur_uri()
        on = bool(u) and any(b["url"] == u for b in self.bookmarks)
        self.star_btn.set_icon_name("starred-symbolic" if on else "non-starred-symbolic")

    def copy_link(self):
        u = self.cur_uri()
        if u:
            self.get_clipboard().set(u)

    @property
    def view(self):
        return self.current.view if self.current else None

    def new_tab(self, uri, related=None, focus_entry=False):
        kw = {"network_session": self.session}
        if related is not None:
            kw = {"related_view": related}
        view = WebKit.WebView(**kw)
        s = view.get_settings()
        s.set_enable_developer_extras(True)
        s.set_enable_smooth_scrolling(True)
        tab = Tab(self, view)
        self.tabs.append(tab)
        self.tabs_box.append(tab.revealer)
        GLib.idle_add(lambda: (tab.revealer.set_reveal_child(True), False)[1])
        self.stack.add_child(view)
        view.connect("notify::title", lambda *_: self.on_title(tab))
        view.connect("notify::uri", lambda *_: self.on_uri(tab))
        view.connect("notify::estimated-load-progress", lambda *_: self.on_progress(tab))
        view.connect("notify::favicon", lambda *_: self.on_favicon(tab))
        view.connect("notify::is-loading", lambda *_: self.on_loading(tab))
        view.connect("create", lambda v, nav: self.new_tab(None, related=v).view)
        view.connect("close", lambda *_: self.close_tab(tab))
        view.connect("enter-fullscreen", lambda *_: (self.fullscreen(), True)[1])
        view.connect("leave-fullscreen", lambda *_: (self.unfullscreen(), True)[1])
        self.select_tab(tab)
        self.refresh_tabs_ui()
        if uri:
            self.load(uri)
        elif related is None:
            view.load_html(start_page(self.bookmarks), None)
            if focus_entry:
                self.entry.grab_focus()
        return tab

    def select_tab(self, tab):
        self.current = tab
        for t in self.tabs:
            t.set_active(t is tab)
        self.stack.set_visible_child(tab.view)
        self.refresh_all()

    def close_tab(self, tab):
        if tab not in self.tabs:
            return
        i = self.tabs.index(tab)
        self.tabs.remove(tab)
        self.stack.remove(tab.view)
        if not self.tabs:
            self.close()
            return
        self.refresh_tabs_ui()
        if tab is self.current:
            self.select_tab(self.tabs[min(i, len(self.tabs) - 1)])
        def finish(revealer, _pspec):
            if not revealer.get_child_revealed():
                self.tabs_box.remove(revealer)
        tab.revealer.connect("notify::child-revealed", finish)
        tab.revealer.set_reveal_child(False)

    def reorder_tab(self, src, target):
        if src not in self.tabs or target not in self.tabs or src is target:
            return
        self.tabs.remove(src)
        self.tabs.insert(self.tabs.index(target), src)
        prev = None
        for t in self.tabs:
            self.tabs_box.reorder_child_after(t.revealer, prev)
            prev = t.revealer

    def cycle(self, d):
        if self.tabs and self.current:
            self.select_tab(self.tabs[(self.tabs.index(self.current) + d) % len(self.tabs)])

    def goto_index(self, i):
        if self.tabs:
            self.select_tab(self.tabs[-1] if i == 9 else self.tabs[min(i - 1, len(self.tabs) - 1)])

    def zoom(self, d):
        if self.view:
            self.view.set_zoom_level(max(0.3, min(5.0, self.view.get_zoom_level() + d)))

    def load(self, text):
        u = to_url(text)
        if u and self.view:
            self.view.load_uri(u)

    def on_title(self, tab):
        t = tab.view.get_title() or host_of(tab.view.get_uri() or "") or "New Tab"
        tab.label.set_label("Start Page" if (tab.view.get_uri() or "").startswith("about:") else t)
        self.refresh_tabs_ui()
        if tab is self.current:
            self.set_title(tab.label.get_label())

    def on_uri(self, tab):
        if tab is self.current:
            self.refresh_entry(); self.refresh_nav(); self.refresh_star()

    def on_progress(self, tab):
        if tab is self.current:
            p = tab.view.get_estimated_load_progress()
            self.entry.set_progress_fraction(p if 0 < p < 1 else 0)

    def on_loading(self, tab):
        if tab is self.current:
            self.entry.set_icon_from_icon_name(Gtk.EntryIconPosition.SECONDARY,
                                               "process-stop-symbolic" if tab.view.is_loading() else "view-refresh-symbolic")
            self.refresh_nav()

    def on_favicon(self, tab):
        tex = tab.view.get_favicon()
        if tex is not None:
            tab.icon.set_from_paintable(tex)

    def refresh_all(self):
        self.refresh_entry(); self.refresh_nav(); self.refresh_star(); self.on_progress(self.current); self.on_loading(self.current)
        self.set_title(self.current.label.get_label())

    def refresh_nav(self):
        v = self.view
        self.back_btn.set_sensitive(bool(v) and v.can_go_back())
        self.fwd_btn.set_sensitive(bool(v) and v.can_go_forward())

    def refresh_entry(self):
        if self.entry_focus:
            return
        u = self.view.get_uri() if self.view else ""
        if not u or u.startswith("about:"):
            self.entry.set_text("")
            self.entry.set_icon_from_icon_name(Gtk.EntryIconPosition.PRIMARY, None)
            return
        h = host_of(u)
        self.entry.set_text(h if h else u)
        secure = u.startswith("https://")
        self.entry.set_icon_from_icon_name(Gtk.EntryIconPosition.PRIMARY,
                                           "changes-prevent-symbolic" if secure else "channel-insecure-symbolic")

    def on_entry_focus_out(self, *_):
        self.entry_focus = False
        self.refresh_entry()

    def on_entry_focus_in(self, *_):
        self.entry_focus = True
        u = self.view.get_uri() if self.view else ""
        if u and not u.startswith("about:"):
            self.entry.set_text(u)
        GLib.idle_add(self.entry.select_region, 0, -1)

    def on_entry_activate(self, entry):
        self.load(entry.get_text())
        if self.view:
            self.view.grab_focus()

    def on_entry_icon(self, entry, pos):
        if pos == Gtk.EntryIconPosition.SECONDARY and self.view:
            self.view.stop_loading() if self.view.is_loading() else self.view.reload()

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
        if not self.private:
            uris = [t.view.get_uri() for t in self.tabs if t.view.get_uri() and not t.view.get_uri().startswith("about:")]
            if self.get_application().windows_count() <= 1:
                save_json("session.json", uris)
        return False

class App(Gtk.Application):
    def __init__(self):
        super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.HANDLES_OPEN)
        self.wins = []

    def windows_count(self):
        return len(self.get_windows())

    def new_window(self, private=False, uris=None):
        win = Window(self, private=private)
        win.present()
        if uris:
            for u in uris:
                win.new_tab(u)
        else:
            win.new_tab(None, focus_entry=True)
        return win

    def do_startup(self):
        Gtk.Application.do_startup(self)
        GLib.set_application_name("Browser")
        self._dark = None
        self.css_prov = Gtk.CssProvider()
        Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), self.css_prov, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        self.apply_theme()
        try:
            os.makedirs(STATE, exist_ok=True)
            self._appmon = Gio.File.new_for_path(os.path.join(STATE, "appearance")).monitor_file(Gio.FileMonitorFlags.NONE, None)
            self._appmon.connect("changed", lambda *_: self.apply_theme())
        except Exception:
            pass
        GLib.timeout_add_seconds(60, self._tick_auto)

    def _tick_auto(self):
        self.apply_theme()
        return True

    def apply_theme(self):
        dark = is_dark()
        if dark == self._dark:
            return
        self._dark = dark
        Gtk.Settings.get_default().props.gtk_application_prefer_dark_theme = dark
        self.css_prov.load_from_string(CSS_COMMON + (CSS_DARK if dark else CSS_LIGHT))

    def do_activate(self):
        if self.get_windows():
            self.get_windows()[-1].present()
            return
        restored = load_json("session.json", [])
        self.new_window(uris=restored if restored else None)

    def do_open(self, files, n, hint):
        uris = [f.get_uri() for f in files]
        wins = self.get_windows()
        if wins:
            for u in uris:
                wins[-1].new_tab(u)
            wins[-1].present()
        else:
            self.new_window(uris=uris)

if __name__ == "__main__":
    sys.exit(App().run(sys.argv))
