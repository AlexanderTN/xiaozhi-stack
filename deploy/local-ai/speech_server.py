"""Offline Vietnamese speech server for the xiaozhi stack (no cloud calls).

OpenAI-compatible endpoints, so xiaozhi-server uses them through its existing
`openai` ASR / TTS providers:

  POST /v1/audio/transcriptions   multipart: file=<wav>, model, language  -> {"text": ...}
       sherpa-onnx Zipformer-RNNT, Vietnamese (k2-fsa release), CPU int8
  POST /v1/audio/speech           json: {input, voice, response_format, speed} -> audio/wav
       VieNeu-TTS v3 Turbo (ONNX Runtime, CPU), preset voices
  GET  /v1/voices                 preset TTS voice names
  POST /v1/chat/completions       streamed through to the local Ollama (which stays on 127.0.0.1),
  GET  /v1/models                 so this server is the only port the containers need
  GET  /health

Run it with start-local-ai.ps1. Settings come from environment variables (see below).
Bearer auth: start-local-ai.ps1 sets LOCAL_AI_API_KEY from local-ai/.api_key, and
deploy/scripts/setup.sh writes the same key into the console's local model configs.
"""
from __future__ import annotations

import io
import json
import logging
import os
import re
import threading
import time
from pathlib import Path

import numpy as np
import soundfile as sf
from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, UploadFile
from fastapi import Request
from fastapi.responses import JSONResponse, Response, StreamingResponse
from pydantic import BaseModel

HERE = Path(__file__).resolve().parent
ASR_MODEL_DIR = Path(os.environ.get("ASR_MODEL_DIR", HERE / "models" / "sherpa-onnx-zipformer-vi-int8-2025-04-20"))
ASR_THREADS = int(os.environ.get("ASR_THREADS", "4"))
TTS_MODE = os.environ.get("TTS_MODE", "v3turbo")          # v3turbo (quality) | v3nano (3x faster, lower quality)
TTS_THREADS = int(os.environ.get("TTS_THREADS", "0"))     # 0 = engine default (~physical cores, cap 8)
TTS_PRECISION = os.environ.get("TTS_PRECISION", "int8")   # int8 (fast, VNNI CPUs) | fp32 (max quality)
TTS_DEFAULT_VOICE = os.environ.get("TTS_DEFAULT_VOICE", "Trúc Ly")  # female, northern, natural style
TTS_OUT_RATE = int(os.environ.get("TTS_OUT_RATE", "24000"))  # resampled down; the robot plays 16/24 kHz
API_KEY = os.environ.get("LOCAL_AI_API_KEY", "")
OLLAMA_URL = os.environ.get("OLLAMA_URL", "http://127.0.0.1:11434").rstrip("/")

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("local-ai")


# --------------------------------------------------------------------------- ASR
def _find(model_dir: Path, kind: str) -> str:
    """Pick encoder/decoder/joiner: prefer int8, fall back to fp32 (file names differ per release)."""
    files = sorted(model_dir.glob(f"{kind}*.onnx"))
    if not files:
        raise FileNotFoundError(f"no {kind}*.onnx in {model_dir}")
    int8 = [f for f in files if ".int8." in f.name]
    return str((int8 or files)[0])


class Asr:
    def __init__(self, model_dir: Path):
        import sherpa_onnx

        self.recognizer = sherpa_onnx.OfflineRecognizer.from_transducer(
            encoder=_find(model_dir, "encoder"),
            decoder=_find(model_dir, "decoder"),
            joiner=_find(model_dir, "joiner"),
            tokens=str(model_dir / "tokens.txt"),
            num_threads=ASR_THREADS,
            sample_rate=16000,
            feature_dim=80,
            decoding_method="modified_beam_search",
            max_active_paths=4,
        )
        self.name = model_dir.name

    def transcribe(self, audio: np.ndarray, sr: int) -> str:
        s = self.recognizer.create_stream()
        s.accept_waveform(sr, audio)
        self.recognizer.decode_stream(s)
        return _tidy_asr(s.result.text)


