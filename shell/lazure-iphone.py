#!/usr/bin/env python3
import json, os, socket

def query(cmd):
    path = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}", "tether", "tetherd.sock")
    s = socket.socket(socket.AF_UNIX)
    s.settimeout(2)
    s.connect(path)
    s.sendall((json.dumps({"command": cmd}) + "\n").encode())
    buf = b""
    while b"\n" not in buf and len(buf) < 1 << 20:
        d = s.recv(65536)
        if not d:
            break
        buf += d
    s.close()
    line = buf.split(b"\n")[0]
    return json.loads(line) if line.strip() else {}

def main():
    try:
        snap0 = query("state_snapshot")
    except Exception:
        return
    try:
        con = query("bt_connection")
    except Exception:
        con = {}
    try:
        devs = query("bt_list_devices").get("devices", []) or []
    except Exception:
        devs = []
    snap = snap0
    phone = None
    for d in devs:
        if d.get("ancs") or d.get("map") or d.get("pbap"):
            if phone is None or d.get("connected") or d.get("le_connected"):
                phone = d
    wifi = snap.get("connected_clients") or []
    name = (phone or {}).get("name") or (wifi[0].get("device_name") if wifi else "")
    if not name and not snap.get("paired_devices") and phone is None:
        return
    reach = bool(con.get("classic_connected") or con.get("le_connected") or wifi)
    bat = con.get("battery")
    bat = bat if isinstance(bat, int) else -1
    calls = con.get("calls") if isinstance(con.get("calls"), dict) else {}
    op, sig = "", -1
    if calls.get("available") and calls.get("indicators", True):
        op = calls.get("operator", "") or ""
        sig = round(int(calls.get("signal", 0) or 0) * 4 / 5)
    fields = ["tether", (name or "iPhone").replace("\t", " "), "1" if reach else "0", str(bat), "0", op, str(sig), "smartphone", "tether"]
    print("\t".join(fields))

if __name__ == "__main__":
    main()
