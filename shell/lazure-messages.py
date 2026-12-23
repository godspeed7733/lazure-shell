#!/usr/bin/env python3
import json
import os
import re
import sys
import threading
import time

import dbus
import dbus.mainloop.glib
from gi.repository import GLib

BUS_NAME_OBEX = "org.bluez.obex"
OBEX_PATH = "/org/bluez/obex"
MAS = "00001132-0000-1000-8000-00805f9b34fb"
POLL = int(os.environ.get("PHONE_POLL", "60"))
CACHE = os.path.expanduser("~/.cache/lazure-phone")
STORE = os.path.expanduser("~/.local/share/lazure-messages")
LOG = os.path.join(STORE, "log.json")
LOG_MAX = 500

_out = threading.Lock()

def die_with_parent():
    try:
        import ctypes
        import signal as _sig
        ctypes.CDLL("libc.so.6", use_errno=True).prctl(1, _sig.SIGTERM)
    except Exception:
        pass

def emit(**kw):
    with _out:
        sys.stdout.write(json.dumps(kw, ensure_ascii=False) + "\n")
        sys.stdout.flush()

def norm(num):
    d = re.sub(r"\D", "", num or "")
    return d[-9:] if len(d) > 9 else d

ANCS_SVC = "7905f431-b5ce-4e99-a40f-4b1e122d00d0"
ANCS_NS = "9fbf120d-6301-42d9-8c58-25e699a21dbd"
ANCS_CP = "69d1d8f3-45e1-49a8-9821-9bbdfdaad9d9"
ANCS_DS = "22eac6e9-24d6-4bb5-be44-b36ace7c7bfb"

CATEGORY = {0: "other", 1: "incoming_call", 2: "missed_call", 3: "voicemail", 4: "social", 5: "schedule",
            6: "email", 7: "news", 8: "health", 9: "business", 10: "location", 11: "entertainment"}
ATTR_APP, ATTR_TITLE, ATTR_SUB, ATTR_MSG, ATTR_SIZE, ATTR_DATE = 0, 1, 2, 3, 4, 5