def _tidy_asr(text: str) -> str:
    # The Zipformer emits lowercase (some releases UPPERCASE) text without punctuation.
    text = re.sub(r"\s+", " ", text).strip().lower()
    return text[:1].upper() + text[1:] if text else text


# --------------------------------------------------------------------------- TTS
class Tts:
    def __init__(self):
        from vieneu import Vieneu

        if TTS_MODE == "v3nano":
            self.engine = Vieneu(mode="v3nano")
        else:
            self.engine = Vieneu(mode="v3turbo", backend="onnx", precision=TTS_PRECISION, threads=TTS_THREADS)
        self.sample_rate = int(getattr(self.engine, "sample_rate", 0) or 48000)
        # [(label, id)]: the label may carry a star prefix; the id is the canonical name
        self.labels = {vid: label for label, vid in self.engine.list_preset_voices()}
        self.voices = list(self.labels)
        self.default_voice = (self.resolve_voice(TTS_DEFAULT_VOICE, strict=False)
                              or getattr(self.engine, "_default_voice", None) or (self.voices[0] if self.voices else None))
        self.lock = threading.Lock()  # one ONNX session; serialise synthesis

    def resolve_voice(self, voice: str | None, strict: bool = True) -> str | None:
        if not voice or voice in ("default", "alloy"):
            return getattr(self, "default_voice", None)
        key = voice.strip().lower()
        for vid, label in self.labels.items():  # id, or label with/without the star, any case
            if key in (vid.lower(), label.lower(), label.lstrip("⭐ ").lower()):
                return vid
        if strict:
            raise HTTPException(400, f"unknown voice '{voice}'; GET /v1/voices")
        return None

    def synth(self, text: str, voice: str | None) -> np.ndarray:
        with self.lock:
            audio = self.engine.infer(text, voice=self.resolve_voice(voice))
        return np.asarray(audio, dtype=np.float32).reshape(-1)


def _resample(x: np.ndarray, sr_in: int, sr_out: int) -> np.ndarray:
    if sr_in == sr_out or x.size == 0:
        return x
    from scipy.signal import resample_poly
    g = np.gcd(sr_in, sr_out)
    return resample_poly(x, sr_out // g, sr_in // g).astype(np.float32)


def _speed(x: np.ndarray, speed: float) -> np.ndarray:
    """Cheap tempo change by resampling (pitch shifts slightly); only used when speed != 1."""
    if abs(speed - 1.0) < 0.02 or x.size == 0:
        return x
    n = max(1, int(len(x) / speed))
    return np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), x).astype(np.float32)


# --------------------------------------------------------------------------- app
app = FastAPI(title="xiaozhi local-ai (offline Vietnamese ASR + TTS)")
state: dict = {}


def auth(authorization: str | None = Header(default=None)):
    if API_KEY and authorization != f"Bearer {API_KEY}":
        raise HTTPException(401, "invalid api key")


@app.on_event("startup")
def _load():
    t = time.time()
    state["asr"] = Asr(ASR_MODEL_DIR)
    log.info("ASR loaded: %s (%.1fs)", state["asr"].name, time.time() - t)
    t = time.time()
    state["tts"] = Tts()
    log.info("TTS loaded: VieNeu %s/%s, %d Hz, voices=%s (%.1fs)", TTS_MODE, TTS_PRECISION,
             state["tts"].sample_rate, state["tts"].voices, time.time() - t)
    # warm-up so the first real request is not slow
    state["tts"].synth("Xin chào.", None)
    state["asr"].transcribe(np.zeros(16000, dtype=np.float32), 16000)
    log.info("warm-up done")
    threading.Thread(target=_warm_from_seed, daemon=True).start()


@app.get("/health")
def health():
    return {"ok": "asr" in state and "tts" in state,
            "asr": getattr(state.get("asr"), "name", None),
            "tts": f"vieneu-{TTS_MODE}-{TTS_PRECISION}"}


@app.get("/v1/voices", dependencies=[Depends(auth)])
def voices():
    tts: Tts = state["tts"]
    return {"default": tts.default_voice, "voices": [{"id": v, "label": tts.labels[v]} for v in tts.voices]}


