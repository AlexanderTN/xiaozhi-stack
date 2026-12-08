"""End-to-end check of the voice pipeline, as the robot sees it. Runs INSIDE the
xiaozhi-server container (it has websockets + opuslib_next):

  docker compose exec -T xiaozhi-esp32-server python3 - <device-mac> <local-ai key> < local-ai/e2e_robot_sim.py

1. gets a WebSocket token from the OTA endpoint, exactly like the robot
2. for each test sentence: synthesises it with local-ai TTS (a stand-in for a human voice),
   streams it as 16 kHz / 60 ms Opus frames, then measures:
   end of speech -> ASR text -> first LLM text -> FIRST AUDIO FRAME back (what you hear)
"""
import asyncio
import io
import json
import sys
import time
import urllib.request
import uuid
import wave

import numpy as np
import opuslib_next
import websockets

DEVICE = sys.argv[1]
KEY = sys.argv[2]
OTA = "http://xiaozhi-esp32-server-web:8002/xiaozhi/ota/"
WS = "ws://127.0.0.1:8000/xiaozhi/v1/"
SENTENCES = sys.argv[3:] or [
    "Chào bạn, hôm nay bạn thế nào?",
    "Giải thích ngắn gọn vì sao lá cây có màu xanh.",
    "Thời tiết Hà Nội hôm nay thế nào?",
]


def tts16k(text):
    req = urllib.request.Request("http://local-ai:8090/v1/audio/speech",
                                 json.dumps({"input": text, "response_format": "wav"}).encode(),
                                 {"Content-Type": "application/json", "Authorization": f"Bearer {KEY}"})
    w = wave.open(io.BytesIO(urllib.request.urlopen(req, timeout=60).read()))
    sr = w.getframerate()
    x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32)
    n = int(len(x) * 16000 / sr)
    y = np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), x)
    y = np.concatenate([np.zeros(4800), y, np.zeros(9600)])  # 0.3 s lead-in, 0.6 s tail
    return y.astype(np.int16)


async def main():
    client_id = str(uuid.uuid4())
    req = urllib.request.Request(OTA, json.dumps({"application": {"version": "1.0.0"}, "board": {"type": "sim"}}).encode(),
                                 {"Content-Type": "application/json", "Device-Id": DEVICE, "Client-Id": client_id})
    ota = json.load(urllib.request.urlopen(req, timeout=10))
    token = (ota.get("websocket") or {}).get("token", "")
    enc = opuslib_next.Encoder(16000, 1, opuslib_next.APPLICATION_VOIP)
    headers = {"Device-Id": DEVICE, "Client-Id": client_id, "Protocol-Version": "1",
               "Authorization": f"Bearer {token}"}
    async with websockets.connect(WS, additional_headers=headers, max_size=None) as ws:
        await ws.send(json.dumps({"type": "hello", "version": 1, "transport": "websocket",
                                  "audio_params": {"format": "opus", "sample_rate": 16000, "channels": 1, "frame_duration": 60}}))
        while True:
            m = json.loads(await ws.recv())
            if m.get("type") == "hello":
                break
        for text in SENTENCES:
            pcm = tts16k(text)
            await ws.send(json.dumps({"type": "listen", "state": "start", "mode": "manual"}))
            for i in range(0, len(pcm) - 960 + 1, 960):  # 60 ms frames, real-time pacing
                await ws.send(enc.encode(pcm[i:i + 960].tobytes(), 960))
                await asyncio.sleep(0.06)
            await ws.send(json.dumps({"type": "listen", "state": "stop"}))
            t0 = time.time(); stt = first_llm = first_audio = None; said = []; frames = 0
            while True:
                try:
                    m = await asyncio.wait_for(ws.recv(), timeout=60)
                except asyncio.TimeoutError:
                    print("  timeout"); break
                now = time.time() - t0
                if isinstance(m, bytes):
                    frames += 1
                    first_audio = first_audio or now
                    continue
                m = json.loads(m)
                if m.get("type") == "stt":
                    stt = (now, m.get("text"))
                elif m.get("type") == "llm" and first_llm is None:
                    first_llm = now
                elif m.get("type") == "tts" and m.get("state") == "sentence_start":
                    said.append(m.get("text"))
                elif m.get("type") == "tts" and m.get("state") == "stop":
                    break
            print(f"\nYOU : {text}")
            print(f"ASR : {stt[1] if stt else None}   (+{stt[0] if stt else -1:.2f}s)")
            print(f"BOT : {' '.join(s for s in said if s)}")
            print(f"first audio +{first_audio or -1:.2f}s after end of speech, "
                  f"{frames * 0.06:.1f}s of audio, done +{time.time() - t0:.2f}s")
            await asyncio.sleep(1)


asyncio.run(main())
