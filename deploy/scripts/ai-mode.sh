#!/usr/bin/env bash
# Switch the robot between the cloud models and the OFFLINE fallback (deploy/local-ai).
#
#   ./scripts/ai-mode.sh status            # which models each agent uses + local-ai health
#   ./scripts/ai-mode.sh local [agent]     # everything on this machine: ASR, LLM, TTS, vision, chat titles
#   ./scripts/ai-mode.sh cloud             # back to exactly what was configured before `local`
#   ./scripts/ai-mode.sh sync              # only (re)register the local models + key + host mapping
#   (setup.sh uses the internal steps `host` and `models`)
#
# `local` first checks that local-ai answers from inside the server container, saves the current
# choice to server-data/ai-mode-cloud-backup.sql, then points every agent (or only [agent], by
# name) and the per-type defaults (used by manager-api for chat titles/summaries) at the local
# models. The robot picks it up on its next connection (say the wake word again).
#
# Before `local`: on Windows run deploy/local-ai/start-local-ai.ps1 (see local-ai/README.md).
set -euo pipefail
cd "$(dirname "$0")/.."

[ -f .env ] || { echo "deploy/.env is missing"; exit 1; }
set -a; . <(tr -d '\r' < .env); set +a

dc()  { docker compose "$@"; }
sql() { dc exec -T -e MYSQL_PWD="$MYSQL_ROOT_PASSWORD" xiaozhi-esp32-server-db \
          mysql -uroot -N --default-character-set=utf8mb4 xiaozhi_esp32_server "$@"; }
sqlh() { dc exec -T -e MYSQL_PWD="$MYSQL_ROOT_PASSWORD" xiaozhi-esp32-server-db           mysql -uroot -t --default-character-set=utf8mb4 xiaozhi_esp32_server "$@"; }
q()   { printf "%s" "$1" | sed -e "s/\\\\/\\\\\\\\/g" -e "s/'/''/g"; }

LOCAL_IDS="'ASR_LocalZipformer','LLM_LocalQwen','TTS_LocalVieNeu','VLLM_LocalGemma'"
BACKUP=server-data/ai-mode-cloud-backup.sql

# Address the containers use for "local-ai". Docker Desktop: host-gateway reaches Windows.
# Docker Engine inside WSL2 (NAT): Windows is the WSL default gateway, which changes on reboot,
# so it is re-detected on every run and written to .env (LOCAL_AI_HOST_AUTO=0 keeps your own value).
detect_local_ai_host() {
  if [ "${LOCAL_AI_HOST_AUTO:-1}" = 0 ] && [ -n "${LOCAL_AI_HOST:-}" ]; then echo "$LOCAL_AI_HOST"; return; fi
  if docker info --format '{{.OperatingSystem}}' 2>/dev/null | grep -qi 'docker desktop'; then
    echo host-gateway
  elif grep -qi microsoft /proc/version 2>/dev/null; then
    ip route show default | awk '{print $3; exit}'
  else
    echo host-gateway
  fi
}

sync_host() {   # writes LOCAL_AI_HOST to .env; recreates the 2 containers only if it changed
  local h; h="$(detect_local_ai_host)"
  if grep -q '^LOCAL_AI_HOST=' .env; then sed -i "s|^LOCAL_AI_HOST=.*|LOCAL_AI_HOST=$h|" .env
  else printf '\n# Written by scripts/ai-mode.sh: address of the offline AI host (local-ai/)\nLOCAL_AI_HOST=%s\n' "$h" >> .env; fi
  export LOCAL_AI_HOST="$h"
  echo "==> local-ai host = $h"
  if [ "${1:-}" = up ]; then dc up -d xiaozhi-esp32-server xiaozhi-esp32-server-web >/dev/null; fi
}

sync_models() { # register/refresh the local model configs and their API key
  tr -d '\r' < db/local-ai.sql | sql
  local key="${LOCAL_AI_API_KEY:-}"
  [ -z "$key" ] && [ -f local-ai/.api_key ] && key="$(tr -d '\r\n' < local-ai/.api_key)"
  if [ -n "$key" ]; then
    sql -e "UPDATE ai_model_config SET config_json = JSON_SET(config_json, '\$.api_key', '$(q "$key")') WHERE id IN ($LOCAL_IDS);"
    echo "==> Local models registered (api key from ${LOCAL_AI_API_KEY:+.env}${LOCAL_AI_API_KEY:-local-ai/.api_key})"
  else
    echo "==> Local models registered; no key yet (start local-ai/start-local-ai.ps1 once, then re-run)"
  fi
}

flush() { dc exec -T xiaozhi-esp32-server-redis redis-cli FLUSHALL >/dev/null; }

