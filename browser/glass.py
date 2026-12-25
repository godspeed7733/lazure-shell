import gi
for _n, _v in (("Gtk", "4.0"), ("Gdk", "4.0"), ("Gsk", "4.0"), ("Graphene", "1.0")):
    gi.require_version(_n, _v)
from gi.repository import Gtk, Gdk, Gsk, Graphene, GLib

def rgba(r, g, b, a=1.0):
    c = Gdk.RGBA()
    c.red, c.green, c.blue, c.alpha = r, g, b, a
    return c

def rect(x, y, w, h): return Graphene.Rect().init(x, y, w, h)
def point(x, y): return Graphene.Point().init(x, y)

def rounded(x, y, w, h, r):
    o = Gsk.RoundedRect()
    o.init_from_rect(rect(x, y, w, h), max(0, min(r, w / 2, h / 2)))
    return o

ICONS = {
    "sidebar": "M4 3h8a2.2 2.2 0 0 1 2.2 2.2v5.6a2.2 2.2 0 0 1 -2.2 2.2h-8a2.2 2.2 0 0 1 -2.2 -2.2v-5.6a2.2 2.2 0 0 1 2.2 -2.2z M6.4 3v10",
    "back": "M10 2.8L4.8 8L10 13.2", "forward": "M6 2.8L11.2 8L6 13.2", "plus": "M8 2.8v10.4 M2.8 8h10.4", "close": "M4.2 4.2l7.6 7.6 M11.8 4.2l-7.6 7.6",
    "reload": "M13 8a5 5 0 1 1 -1.5 -3.55 M13.2 2.2v2.9h-2.9",
    "share": "M8 9.6v-7.6 M5.3 4.5L8 1.8L10.7 4.5 M5.4 6.8h-0.9a1.2 1.2 0 0 0 -1.2 1.2v4.8a1.2 1.2 0 0 0 1.2 1.2h7a1.2 1.2 0 0 0 1.2 -1.2v-4.8a1.2 1.2 0 0 0 -1.2 -1.2h-0.9",
    "star": "M8 2l1.8 3.75l4.1 0.55l-3 2.85l0.75 4.1L8 11.25l-3.65 2l0.75 -4.1l-3 -2.85l4.1 -0.55z",
    "tabs": "M6.8 5.2h5.2a1.8 1.8 0 0 1 1.8 1.8v5a1.8 1.8 0 0 1 -1.8 1.8h-5.2a1.8 1.8 0 0 1 -1.8 -1.8v-5a1.8 1.8 0 0 1 1.8 -1.8z M2.4 10.6v-6.2a2 2 0 0 1 2 -2h6.2",
    "more": "M3.2 8h0.01 M8 8h0.01 M12.8 8h0.01",
    "lock": "M4.9 7.2h6.2a1 1 0 0 1 1 1v4a1 1 0 0 1 -1 1h-6.2a1 1 0 0 1 -1 -1v-4a1 1 0 0 1 1 -1z M5.6 7.2v-1.9a2.4 2.4 0 0 1 4.8 0v1.9",
    "warn": "M8 2.6l5.9 10.4h-11.8z M8 6.6v2.8 M8 11.2v0.01", "search": "M7 2.6a4.4 4.4 0 1 1 -0.01 0 M10.3 10.3l3.2 3.2",
    "globe": "M8 2.2a5.8 5.8 0 1 1 -0.01 0 M2.4 8h11.2 M8 2.2c-3.6 3.4 -3.6 8.2 0 11.6 M8 2.2c3.6 3.4 3.6 8.2 0 11.6",
    "check": "M3.4 8.6l3 3l6.2 -7", "link": "M6.6 9.4l2.8 -2.8 M7.4 5l1.4 -1.4a2.55 2.55 0 0 1 3.6 3.6L11 8.6 M8.6 11l-1.4 1.4a2.55 2.55 0 0 1 -3.6 -3.6L5 7.4",
    "minus": "M3.2 8h9.6",
}

class Icon(Gtk.Widget):
    __gtype_name__ = "LzIcon"

    def __init__(self, name, size=16, weight=1.5, fill=False):
        super().__init__(valign=Gtk.Align.CENTER, halign=Gtk.Align.CENTER)
        self.size, self.weight, self.fill = size, weight, fill
        self.set_name(name)

    def set_name(self, name, fill=None):
        self.path = Gsk.Path.parse(ICONS[name])
        if fill is not None: self.fill = fill
        self.queue_draw()

    def do_measure(self, orientation, for_size): return self.size, self.size, -1, -1

    def do_snapshot(self, s):
        k = self.size / 16
        st = Gsk.Stroke.new(self.weight / k if k < 1 else self.weight)
        st.set_line_cap(Gsk.LineCap.ROUND); st.set_line_join(Gsk.LineJoin.ROUND)
        s.save(); s.scale(k, k)
        if self.fill: s.append_fill(self.path, Gsk.FillRule.WINDING, self.get_color())
        s.append_stroke(self.path, st, self.get_color())
        s.restore()

