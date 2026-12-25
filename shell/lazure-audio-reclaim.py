#!/usr/bin/env python3
import glob
import json
import os
import signal
import subprocess
import sys
import threading
import time

PACTL = os.environ.get("RECLAIM_PACTL", "pactl")
STATE = os.path.expanduser(os.environ.get("RECLAIM_STATE", "~/.local/state/lazure-settings"))
KNOWN = os.path.join(STATE, "bt-headphones")
MANUAL = os.path.join(STATE, "bt-headphones-off")
PAUSED = os.path.join(STATE, "bt-paused-players")
WINDOW = 4 * 3600
RETRY = 45
LOCK = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "lazure-bt-connect")
PAGE = 6.5
USER, AUTO = 45, 13
QUIET = ("pw-play", "paplay", "canberra-gtk-play", "qs", "quickshell", "notify-send")
QUIET_ROLES = ("event", "notification", "a11y", "test")

def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)

def pactl(*a, timeout=6):
    try:
        return subprocess.run([PACTL, *a], capture_output=True, text=True, timeout=timeout).stdout
    except (subprocess.TimeoutExpired, OSError):
        return ""

def pactl_json(*a):
    try:
        return json.loads(pactl("-f", "json", *a) or "[]")
    except ValueError:
        return []

def to_mac(card):
    return card.split(".", 1)[1].replace("_", ":") if "." in card else ""

def device(mac):
    hci = [os.path.basename(p) for p in sorted(glob.glob("/sys/class/bluetooth/hci*")) if ":" not in p]
    return f"/org/bluez/{hci[0] if hci else 'hci0'}/dev_{mac.replace(':', '_')}"

def bluez_get(mac, prop):
    try:
        r = subprocess.run(["busctl", "--system", "--json=short", "get-property", "org.bluez", device(mac), "org.bluez.Device1", prop],
                           capture_output=True, text=True, timeout=5)
        return json.loads(r.stdout)["data"]
    except (subprocess.TimeoutExpired, OSError, ValueError, KeyError):
        return None

def bluez_call(mac, method):
    return subprocess.Popen(["busctl", "--system", "--timeout=60", "call", "org.bluez", device(mac), "org.bluez.Device1", method],
                            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)

def is_phone(mac):
    return (bluez_get(mac, "Icon") or "").startswith(("phone", "computer"))

def lock_owner():
    try:
        return open(LOCK).read()
    except OSError:
        return ""

def connect(mac, seconds, auto=False):
    if auto and lock_owner():
        try:
            os.kill(int(lock_owner().split(".")[0]), 0)
            return False
        except (OSError, ValueError):
            pass
    me = f"{os.getpid()}.{time.time()}"
    with open(LOCK, "w") as f:
        f.write(me)
    t0, n, p = time.time(), 0, None
    try:
        while time.time() - t0 < seconds and lock_owner() == me:
            if bluez_get(mac, "Connected"):
                break
            n += 1
            bluez_call(mac, "Disconnect").wait()
            p, t = bluez_call(mac, "Connect"), time.time()
            while p.poll() is None and time.time() - t < PAGE and lock_owner() == me and not bluez_get(mac, "Connected"):
                time.sleep(0.4)
            if p.poll():
                log("connect:", p.stderr.read().strip())
                time.sleep(1)
        ok = bool(bluez_get(mac, "Connected"))
        log("connected" if ok else "no answer" if lock_owner() == me else "replaced by a newer request", mac, f"{n} calls, {time.time() - t0:.1f}s")
        return ok
    finally:
        if lock_owner() == me:
            if not bluez_get(mac, "Connected"):
                bluez_call(mac, "Disconnect").wait()
            os.remove(LOCK)
        if p and p.poll() is None and not bluez_get(mac, "Connected"):
            p.kill()

