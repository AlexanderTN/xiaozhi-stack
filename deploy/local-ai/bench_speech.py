"""Benchmark the local speech server: TTS latency/RTF per voice, then ASR accuracy on
(a) the Vietnamese test wavs shipped with the Zipformer models and (b) a TTS->ASR round trip.

  .venv\\Scripts\\python.exe bench_speech.py [http://127.0.0.1:8090] [voice]
"""
import io
import json
import re
import sys
import time
import unicodedata
import urllib.request
import uuid
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import resample_poly

BASE = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8090"
VOICE = sys.argv[2] if len(sys.argv) > 2 else None
HERE = Path(__file__).resolve().parent

SENTENCES = [
    "Xin chào, mình là Tâm, rất vui được trò chuyện với bạn.",
    "Hôm nay trời Hà Nội nắng nhẹ, nhiệt độ khoảng hai mươi lăm độ.",
    "Bạn có muốn nghe một bài hát vui nhộn không?",
    "Bầu trời có màu xanh vì ánh sáng xanh bị tán xạ mạnh hơn các màu khác.",
    "Nhớ uống đủ nước và ngủ sớm nhé, chúc bạn một ngày tốt lành.",
]


def post_json(path, body):
    req = urllib.request.Request(BASE + path, json.dumps(body).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def transcribe(wav_bytes: bytes) -> str:
    b = uuid.uuid4().hex
    body = (f"--{b}\r\nContent-Disposition: form-data; name=\"model\"\r\n\r\nlocal\r\n"
            f"--{b}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"a.wav\"\r\n"
            f"Content-Type: audio/wav\r\n\r\n").encode() + wav_bytes + f"\r\n--{b}--\r\n".encode()
    req = urllib.request.Request(BASE + "/v1/audio/transcriptions", body,
                                 {"Content-Type": f"multipart/form-data; boundary={b}"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)["text"]


def words(s):
    s = unicodedata.normalize("NFC", s.lower())
    return re.sub(r"[^\w\s]", " ", s).split()


def wer(ref, hyp):
    r, h = words(ref), words(hyp)
    d = np.zeros((len(r) + 1, len(h) + 1), dtype=int)
    d[:, 0] = range(len(r) + 1); d[0, :] = range(len(h) + 1)
    for i in range(1, len(r) + 1):
        for j in range(1, len(h) + 1):
            d[i, j] = min(d[i - 1, j] + 1, d[i, j - 1] + 1, d[i - 1, j - 1] + (r[i - 1] != h[j - 1]))
    return d[-1, -1] / max(len(r), 1)


def to_16k_wav(wav_bytes):
    a, sr = sf.read(io.BytesIO(wav_bytes), dtype="float32")
    a = resample_poly(a, 16000 // np.gcd(sr, 16000), sr // np.gcd(sr, 16000)).astype(np.float32)
    buf = io.BytesIO(); sf.write(buf, a, 16000, format="WAV", subtype="PCM_16")
    return buf.getvalue()


if __name__ == "__main__":
    print("voices:", json.loads(urllib.request.urlopen(BASE + "/v1/voices").read())["default"])
    out = HERE / "bench_out"; out.mkdir(exist_ok=True)
    print("\n== TTS (each call = one sentence, as xiaozhi sends them)")
    wavs = []
    for i, s in enumerate(SENTENCES):
        t = time.time()
        wav = post_json("/v1/audio/speech", {"input": s, "voice": VOICE, "response_format": "wav"})
        took = time.time() - t
        info = sf.info(io.BytesIO(wav))
        (out / f"tts_{i}.wav").write_bytes(wav)
        wavs.append(wav)
        print(f"  {took:5.2f}s for {info.duration:4.1f}s audio (RTF {took / info.duration:.2f})  {s}")

    print("\n== ASR on the model's own test wavs")
    for d in sorted((HERE / "models").glob("sherpa-onnx-zipformer-vi*")):
        for w in sorted((d / "test_wavs").glob("*.wav"))[:3]:
            t = time.time(); txt = transcribe(w.read_bytes())
            print(f"  [{time.time() - t:4.2f}s] {d.name[:38]}/{w.name}: {txt}")
        break

    print("\n== ASR round trip (TTS -> 16 kHz -> ASR)")
    tot = 0
    for s, wav in zip(SENTENCES, wavs):
        t = time.time(); hyp = transcribe(to_16k_wav(wav)); e = wer(s, hyp); tot += e
        print(f"  [{time.time() - t:4.2f}s WER {e:4.0%}] {hyp}")
    print(f"  mean WER {tot / len(SENTENCES):.1%}")
