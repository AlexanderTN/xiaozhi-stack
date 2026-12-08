# xiaozhi stack — run it anywhere

This repository is a fork of
[xinnan-tech/xiaozhi-esp32-server](https://github.com/xinnan-tech/xiaozhi-esp32-server)
(base commit `eb9dc8ca`, 2026-10-15) with everything that runs on
`console.pinkgarden.dev` / `xiaozhi.pinkgarden.dev`:

| Commit | What |
|---|---|
| Console: English UI | `main/manager-web` — English i18n default, labels, page texts |
| Server base image | `Dockerfile-server-base` uses pypi.org instead of the Aliyun mirror |
| English audio prompts | `main/xiaozhi-server/config/assets/*.wav` |
| Claude / Azure TTS / ASR filter | new providers `llm/claude`, `tts/azure.py`, `utils/asr_hallucination.py` |
| English logs, Vietnamese prompt… | English log/messages everywhere, Vietnamese `agent-base-prompt.txt`, ASR `language` option, Gemini fix, hallucination filter hook |

`deploy/` holds what is needed to run it:

```
deploy/
├── docker-compose.yml        # 5 services, built from this repo
├── .env.example              # copy to .env: DB password, HOST_IP, provider keys
├── docker/                   # Dockerfiles (pinned upstream base images, amd64 + arm64)
├── db/init/                  # MySQL seed, applied on the FIRST start only
│   ├── 01-schema.sql         #   all tables + Liquibase history
│   └── 02-config.sql         #   models, voices, agent templates, params — secrets blanked
├── db/local-ai.sql           # offline model configs + voices (applied by the scripts, not on init)
├── scripts/
│   ├── setup.sh              # build + start + wire URLs/keys (re-runnable)
│   ├── ai-mode.sh            # switch the robot between cloud and offline models
│   └── export-db-seed.sh     # refresh db/init from a running stack (run on the VM)
├── local-ai/                 # OFFLINE fallback: Vietnamese ASR + LLM + TTS on the Windows host
├── production/               # how the VM runs it (compose, Caddy blocks) — reference only
└── docs/ARCHITECTURE.md|html # full guide (Vietnamese): pipeline, ops, logs, MCP
```

## Run on a laptop (macOS / Linux / Windows WSL2)

Needs Docker Desktop (or Docker Engine + compose v2), ~8 GB free disk, internet.

```bash
git clone <this repo> xiaozhi-stack
```

```bash
cd xiaozhi-stack/deploy && cp .env.example .env
```

Edit `deploy/.env`: set `MYSQL_ROOT_PASSWORD`, and the keys `GROQ_API_KEY`, `LLM_API_KEY`,
`AZURE_SPEECH_KEY` (+ region). Leave `HOST_IP` empty to auto-detect the Wi-Fi IP. Then:

```bash
./scripts/setup.sh
```

First run builds 3 images (~15–25 min: the server image installs the Python deps, torch included, ~3 GB). When it ends it prints the addresses. Then:

1. Open `http://localhost:8002`, **register** — the first account becomes admin
   (public registration is otherwise off).
2. **Agents → Add agent**, pick the template **TamAgent** (Vietnamese robot persona:
   Groq Whisper ASR → Claude Haiku → Azure `vi-VN-HoaiMyNeural`). Enable the plugins you
   want under *Edit Functions* (the VM agent uses: music, NewsNow news, weather).
3. Point the robot at the laptop: in the robot's Wi-Fi/config portal set the OTA URL to
   `http://<HOST_IP>:8002/xiaozhi/ota/`, reboot it, it speaks a 6-digit code →
   **Agent → Devices → Add device** with that code.
4. Watch it work: `docker compose logs -f xiaozhi-esp32-server`
   (how to read the log: `docs/ARCHITECTURE.md` §3.17 "Xem log").

The robot and the laptop must be on the same network, and the laptop firewall must allow
inbound 8000, 8002, 8003 and 8004. For browser-only testing set `BIND_ADDR=127.0.0.1`.

### Everyday commands (run in `deploy/`)

```bash
docker compose ps
```

```bash
docker compose logs -f --tail 100 xiaozhi-esp32-server
```

```bash
docker compose down
```

```bash
docker compose up -d
```

After changing a key in `.env` or moving to another network: `./scripts/setup.sh --no-build`.
After changing code in `main/xiaozhi-server`:
`docker compose up -d --build xiaozhi-esp32-server`.
Start over from scratch (deletes the local DB, accounts, chat history):
`docker compose down -v` then `./scripts/setup.sh`.

## Offline mode (no cloud models)

When voice/text must not leave the machine, run everything locally. ASR is a Zipformer
Vietnamese model, the LLM is Qwen3 4B on the iGPU, TTS is VieNeu with the voice Trúc Ly, and
vision is Gemma 3. The first audio arrives ~4–5 s after you stop speaking. Setup and
details: [`local-ai/README.md`](local-ai/README.md). After a Windows reboot:

```powershell
powershell -ExecutionPolicy Bypass -File deploy\local-ai\start-local-ai.ps1 -Background
```

```bash
./scripts/ai-mode.sh local    # back with: ./scripts/ai-mode.sh cloud   (state: status)
```

## What is and is not carried over

Carried over (in `db/init/02-config.sql`): every model config (with the custom ones:
`LLM_ClaudeHaiku`, `LLM_ClaudeLLM`, `ASR_GroqASR` with `language=vi`, `TTS_AzureTTS`,
Silero VAD thresholds), voices, English labels, agent templates (+ **TamAgent** copied
from the live agent), system params (MCP access point menu enabled, etc.). Default models
are the ones the robot uses.

Not carried over, on purpose:

- **Secrets** — every API key/token in model configs is blank; `server.secret`, SM2 keys
  and the MCP key regenerate on first start; `setup.sh` fills keys from `.env`.
- **Users, devices, agents, chat history/audio** — personal data stays on the VM.
- **SenseVoice `model.pt`** (900 MB, only for the local `ASR_FunASR`). If you want it:
  download `https://modelscope.cn/models/iic/SenseVoiceSmall/resolve/master/model.pt` to
  `deploy/models/SenseVoiceSmall/model.pt` and add
  `- ./models/SenseVoiceSmall/model.pt:/opt/xiaozhi-esp32-server/models/SenseVoiceSmall/model.pt`
  to the server's volumes.
- **Server-side MCP servers** (`data/.mcp_server_settings.json` on the VM) — put your own
  in `deploy/server-data/.mcp_server_settings.json` (format:
  `main/xiaozhi-server/mcp_server_settings.json`).

## Keeping this repo in sync with the VM

Code: the VM builds from `/home/ubuntu/xiaozhi-server/src`; after changing code there, copy
the change into this repo and commit. Console configuration (models, prompts, params):
on the VM run `deploy/scripts/export-db-seed.sh /home/ubuntu/xiaozhi-server/.env`, review
`git diff deploy/db/init`, commit. The script blanks secrets and refuses (exit 1) if it
still finds a credential-looking value.

Updating to a newer upstream: `git fetch upstream && git rebase upstream/main`, then bump
the web base-image digest in `deploy/docker/Dockerfile-web` to the matching upstream release.
The server image installs `main/xiaozhi-server/requirements.txt` itself, so it follows the rebase.
A new upstream manager-api may add Liquibase migrations — they run on top of the seed
automatically.