def bt_cards():
    out = {}
    for c in pactl_json("list", "cards"):
        n = c.get("name", "")
        if n.startswith("bluez_card."):
            p = c.get("properties", {})
            mac = to_mac(n)
            if p.get("device.form_factor") in ("phone", "computer") or c.get("active_profile") == "audio-gateway":
                continue
            out[mac] = {"card": n, "name": bluez_get(mac, "Alias") or "Headphones",
                              "profile": c.get("active_profile", "")}
    return out

def known():
    try:
        rows = [l.split("\t", 1) for l in open(KNOWN).read().splitlines() if "\t" in l]
        return [(m, n) for m, n in rows]
    except OSError:
        return []

def remember(cards):
    old = known()
    rows = [(m, c["name"]) for m, c in cards.items()]
    rows += [(m, bluez_get(m, "Alias") or n) for m, n in old if m not in cards and not is_phone(m)]
    if rows == old:
        return
    os.makedirs(STATE, exist_ok=True)
    tmp = KNOWN + ".tmp"
    with open(tmp, "w") as f:
        f.write("".join(f"{m}\t{n}\n" for m, n in rows[:4]))
    os.replace(tmp, KNOWN)

def manual_off_since(t):
    try:
        return os.path.getmtime(MANUAL) >= t - 2
    except OSError:
        return False

def sink_for(mac):
    key = "bluez_output." + mac.replace(":", "_")
    for line in pactl("list", "short", "sinks").splitlines():
        f = line.split("\t")
        if len(f) > 1 and f[1].startswith(key):
            return f[1]
    return None

def use_here(mac, quiet=False, auto=False):
    cards = bt_cards()
    t0 = time.time()
    log("reclaim", mac, "card present" if mac in cards else "not connected, connecting")
    if mac not in cards:
        ok = connect(mac, AUTO if auto else USER, auto)
        for _ in range(16 if ok else 0):
            time.sleep(0.5)
            cards = bt_cards()
            if mac in cards:
                break
        else:
            log("no card after connect", f"({time.time() - t0:.1f}s)")
            if not quiet:
                notify(dict(known()).get(mac, "Headphones"), "Not nearby, or in use by another device")
            return False
    c = cards[mac]
    if c["profile"] in ("off", ""):
        for p in ("a2dp-sink", "a2dp-sink-aac", "a2dp-sink-sbc_xq", "a2dp-sink-sbc"):
            pactl("set-card-profile", c["card"], p)
            time.sleep(0.4)
            if sink_for(mac):
                break
    sink = None
    for _ in range(10):
        sink = sink_for(mac)
        if sink:
            break
        time.sleep(0.4)
    if not sink:
        log("no sink, profile", cards[mac]["profile"], f"({time.time() - t0:.1f}s)")
        if not quiet:
            notify(c["name"], "Connected, but no audio output appeared")
        return False
    log("using", sink, f"({time.time() - t0:.1f}s)")
    pactl("set-default-sink", sink)
    for line in pactl("list", "short", "sink-inputs").splitlines():
        sid = line.split("\t", 1)[0]
        if sid.isdigit():
            pactl("move-sink-input", sid, sink)
    try:
        os.remove(MANUAL)
    except OSError:
        pass
    return True

def notify(title, body):
    subprocess.run(["notify-send", "-a", "Sound", "-i", "audio-headphones", title, body], capture_output=True)

def stream_info(idx=None):
    out = {}
    for s in pactl_json("list", "sink-inputs"):
        p = s.get("properties", {})
        binary = (p.get("application.process.binary") or "").lower()
        app = (p.get("application.name") or "").lower()
        quiet = binary in QUIET or app in QUIET or (p.get("media.role") or "").lower() in QUIET_ROLES
        out[s.get("index")] = {"quiet": quiet, "corked": bool(s.get("corked")), "app": app or binary}
    return out if idx is None else out.get(idx)

def playerctl(*a):
    try:
        return subprocess.run(["playerctl", *a], capture_output=True, text=True, timeout=4).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""