@app.post("/v1/audio/transcriptions", dependencies=[Depends(auth)])
def transcriptions(file: UploadFile = File(...), model: str = Form(""), language: str = Form(""),
                   response_format: str = Form("json")):
    t = time.time()
    try:
        audio, sr = sf.read(io.BytesIO(file.file.read()), dtype="float32", always_2d=True)
    except Exception as e:  # noqa: BLE001
        raise HTTPException(400, f"cannot read audio (send wav/flac/ogg): {e}")
    audio = audio.mean(axis=1)
    text = state["asr"].transcribe(audio, sr)
    log.info("ASR %.2fs audio in %.3fs: %s", len(audio) / sr, time.time() - t, text)
    if response_format == "text":
        return Response(text, media_type="text/plain")
    return {"text": text}


class SpeechReq(BaseModel):
    input: str
    model: str | None = None
    voice: str | None = None
    response_format: str | None = "wav"
    speed: float | None = 1.0


@app.post("/v1/audio/speech", dependencies=[Depends(auth)])
def speech(req: SpeechReq):
    text = req.input.strip()
    if not text:
        raise HTTPException(400, "empty input")
    fmt = (req.response_format or "wav").lower()
    if fmt not in ("wav", "pcm", "flac"):
        fmt = "wav"
    t = time.time()
    tts: Tts = state["tts"]
    audio = tts.synth(text, req.voice)
    audio = _speed(_resample(audio, tts.sample_rate, TTS_OUT_RATE), float(req.speed or 1.0))
    dur = len(audio) / TTS_OUT_RATE
    took = time.time() - t
    log.info("TTS %d chars -> %.2fs audio in %.3fs (RTF %.2f)", len(text), dur, took, took / max(dur, 1e-6))
    if fmt == "pcm":
        return Response((np.clip(audio, -1, 1) * 32767).astype("<i2").tobytes(), media_type="audio/pcm")
    buf = io.BytesIO()
    sf.write(buf, audio, TTS_OUT_RATE, format=fmt.upper(), subtype="PCM_16" if fmt == "wav" else None)
    return Response(buf.getvalue(), media_type=f"audio/{fmt}")


# --------------------------------------------------------------------------- LLM proxy
# Prompt-cache friendliness. xiaozhi puts blocks that change every turn or session (<context> with
# the current time, <memory>) inside the FIRST system message, and Ollama renders the tool list
# after it, so each minute the whole tools + history part (~2k tokens, ~15 s of iGPU prefill)
# fell out of the KV cache. Moving those blocks into a system message placed just before the
# latest user turn keeps system prompt + tools + earlier turns byte-identical between requests,
# so only the last few hundred tokens are prefilled. LLM_CACHE_REORDER=0 sends requests untouched.
CACHE_REORDER = os.environ.get("LLM_CACHE_REORDER", "1") != "0"
_DYNAMIC_BLOCKS = re.compile(r"\s*<(context|memory)>.*?</\1>", re.S)
# Appended to that late system message. A 4B model otherwise often opens with one long sentence,
# and the robot only starts speaking once the first sentence is complete. LLM_STYLE_HINT="" disables.
STYLE_HINT = os.environ.get(
    "LLM_STYLE_HINT",
    "[Spoken reply] Answer as fully as the request needs (a story is a full story), but write it as "
    "short sentences of under 15 words, and make the first sentence very short. "
    "No markdown, lists or headings.")


def _cache_friendly(j: dict) -> bool:
    msgs = j.get("messages") or []
    if not msgs or msgs[0].get("role") != "system" or not isinstance(msgs[0].get("content"), str):
        return False
    blocks = [m.group(0).strip() for m in _DYNAMIC_BLOCKS.finditer(msgs[0]["content"])]
    last_user = max((i for i, m in enumerate(msgs) if m.get("role") == "user"), default=0)
    if not blocks or last_user == 0:
        return False
    if j.get("tools"):  # xiaozhi's tool order differs between server processes: make it stable
        j["tools"] = sorted(j["tools"], key=lambda t: str((t.get("function") or {}).get("name", "")))
    if STYLE_HINT:
        blocks.append(STYLE_HINT)
    msgs[0] = {**msgs[0], "content": _DYNAMIC_BLOCKS.sub("", msgs[0]["content"]).rstrip()}
    msgs.insert(last_user, {"role": "system", "content": "\n\n".join(blocks)})
    _save_seed(j)
    return True


