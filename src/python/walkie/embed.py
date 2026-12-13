"""Sentence embeddings for IRIS Vector Search.

Default: all-MiniLM-L6-v2 (Apache-2.0) as ONNX, run with onnxruntime + tokenizers
(384 dims, mean pooling, L2 normalised). The installer downloads the two model files
once, pinned to one Hugging Face revision.

Fallback: a hashing embedder (word and character 3-gram features, signed feature
hashing into 384 dims). It needs no download and no extra package, so the assistant
still works offline; it is weaker on paraphrases. The embedder in use is shown on the
page and stored with every trace.
"""

import hashlib
import math
import os
import re

DIM = 384
MODEL_REPO = "sentence-transformers/all-MiniLM-L6-v2"
MODEL_REVISION = "1110a243fdf4706b3f48f1d95db1a4f5529b4d41"
MODEL_FILES = {"model.onnx": "onnx/model.onnx", "tokenizer.json": "tokenizer.json"}

_WORD = re.compile(r"[a-z0-9]+")


def _normalise(vec):
    n = math.sqrt(sum(x * x for x in vec))
    return [x / n for x in vec] if n else vec


class HashEmbedder:
    name = "hashing-384 (fallback)"

    def _features(self, text):
        words = _WORD.findall(text.lower())
        for w in words:
            yield "w:" + w, 1.0
            padded = "#" + w + "#"
            for i in range(len(padded) - 2):
                yield "c:" + padded[i:i + 3], 0.5
        for a, b in zip(words, words[1:]):
            yield "b:" + a + "_" + b, 0.7

    def embed(self, texts):
        out = []
        for t in texts:
            v = [0.0] * DIM
            for feat, w in self._features(t):
                h = hashlib.md5(feat.encode()).digest()
                idx = int.from_bytes(h[:4], "little") % DIM
                v[idx] += w if h[4] & 1 else -w
            out.append(_normalise(v))
        return out


class OnnxEmbedder:
    name = "all-MiniLM-L6-v2 (onnx)"

    def __init__(self, model_dir):
        import numpy as np
        import onnxruntime as ort
        from tokenizers import Tokenizer

        self.np = np
        opts = ort.SessionOptions()
        opts.intra_op_num_threads = 2
        opts.log_severity_level = 3
        self.session = ort.InferenceSession(os.path.join(model_dir, "model.onnx"), opts, providers=["CPUExecutionProvider"])
        self.inputs = {i.name for i in self.session.get_inputs()}
        self.tok = Tokenizer.from_file(os.path.join(model_dir, "tokenizer.json"))
        self.tok.enable_truncation(max_length=256)
        self.tok.enable_padding(pad_id=0, pad_token="[PAD]")

    def embed(self, texts):
        np = self.np
        out = []
        for start in range(0, len(texts), 32):
            batch = self.tok.encode_batch(list(texts[start:start + 32]))
            ids = np.array([e.ids for e in batch], dtype=np.int64)
            mask = np.array([e.attention_mask for e in batch], dtype=np.int64)
            feed = {"input_ids": ids, "attention_mask": mask}
            if "token_type_ids" in self.inputs:
                feed["token_type_ids"] = np.zeros_like(ids)
            hidden = self.session.run(None, feed)[0]
            m = mask[..., None].astype(np.float32)
            pooled = (hidden * m).sum(axis=1) / np.clip(m.sum(axis=1), 1e-9, None)
            pooled = pooled / np.clip(np.linalg.norm(pooled, axis=1, keepdims=True), 1e-9, None)
            out.extend(pooled.astype(float).tolist())
        return out


_cache = {}


def get(model_dir=None):
    """The best embedder available. Cached per process."""
    key = model_dir or ""
    if key in _cache:
        return _cache[key]
    emb = None
    if model_dir and all(os.path.exists(os.path.join(model_dir, f)) for f in MODEL_FILES):
        try:
            emb = OnnxEmbedder(model_dir)
        except Exception:  # onnxruntime/tokenizers missing or model unreadable
            emb = None
    if emb is None:
        emb = HashEmbedder()
    _cache[key] = emb
    return emb


def download(model_dir, timeout=120):
    """Fetch the pinned model files into model_dir (skips files already there)."""
    import urllib.request

    os.makedirs(model_dir, exist_ok=True)
    got = []
    for local, remote in MODEL_FILES.items():
        path = os.path.join(model_dir, local)
        if os.path.exists(path) and os.path.getsize(path) > 0:
            continue
        url = "https://huggingface.co/%s/resolve/%s/%s" % (MODEL_REPO, MODEL_REVISION, remote)
        req = urllib.request.Request(url, headers={"User-Agent": "sco-walkie/1.0"})
        with urllib.request.urlopen(req, timeout=timeout) as r, open(path + ".part", "wb") as f:
            while True:
                chunk = r.read(1 << 20)
                if not chunk:
                    break
                f.write(chunk)
        os.replace(path + ".part", path)
        got.append(local)
    return got


def to_vector_literal(vec):
    """IRIS TO_VECTOR() input: comma separated floats."""
    return ",".join("%.6f" % x for x in vec)
