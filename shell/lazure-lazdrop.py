#!/usr/bin/env python3
import hashlib
import http.client
import json
import mimetypes
import os
import socket
import ssl
import struct
import subprocess
import sys
import threading
import time
import urllib.parse
import uuid
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("LAZDROP_PORT", "53317"))
GROUP = "224.0.0.167"
STATE = os.path.expanduser(os.environ.get("LAZDROP_STATE", "~/.local/state/lazure-settings/lazdrop.d"))
OPENSSL = os.environ.get("LAZDROP_OPENSSL", "openssl")
CHUNK = 256 * 1024

_out = threading.Lock()

def emit(ev, **kw):
    kw["ev"] = ev
    with _out:
        try:
            sys.stdout.write(json.dumps(kw) + "\n")
            sys.stdout.flush()
        except BrokenPipeError:
            os._exit(0)

def device_name():
    n = os.environ.get("LAZDROP_NAME", "").strip()
    if n:
        return n
    try:
        n = subprocess.run(["hostnamectl", "--pretty"], capture_output=True, text=True, timeout=2).stdout.strip()
    except Exception:
        n = ""
    return n or socket.gethostname()

def download_dir():
    d = os.environ.get("LAZDROP_DIR", "")
    if not d:
        try:
            d = subprocess.run(["xdg-user-dir", "DOWNLOAD"], capture_output=True, text=True, timeout=2).stdout.strip()
        except Exception:
            d = ""
    if not d or d == os.path.expanduser("~"):
        d = os.path.expanduser("~/Downloads")
    os.makedirs(d, exist_ok=True)
    return d

def ensure_cert():
    os.makedirs(STATE, exist_ok=True)
    cert, key = os.path.join(STATE, "cert.pem"), os.path.join(STATE, "key.pem")
    if not (os.path.exists(cert) and os.path.exists(key)):
        subprocess.run([OPENSSL, "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", key, "-out", cert,
                        "-days", "3650", "-subj", "/CN=LocalSend User"], check=True, capture_output=True)
        os.chmod(key, 0o600)
    with open(cert) as f:
        der = ssl.PEM_cert_to_DER_cert(f.read())
    return cert, key, hashlib.sha256(der).hexdigest().upper()

CERT, KEY, FP = ensure_cert()
NAME = device_name()
DL = download_dir()
INFO = {"alias": NAME, "version": "2.1", "deviceModel": "Linux", "deviceType": "desktop",
        "fingerprint": FP, "port": PORT, "protocol": "https", "download": False}

CLIENT_CTX = ssl.create_default_context()
CLIENT_CTX.check_hostname = False
CLIENT_CTX.verify_mode = ssl.CERT_NONE
CLIENT_CTX.load_cert_chain(CERT, KEY)

receiving = True
lock = threading.RLock()

devices = {}

def device_list():
    return [{"id": k, "name": d["alias"], "type": d.get("deviceType") or "desktop",
             "model": d.get("deviceModel") or "", "ip": d["ip"]}
            for k, d in sorted(devices.items(), key=lambda x: x[1]["alias"].lower())]

def add_device(info, ip):
    fp = info.get("fingerprint")
    if not fp or fp == FP or not info.get("alias"):
        return
    with lock:
        old = devices.get(fp)
        devices[fp] = {"alias": info["alias"], "ip": ip, "port": int(info.get("port") or PORT),
                       "protocol": info.get("protocol") or "https", "deviceType": info.get("deviceType"),
                       "deviceModel": info.get("deviceModel"), "seen": time.time()}
        changed = old is None or old["ip"] != ip or old["alias"] != info["alias"]
    if changed:
        emit("devices", list=device_list())

def connect(dev, timeout=10):
    if dev.get("protocol", "https") == "https":
        return http.client.HTTPSConnection(dev["ip"], dev["port"], timeout=timeout, context=CLIENT_CTX)
    return http.client.HTTPConnection(dev["ip"], dev["port"], timeout=timeout)

def post_json(dev, path, obj, timeout=10):
    c = connect(dev, timeout)
    try:
        body = json.dumps(obj).encode()
        c.request("POST", path, body=body, headers={"Content-Type": "application/json"})
        r = c.getresponse()
        data = r.read()
        return r.status, data
    finally:
        c.close()

def mcast_socket():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    if hasattr(socket, "SO_REUSEPORT"):
        s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEPORT, 1)
    s.bind(("", PORT))
    s.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, struct.pack("4sl", socket.inet_aton(GROUP), socket.INADDR_ANY))
    s.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 1)
    s.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_LOOP, 0)
    return s

def announce():
    try:
        msock.sendto(json.dumps(dict(INFO, announce=True)).encode(), (GROUP, PORT))
    except OSError:
        pass

