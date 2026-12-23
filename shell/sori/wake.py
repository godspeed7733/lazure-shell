import os
import numpy as np
import onnxruntime as ort

HERE = os.path.dirname(os.path.abspath(__file__))

def _sess(path):
    o = ort.SessionOptions()
    o.intra_op_num_threads = 1
    o.inter_op_num_threads = 1
    return ort.InferenceSession(path, sess_options=o, providers=["CPUExecutionProvider"])

class Features:
    def __init__(self, models):
        self.mel = _sess(os.path.join(models, "melspectrogram.onnx"))
        self.emb = _sess(os.path.join(models, "embedding_model.onnx"))
        self.reset()

    def reset(self):
        self.raw = np.zeros(0, np.int16)
        self.acc = 0
        self.melbuf = np.ones((76, 32), np.float32)
        self.feat = np.zeros((0, 96), np.float32)
        self.n_new = 0

    def _mel(self, x):
        out = self.mel.run(None, {"input": x.astype(np.float32)[None, :]})[0]
        return np.squeeze(out) / 10 + 2

    def embed_clip(self, x16):
        x16 = np.concatenate([x16, np.zeros((-len(x16)) % 1280, np.int16)])
        spec = self._mel(x16)
        wins = [spec[i:i + 76] for i in range(0, spec.shape[0], 8) if spec[i:i + 76].shape[0] == 76]
        if not wins:
            return np.zeros((0, 96), np.float32)
        b = np.array(wins, np.float32)[:, :, :, None]
        return self.emb.run(None, {"input_1": b})[0].reshape(len(wins), 96)

    def push(self, x16):
        self.raw = np.concatenate([self.raw, x16])[-16000 * 4:]
        self.acc += len(x16)
        new = 0
        if self.acc >= 1280:
            left = self.acc % 1280
            n = self.acc - left
            end = len(self.raw) - left
            spec = self._mel(self.raw[max(0, end - (n + 480)):end])
            self.melbuf = np.vstack([self.melbuf, spec])[-970:]
            k = n // 1280
            for i in range(k - 1, -1, -1):
                end = len(self.melbuf) - 8 * i
                w = self.melbuf[end - 76:end]
                if w.shape[0] == 76:
                    e = self.emb.run(None, {"input_1": w[None, :, :, None].astype(np.float32)})[0].reshape(1, 96)
                    self.feat = np.vstack([self.feat, e])[-64:]
                    new += 1
            self.acc %= 1280
        return new

    def window(self, n=16):
        return self.feat[-n:] if len(self.feat) >= n else None

class Net:
    def __init__(self, path):
        z = np.load(path)
        self.mean, self.std = z["mean"], z["std"]
        self.layers = []
        i = 0
        while f"W{i}" in z:
            self.layers.append((z[f"W{i}"].astype(np.float32), z[f"b{i}"].astype(np.float32)))
            i += 1

    def __call__(self, x):
        h = (x.reshape(len(x), -1) - self.mean) / self.std
        for j, (W, b) in enumerate(self.layers):
            h = h @ W + b
            if j < len(self.layers) - 1:
                h = np.maximum(h, 0)
        return 1 / (1 + np.exp(-np.clip(h[:, 0], -40, 40)))

class Personal:
    def __init__(self, path):
        self.t = []
        if os.path.exists(path):
            z = np.load(path)
            self.t = [z[k] for k in z.files]

    def __bool__(self):
        return bool(self.t)

    def score(self, w):
        if not self.t:
            return 0.0
        a = w / (np.linalg.norm(w, axis=1, keepdims=True) + 1e-9)
        best = 0.0
        for t in self.t:
            b = t / (np.linalg.norm(t, axis=1, keepdims=True) + 1e-9)
            for s in range(4):
                n = min(len(b), len(a) - s)
                if n < 4:
                    continue
                aa = a[len(a) - s - n:len(a) - s]
                best = max(best, float((aa * b[-n:]).sum(1).mean()))
        return best

class WakeDetector:
    def __init__(self, models, net_path=None, personal_path=None, sensitivity=0.5):
        self.f = Features(models)
        self.net = Net(net_path or os.path.join(HERE, "sori-wake.npz"))
        self.personal = Personal(personal_path) if personal_path else Personal("")
        self.set_sensitivity(sensitivity)
        self.hits = 0
        self.cool = 0
        self.last = 0.0

    def set_sensitivity(self, s):
        s = min(1.0, max(0.0, float(s)))
        self.thr = 0.5
        self.need = 4 - int(round(s * 2))

    def reset(self):
        self.f.reset()
        self.hits = 0
        self.cool = 12

    def push(self, chunk_f32):
        x16 = (np.clip(chunk_f32, -1, 1) * 32767).astype(np.int16)
        n = self.f.push(x16)
        fired = False
        for _ in range(n):
            if self.cool > 0:
                self.cool -= 1
                continue
            w = self.f.window()
            if w is None:
                continue
            p = float(self.net(w[None])[0])
            if self.personal:
                ps = self.personal.score(w)
                p = min(1.0, p + max(0.0, ps - 0.80) * 2.5) if ps > 0.80 else p * 0.9
            self.last = p
            self.hits = self.hits + 1 if p >= self.thr else 0
            if self.hits >= self.need:
                fired = True
                self.hits = 0
                self.cool = 20
        return fired