def pause_all():
    names = [l.rsplit(" ", 1)[0] for l in playerctl("--all-players", "status", "--format", "{{playerInstance}} {{status}}").splitlines()
             if l.endswith(" Playing")]
    for n in names:
        playerctl("-p", n, "pause")
    os.makedirs(STATE, exist_ok=True)
    with open(PAUSED, "w") as f:
        json.dump({"t": time.time(), "players": names}, f)

def resume_paused():
    try:
        d = json.load(open(PAUSED))
        os.remove(PAUSED)
    except (OSError, ValueError):
        return
    if time.time() - d.get("t", 0) > 900:
        return
    for n in d.get("players", []):
        playerctl("-p", n, "play")
    log("resumed", ", ".join(d.get("players", [])))

def watch():
    cards = bt_cards()
    remember(cards)
    present = set(cards)
    lost = {}
    tried = {}
    misses = {}
    corked = {i: v["corked"] for i, v in stream_info().items()}
    busy = threading.Lock()

    def attempt(reason, retry):
        now = time.time()
        try:
            os.remove(PAUSED)
        except OSError:
            pass
        log(reason, "while away:", ", ".join(lost))
        for m, t in list(lost.items()):
            wait = retry if retry < RETRY else min(retry << misses.get(m, 0), 600)
            if now - t > WINDOW:
                lost.pop(m)
                continue
            if manual_off_since(t) or now - tried.get(m, 0) < wait or busy.locked():
                log("skip", m, "manual" if manual_off_since(t) else "retry-wait" if now - tried.get(m, 0) < wait else "busy")
                continue
            tried[m] = now

            def run(mac=m):
                with busy:
                    if use_here(mac, quiet=True, auto=True):
                        lost.pop(mac, None)
                    else:
                        misses[mac] = min(misses.get(mac, 0) + 1, 4)
            threading.Thread(target=run, daemon=True).start()
            break

    proc = subprocess.Popen([PACTL, "subscribe"], stdout=subprocess.PIPE, text=True)
    for line in proc.stdout:
        if " on card " in line:
            cards = bt_cards()
            remember(cards)
            cur = set(cards)
            now = time.time()
            gone = present - cur
            for m in gone:
                lost[m] = now
                log("lost", m, dict(known()).get(m, ""))
            for m in cur - present:
                lost.pop(m, None)
                tried.pop(m, None)
                misses.pop(m, None)
                log("back", m, cards[m]["profile"])
            present = cur
            if gone and not manual_off_since(now):
                for m in gone:
                    try:
                        subprocess.run(["lazure-ipc", "airpods", "lost", m], capture_output=True, timeout=5)
                    except (OSError, subprocess.TimeoutExpired):
                        pass
                time.sleep(0.3)
                playing = [v["app"] for v in stream_info().values() if not v["quiet"] and not v["corked"]]
                if playing:
                    log("pausing", ", ".join(playing))
                    pause_all()
        elif "on sink-input #" in line:
            try:
                idx = int(line.rsplit("#", 1)[1])
            except ValueError:
                continue
            if "'remove'" in line:
                corked.pop(idx, None)
                continue
            new = "'new'" in line
            if new:
                time.sleep(0.2)
            info = stream_info(idx)
            if info is None:
                continue
            was = corked.get(idx, True)
            corked[idx] = info["corked"]
            if not lost or info["quiet"] or info["corked"]:
                continue
            if new:
                attempt("playback started", RETRY)
            elif was:
                attempt("playback resumed", 6)
    return proc.wait()

def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "now"
    if cmd == "watch":
        sys.exit(watch())
    if cmd == "off":
        os.makedirs(STATE, exist_ok=True)
        open(MANUAL, "w").close()
        return
    k = known()
    mac = sys.argv[2] if len(sys.argv) > 2 else (k[0][0] if k else None)
    if not mac:
        notify("Headphones", "No Bluetooth headphones have been used with this computer yet")
        sys.exit(1)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    ok = use_here(mac, quiet="quiet" in sys.argv[3:])
    if ok:
        resume_paused()
    sys.exit(0 if ok else 1)

if __name__ == "__main__":
    main()