def answer(info, ip):
    dev = {"ip": ip, "port": int(info.get("port") or PORT), "protocol": info.get("protocol") or "https"}
    try:
        post_json(dev, "/api/localsend/v2/register", INFO, timeout=3)
    except Exception:
        try:
            msock.sendto(json.dumps(dict(INFO, announce=False)).encode(), (GROUP, PORT))
        except OSError:
            pass

def mcast_loop():
    while True:
        try:
            data, addr = msock.recvfrom(65535)
            info = json.loads(data.decode("utf-8", "replace"))
        except Exception:
            continue
        if info.get("fingerprint") == FP:
            continue
        add_device(info, addr[0])
        if info.get("announce") or info.get("announcement"):
            threading.Thread(target=answer, args=(info, addr[0]), daemon=True).start()

def local_ip():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("10.255.255.255", 1))
        return s.getsockname()[0]
    except OSError:
        return None
    finally:
        s.close()

def http_sweep():
    ip = local_ip()
    if not ip:
        return
    base = ip.rsplit(".", 1)[0]

    def probe(i):
        t = f"{base}.{i}"
        if t == ip:
            return
        for proto in ("https", "http"):
            try:
                st, data = post_json({"ip": t, "port": PORT, "protocol": proto}, "/api/localsend/v2/register", INFO, timeout=0.6)
                if st == 200:
                    add_device(json.loads(data), t)
                return
            except (ssl.SSLError, http.client.HTTPException):
                continue
            except Exception:
                return

    with ThreadPoolExecutor(48) as ex:
        list(ex.map(probe, range(1, 255)))

def scan():
    with lock:
        stale = [k for k, d in devices.items() if time.time() - d["seen"] > 30]
        for k in stale:
            del devices[k]
    emit("devices", list=device_list())
    announce()

    def later():
        time.sleep(1.5)
        announce()
        if not devices:
            http_sweep()
        emit("scanned", list=device_list())
    threading.Thread(target=later, daemon=True).start()

incoming = {}

def unique_path(rel):
    rel = rel.replace("\\", "/")
    parts = [p for p in rel.split("/") if p not in ("", ".", "..")]
    if not parts:
        parts = ["file"]
    path = os.path.join(DL, *parts)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    root, ext = os.path.splitext(path)
    n = 1
    while os.path.exists(path):
        path = f"{root} ({n}){ext}"
        n += 1
    return path

