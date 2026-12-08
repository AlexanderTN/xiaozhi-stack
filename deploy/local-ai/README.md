# Offline AI fallback (no cloud models)

For when the robot must not send voice or text to cloud services. Speech recognition, the
chat model, speech synthesis, vision and chat titles all run on the Windows host. The
xiaozhi stack reaches them through its existing `openai` providers, so no server code
changes are needed.

| Part | Model | Runs on | Measured on this laptop (Core Ultra, Arc 140T iGPU, 32 GB) |
|---|---|---|---|
| ASR | sherpa-onnx Zipformer-RNNT Vietnamese, 70k h ([k2-fsa](https://github.com/k2-fsa/sherpa-onnx/releases/tag/asr-models), int8) | CPU | ~0.1 s per utterance, WER ~1.4 % on a TTS round trip |
| LLM | Qwen3-4B-Instruct-2507 (`qwen3:4b-instruct`, Q4_K_M, Ollama) | iGPU (Vulkan) | 12–20 tok/s; function calling works |
| TTS | VieNeu-TTS v3 Turbo, ONNX int8, voice **Trúc Ly** (female, northern) | CPU | real-time factor ~0.3 |
| Vision | Gemma 3 4B (`gemma3:4b`) | iGPU | swaps with the chat model, the first answer after a photo is ~10 s slower |

End to end, measured with the robot simulator (`e2e_robot_sim.py`, full agent prompt with
11 tools): **3.6–5.4 s** from the end of speech to the first audio. That holds after a
reboot too. The same test with the cloud models (Groq → Claude Haiku → Azure) gives 3.1–4.0 s.

## How it fits together

```
robot ──ws──▶ xiaozhi-server (Docker, WSL2) ──http://local-ai:8090 + Bearer key──▶ Windows
                                                     netsh portproxy :8090 (WSL range only)
                                                     └▶ speech_server.py 127.0.0.1:18090
                                                          ├ /v1/audio/transcriptions  Zipformer
                                                          ├ /v1/audio/speech          VieNeu
                                                          └ /v1/chat/completions ──▶ Ollama 127.0.0.1:11434
```

- Nothing listens on the LAN. Ollama and the speech server listen on loopback only.
- The port proxy publishes :8090, and a firewall rule allows it only from 172.16.0.0/12
  (WSL/Docker).
- Every request needs the key in `local-ai/.api_key`. `start-local-ai.ps1` creates it, and
  `scripts/ai-mode.sh` copies it into the model configs.
- At run time there are no model-hub calls (`HF_HUB_OFFLINE=1`). The **weather and news
  plugins** still need internet; offline they answer that they cannot fetch.

### Why it is fast enough on an iGPU

On this GPU, prefill of the ~3,700-token agent prompt takes ~20 s cold. The proxy therefore
keeps it in Ollama's KV cache:

- **Changing blocks moved out of the cached part.** xiaozhi puts `<context>` (current time)
  and `<memory>` inside the first system message, before the tool list. The proxy moves them
  into a system message just before the latest user turn. The system prompt, tools and
  earlier turns then stay identical, and each turn prefills only ~200 tokens.
  `LLM_CACHE_REORDER=0` turns this off.
- **Tools sorted by name.** xiaozhi's tool order changes between server restarts.
- **Warm start.** The cacheable part, which holds no conversation, is saved to
  `prompt_seed.json`. It is prefilled when the speech server starts, so the first question
  after a reboot is fast too.
- **Short spoken sentences.** A short instruction asks for this (`LLM_STYLE_HINT`, empty =
  off). The robot speaks a sentence only once it is complete.
- **Two Ollama slots.** Chat titles and summaries do not evict the conversation.
  `LLAMA_ARG_CACHE_RAM=2048` caps llama-server's RAM prompt cache (default 8 GB).

The server-side counterpart is `main/xiaozhi-server/core/providers/tts/base.py`. It now also
cuts sentences at a Latin `.` followed by a space (it only knew `。`), so in cloud mode too
the first sentence reaches TTS sooner.

## One-time setup (Windows host)

Needs Python 3.10+, [Ollama for Windows](https://ollama.com/download/windows), and ~12 GB
free on the drive of this folder (the models go there, not to C:).

```powershell
cd deploy\local-ai
powershell -ExecutionPolicy Bypass -File .\setup-local-ai.ps1
```

The script does the following:

- creates `.venv` and installs `requirements.txt`
- downloads the ASR model and the VieNeu model
- moves Ollama's model folder to `<drive>\AI_SETUP\ollama\models` and keeps Ollama on
  127.0.0.1
- sets the `OLLAMA_*` / `LLAMA_ARG_CACHE_RAM` user variables
- pulls `qwen3:4b-instruct` and `gemma3:4b`
- opens one UAC prompt for the port proxy and the firewall rule (the `-Firewall` switch
  re-runs only that part)

Then, in WSL, register the models in the console DB once: `./scripts/ai-mode.sh sync`.

## Every time (after a Windows reboot)

1. Start the local models:
   ```powershell
   powershell -ExecutionPolicy Bypass -File deploy\local-ai\start-local-ai.ps1 -Background
   ```
   Allow ~1 minute: it loads the LLM, ASR and TTS, then warms the prompt cache. The log is
   in `local-ai.log.err`.
2. Switch the robot (in WSL, `deploy/`):
   ```bash
   ./scripts/ai-mode.sh local     # every agent; or: ./scripts/ai-mode.sh local TamAgent
   ./scripts/ai-mode.sh status
   ./scripts/ai-mode.sh cloud     # back to exactly what was configured before
   ```
   `local` first checks local-ai from inside the server container. It then saves the cloud
   choice (agents and default models) to `server-data/ai-mode-cloud-backup.sql` and points
   ASR, LLM, the title/summary model, vision and TTS at the local models. Say the wake word
   again so the robot reconnects.

The WSL gateway IP (the containers' route to Windows) changes on reboot. `ai-mode.sh local`
and `sync` re-detect it and recreate the two containers when it changed.

Other voices are in the console under the TTS model *Local VieNeu-TTS v3 Turbo*. The full
list is in `GET http://127.0.0.1:18090/v1/voices`.

## Tests and benchmarks

```bash
# from deploy/, robot path end to end (OTA -> WebSocket -> ASR -> LLM -> TTS), agent in local mode:
docker compose exec -T xiaozhi-esp32-server python3 - <device-mac> "$(cat local-ai/.api_key)" < local-ai/e2e_robot_sim.py
```

```powershell
.venv\Scripts\python.exe bench_speech.py   # TTS speed + ASR WER round trip
.venv\Scripts\python.exe bench_llm.py      # TTFT / tok/s / tool calls
```

## Limits and tuning

- A 4B model is weaker than Claude Haiku. It sometimes misses a music request or answers in
  the persona instead of calling a tool, and its stories are simpler.
  `start-local-ai.ps1 -LlmModel <name>` switches models. Keep one that supports tools and
  does not "think" by default.
- Memory is the limit on this laptop. The iGPU shares RAM with WSL, Chrome and VS Code.
  When RAM is full, decode drops from ~15 to ~5 tok/s. Close heavy apps, or cap WSL in
  `%UserProfile%\.wslconfig` (`[wsl2]` `memory=8GB`).
- Faster but lower-quality TTS: `-Mode v3nano`. Best TTS quality: `-Precision fp32` (~2x
  slower).
- Running on a host with an NVIDIA GPU: Ollama uses CUDA automatically, and the rest is the
  same.