class Ancs:

    def __init__(self, bus, dev_path, on_notif=None):
        self.bus = bus
        self.dev = dev_path
        self.on_notif = on_notif
        self.ns = self.cp = self.ds = None
        self.buf = b""
        self.meta = {}
        self.calls = {}
        self.ready = False

    def chars(self):
        om = dbus.Interface(self.bus.get_object("org.bluez", "/"), "org.freedesktop.DBus.ObjectManager")
        out = {}
        for path, ifaces in om.GetManagedObjects().items():
            c = ifaces.get("org.bluez.GattCharacteristic1")
            if not c or not str(path).startswith(self.dev):
                continue
            out[str(c.get("UUID", "")).lower()] = str(path)
        return out

    def start(self):
        if self.ready:
            return True
        try:
            cs = self.chars()
            self.ns, self.cp, self.ds = cs.get(ANCS_NS), cs.get(ANCS_CP), cs.get(ANCS_DS)
            if not (self.ns and self.cp and self.ds):
                return False
            for path, cb in ((self.ns, self.on_ns), (self.ds, self.on_ds)):
                self.bus.add_signal_receiver(
                    lambda iface, changed, inv, cb=cb: self.on_props(changed, cb),
                    dbus_interface="org.freedesktop.DBus.Properties",
                    signal_name="PropertiesChanged", path=path)
                dbus.Interface(self.bus.get_object("org.bluez", path),
                               "org.bluez.GattCharacteristic1").StartNotify()
            self.ready = True
            emit(t="ancs", ok=True)
            return True
        except Exception as e:
            emit(t="error", msg="ANCS watch did not start: %s" % e)
            self.ready = False
            return False

    def stop(self):
        self.ready = False
        self.buf = b""
        self.meta.clear()
        self.calls.clear()

    def on_props(self, changed, cb):
        v = changed.get("Value")
        if v is not None:
            cb(bytes(bytearray(v)))

    def on_ns(self, data):
        if len(data) < 8:
            return
        event, flags, cat, _count = data[0], data[1], data[2], data[3]
        uid = int.from_bytes(data[4:8], "little")
        kind = CATEGORY.get(cat, "other")
        if event == 2:
            if uid in self.calls:
                emit(t="call", state="idle", name=self.calls.pop(uid), uid=uid)
            self.meta.pop(uid, None)
            emit(t="notif_removed", uid=uid)
            return
        if flags & 0x04:
            return
        self.meta[uid] = {"cat": kind, "flags": int(flags)}
        self.request_attrs(uid)

    def request_attrs(self, uid):
        req = bytes([0]) + uid.to_bytes(4, "little")
        req += bytes([ATTR_APP])
        for a in (ATTR_TITLE, ATTR_SUB, ATTR_MSG):
            req += bytes([a]) + (400).to_bytes(2, "little")
        req += bytes([ATTR_DATE])
        try:
            dbus.Interface(self.bus.get_object("org.bluez", self.cp),
                           "org.bluez.GattCharacteristic1").WriteValue(
                dbus.Array([dbus.Byte(b) for b in req], signature="y"),
                dbus.Dictionary({}, signature="sv"))
        except Exception as e:
            emit(t="error", msg="ANCS request: %s" % e)

    def on_ds(self, data):
        self.buf += data
        while True:
            parsed, used = self.parse(self.buf)
            if not parsed:
                return
            self.buf = self.buf[used:]
            self.deliver(parsed)

    def parse(self, b):
        if len(b) < 5 or b[0] != 0:
            return None, 0
        uid = int.from_bytes(b[1:5], "little")
        i = 5
        attrs = {}
        while i + 3 <= len(b):
            aid = b[i]
            ln = int.from_bytes(b[i + 1:i + 3], "little")
            if i + 3 + ln > len(b):
                return None, 0
            attrs[aid] = b[i + 3:i + 3 + ln].decode("utf-8", "replace")
            i += 3 + ln
            if aid == ATTR_DATE:
                return {"uid": uid, "attrs": attrs}, i
        return None, 0

    def deliver(self, p):
        uid, a = p["uid"], p["attrs"]
        m = self.meta.get(uid, {})
        cat = m.get("cat", "other")
        flags = m.get("flags", 0)
        title = a.get(ATTR_TITLE, "")
        sub = a.get(ATTR_SUB, "")
        msg = a.get(ATTR_MSG, "")
        app = a.get(ATTR_APP, "")
        if cat == "incoming_call":
            self.calls[uid] = title or msg
            emit(t="call", state="incoming", name=title or msg, number=sub, uid=uid,
                 can_answer=bool(flags & 0x08), can_reject=bool(flags & 0x10))
            return
        if cat == "missed_call":
            emit(t="call", state="missed", name=title or msg, uid=uid)
            return
        item = {"uid": uid, "app": app, "category": cat, "title": title, "sub": sub, "text": msg,
                "date": a.get(ATTR_DATE, ""), "at": int(time.time())}
        if self.on_notif:
            self.on_notif(item)
        emit(t="notif", **item)

    def call_action(self, positive):
        if not self.calls:
            return False
        uid = sorted(self.calls)[-1]
        req = bytes([2]) + uid.to_bytes(4, "little") + bytes([0 if positive else 1])
        try:
            dbus.Interface(self.bus.get_object("org.bluez", self.cp),
                           "org.bluez.GattCharacteristic1").WriteValue(
                dbus.Array([dbus.Byte(b) for b in req], signature="y"),
                dbus.Dictionary({}, signature="sv"))
            return True
        except Exception as e:
            emit(t="error", msg="Call action: %s" % e)
            return False