class Glass(Gtk.Box):
    __gtype_name__ = "LzGlass"

    def __init__(self, radius=20, **kw):
        super().__init__(**kw)
        self.radius = radius
        self.canvas = None
        self.connect("map", self._mapped)
        self.connect("unmap", self._unmapped)

    def _mapped(self, *_):
        w = self.get_parent()
        while w is not None and not isinstance(w, Canvas): w = w.get_parent()
        self.canvas = w
        if w is not None: w.panes.append(self); w.queue_draw()

    def _unmapped(self, *_):
        if self.canvas is not None and self in self.canvas.panes:
            self.canvas.panes.remove(self); self.canvas.queue_draw()

class Canvas(Gtk.Box):
    __gtype_name__ = "LzCanvas"

    def __init__(self):
        super().__init__(orientation=Gtk.Orientation.VERTICAL)
        self.panes = []
        self.dark = True
        self.plain = False
        self.bar = None
        self.page = None
        self.paper = None
        self._paint, self._hid, self._last, self._wait = None, 0, 0, 0
        self.active = None
        self._pos, self._vel, self._tick = None, [0.0, 0.0], 0

    def set_page(self, view):
        if view is self.page: return
        if self._paint is not None: self._paint.disconnect(self._hid); self._paint = None
        self.page = view
        if view is not None:
            self._paint = Gtk.WidgetPaintable.new(view)
            self._hid = self._paint.connect("invalidate-contents", self._changed)
        self.queue_draw()

    def set_paper(self, tex): self.paper = tex; self.queue_draw()
    def set_look(self, dark, plain): self.dark, self.plain = dark, plain; self.queue_draw()

    def _changed(self, *_):
        if self._wait or self.plain: return
        left = 33 - (GLib.get_monotonic_time() - self._last) // 1000
        if left <= 0: self.queue_draw()
        else: self._wait = GLib.timeout_add(left, self._late)

    def _late(self):
        self._wait = 0
        self.queue_draw()
        return False

    def _bounds(self, w):
        ok, b = w.compute_bounds(self)
        return (b.get_x(), b.get_y(), b.get_width(), b.get_height()) if ok else None

    def set_active(self, w):
        self.active = w
        self.kick()

    def kick(self):
        if not self._tick: self._tick = self.add_tick_callback(self._spring); self._t = 0
        self.queue_draw()

    def _spring(self, _w, clock):
        t = clock.get_frame_time() / 1e6
        dt = min(1 / 30, t - self._t) if self._t else 1 / 60
        self._t = t
        b = self._bounds(self.active) if self.active is not None and self.active.get_mapped() else None
        if b is None or b[2] < 1: self._pos, self._tick = None, 0; return False
        goal = (b[0], b[2])
        if self._pos is None: self._pos = list(goal)
        k, c, n = 420.0, 34.0, 4
        for _ in range(n):
            for i in (0, 1):
                self._vel[i] += (k * (goal[i] - self._pos[i]) - c * self._vel[i]) * dt / n
                self._pos[i] += self._vel[i] * dt / n
        self.queue_draw()
        if all(abs(goal[i] - self._pos[i]) < 0.3 and abs(self._vel[i]) < 4 for i in (0, 1)):
            self._pos, self._vel, self._tick = list(goal), [0.0, 0.0], 0
            return False
        return True

    def do_size_allocate(self, w, h, base):
        Gtk.Box.do_size_allocate(self, w, h, base)
        if self.active is not None: self.kick()

    def _scene(self, s, w, h, top, left):
        if self.page is None:
            if self.paper is None:
                s.append_color(rgba(.13, .14, .17) if self.dark else rgba(.90, .91, .94), rect(-80, -80, w + 160, h + 160)); return
            tw, th = self.paper.get_width(), self.paper.get_height()
            k = max(w / tw, h / th)
            s.append_texture(self.paper, rect((w - tw * k) / 2, (h - th * k) / 2, tw * k, th * k)); return
        pw, ph = self.page.get_width(), self.page.get_height()
        s.append_color(rgba(.11, .11, .12) if self.dark else rgba(.96, .96, .97), rect(-80, -80, w + 160, h + 160))
        for kx, ky in ((1, -3), (1, 1)) + (((-14, 1), (-14, -3)) if left > 0 else ()):
            s.save(); s.translate(point(left, top)); s.scale(kx, ky); self._paint.snapshot(s, pw, ph); s.restore()

    def _blurred(self, s, box, blur, scene, about=None, zoom=(1, 1)):
        x, y, w, h = box
        s.push_blur(blur)
        s.push_clip(rect(x - 2 * blur, y - 2 * blur, w + 4 * blur, h + 4 * blur))
        s.save()
        if about: s.translate(point(*about)); s.scale(*zoom); s.translate(point(-about[0], -about[1]))
        scene(s)
        s.restore(); s.pop(); s.pop()

    def _glass(self, s, box, radius, scene):
        x, y, w, h = box
        if w < 2 or h < 2: return
        d, rr, mid = self.dark, rounded(x, y, w, h, radius), (x + w / 2, y + h / 2)
        s.append_outset_shadow(rounded(x, y, w, h, min(radius, h / 2, w / 2) - 1), rgba(0, 0, 0, .30 if d else .16), 0, 2, 0, 9)
        if self.plain: s.push_rounded_clip(rr); s.append_color(rgba(.24, .24, .26) if d else rgba(1, 1, 1), rect(*box)); s.pop()
        for inset, push, blur in () if self.plain else ((0, 16, 4), (3, 4, 7)) if self.page is None else ((0, 9, 7),):
            bx = (x + inset, y + inset, w - 2 * inset, h - 2 * inset)
            s.push_rounded_clip(rounded(*bx, radius - inset))
            self._blurred(s, bx, blur, scene, mid, (1 + 2 * push / w, 1 + 2 * push / h))
            s.append_color(rgba(.12, .12, .13, .50) if d else rgba(1, 1, 1, .52 if self.page else .62), rect(*bx))
            s.append_color(rgba(1, 1, 1, .07), rect(*bx))
            s.pop()
        a = 1 if d else 1.5
        s.append_border(rr, [1, 1, 1, 1], [rgba(1, 1, 1, min(1, .50 * a)), rgba(1, 1, 1, .16 * a), rgba(1, 1, 1, .28 * a), rgba(1, 1, 1, .16 * a)])

    def do_snapshot(self, s):
        self._last = GLib.get_monotonic_time()
        w, h = self.get_width(), self.get_height()
        top = self.bar.get_height() if self.bar else 0
        b = self._bounds(self.page) if self.page is not None else None
        left = b[0] if b else 0
        def scene(q): self._scene(q, w, h, top, left)
        veil = rgba(.11, .11, .12, .60) if self.dark else rgba(.965, .965, .975, .62)
        if self.plain: s.append_color(rgba(.15, .15, .16) if self.dark else rgba(.93, .93, .95), rect(0, 0, w, h))
        elif self.page is None:
            scene(s)
            s.append_color(rgba(.05, .05, .07, .28 if self.dark else .10), rect(0, 0, w, h))
        else:
            for box in [(0, 0, w, top)] + ([(0, top, left, h - top)] if left > 0 else []):
                s.push_clip(rect(*box)); self._blurred(s, box, 14, scene, (w / 2, top), (1 + 56 / w, 1)); s.append_color(veil, rect(*box)); s.pop()
        for p in self.panes:
            b = self._bounds(p)
            if b is None: continue
            clip = getattr(p, "within", None)
            c = self._bounds(clip) if clip is not None else None
            if c: s.push_clip(rect(*c))
            self._glass(s, b, p.radius, scene)
            if c: s.pop()
        if self._pos is not None and self.active is not None and self.active.get_mapped():
            b = self._bounds(self.active)
            r = rounded(self._pos[0], b[1], self._pos[1], b[3], b[3] / 2)
            s.append_outset_shadow(rounded(self._pos[0], b[1], self._pos[1], b[3], b[3] / 2 - 1), rgba(0, 0, 0, .28 if self.dark else .14), 0, 1, 0, 5)
            s.push_rounded_clip(r)
            s.append_color(rgba(1, 1, 1, .20) if self.dark else rgba(0, 0, 0, .09) if self.plain else rgba(1, 1, 1, .72), rect(self._pos[0], b[1], self._pos[1], b[3])); s.pop()
            s.append_border(r, [1, 1, 1, 1], [rgba(1, 1, 1, .45), rgba(1, 1, 1, .12), rgba(1, 1, 1, .20), rgba(1, 1, 1, .12)])
        Gtk.Box.do_snapshot(self, s)