check_local_ai() {
  local key="${LOCAL_AI_API_KEY:-}"; [ -z "$key" ] && [ -f local-ai/.api_key ] && key="$(tr -d '\r\n' < local-ai/.api_key)"
  dc exec -T xiaozhi-esp32-server python3 - "$key" <<'PY'
import json, sys, urllib.request
key = sys.argv[1]
try:
    h = json.load(urllib.request.urlopen("http://local-ai:8090/health", timeout=5))
    req = urllib.request.Request("http://local-ai:8090/v1/models", headers={"Authorization": f"Bearer {key}"})
    models = [m["id"] for m in json.load(urllib.request.urlopen(req, timeout=5)).get("data", [])]
except Exception as e:
    print(f"local-ai NOT reachable from the server container: {e}"); sys.exit(1)
ok = h.get("ok") and "qwen3:4b-instruct" in models
print(f"local-ai: asr={h.get('asr')} tts={h.get('tts')} ollama={models} -> {'OK' if ok else 'NOT READY'}")
sys.exit(0 if ok else 1)
PY
}

status() {
  echo "Agents:"
  sqlh -e "SELECT agent_name, asr_model_id, llm_model_id, slm_model_id, vllm_model_id, tts_model_id, tts_voice_id FROM ai_agent;"
  echo "Defaults (manager-api uses the default LLM for chat titles/summaries):"
  sqlh -e "SELECT model_type, id FROM ai_model_config WHERE is_default=1 AND UPPER(model_type) IN ('ASR','LLM','TTS','VLLM') ORDER BY 1;"
  if [ -f "$BACKUP" ]; then echo "Mode: LOCAL (cloud settings saved in $BACKUP)"; else echo "Mode: cloud"; fi
  check_local_ai || true
}

to_local() {
  local agent="${1:-}" where="1=1"
  [ -n "$agent" ] && where="agent_name='$(q "$agent")'"
  [ -n "$agent" ] && [ "$(sql -e "SELECT COUNT(*) FROM ai_agent WHERE $where")" = 0 ] && { echo "No agent named '$agent'"; exit 1; }
  sync_host up
  sync_models
  echo -n "==> Checking local-ai from the server container"
  for _ in $(seq 1 20); do check_local_ai >/dev/null 2>&1 && break; echo -n "."; sleep 3; done; echo
  check_local_ai || { echo "Start it on Windows: deploy\\local-ai\\start-local-ai.ps1 -Background"; exit 1; }

  if [ ! -f "$BACKUP" ]; then   # remember the cloud setup once (a second `local` must not overwrite it)
    umask 077
    {
      echo "-- Written by scripts/ai-mode.sh local on $(date -Iseconds); applied by: ai-mode.sh cloud"
      sql -e "SELECT CONCAT('UPDATE ai_agent SET asr_model_id=', QUOTE(asr_model_id), ', llm_model_id=', QUOTE(llm_model_id),
                ', slm_model_id=', QUOTE(slm_model_id), ', vllm_model_id=', QUOTE(vllm_model_id),
                ', tts_model_id=', QUOTE(tts_model_id), ', tts_voice_id=', QUOTE(tts_voice_id),
                ' WHERE id=', QUOTE(id), ';') FROM ai_agent;"
      sql -e "SELECT CONCAT('UPDATE ai_model_config SET is_default=', is_default, ' WHERE id=', QUOTE(id), ';')
              FROM ai_model_config WHERE UPPER(model_type) IN ('ASR','LLM','TTS','VLLM');"
    } > "$BACKUP"
    echo "==> Cloud settings saved to $BACKUP"
  fi

  sql -e "UPDATE ai_agent SET asr_model_id='ASR_LocalZipformer', llm_model_id='LLM_LocalQwen',
            slm_model_id='LLM_LocalQwen', vllm_model_id='VLLM_LocalGemma', tts_model_id='TTS_LocalVieNeu',
            tts_voice_id=IF(tts_voice_id LIKE 'LOCALVIENEU\\_%', tts_voice_id, 'LOCALVIENEU_01')
          WHERE $where;"
  sql -e "UPDATE ai_model_config SET is_default = IF(id IN ($LOCAL_IDS), 1, 0)
          WHERE UPPER(model_type) IN ('ASR','LLM','TTS','VLLM');"
  flush
  echo "==> LOCAL mode: ASR Zipformer-vi, LLM Qwen3 4B, TTS VieNeu, vision Gemma3 4B - all on this machine."
  echo "    Wake the robot again to reconnect. Weather/news plugins still need internet."
  status
}

to_cloud() {
  [ -f "$BACKUP" ] || { echo "No $BACKUP: already in cloud mode (or the backup was removed)."; exit 0; }
  tr -d '\r' < "$BACKUP" | sql
  flush
  mv "$BACKUP" "$BACKUP.applied-$(date +%Y%m%d-%H%M%S)"
  echo "==> CLOUD mode restored."
  status
}

case "${1:-status}" in
  status) status ;;
  local)  to_local "${2:-}" ;;
  cloud)  to_cloud ;;
  sync)   sync_host up; sync_models; flush ;;
  host)   sync_host ;;
  models) sync_models ;;
  *) echo "usage: $0 status|local [agent name]|cloud|sync"; exit 1 ;;
esac