class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version = "LocalSend"

    def log_message(self, *a):
        pass

    def reply(self, code, obj=None):
        body = json.dumps(obj).encode() if obj is not None else b""
        self.send_response(code)
        if obj is not None:
            self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)

    def read_body(self, limit=4 * 1024 * 1024):
        n = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(min(n, limit)) if n > 0 else b""

    def do_GET(self):
        p = urllib.parse.urlparse(self.path).path
        if p.endswith("/info"):
            return self.reply(200, {k: INFO[k] for k in ("alias", "version", "deviceModel", "deviceType", "fingerprint", "download")})
        self.reply(404)

    def do_POST(self):
        u = urllib.parse.urlparse(self.path)
        q = {k: v[0] for k, v in urllib.parse.parse_qs(u.query).items()}
        p = u.path
        try:
            if p == "/api/localsend/v2/register" or p == "/api/localsend/v1/register":
                try:
                    add_device(json.loads(self.read_body() or b"{}"), self.client_address[0])
                except ValueError:
                    pass
                return self.reply(200, {k: INFO[k] for k in ("alias", "version", "deviceModel", "deviceType", "fingerprint", "download")})
            if p == "/api/localsend/v2/prepare-upload":
                return self.prepare(q)
            if p == "/api/localsend/v2/upload":
                return self.upload(q)
            if p == "/api/localsend/v2/cancel":
                s = incoming.get(q.get("sessionId", ""))
                if s:
                    s["state"] = "cancelled"
                    s["ev"].set()
                    emit("failed", sid=s["sid"], dir="in", reason="cancelled")
                    incoming.pop(s["sid"], None)
                return self.reply(200)
            self.reply(404)
        except (BrokenPipeError, ConnectionResetError, ssl.SSLError):
            pass

    def prepare(self, q):
        try:
            data = json.loads(self.read_body())
            info, files = data["info"], data["files"]
        except (ValueError, KeyError, TypeError):
            return self.reply(400)
        if not receiving:
            return self.reply(403)
        ip = self.client_address[0]
        add_device(info, ip)
        with lock:
            if any(s["state"] in ("ask", "run") for s in incoming.values()):
                return self.reply(409)
            sid = uuid.uuid4().hex
            s = {"sid": sid, "ip": ip, "from": info.get("alias") or ip, "state": "ask", "ev": threading.Event(),
                 "files": {}, "total": 0, "recv": 0, "paths": [], "last": 0}
            for fid, f in files.items():
                s["files"][fid] = {"name": f.get("fileName") or "file", "size": int(f.get("size") or 0),
                                   "type": f.get("fileType") or "", "token": uuid.uuid4().hex, "done": False,
                                   "preview": f.get("preview")}
                s["total"] += s["files"][fid]["size"]
            incoming[sid] = s
        flist = [{"name": f["name"], "size": f["size"], "type": f["type"]} for f in s["files"].values()]
        only = list(s["files"].values())
        if len(only) == 1 and only[0]["type"].startswith("text/") and only[0]["preview"]:
            incoming.pop(sid, None)
            emit("text", sid=sid, peer=s["from"], text=only[0]["preview"])
            return self.reply(204)
        emit("incoming", sid=sid, peer=s["from"], device=info.get("deviceType") or "", files=flist, total=s["total"])
        s["ev"].wait(90)
        if s["state"] != "run":
            incoming.pop(sid, None)
            if s["state"] == "ask":
                emit("failed", sid=sid, dir="in", reason="expired")
            return self.reply(403)
        s["started"] = time.time()
        return self.reply(200, {"sessionId": sid, "files": {fid: f["token"] for fid, f in s["files"].items()}})

    def upload(self, q):
        s = incoming.get(q.get("sessionId", ""))
        if not s or s["state"] != "run":
            return self.reply(403 if s is None else 409)
        f = s["files"].get(q.get("fileId", ""))
        if not f or f["token"] != q.get("token") or self.client_address[0] != s["ip"]:
            return self.reply(403)
        path = unique_path(f["name"])
        part = path + ".part"
        ok = False
        try:
            with open(part, "wb") as out:
                for chunk in self.body_chunks():
                    if s["state"] != "run":
                        break
                    out.write(chunk)
                    s["recv"] += len(chunk)
                    now = time.time()
                    if now - s["last"] > 0.12:
                        s["last"] = now
                        emit("progress", sid=s["sid"], dir="in", done=s["recv"], total=s["total"])
                else:
                    ok = True
        except (OSError, ConnectionError, ssl.SSLError):
            ok = False
        if not ok:
            try:
                os.remove(part)
            except OSError:
                pass
            time.sleep(0.6)
            if s["state"] == "run":
                s["state"] = "failed"
                incoming.pop(s["sid"], None)
                emit("failed", sid=s["sid"], dir="in", reason="error")
            self.close_connection = True
            return self.reply(500) if s["state"] == "failed" else None
        os.replace(part, path)
        f["done"] = True
        s["paths"].append(path)
        self.reply(200)
        if all(x["done"] for x in s["files"].values()):
            s["state"] = "done"
            incoming.pop(s["sid"], None)
            emit("done", sid=s["sid"], dir="in", paths=s["paths"], total=s["total"])

    def body_chunks(self):
        if "chunked" in (self.headers.get("Transfer-Encoding") or "").lower():
            while True:
                line = self.rfile.readline()
                n = int(line.split(b";")[0].strip() or b"0", 16)
                if n == 0:
                    self.rfile.readline()
                    return
                left = n
                while left > 0:
                    b = self.rfile.read(min(CHUNK, left))
                    if not b:
                        raise ConnectionError("eof")
                    left -= len(b)
                    yield b
                self.rfile.readline()
        left = int(self.headers.get("Content-Length") or 0)
        while left > 0:
            b = self.rfile.read(min(CHUNK, left))
            if not b:
                raise ConnectionError("eof")
            left -= len(b)
            yield b