# Warm start: the static prefix (agent system prompt without <context>/<memory> + tool list, no
# conversation) is kept in prompt_seed.json and prefilled once when the server starts, so the
# first question after a reboot does not pay the ~20 s cold prefill.
SEED_FILE = HERE / "prompt_seed.json"


def _save_seed(j: dict):
    seed = {"model": j.get("model"), "system": j["messages"][0]["content"], "tools": j.get("tools") or []}
    if state.get("seed") == seed:
        return
    state["seed"] = seed
    try:
        SEED_FILE.write_text(json.dumps(seed, ensure_ascii=False), encoding="utf-8")
    except OSError:
        pass


def _warm_from_seed():
    try:
        seed = json.loads(SEED_FILE.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return
    state["seed"] = seed
    import httpx

    body = {"model": seed["model"], "max_tokens": 1, "stream": False,
            "messages": [{"role": "system", "content": seed["system"]}, {"role": "user", "content": "Xin chào"}]}
    if seed["tools"]:
        body["tools"] = seed["tools"]
    t = time.time()
    try:
        httpx.post(OLLAMA_URL + "/v1/chat/completions", json=body, timeout=300).raise_for_status()
        log.info("LLM prompt cache warmed from %s (%.1fs)", SEED_FILE.name, time.time() - t)
    except Exception as e:  # noqa: BLE001
        log.warning("LLM warm-up skipped: %s", e)


@app.api_route("/v1/chat/completions", methods=["POST"], dependencies=[Depends(auth)])
@app.api_route("/v1/models", methods=["GET"], dependencies=[Depends(auth)])
async def llm_proxy(request: Request):
    import httpx

    client = state.setdefault("http", httpx.AsyncClient(timeout=httpx.Timeout(300, connect=5)))
    raw = await request.body()
    if raw:
        try:
            j = json.loads(raw)
            if CACHE_REORDER and _cache_friendly(j):
                raw = json.dumps(j, ensure_ascii=False).encode("utf-8")
            msgs = j.get("messages") or []
            log.info("LLM %s: %d messages (%d chars, system %d chars), %d tools (%d chars)", j.get("model"),
                     len(msgs), sum(len(str(m.get("content") or "")) for m in msgs),
                     sum(len(str(m.get("content") or "")) for m in msgs if m.get("role") == "system"),
                     len(j.get("tools") or []), len(json.dumps(j.get("tools") or [], ensure_ascii=False)))
            if os.environ.get("LOCAL_AI_DUMP"):
                d = HERE / "llm_dumps"; d.mkdir(exist_ok=True)
                (d / f"{time.strftime('%H%M%S')}-{len(msgs):02d}.json").write_text(
                    json.dumps(j, ensure_ascii=False, indent=1), encoding="utf-8")
        except Exception:  # noqa: BLE001
            pass
    upstream = client.build_request(request.method, OLLAMA_URL + request.url.path,
                                    content=raw,
                                    headers={"Content-Type": request.headers.get("content-type", "application/json")})
    try:
        resp = await client.send(upstream, stream=True)
    except httpx.HTTPError as e:
        raise HTTPException(502, f"Ollama not reachable at {OLLAMA_URL}: {e}")

    async def body():
        try:
            async for chunk in resp.aiter_raw():
                yield chunk
        finally:
            await resp.aclose()

    return StreamingResponse(body(), status_code=resp.status_code,
                             media_type=resp.headers.get("content-type", "application/json"))


@app.exception_handler(Exception)
async def _err(_, exc: Exception):
    log.exception("request failed")
    return JSONResponse({"error": str(exc)}, status_code=500)


if __name__ == "__main__":
    import uvicorn

    # Loopback only: the Windows port proxy set up by setup-local-ai.ps1 publishes :8090 to WSL.
    uvicorn.run(app, host=os.environ.get("LOCAL_AI_BIND", "127.0.0.1"),
                port=int(os.environ.get("LOCAL_AI_PORT", "18090")), log_level="info")
