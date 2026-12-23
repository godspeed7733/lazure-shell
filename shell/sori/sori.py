#!/usr/bin/env python3
import argparse, shutil, json, os, queue, re, signal, subprocess, sys, tarfile, tempfile, threading, time, urllib.request, wave

import numpy as np
import sherpa_onnx as so

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import intents
import brain
import wake

HOME = os.path.expanduser("~")
DATA = os.path.join(os.environ.get("XDG_DATA_HOME", HOME + "/.local/share"), "sori")
MODELS_DEFAULT = os.path.join(DATA, "models")
MODELS = MODELS_DEFAULT
STATE = os.path.join(HOME, ".local/state/lazure-settings")
CFG_PATH = os.path.join(STATE, "sori.json")
REL = "https://github.com/k2-fsa/sherpa-onnx/releases/download"
SR = 16000

PERSONAL = os.path.join(DATA, "personal-wake.npz")
DEFAULT_CFG = {
    "listen": True,
    "sensitivity": 0.5,
    "voice": True,
    "voiceGender": "female",
    "modelDir": "",
    "voiceIsolation": True,
    "lang": "auto",
    "apiKey": "",
    "model": "claude-haiku-5-5",
}

OWW = "https://github.com/dscripka/openWakeWord/releases/download/v0.5.1"
MODEL_FILES = {
    "wake-mel": (f"{OWW}/melspectrogram.onnx", None, None),
    "wake-emb": (f"{OWW}/embedding_model.onnx", None, None),
    "vad": (f"{REL}/asr-models/silero_vad.onnx", None, None),
    "small": (f"{REL}/asr-models/sherpa-onnx-whisper-small.tar.bz2", "sherpa-onnx-whisper-small",
              ["small-encoder.int8.onnx", "small-decoder.int8.onnx", "small-tokens.txt"]),
}
VOICES = {
    "female": {"hu": "vits-piper-hu_HU-anna-medium", "en": "vits-piper-en_US-amy-medium", "de": "vits-piper-de_DE-ramona-low"},
    "male":   {"hu": "vits-piper-hu_HU-imre-medium", "en": "vits-piper-en_US-ryan-medium", "de": "vits-piper-de_DE-thorsten-medium"},
}
for _g, _vs in VOICES.items():
    for _l, _d in _vs.items():
        MODEL_FILES[f"tts-{_g}-{_l}"] = (f"{REL}/tts-models/{_d}.tar.bz2", _d, None)

def voice_models(cfg):
    g = cfg.get("voiceGender") if cfg.get("voiceGender") in VOICES else "female"
    return [f"tts-{g}-{l}" for l in ("hu", "en", "de")]

NAME_RE = r"(?:s|sz|sh|z|ts|c|ß)[oóöő]u?r+(?:i|í|y|ie|ee|é|e|ri)"
STRIP_RE = re.compile(r"^\W*(?:(?:hey|hej|hé|hei|szia|szija|sziasztok|sziasz|see ya|sia|cia|hallo|hello|halló|helló|hi|hoi)[\s,!.\-]*)?"
                      + NAME_RE + r"\b[\s,!.\-]*", re.I | re.U)

def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)

def load_cfg():
    c = json.loads(json.dumps(DEFAULT_CFG))
    try:
        with open(CFG_PATH) as f:
            u = json.load(f)
        for k, v in u.items():
            if isinstance(v, dict) and isinstance(c.get(k), dict):
                c[k].update(v)
            else:
                c[k] = v
    except Exception:
        pass
    return c

