#!/usr/bin/env python3
import json
import os
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

def die_with_parent():
    try:
        import ctypes
        import signal as _sig
        ctypes.CDLL("libc.so.6", use_errno=True).prctl(1, _sig.SIGTERM)
    except Exception:
        pass

AGENT_PATH = "/org/lazure/btagent"
CAPABILITY = "DisplayYesNo"
TIMEOUT = 60

def emit(**kw):
    sys.stdout.write(json.dumps(kw, ensure_ascii=False) + "\n")
    sys.stdout.flush()

class Rejected(dbus.DBusException):
    _dbus_error_name = "org.bluez.Error.Rejected"

class Agent(dbus.service.Object):
    def __init__(self, bus, path):
        super().__init__(bus, path)
        self.bus = bus
        self.pending = None

    def dev_name(self, device):
        try:
            p = dbus.Interface(self.bus.get_object("org.bluez", device), "org.freedesktop.DBus.Properties")
            return str(p.Get("org.bluez.Device1", "Alias"))
        except Exception:
            return str(device).split("/")[-1].replace("dev_", "").replace("_", ":")

    def ask(self, kind, device, ok, err, passkey=None):
        self.clear(answered=False)
        tid = GLib.timeout_add_seconds(TIMEOUT, self.expire)
        self.pending = (ok, err, tid)
        emit(t=kind, device=str(device), name=self.dev_name(device),
             passkey=int(passkey) if passkey is not None else None)

    def clear(self, answered=True):
        if self.pending:
            _, err, tid = self.pending
            GLib.source_remove(tid)
            if not answered:
                try:
                    err(Rejected("Replaced by a newer request"))
                except Exception:
                    pass
        self.pending = None

    def expire(self):
        if self.pending:
            _, err, _ = self.pending
            self.pending = None
            err(Rejected("Timed out"))
            emit(t="cancel")
        return False

    def answer(self, accept):
        if not self.pending:
            return
        ok, err, tid = self.pending
        GLib.source_remove(tid)
        self.pending = None
        if accept:
            ok()
        else:
            err(Rejected("Rejected by the user"))

    @dbus.service.method("org.bluez.Agent1", in_signature="", out_signature="")
    def Release(self):
        self.clear(answered=False)

    @dbus.service.method("org.bluez.Agent1", in_signature="ou", out_signature="",
                         async_callbacks=("ok", "err"))
    def RequestConfirmation(self, device, passkey, ok, err):
        self.ask("confirm", device, ok, err, passkey=passkey)

    @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="",
                         async_callbacks=("ok", "err"))
    def RequestAuthorization(self, device, ok, err):
        self.ask("authorize", device, ok, err)

    @dbus.service.method("org.bluez.Agent1", in_signature="os", out_signature="")
    def AuthorizeService(self, device, uuid):
        emit(t="service", device=str(device), name=self.dev_name(device), uuid=str(uuid))
        return

    @dbus.service.method("org.bluez.Agent1", in_signature="ouq", out_signature="")
    def DisplayPasskey(self, device, passkey, entered):
        emit(t="display", device=str(device), name=self.dev_name(device), passkey=int(passkey),
             entered=int(entered))

    @dbus.service.method("org.bluez.Agent1", in_signature="os", out_signature="")
    def DisplayPinCode(self, device, pincode):
        emit(t="display", device=str(device), name=self.dev_name(device), pin=str(pincode))

    @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="u")
    def RequestPasskey(self, device):
        emit(t="needpasskey", device=str(device), name=self.dev_name(device))
        raise Rejected("Passkey entry is not supported")

    @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="s")
    def RequestPinCode(self, device):
        emit(t="needpin", device=str(device), name=self.dev_name(device))
        return "0000"

    @dbus.service.method("org.bluez.Agent1", in_signature="", out_signature="")
    def Cancel(self):
        self.clear(answered=False)
        emit(t="cancel")

def on_stdin(fd, cond, agent):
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
    if k == "accept":
        agent.answer(True)
    elif k == "reject":
        agent.answer(False)
    return True

if __name__ == "__main__":
    die_with_parent()
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SystemBus()
    agent = Agent(bus, AGENT_PATH)
    mgr = dbus.Interface(bus.get_object("org.bluez", "/org/bluez"), "org.bluez.AgentManager1")
    try:
        mgr.RegisterAgent(AGENT_PATH, CAPABILITY)
        mgr.RequestDefaultAgent(AGENT_PATH)
        emit(t="ready")
    except dbus.DBusException as e:
        emit(t="error", msg=str(e))
        sys.exit(2)
    loop = GLib.MainLoop()
    GLib.io_add_watch(sys.stdin.fileno(), GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR, on_stdin, agent)
    try:
        loop.run()
    finally:
        try:
            mgr.UnregisterAgent(AGENT_PATH)
        except Exception:
            pass