class Server(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True

    def handle_error(self, request, client_address):
        pass

    def get_request(self):
        sock, addr = self.socket.accept()
        return sock, addr

    def finish_request(self, request, client_address):
        try:
            request = SERVER_CTX.wrap_socket(request, server_side=True)
        except (ssl.SSLError, OSError):
            return
        self.RequestHandlerClass(request, client_address, self)

outgoing = {}

def collect(paths):
    files = []
    for p in paths:
        p = os.path.abspath(os.path.expanduser(p))
        if os.path.isdir(p):
            base = os.path.dirname(p.rstrip("/"))
            for root, _dirs, names in os.walk(p):
                for n in sorted(names):
                    full = os.path.join(root, n)
                    files.append((full, os.path.relpath(full, base)))
        elif os.path.isfile(p):
            files.append((p, os.path.basename(p)))
    return files

def send(sid, dev_id, paths):
    dev = devices.get(dev_id)
    if not dev:
        return emit("failed", sid=sid, dir="out", reason="gone")
    files = collect(paths)
    if not files:
        return emit("failed", sid=sid, dir="out", reason="nofiles")
    meta, local = {}, {}
    total = 0
    for full, rel in files:
        fid = uuid.uuid4().hex
        size = os.path.getsize(full)
        total += size
        meta[fid] = {"id": fid, "fileName": rel, "size": size,
                     "fileType": mimetypes.guess_type(full)[0] or "application/octet-stream", "sha256": None, "preview": None}
        local[fid] = full
    o = {"cancel": False, "remote": None, "dev": dev}
    outgoing[sid] = o
    emit("sending", sid=sid, peer=dev["alias"], files=[{"name": m["fileName"], "size": m["size"]} for m in meta.values()], total=total)
    try:
        st, data = post_json(dev, "/api/localsend/v2/prepare-upload", {"info": INFO, "files": meta}, timeout=120)
    except Exception:
        outgoing.pop(sid, None)
        return emit("failed", sid=sid, dir="out", reason="unreachable")
    if o["cancel"]:
        outgoing.pop(sid, None)
        return
    if st == 204:
        outgoing.pop(sid, None)
        return emit("done", sid=sid, dir="out", total=total)
    if st != 200:
        outgoing.pop(sid, None)
        return emit("failed", sid=sid, dir="out",
                    reason={403: "declined", 409: "busy", 401: "pin", 429: "busy"}.get(st, "error"))
    try:
        resp = json.loads(data)
        o["remote"], tokens = resp["sessionId"], resp["files"]
    except (ValueError, KeyError):
        outgoing.pop(sid, None)
        return emit("failed", sid=sid, dir="out", reason="error")
    emit("accepted", sid=sid, dir="out")
    sent, last = 0, 0
    for fid, full in local.items():
        if fid not in tokens:
            continue
        qs = urllib.parse.urlencode({"sessionId": o["remote"], "fileId": fid, "token": tokens[fid]})
        c = connect(dev, timeout=60)
        try:
            c.putrequest("POST", "/api/localsend/v2/upload?" + qs)
            c.putheader("Content-Type", "application/octet-stream")
            c.putheader("Content-Length", str(meta[fid]["size"]))
            c.endheaders()
            with open(full, "rb") as fh:
                while True:
                    if o["cancel"]:
                        raise InterruptedError()
                    b = fh.read(CHUNK)
                    if not b:
                        break
                    c.send(b)
                    sent += len(b)
                    now = time.time()
                    if now - last > 0.12:
                        last = now
                        emit("progress", sid=sid, dir="out", done=sent, total=total)
            r = c.getresponse()
            r.read()
            if r.status != 200:
                raise ConnectionError(r.status)
        except InterruptedError:
            c.close()
            try:
                post_json(dev, "/api/localsend/v2/cancel?sessionId=" + o["remote"], {}, timeout=3)
            except Exception:
                pass
            outgoing.pop(sid, None)
            return emit("failed", sid=sid, dir="out", reason="cancelled")
        except Exception:
            c.close()
            outgoing.pop(sid, None)
            return emit("failed", sid=sid, dir="out", reason="error")
        c.close()
    outgoing.pop(sid, None)
    emit("done", sid=sid, dir="out", total=total)

def command(c):
    global receiving
    k = c.get("cmd")
    if k == "receive":
        receiving = bool(c.get("on"))
    elif k == "scan":
        scan()
    elif k in ("accept", "decline"):
        s = incoming.get(c.get("sid", ""))
        if s and s["state"] == "ask":
            s["state"] = "run" if k == "accept" else "declined"
            s["ev"].set()
    elif k == "cancel":
        s = incoming.get(c.get("sid", ""))
        if s:
            s["state"] = "cancelled"
            s["ev"].set()
            incoming.pop(s["sid"], None)
            emit("failed", sid=s["sid"], dir="in", reason="cancelled")
        o = outgoing.get(c.get("sid", ""))
        if o:
            o["cancel"] = True
    elif k == "send":
        threading.Thread(target=send, args=(c.get("sid") or uuid.uuid4().hex, c.get("to"), c.get("paths") or []), daemon=True).start()

if __name__ == "__main__":
    SERVER_CTX = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    SERVER_CTX.load_cert_chain(CERT, KEY)
    try:
        httpd = Server(("0.0.0.0", PORT), Handler)
        msock = mcast_socket()
    except OSError as e:
        emit("error", reason="port", msg=str(e))
        sys.exit(2)
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    threading.Thread(target=mcast_loop, daemon=True).start()
    emit("ready", name=NAME, dir=DL)

    def announcer():
        while True:
            announce()
            time.sleep(45)
    threading.Thread(target=announcer, daemon=True).start()
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            command(json.loads(line))
        except Exception as e:
            emit("log", msg=repr(e))
    os._exit(0)