class UI:
    def __init__(self, dry=False):
        self.dry = dry
        self.fd = None
        self.path = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "sori-ui.fifo")

    def _write(self, line):
        if self.dry:
            return False
        try:
            if self.fd is None:
                if not os.path.exists(self.path):
                    os.mkfifo(self.path, 0o600)
                self.fd = os.open(self.path, os.O_WRONLY | os.O_NONBLOCK)
            os.write(self.fd, (line.replace("\n", " ") + "\n").encode())
            return True
        except OSError:
            if self.fd is not None:
                try:
                    os.close(self.fd)
                except OSError:
                    pass
            self.fd = None
            return False

    def level(self, v):
        self._write(f"level\t{v:.2f}")

    def send(self, fn, *args):
        if self.dry:
            log("UI", fn, *args)
            return
        try:
            subprocess.Popen(["lazure-ipc", "sori", fn, *[str(a) for a in args]],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except Exception as e:
            log("ui error", e)

    def state(self, st, text=""):
        if self.dry:
            log("UI state", st, text)
            return
        if not self._write(f"state\t{st}\t{text}"):
            self.send("state", st, text)

_TAG = re.compile(r"\[[^\]]*\]|\([^)]*\)|♪+|^[-–\s]+")

def clean_transcript(t):
    t = _TAG.sub(" ", t or "").strip()
    w = re.findall(r"\w+", t.lower())
    for n in range(1, 7):
        grams = [" ".join(w[i:i + n]) for i in range(0, max(0, len(w) - n + 1))]
        if grams and max(grams.count(g) for g in set(grams)) >= 3 and len(w) >= 3 * n + 2:
            return ""
    return re.sub(r"\s+", " ", t)

def use_model_dir(cfg, ui):
    global MODELS
    d = os.path.expanduser((cfg.get("modelDir") or "").strip()) or MODELS_DEFAULT
    if d == MODELS_DEFAULT:
        os.makedirs(d, exist_ok=True)
    warned = False
    while True:
        parent = os.path.dirname(d.rstrip("/")) or "/"
        if os.path.isdir(d) or (os.path.isdir(parent) and os.access(parent, os.W_OK)):
            break
        if not warned:
            log("model folder not available, waiting:", d)
            ui.state("error", f"model-dir|{d}")
            warned = True
        time.sleep(15)
    MODELS = d
    log("models:", MODELS)

def ensure_models(ui, names):
    import shutil
    os.makedirs(MODELS, exist_ok=True)
    for n in names:
        url, folder, keep = MODEL_FILES[n]
        target = os.path.join(MODELS, folder) if folder else os.path.join(MODELS, os.path.basename(url))
        if os.path.exists(target) and (not keep or all(os.path.exists(os.path.join(target, k)) for k in keep)):
            continue
        warned = False
        while shutil.disk_usage(MODELS).free < 1.2e9:
            if not warned:
                log("not enough space in", MODELS)
                ui.state("error", f"no-space|{MODELS}")
                warned = True
            time.sleep(30)
        log("downloading", n, url)
        ui.state("download", n)
        tmp = target + ".part"
        try:
            with urllib.request.urlopen(url, timeout=60) as r, open(tmp, "wb") as f:
                total = int(r.headers.get("Content-Length") or 0)
                got, last = 0, 0
                while True:
                    b = r.read(1 << 20)
                    if not b:
                        break
                    f.write(b)
                    got += len(b)
                    if total and got * 100 // total >= last + 10:
                        last = got * 100 // total
                        ui.state("download", f"{n} {last}%")
            if not folder:
                os.replace(tmp, target)
                continue
            with tarfile.open(tmp, "r:bz2") as t:
                members = [m for m in t.getmembers()
                           if keep is None or os.path.basename(m.name) in keep]
                t.extractall(MODELS, members=members, filter="data") if sys.version_info >= (3, 12) else t.extractall(MODELS, members=members)
            os.remove(tmp)
        except Exception as e:
            log("download failed", n, e)
            ui.state("error", f"download {n}: {e}")
            try:
                os.remove(tmp)
            except OSError:
                pass
            raise

def m(*p):
    return os.path.join(MODELS, *p)

class Mic:
    def __init__(self, wav=None, isolate=lambda: True):
        self.q = queue.Queue(maxsize=200)
        self.wav = wav
        self.isolate = isolate
        self.proc = None
        threading.Thread(target=self._run, daemon=True).start()

    def _run(self):
        if self.wav:
            import soundfile as sf
            x, sr = sf.read(self.wav, dtype="float32")
            if x.ndim > 1:
                x = x.mean(axis=1)
            if sr != SR:
                n = int(len(x) * SR / sr)
                x = np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), x).astype(np.float32)
            x = np.concatenate([np.zeros(SR // 2, np.float32), x, np.zeros(SR * 3, np.float32)])
            for i in range(0, len(x), 1600):
                self.q.put(x[i:i + 1600])
                time.sleep(0.02)
            self.q.put(None)
            return
        while True:
            try:
                src = self.isolated_source() if self.isolate() else None
                if shutil.which("parec"):
                    cmd = ["parec", "--raw", "--format=s16le", f"--rate={SR}", "--channels=1", "--latency-msec=50",
                           "--client-name=Sori", "--stream-name=Sori"] + ([f"--device={src}"] if src else [])
                else:
                    cmd = ["pw-record", "--rate", str(SR), "--channels", "1", "--format", "s16",
                           "--media-category", "Capture", "--media-role", "Communication"] + (["--target", src] if src else []) + ["-"]
                log("mic:", src or "default", "via", cmd[0])
                self.proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
                first = True
                rest = b""
                while True:
                    b = self.proc.stdout.read(3200)
                    if not b:
                        break
                    if first:
                        first = False
                        b = self._skip_header(b)
                    b = rest + b
                    if len(b) % 2:
                        rest, b = b[-1:], b[:-1]
                    else:
                        rest = b""
                    self.q.put(np.frombuffer(b, dtype="<i2").astype(np.float32) / 32768.0)
            except Exception as e:
                log("mic error", e)
            time.sleep(2)

    @staticmethod
    def _skip_header(b):
        if b[:4] == b"RIFF" and b[8:12] == b"WAVE":
            i = b.find(b"data")
            if i >= 0:
                return b[i + 8:]
        return b

    @staticmethod
    def isolated_source():
        try:
            out = subprocess.run(["pw-cli", "ls", "Node"], capture_output=True, text=True, timeout=3).stdout
        except Exception:
            return None
        for name in ("rnnoise_source", "effect_input.rnnoise", "noise_suppression_source", "echo-cancel-source"):
            if f'node.name = "{name}"' in out:
                return name
        return None

    def restart(self):
        p = self.proc
        if p and p.poll() is None:
            p.terminate()

class Speaker:
    def __init__(self, cfg, dry=False):
        self.cfg = cfg
        self.dry = dry
        self.tts = {}
        self.busy = threading.Event()

    def _voice(self, lang):
        lang = lang if lang in ("hu", "en", "de") else "hu"
        if lang not in self.tts:
            g = self.cfg.get("voiceGender") if self.cfg.get("voiceGender") in VOICES else "female"
            d = VOICES[g][lang]
            if not os.path.isdir(m(d)):
                d = next((v[lang] for v in VOICES.values() if os.path.isdir(m(v[lang]))), d)
            onnx = [f for f in os.listdir(m(d)) if f.endswith(".onnx")][0]
            cfg = so.OfflineTtsConfig(model=so.OfflineTtsModelConfig(
                vits=so.OfflineTtsVitsModelConfig(model=m(d, onnx), tokens=m(d, "tokens.txt"), data_dir=m(d, "espeak-ng-data")),
                num_threads=2))
            self.tts[lang] = so.OfflineTts(cfg)
        return self.tts[lang]

    def say(self, text, lang):
        if not text:
            return
        a = self._voice(lang).generate(text, sid=0, speed=1.05)
        x = np.clip(np.array(a.samples, dtype=np.float32), -1, 1)
        if self.dry:
            log("SAY", lang, text)
            return
        fd, path = tempfile.mkstemp(suffix=".wav")
        os.close(fd)
        with wave.open(path, "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(a.sample_rate)
            w.writeframes((x * 32767).astype(np.int16).tobytes())
        self.busy.set()
        try:
            subprocess.run(["pw-play", "--media-role", "Assistant", path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        finally:
            self.busy.clear()
            os.remove(path)

    def unload(self):
        self.tts.clear()

def chime(kind, dry=False):
    if dry:
        return
    sr = 24000
    f0, f1 = (660, 990) if kind == "wake" else (880, 587)
    t = np.linspace(0, 0.16, int(sr * 0.16), False)
    f = np.linspace(f0, f1, len(t))
    x = 0.18 * np.sin(2 * np.pi * np.cumsum(f) / sr) * np.hanning(len(t))
    fd, path = tempfile.mkstemp(suffix=".wav")
    os.close(fd)
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
        w.writeframes((x * 32767).astype(np.int16).tobytes())
    subprocess.Popen(["sh", "-c", 'pw-play "$1"; rm -f "$1"', "_", path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

class Recognizers:
    def __init__(self, cfg):
        self.cfg = cfg
        self.small = {}
        self.small_used = 0.0
        self.lock = threading.Lock()

    def vad(self):
        c = so.VadModelConfig()
        c.silero_vad.model = m("silero_vad.onnx")
        c.silero_vad.threshold = 0.5
        c.silero_vad.min_silence_duration = 0.6
        c.silero_vad.min_speech_duration = 0.25
        c.silero_vad.max_speech_duration = 12
        c.sample_rate = SR
        c.num_threads = 1
        return so.VoiceActivityDetector(c, buffer_size_in_seconds=30)

    def _whisper(self, name, lang):
        d = f"sherpa-onnx-whisper-{name}"
        return so.OfflineRecognizer.from_whisper(
            encoder=m(d, f"{name}-encoder.int8.onnx"), decoder=m(d, f"{name}-decoder.int8.onnx"),
            tokens=m(d, f"{name}-tokens.txt"), language=lang, task="transcribe", num_threads=max(2, (os.cpu_count() or 4) // 2))

    def _get(self, lang):
        if lang not in self.small:
            t0 = time.time()
            self.small[lang] = self._whisper("small", lang)
            log("whisper small loaded", lang or "auto", round(time.time() - t0, 1), "s")
        return self.small[lang]

    def transcribe(self, audio, pref="auto"):
        with self.lock:
            fixed = pref if pref in ("hu", "en", "de") else ""
            rec = self._get(fixed)
            self.small_used = time.time()
            audio = audio - float(np.mean(audio)) if len(audio) else audio
            pk = float(np.percentile(np.abs(audio), 99.5)) if len(audio) else 0.0
            if 1e-4 < pk < 0.5:
                audio = np.clip(audio * min(8.0, 0.5 / pk), -1, 1)
            x = np.concatenate([np.zeros(SR // 4, np.float32), audio, np.zeros(SR, np.float32)])
            s = rec.create_stream()
            s.accept_waveform(SR, x)
            rec.decode_stream(s)
            txt, lang = s.result.text.strip(), (getattr(s.result, "lang", "") or "").strip("<|>")
            if fixed:
                return txt, fixed
            if lang not in ("hu", "en", "de"):
                hu = self._get("hu")
                s = hu.create_stream(); s.accept_waveform(SR, x); hu.decode_stream(s)
                txt, lang = s.result.text.strip(), "hu"
            return txt, lang

    def maybe_unload(self, idle=120):
        with self.lock:
            if self.small and time.time() - self.small_used > idle:
                self.small = {}
                log("whisper small unloaded")
                return True
        return False

class Sori:
    def __init__(self, args):
        self.args = args
        self.cfg = load_cfg()
        self.ui = UI(args.dry)
        self.spk = Speaker(self.cfg, args.dry)
        self.rec = Recognizers(self.cfg)
        self.manual = threading.Event()
        self.convo = []
        self.convo_t = 0.0
        self.enroll_req = threading.Event()
        self.brain = brain.Brain(self.cfg, log)
        self.wake = None
        self.cfg_mtime = None

    def _reload_cfg(self):
        try:
            mt = os.path.getmtime(CFG_PATH)
        except OSError:
            mt = 0
        if mt != self.cfg_mtime:
            self.cfg_mtime = mt
            old_voice, old_dir, old_iso = self.cfg.get("voiceGender"), self.cfg.get("modelDir"), self.cfg.get("voiceIsolation", True)
            self.cfg.clear(); self.cfg.update(load_cfg())
            if self.wake and self.cfg.get("voiceIsolation", True) != old_iso and getattr(self, "_mic", None):
                self._mic.restart()
            if self.wake and (self.cfg.get("modelDir") or "") != (old_dir or ""):
                log("model folder changed -> restart")
                os.execv(sys.executable, sys.orig_argv)
            if self.wake and self.cfg.get("voiceGender") != old_voice:
                self.spk.unload()
                threading.Thread(target=self._fetch_voices, daemon=True).start()
            if self.wake:
                self.wake.set_sensitivity(self.cfg.get("sensitivity", 0.5))
            log("config", {k: v for k, v in self.cfg.items() if k != "apiKey"}, "key:", bool(self.cfg.get("apiKey")))

    def _fetch_voices(self):
        try:
            ensure_models(self.ui, voice_models(self.cfg))
            self.ui.state("idle")
        except Exception:
            pass

    def _new_wake(self):
        self.wake = wake.WakeDetector(MODELS, personal_path=PERSONAL, sensitivity=self.cfg.get("sensitivity", 0.5))

    def run(self):
        use_model_dir(self.cfg, self.ui)
        ensure_models(self.ui, ["wake-mel", "wake-emb", "vad", "small"] + voice_models(self.cfg))
        self._new_wake()
        self.ui.state("idle")
        mic = Mic(self.args.wav, isolate=lambda: self.cfg.get("voiceIsolation", True))
        self._mic = mic
        ring = np.zeros(0, np.float32)
        n = 0
        log("ready")
        while True:
            try:
                chunk = mic.q.get(timeout=1.0)
            except queue.Empty:
                chunk = np.zeros(0, np.float32)
            if chunk is None:
                log("input ended")
                return
            n += 1
            if n % 20 == 0 or not len(chunk):
                self._reload_cfg()
                if self.rec.maybe_unload():
                    self.spk.unload()
            if self.enroll_req.is_set():
                self.enroll_req.clear()
                self.enroll(mic)
                self._new_wake(); ring = np.zeros(0, np.float32)
                continue
            if self.manual.is_set():
                self.manual.clear()
                self.drain(mic)
                self.converse(np.zeros(0, np.float32), "manual", mic)
                self.drain(mic)
                self.wake.reset(); ring = np.zeros(0, np.float32)
                continue
            if not len(chunk) or self.spk.busy.is_set() or not self.cfg.get("listen", True):
                continue
            ring = np.concatenate([ring, chunk])[-SR * 3:]
            if self.wake.push(chunk):
                log("wake", round(self.wake.last, 2))
                self.converse(ring[-int(SR * 0.25):], "wake", mic)
                self.drain(mic)
                self.wake.reset(); ring = np.zeros(0, np.float32)

    ENROLL = [("Hey Sori", "en"), ("Szia Sori", "hu"), ("Hallo Sori", "de")] * 2

    def enroll(self, mic):
        f = wake.Features(MODELS)
        temps = []
        for i, (phrase, lang) in enumerate(self.ENROLL):
            self.ui.state("enroll", f"{i + 1}/{len(self.ENROLL)}|{phrase}")
            while not mic.q.empty():
                mic.q.get_nowait()
            audio, heard = self.record_utterance(mic, np.zeros(0, np.float32), max_s=4.0, wait_s=6.0)
            if not heard:
                self.ui.state("error", "enroll-timeout")
                return
            e = np.abs(audio); th = e.max() * 0.05; idx = np.where(e > th)[0]
            seg = audio[max(0, idx[0] - 1600): idx[-1] + 1600]
            x = np.concatenate([np.zeros(SR, np.float32), seg, np.zeros(SR // 4, np.float32)])
            emb = f.embed_clip((np.clip(x, -1, 1) * 32767).astype(np.int16))
            nfr = min(16, max(4, int(len(seg) / 1280) + 2))
            temps.append(emb[-nfr:])
            chime("done", self.args.dry)
        os.makedirs(DATA, exist_ok=True)
        np.savez(PERSONAL, *temps)
        log("enrolled", len(temps))
        self.ui.state("enroll", "done")

    def record_utterance(self, mic, pre, max_s=9.0, wait_s=4.0):
        vad = self.rec.vad()
        buf = [pre] if len(pre) else []
        segs = []
        heard = len(pre) > SR * 0.3
        silent = 0
        t0 = time.time()
        why_end = "timeout"
        if len(pre):
            vad.accept_waveform(pre)
        while time.time() - t0 < max_s:
            try:
                c = mic.q.get(timeout=1.0)
            except queue.Empty:
                continue
            if c is None:
                why_end = "input-end"
                break
            buf.append(c)
            rms = float(np.sqrt(np.mean(c * c)) + 1e-9)
            self.ui.level(min(1.0, max(0.0, (20 * np.log10(rms) + 50) / 38)))
            vad.accept_waveform(c)
            if vad.is_speech_detected():
                heard, silent = True, 0
            else:
                silent += len(c)
            while not vad.empty():
                segs.append((vad.front.start, len(vad.front.samples)))
                vad.pop()
            if heard and silent > SR * 0.8:
                why_end = "silence"
                break
            if not heard and time.time() - t0 > wait_s:
                why_end = "no-speech"
                break
        self.ui.level(0)
        vad.flush()
        while not vad.empty():
            segs.append((vad.front.start, len(vad.front.samples)))
            vad.pop()
        raw = np.concatenate(buf) if buf else np.zeros(0, np.float32)
        spans = []
        for st, n in segs:
            a, b = max(0, st - int(SR * 0.35)), min(len(raw), st + n + int(SR * 0.25))
            if spans and a <= spans[-1][1]:
                spans[-1][1] = max(spans[-1][1], b)
            else:
                spans.append([a, b])
        gap = np.zeros(int(SR * 0.15), np.float32)
        speech = np.concatenate([x for a, b in spans for x in (raw[a:b], gap)]) if spans else np.zeros(0, np.float32)
        use = speech if len(speech) > SR * 0.3 else raw
        if not segs and why_end != "no-speech":
            heard = heard and len(raw) > SR * 0.3
        pk = float(np.abs(raw).max()) if len(raw) else 0.0
        rms = float(np.sqrt(np.mean(raw * raw))) if len(raw) else 0.0
        log(f"rec {len(raw) / SR:.1f}s end={why_end} speech={len(speech) / SR:.1f}s in {len(segs)} seg "
            f"peak={20 * np.log10(pk + 1e-9):.0f}dB rms={20 * np.log10(rms + 1e-9):.0f}dB")
        self._save_debug(raw)
        return use, heard

    def _save_debug(self, x):
        if self.args.dry or not len(x):
            return
        try:
            p = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "sori-last.wav")
            with wave.open(p, "wb") as w:
                w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
                w.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())
        except Exception:
            pass

    def converse(self, pre, why, mic=None):
        mic = mic or getattr(self, "_mic", None)
        chime("wake", self.args.dry)
        self.ui.state("listening")
        audio, heard = self.record_utterance(mic, pre, wait_s=5.0) if mic else (pre, len(pre) > 0)
        text, lang = ("", "hu")
        if heard:
            self.ui.state("thinking")
            text, lang = self.rec.transcribe(audio, self.cfg.get("lang", "auto"))
        text = clean_transcript(text)
        cmd = STRIP_RE.sub("", text).strip(" ,.!?") if text else ""
        log("heard", repr(text), lang, "->", repr(cmd))
        if not cmd and heard and why != "manual":
            self.ui.state("listening", "")
            self.spk.say(intents.T("yes?", lang), lang)
            self.drain(mic)
            audio, heard = self.record_utterance(mic, np.zeros(0, np.float32), wait_s=5.0)
            if heard:
                self.ui.state("thinking")
                text, lang = self.rec.transcribe(audio, self.cfg.get("lang", "auto"))
                cmd = STRIP_RE.sub("", text).strip(" ,.!?")
        if not cmd:
            self.ui.state("idle")
            return
        self.ui.state("heard", cmd)
        try:
            res = intents.handle(cmd, lang, self.cfg, dry=self.args.dry, ask=self.ask_llm)
        except Exception as e:
            log("intent error", e)
            res = intents.Result(intents.T("error", lang), lang)
        self.ui.state("answer", res.text)
        if self.cfg.get("voice", True) and res.speak:
            self.spk.say(res.speak, res.lang)
        self.drain(mic)
        if res.text.rstrip().endswith("?") and why != "follow" and mic:
            return self.converse(np.zeros(0, np.float32), "follow", mic)
        chime("done", self.args.dry)
        self.ui.state("done", res.text)

    def drain(self, mic):
        if not mic or self.args.wav:
            return
        time.sleep(0.15)
        while not mic.q.empty():
            try:
                mic.q.get_nowait()
            except queue.Empty:
                break

    def ask_llm(self, text, lang):
        self.ui.state("thinking", text)
        return self.brain.ask(text, lang)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--wav", help="mikrofon helyett ez a fájl (teszt)")
    ap.add_argument("--dry", action="store_true", help="műveletek és hang csak naplózva")
    ap.add_argument("--debug", action="store_true")
    ap.add_argument("--forget-voice", action="store_true", help="a saját hangminták törlése")
    args = ap.parse_args()
    if args.forget_voice:
        try:
            os.remove(PERSONAL)
        except OSError:
            pass
        return
    s = Sori(args)
    signal.signal(signal.SIGUSR1, lambda *_: s.manual.set())
    signal.signal(signal.SIGUSR2, lambda *_: s.enroll_req.set())
    signal.signal(signal.SIGTERM, lambda *_: (s.ui.state("off"), sys.exit(0)))
    s.run()

if __name__ == "__main__":
    main()