class Phone:
    def __init__(self):
        dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
        self.sys = dbus.SystemBus()
        self.ses = dbus.SessionBus()
        self.dev = None
        self.addr = ""
        self.name = ""
        self.map_session = None
        self.mas = None
        self.contacts = {}
        self.seen = set()
        self.threads = {}
        self.calls = {}
        self.map_retry_at = 0
        self.tick_pending = False
        self.ancs = None
        self.log = []
        os.makedirs(STORE, exist_ok=True)
        try:
            self.log = json.load(open(LOG))[-LOG_MAX:]
        except Exception:
            self.log = []
        os.makedirs(CACHE, exist_ok=True)

    def remember(self, item):
        self.log.append(item)
        self.log = self.log[-LOG_MAX:]
        try:
            with open(LOG + ".tmp", "w") as f:
                json.dump(self.log, f, ensure_ascii=False)
            os.replace(LOG + ".tmp", LOG)
        except Exception:
            pass

    def send_history(self):
        emit(t="history", items=self.log)

    def watch_bluez(self):
        try:
            for sig in ("InterfacesAdded", "InterfacesRemoved"):
                self.sys.add_signal_receiver(self.on_bluez_iface,
                                             dbus_interface="org.freedesktop.DBus.ObjectManager",
                                             signal_name=sig, bus_name="org.bluez")
            self.sys.add_signal_receiver(self.on_bluez_props,
                                         dbus_interface="org.freedesktop.DBus.Properties",
                                         signal_name="PropertiesChanged", bus_name="org.bluez",
                                         arg0="org.bluez.Device1")
        except Exception as e:
            emit(t="error", msg="BlueZ signals: %s" % e)

    def on_bluez_iface(self, *a):
        self.schedule_tick()

    def on_bluez_props(self, iface, changed, inv):
        if "Connected" in changed or "ServicesResolved" in changed:
            self.schedule_tick()

    def schedule_tick(self, delay=1):
        if self.tick_pending:
            return
        self.tick_pending = True
        GLib.timeout_add_seconds(delay, self.run_tick)

    def run_tick(self):
        self.tick_pending = False
        self.tick()
        return False

    def first_tick(self):
        self.tick()
        return False

    def find_phone(self):
        try:
            om = dbus.Interface(self.sys.get_object("org.bluez", "/"), "org.freedesktop.DBus.ObjectManager")
            objs = om.GetManagedObjects()
        except Exception as e:
            emit(t="error", msg="BlueZ is not available: %s" % e)
            return None
        for path, ifaces in objs.items():
            d = ifaces.get("org.bluez.Device1")
            if not d or not d.get("Connected"):
                continue
            uuids = [str(u).lower() for u in d.get("UUIDs", [])]
            if MAS in uuids:
                return str(path), str(d.get("Address", "")), str(d.get("Alias", d.get("Name", "")))
        return None

    def obex_client(self):
        return dbus.Interface(self.ses.get_object(BUS_NAME_OBEX, OBEX_PATH), "org.bluez.obex.Client1")

    def open_map(self):
        if self.mas is not None:
            return True
        if self.ancs and self.ancs.ready:
            return False
        if time.time() < self.map_retry_at:
            return False
        try:
            path = self.obex_client().CreateSession(self.addr, {"Target": "map"})
            self.map_session = str(path)
            self.mas = dbus.Interface(self.ses.get_object(BUS_NAME_OBEX, self.map_session),
                                      "org.bluez.obex.MessageAccess1")
            self.map_retry_at = 0
            emit(t="map", ok=True)
            return True
        except Exception as e:
            msg = str(e)
            self.mas = None
            if "0x43" in msg or "Forbidden" in msg:
                emit(t="denied", msg=msg)
                self.map_retry_at = time.time() + 60
            else:
                emit(t="error", msg="MAP connection failed: %s" % msg)
                self.map_retry_at = time.time() + 30
            return False

    def close_map(self):
        if self.map_session:
            try:
                self.obex_client().RemoveSession(self.map_session)
            except Exception:
                pass
        self.map_session = None
        self.mas = None

    def load_contacts(self):
        sess = None
        try:
            sess = str(self.obex_client().CreateSession(self.addr, {"Target": "pbap"}))
            pb = dbus.Interface(self.ses.get_object(BUS_NAME_OBEX, sess), "org.bluez.obex.PhonebookAccess1")
            pb.Select("int", "pb")
            target = os.path.join(CACHE, "contacts.vcf")
            xfer, props = pb.PullAll(target, dbus.Dictionary({}, signature="sv"))
            self.wait_transfer(str(xfer))
            self.parse_vcf(target)
        except Exception as e:
            emit(t="error", msg="Contacts could not be fetched (PBAP): %s" % e)
        finally:
            if sess:
                try:
                    self.obex_client().RemoveSession(sess)
                except Exception:
                    pass

    def parse_vcf(self, path):
        try:
            txt = open(path, "r", errors="replace").read()
        except Exception:
            return
        name = ""
        for line in txt.splitlines():
            line = line.strip()
            if line.upper().startswith("FN:"):
                name = line[3:].strip()
            elif line.upper().startswith("N:") and not name:
                parts = line[2:].split(";")
                name = " ".join(p for p in reversed(parts[:2]) if p).strip()
            elif line.upper().startswith("TEL"):
                num = line.split(":", 1)[-1]
                k = norm(num)
                if k and name:
                    self.contacts[k] = name
            elif line.upper().startswith("END:VCARD"):
                name = ""
        emit(t="contacts", count=len(self.contacts))

    def wait_transfer(self, xfer_path, timeout=30):
        t0 = time.time()
        props = dbus.Interface(self.ses.get_object(BUS_NAME_OBEX, xfer_path), "org.freedesktop.DBus.Properties")
        while time.time() - t0 < timeout:
            try:
                st = str(props.Get("org.bluez.obex.Transfer1", "Status"))
            except dbus.DBusException:
                return True
            if st in ("complete", "error"):
                return st == "complete"
            time.sleep(0.15)
        return False

    def list_messages(self, folder="inbox", count=40):
        if not self.open_map():
            return []
        out = []
        try:
            self.mas.SetFolder("/")
            self.mas.SetFolder("telecom")
            self.mas.SetFolder("msg")
            flt = dbus.Dictionary({"MaxCount": dbus.UInt16(count), "Fields": "subject,sender,senderaddress,"
                                   "recipient,recipientaddress,datetime,read,sent,type,size,status"},
                                  signature="sv")
            msgs = self.mas.ListMessages(folder, flt)
        except Exception as e:
            emit(t="error", msg="Messages could not be fetched: %s" % e)
            self.close_map()
            return []
        for path, p in msgs:
            out.append({
                "id": str(path),
                "sender": str(p.get("Sender", "")),
                "addr": str(p.get("SenderAddress", "")),
                "to": str(p.get("RecipientAddress", "")),
                "toname": str(p.get("Recipient", "")),
                "text": str(p.get("Subject", "")),
                "time": str(p.get("Timestamp", "")),
                "read": bool(p.get("Read", False)),
                "out": bool(p.get("Sent", False)) or folder == "sent",
            })
        return out

    def fetch_body(self, msg_path):
        target = os.path.join(CACHE, "msg.bmsg")
        try:
            msg = dbus.Interface(self.ses.get_object(BUS_NAME_OBEX, msg_path), "org.bluez.obex.Message1")
            xfer, props = msg.Get(target, False)
            if not self.wait_transfer(str(xfer)):
                return ""
            txt = open(target, "r", errors="replace").read()
        except Exception:
            return ""
        m = re.search(r"BEGIN:MSG\s*(.*?)\s*END:MSG", txt, re.S)
        return m.group(1).strip() if m else ""

    def key_of(self, m):
        other = m["to"] if m["out"] else m["addr"]
        return norm(other) or (m["toname"] if m["out"] else m["sender"]) or "?"

    def rebuild(self, announce_new=True):
        msgs = self.list_messages("inbox") + self.list_messages("sent")
        if not msgs:
            return
        th = {}
        for m in msgs:
            k = self.key_of(m)
            t = th.setdefault(k, {"id": k, "name": "", "addr": "", "items": [], "unread": 0})
            who = m["toname"] if m["out"] else m["sender"]
            if not t["name"] and who:
                t["name"] = who
            if not t["addr"]:
                t["addr"] = m["to"] if m["out"] else m["addr"]
            t["items"].append(m)
            if not m["read"] and not m["out"]:
                t["unread"] += 1
        for k, t in th.items():
            t["items"].sort(key=lambda m: m["time"])
            nm = self.contacts.get(k)
            if nm:
                t["name"] = nm
            if not t["name"]:
                t["name"] = t["addr"] or k
        self.threads = th
        if announce_new:
            for t in th.values():
                for m in t["items"]:
                    if m["id"] in self.seen or m["out"] or m["read"]:
                        continue
                    self.seen.add(m["id"])
                    emit(t="new", thread=t["id"], name=t["name"], text=m["text"], time=m["time"])
        else:
            for t in th.values():
                for m in t["items"]:
                    self.seen.add(m["id"])
        self.send_threads()

    def send_threads(self):
        items = []
        for t in sorted(self.threads.values(), key=lambda x: x["items"][-1]["time"] if x["items"] else "",
                        reverse=True):
            last = t["items"][-1] if t["items"] else {"text": "", "time": ""}
            items.append({"id": t["id"], "name": t["name"], "addr": t["addr"], "unread": t["unread"],
                          "last": last["text"], "time": last["time"]})
        emit(t="threads", items=items)

    def send_thread(self, tid):
        t = self.threads.get(tid)
        if not t:
            emit(t="messages", thread=tid, items=[])
            return
        items = []
        for m in t["items"]:
            text = m["text"]
            if len(text) >= 20:
                full = self.fetch_body(m["id"])
                if full:
                    text = full
            items.append({"id": m["id"], "text": text, "time": m["time"], "out": m["out"], "read": m["read"]})
        emit(t="messages", thread=tid, name=t["name"], addr=t["addr"], items=items)

    def send_message(self, to, text):
        if not self.open_map():
            return
        body = text.replace("\r\n", "\n")
        bmsg = ("BEGIN:BMSG\r\nVERSION:1.0\r\nSTATUS:UNREAD\r\nTYPE:SMS_GSM\r\nFOLDER:telecom/msg/outbox\r\n"
                "BEGIN:VCARD\r\nVERSION:2.1\r\nN:\r\nTEL:%s\r\nEND:VCARD\r\n"
                "BEGIN:BENV\r\nBEGIN:BBODY\r\nCHARSET:UTF-8\r\nLENGTH:%d\r\n"
                "BEGIN:MSG\r\n%s\r\nEND:MSG\r\nEND:BBODY\r\nEND:BENV\r\nEND:BMSG\r\n"
                % (to, len(body.encode("utf-8")) + 24, body))
        path = os.path.join(CACHE, "out.bmsg")
        with open(path, "w") as f:
            f.write(bmsg)
        try:
            self.mas.SetFolder("/")
            self.mas.SetFolder("telecom")
            self.mas.SetFolder("msg")
            xfer, props = self.mas.PushMessage(path, "outbox", dbus.Dictionary({"Transparent": False,
                                                                                "Retry": True,
                                                                                "Charset": "utf8"}, signature="sv"))
            ok = self.wait_transfer(str(xfer))
            emit(t="sent", to=to, ok=bool(ok))
        except Exception as e:
            emit(t="sent", to=to, ok=False, msg=str(e))

    def ofono_setup(self):
        try:
            mgr = dbus.Interface(self.sys.get_object("org.ofono", "/"), "org.ofono.Manager")
            modems = mgr.GetModems()
        except Exception:
            return False
        for path, props in modems:
            try:
                vcm = dbus.Interface(self.sys.get_object("org.ofono", path), "org.ofono.VoiceCallManager")
                self.vcm = vcm
                vcm.connect_to_signal("CallAdded", self.on_call_added)
                vcm.connect_to_signal("CallRemoved", self.on_call_removed)
                for cpath, cprops in vcm.GetCalls():
                    self.on_call_added(cpath, cprops)
                emit(t="ofono", ok=True, modem=str(path))
                return True
            except Exception:
                continue
        return False

    def on_call_added(self, path, props):
        num = str(props.get("LineIdentification", ""))
        name = self.contacts.get(norm(num), str(props.get("Name", "")) or num)
        self.calls[str(path)] = {"num": num, "name": name}
        state = str(props.get("State", "incoming"))
        emit(t="call", state=state, number=num, name=name, path=str(path))
        try:
            p = dbus.Interface(self.sys.get_object("org.ofono", path), "org.ofono.VoiceCall")
            p.connect_to_signal("PropertyChanged",
                                lambda k, v, cp=str(path): self.on_call_prop(cp, str(k), v))
        except Exception:
            pass

    def on_call_prop(self, path, key, value):
        if key != "State":
            return
        c = self.calls.get(path, {})
        emit(t="call", state=str(value), number=c.get("num", ""), name=c.get("name", ""), path=path)

    def on_call_removed(self, path):
        c = self.calls.pop(str(path), {})
        emit(t="call", state="idle", number=c.get("num", ""), name=c.get("name", ""), path=str(path))

    def call_action(self, action, number=""):
        if self.ancs and self.ancs.ready and action in ("answer", "hangup"):
            if self.ancs.call_action(action == "answer"):
                return
        try:
            if action == "answer":
                for p in list(self.calls):
                    dbus.Interface(self.sys.get_object("org.ofono", p), "org.ofono.VoiceCall").Answer()
            elif action == "hangup":
                for p in list(self.calls):
                    dbus.Interface(self.sys.get_object("org.ofono", p), "org.ofono.VoiceCall").Hangup()
            elif action == "dial" and number:
                self.vcm.Dial(number, "default")
        except Exception as e:
            emit(t="error", msg="Call: %s" % e)

    def tick(self):
        found = self.find_phone()
        if not found:
            if self.dev:
                self.dev = None
                self.close_map()
                if self.ancs:
                    self.ancs.stop()
                    self.ancs = None
                emit(t="phone", connected=False)
            return True
        path, addr, name = found
        if path != self.dev:
            self.dev, self.addr, self.name = path, addr, name
            emit(t="phone", connected=True, name=name, addr=addr)
            self.close_map()
            self.ancs = Ancs(self.sys, path, on_notif=self.remember)
            self.ancs.start()
            threading.Thread(target=self.first_sync, daemon=True).start()
            return True
        if self.ancs and not self.ancs.ready:
            self.ancs.start()
        threading.Thread(target=lambda: self.rebuild(True), daemon=True).start()
        return True

    def first_sync(self):
        self.send_history()
        self.load_contacts()
        self.rebuild(announce_new=False)

    def on_stdin(self, fd, cond):
        if cond & (GLib.IO_HUP | GLib.IO_ERR):
            os._exit(0)
        line = sys.stdin.readline()
        if not line:
            os._exit(0)
        try:
            c = json.loads(line)
        except Exception:
            return True
        k = c.get("c", "")
        if k == "refresh":
            self.send_history()
            threading.Thread(target=lambda: self.rebuild(False), daemon=True).start()
        elif k == "thread":
            threading.Thread(target=lambda: self.send_thread(c.get("id", "")), daemon=True).start()
        elif k == "send":
            threading.Thread(target=lambda: self.send_message(c.get("to", ""), c.get("text", "")), daemon=True).start()
        elif k in ("answer", "hangup", "dial"):
            self.call_action(k, c.get("number", ""))
        return True

if __name__ == "__main__":
    die_with_parent()
    ph = Phone()
    loop = GLib.MainLoop()
    ph.ofono_setup()
    GLib.io_add_watch(sys.stdin.fileno(), GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR, ph.on_stdin)
    ph.watch_bluez()
    GLib.timeout_add_seconds(2, ph.first_tick)
    GLib.timeout_add_seconds(POLL, ph.tick)
    try:
        loop.run()
    except KeyboardInterrupt:
        pass
