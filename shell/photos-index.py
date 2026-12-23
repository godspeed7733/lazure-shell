#!/usr/bin/env python3
import hashlib
import json
import os
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone

try:
    from PIL import Image, ImageOps
    Image.MAX_IMAGE_PIXELS = 200_000_000
except Exception:
    Image = None

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.join(HOME, ".cache")), "lazure-photos")
THUMBS = os.path.join(CACHE, "thumbs")
ROOTS_FILE = os.path.join(HOME, ".local/state/lazure-settings/photos-roots")
IMG = {"png", "jpg", "jpeg", "webp", "gif", "bmp", "avif", "tif", "tiff", "heic", "heif", "jxl"}
VID = {"mp4", "mkv", "webm", "mov", "avi", "m4v", "ogv", "3gp", "wmv"}
TH = 360
MIN_BYTES = 12 * 1024
MIN_SIDE = 160
SKIP_DIRS = {"node_modules", "target", "build", "dist", "result", "venv", "__pycache__", "site-packages", "vendor",
             "Steam", "SteamLibrary", "PrismLauncher", "flatpak", "nixpkgs", "Trash", "go", "snap"}
MEDIA = {"Pictures", "Videos"}

def roots_from_args(args):
    if args:
        return [os.path.abspath(os.path.expanduser(a)) for a in args]
    try:
        with open(ROOTS_FILE) as f:
            r = [os.path.expanduser(l.strip()) for l in f if l.strip() and not l.startswith("#")]
        if r:
            return r
    except OSError:
        pass
    return [HOME]

def scan(roots):
    seen = set()
    for root in roots:
        if not os.path.isdir(root):
            continue
        for d, dirs, files in os.walk(root, followlinks=False):
            dirs[:] = sorted(x for x in dirs if not x.startswith(".") and x not in SKIP_DIRS)
            for n in files:
                if n.startswith("."):
                    continue
                e = n.rsplit(".", 1)[-1].lower() if "." in n else ""
                if e not in IMG and e not in VID:
                    continue
                p = os.path.join(d, n)
                if p in seen:
                    continue
                if e in IMG:
                    try:
                        if os.path.getsize(p) < MIN_BYTES:
                            continue
                    except OSError:
                        continue
                seen.add(p)
                rel = os.path.relpath(d, root)
                parts = [] if rel == "." else rel.split(os.sep)
                if root == HOME:
                    if parts and parts[0] in MEDIA:
                        parts = parts[1:]
                album = parts[0] if parts else ""
                yield p, e in VID, album

def exif_time(im):
    try:
        ex = im.getexif()
        v = ex.get_ifd(0x8769).get(36867) or ex.get(306)
        if v:
            return time.mktime(datetime.strptime(str(v).strip()[:19], "%Y:%m:%d %H:%M:%S").timetuple())
    except Exception:
        pass
    return None

def ffprobe(p):
    try:
        out = subprocess.run(["ffprobe", "-v", "error", "-print_format", "json", "-show_format", "-show_streams", p],
                             capture_output=True, timeout=30, text=True).stdout
        j = json.loads(out or "{}")
    except Exception:
        return {}
    r = {}
    for s in j.get("streams", []):
        if s.get("codec_type") == "video" and "w" not in r:
            w, h = s.get("width", 0), s.get("height", 0)
            rot = 0
            for sd in s.get("side_data_list", []) or []:
                rot = int(sd.get("rotation", 0) or 0)
            rot = int((s.get("tags") or {}).get("rotate", rot) or 0)
            if abs(rot) % 180 == 90:
                w, h = h, w
            r["w"], r["h"] = w, h
    fmt = j.get("format", {})
    try:
        r["d"] = round(float(fmt.get("duration", 0)), 2)
    except ValueError:
        r["d"] = 0
    ct = (fmt.get("tags") or {}).get("creation_time")
    if ct:
        try:
            r["t"] = datetime.fromisoformat(ct.replace("Z", "+00:00")).astimezone(timezone.utc).timestamp()
        except ValueError:
            pass
    return r

