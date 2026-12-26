#!/usr/bin/env python3
import fcntl
import os
import select
import struct
import sys

EV = struct.Struct("llHHi")
EV_SYN, EV_ABS = 0, 3
SYN_REPORT, SYN_DROPPED = 0, 3
MT_SLOT, MT_X, MT_Y, MT_TOOL, MT_ID = 0x2F, 0x35, 0x36, 0x37, 0x39
BTN_TRIPLETAP = 0x14E
PALM = 2

START = 2.5
PINCH = 6.0
EDGE = 7.0
EDGE_SECOND = 32.0

cfg = {"n": 3, "panel": False}

def out(*a):
    print(*a, flush=True)

def radius(p):
    cx = sum(a for a, _ in p) / len(p)
    cy = sum(b for _, b in p) / len(p)
    return sum(((a - cx) ** 2 + (b - cy) ** 2) ** 0.5 for a, b in p) / len(p)

class Pad:
    def __init__(self, fd, xr, yr):
        self.fd = fd
        self.x0, self.x1, self.rx = xr
        self.y0, self.y1, self.ry = yr
        self.w = (self.x1 - self.x0) / self.rx
        self.reset()

    def reset(self):
        self.slot = 0
        self.raw = {}
        self.palm = set()
        self.ids = ()
        self.start = {}
        self.landed = {}
        self.mode = ""
        self.sign = 1
        self.base = 0.0
        self.trail = []

    def feed(self, data):
        for sec, usec, t, c, v in EV.iter_unpack(data):
            if t == EV_ABS:
                if c == MT_SLOT:
                    self.slot = v
                elif c == MT_ID:
                    self.palm.discard(self.slot)
                    if v < 0:
                        self.raw.pop(self.slot, None)
                    else:
                        self.raw[self.slot] = [None, None]
                elif c == MT_X and self.slot in self.raw:
                    self.raw[self.slot][0] = (v - self.x0) / self.rx
                elif c == MT_Y and self.slot in self.raw:
                    self.raw[self.slot][1] = (v - self.y0) / self.ry
                elif c == MT_TOOL and v == PALM:
                    self.palm.add(self.slot)
            elif t == EV_SYN:
                if c == SYN_DROPPED:
                    self.finish(0.0)
                    self.reset()
                elif c == SYN_REPORT and (len(self.raw) > 1 or len(self.raw) != len(self.ids)):
                    self.frame(sec + usec / 1e6)

    def finish(self, v):
        if self.mode in ("swipe", "edge"):
            out("se" if self.mode == "swipe" else "ee", round(v))
        self.mode = "done"

    def speed(self, now):
        t = [p for p in self.trail if now - p[0] < 0.08]
        return (t[-1][1] - t[0][1]) / (t[-1][0] - t[0][0]) if len(t) > 1 and t[-1][0] > t[0][0] else 0.0

    def frame(self, now):
        pts = {s: tuple(p) for s, p in self.raw.items() if s not in self.palm and None not in p}
        ids = tuple(sorted(pts))
        if ids != self.ids:
            fewer = not set(self.ids) <= set(ids)
            if fewer:
                self.finish(self.speed(now))
            elif len(self.ids) == 2 and self.mode == "done":
                self.mode = ""
            if len(ids) <= 1:
                self.mode = ""
            self.landed = {s: self.landed.get(s, now) for s in ids}
            if self.mode in ("", "done"):
                keep = [s for s in self.start if len(ids) == 2 and not fewer and now - self.landed[s] < 0.35]
                self.start = {s: self.start[s] if s in keep else pts[s] for s in ids}
                self.trail = []
            self.ids = ids
        if self.mode == "done" or len(ids) < 2:
            return
        use = [s for s in ids if s in self.start]
        mv = [(pts[s][0] - self.start[s][0], pts[s][1] - self.start[s][1]) for s in use]
        dx = sum(m[0] for m in mv) / len(mv)
        dy = sum(m[1] for m in mv) / len(mv)
        if self.mode:
            d = (-dy if self.mode == "swipe" else -dx) * self.sign - self.base
            self.trail = self.trail[-15:] + [(now, d)]
            out("s" if self.mode == "swipe" else "e", round(d, 2))
            return
        dist = (dx * dx + dy * dy) ** 0.5
        together = dist > 0 and all((a * dx + b * dy) / dist > 0.35 * dist for a, b in mv)
        spread = radius([pts[s] for s in use]) - radius([self.start[s] for s in use])
        if len(ids) == 4 and not together and abs(spread) > PINCH:
            out("po" if spread > 0 else "pi")
            self.mode = "done"
        if self.mode or dist < START or not together or (len(ids) > 2 and abs(spread) > 0.5 * dist):
            return
        if len(ids) == cfg["n"]:
            if abs(dy) > abs(dx):
                self.begin("swipe", -1 if dy > 0 else 1, now)
                out("sb", "u" if dy < 0 else "d")
            else:
                self.mode = "done"
        elif len(ids) == 2:
            xs = sorted((self.start[s][0] for s in ids), reverse=True)
            side = abs(dx) > 1.5 * abs(dy)
            if side and dx < 0 and not cfg["panel"] and xs[0] > self.w - EDGE and xs[1] > self.w - EDGE_SECOND:
                self.begin("edge", 1, now)
                out("eb", "o")
            elif side and dx > 0 and cfg["panel"]:
                self.begin("edge", -1, now)
                out("eb", "c")
            else:
                self.mode = "done"

    def begin(self, mode, sign, now):
        self.mode, self.sign, self.base, self.trail = mode, sign, START, [(now, 0.0)]

def bit(buf, n):
    return buf[n // 8] >> (n % 8) & 1

def open_pad(path):
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
    except OSError:
        return None
    try:
        keys, props = bytearray(96), bytearray(8)
        fcntl.ioctl(fd, 0x80604521, keys)
        fcntl.ioctl(fd, 0x80084509, props)
        if bit(props, 0) and bit(keys, BTN_TRIPLETAP):
            def axis(c):
                b = bytearray(24)
                fcntl.ioctl(fd, 0x80184540 + c, b)
                _, lo, hi, _, _, res = struct.unpack("6i", b)
                return lo, hi, res or max(1, (hi - lo) / (100 if c == MT_X else 60))
            return Pad(fd, axis(MT_X), axis(MT_Y))
    except OSError:
        pass
    os.close(fd)
    return None

def command(line):
    f = line.split()
    if len(f) == 2 and f[0] == "n":
        cfg["n"] = 4 if f[1] == "4" else 3
    elif len(f) == 2 and f[0] == "p":
        cfg["panel"] = f[1] == "1"

def main():
    test = os.environ.get("TRACKPAD_TEST")
    pads, seen, stdin, buf = {}, None, True, b""
    if test:
        fd = os.open(test, os.O_RDWR | os.O_NONBLOCK)
        pads[fd] = Pad(fd, (0, 1392, 12), (0, 732, 12))
    while True:
        if not test:
            try:
                now = sorted(e for e in os.listdir("/dev/input") if e.startswith("event"))
            except OSError:
                now = []
            if now != seen:
                for p in pads.values():
                    p.finish(0.0)
                    os.close(p.fd)
                pads = {p.fd: p for p in (open_pad("/dev/input/" + e) for e in now) if p}
                seen = now
        ready, _, _ = select.select(list(pads) + ([0] if stdin else []), [], [], 5)
        for fd in ready:
            if fd == 0:
                d = os.read(0, 4096)
                if not d:
                    return
                buf += d
                *lines, buf = buf.split(b"\n")
                for ln in lines:
                    command(ln.decode("utf-8", "replace"))
                continue
            try:
                pads[fd].feed(os.read(fd, EV.size * 64))
            except OSError:
                pads.pop(fd).finish(0.0)
                os.close(fd)
                seen = None
                break

if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