def ff_thumb(p, out, video):
    cmd = ["ffmpeg", "-v", "error", "-y"]
    if video:
        cmd += ["-ss", "1"]
    cmd += ["-i", p, "-frames:v", "1", "-vf", "scale='min(%d,iw)':-2:force_original_aspect_ratio=decrease" % TH, "-q:v", "4", out]
    try:
        subprocess.run(cmd, capture_output=True, timeout=60)
        if video and not os.path.exists(out):
            subprocess.run([c for c in cmd if c not in ("-ss", "1")], capture_output=True, timeout=60)
    except Exception:
        pass
    return os.path.exists(out)

def process(item, old):
    p, video, album = item
    try:
        st = os.stat(p)
    except OSError:
        return None
    key = hashlib.sha1(("%s|%d|%d" % (p, st.st_size, int(st.st_mtime))).encode()).hexdigest()[:20]
    th = os.path.join(THUMBS, key + ".jpg")
    prev = old.get(p)
    if prev and prev.get("k") == key and os.path.exists(th):
        prev["a"] = album
        return prev
    r = {"p": p, "k": key, "m": int(st.st_mtime), "s": st.st_size, "v": video, "a": album, "w": 0, "h": 0, "th": th}
    t = None
    if video:
        info = ffprobe(p)
        r["w"], r["h"], r["d"] = info.get("w", 0), info.get("h", 0), info.get("d", 0)
        t = info.get("t")
        ok = ff_thumb(p, th, True)
    else:
        ok = False
        if Image is not None:
            try:
                with Image.open(p) as im:
                    t = exif_time(im)
                    im.draft("RGB", (TH * 2, TH * 2))
                    im = ImageOps.exif_transpose(im)
                    r["w"], r["h"] = im.size
                    if hasattr(im, "n_frames") and getattr(im, "is_animated", False):
                        im.seek(0)
                    im = im.convert("RGB")
                    im.thumbnail((TH, TH), Image.LANCZOS)
                    im.save(th + ".tmp", "JPEG", quality=82)
                    os.replace(th + ".tmp", th)
                    ok = True
                with Image.open(p) as im2:
                    w, h = im2.size
                    o = (im2.getexif() or {}).get(274, 1)
                    r["w"], r["h"] = (h, w) if o in (5, 6, 7, 8) else (w, h)
            except Exception:
                ok = False
        if not ok:
            ok = ff_thumb(p, th, False)
    if not ok:
        r["th"] = ""
    if not video and r.get("w") and r.get("h") and max(r["w"], r["h"]) < MIN_SIDE:
        return None
    r["t"] = int(t) if t else r["m"]
    return r

def main():
    argv = sys.argv[1:]
    out = os.path.join(CACHE, "library.json")
    if "--out" in argv:
        i = argv.index("--out")
        out = os.path.expanduser(argv[i + 1])
        del argv[i:i + 2]
    roots = roots_from_args(argv)
    os.makedirs(THUMBS, exist_ok=True)
    old = {}
    try:
        with open(out) as f:
            for it in json.load(f).get("items", []):
                old[it["p"]] = it
    except Exception:
        pass
    items = list(scan(roots))
    total = len(items)
    print("progress 0 %d" % total, flush=True)
    res = []
    done = 0
    last = 0.0
    with ThreadPoolExecutor(max_workers=max(2, min(4, (os.cpu_count() or 2)))) as ex:
        for r in ex.map(lambda it: process(it, old), items):
            done += 1
            if r:
                res.append(r)
            now = time.time()
            if now - last > 0.25 or done == total:
                print("progress %d %d" % (done, total), flush=True)
                last = now
    res.sort(key=lambda r: (-r["t"], r["p"]))
    tmp = out + ".tmp"
    with open(tmp, "w") as f:
        json.dump({"version": 1, "roots": roots, "items": res}, f, separators=(",", ":"))
    os.replace(tmp, out)
    keep = {os.path.basename(r["th"]) for r in res if r.get("th")}
    for n in os.listdir(THUMBS):
        if n not in keep:
            try:
                os.remove(os.path.join(THUMBS, n))
            except OSError:
                pass
    print("done %d" % len(res), flush=True)

if __name__ == "__main__":
    main()
