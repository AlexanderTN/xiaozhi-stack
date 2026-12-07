#!/usr/bin/env bash
# Re-create deploy/db/init/*.sql from a RUNNING xiaozhi stack (run on the server that has
# the configuration you want to copy, e.g. the VM).
#
#   deploy/scripts/export-db-seed.sh [path/to/.env-with-MYSQL_ROOT_PASSWORD] [db-container]
#
# Output:
#   deploy/db/init/01-schema.sql  all tables, no rows (+ Liquibase history rows)
#   deploy/db/init/02-config.sql  configuration rows only, with every secret blanked:
#        models, providers, voices, agent templates, dictionaries, system params.
# Never exported: users, tokens, devices, agents, chat history/audio, voiceprints, OTA.
# Secrets are scrubbed in a temporary schema (xz_seed_export) that is dropped afterwards;
# nothing in the live schema is changed.
set -euo pipefail

HERE="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="${1:-$HERE/.env}"
DB_CTR="${2:-xiaozhi-esp32-server-db}"
OUT="$HERE/db/init"
DB=xiaozhi_esp32_server
TMP=xz_seed_export

MYSQL_ROOT_PASSWORD="$(grep -E '^MYSQL_ROOT_PASSWORD=' "$ENV_FILE" | cut -d= -f2-)"
mysql()     { docker exec -i -e MYSQL_PWD="$MYSQL_ROOT_PASSWORD" "$DB_CTR" mysql -uroot "$@"; }
mysqldump() { docker exec -i -e MYSQL_PWD="$MYSQL_ROOT_PASSWORD" "$DB_CTR" mysqldump -uroot \
                --skip-comments --skip-add-locks --skip-lock-tables --set-gtid-purged=OFF \
                --default-character-set=utf8mb4 "$@"; }

CONFIG_TABLES="ai_model_config ai_model_provider ai_tts_voice ai_agent_template sys_dict_type sys_dict_data sys_params"
# Keys inside ai_model_config.config_json that hold credentials or account ids
SECRET_KEYS="api_key token access_key_id access_key_secret secret_key secret_id access_token
authorization api_secret llm_api_key embedding_api_key appid app_id appkey group_id"

mkdir -p "$OUT"

# 1) schema of every table + Liquibase history (so manager-api does not re-run migrations)
mysqldump --no-data "$DB" > "$OUT/01-schema.sql"
mysqldump --no-create-info "$DB" DATABASECHANGELOG >> "$OUT/01-schema.sql"

# 2) copy config tables to a scratch schema and scrub there
{
  echo "DROP DATABASE IF EXISTS $TMP; CREATE DATABASE $TMP;"
  for t in $CONFIG_TABLES; do
    echo "CREATE TABLE $TMP.$t LIKE $DB.$t; INSERT INTO $TMP.$t SELECT * FROM $DB.$t;"
  done
  for k in $SECRET_KEYS; do
    echo "UPDATE $TMP.ai_model_config SET config_json = JSON_SET(config_json, '\$.$k', '')
          WHERE JSON_CONTAINS_PATH(config_json, 'one', '\$.$k');"
  done
  # custom HTTP headers may carry bearer tokens
  echo "UPDATE $TMP.ai_model_config SET config_json = JSON_SET(config_json, '\$.headers', JSON_OBJECT())
        WHERE JSON_CONTAINS_PATH(config_json, 'one', '\$.headers');"
  # system params: secrets regenerate on first start ('null' = generate), URLs are set by setup.sh
  echo "UPDATE $TMP.sys_params SET param_value = 'null' WHERE param_code IN
        ('server.secret','server.public_key','server.private_key','server.mcp_endpoint',
         'server.mqtt_signature_key','server.voice_print','server.mqtt_gateway','server.udp_gateway',
         'server.mqtt_manager_api');"
  echo "UPDATE $TMP.sys_params SET param_value = '' WHERE param_code LIKE 'aliyun.sms.%';"
  echo "UPDATE $TMP.sys_params SET param_value = 'ws://localhost:8000/xiaozhi/v1/' WHERE param_code = 'server.websocket';"
  echo "UPDATE $TMP.sys_params SET param_value = 'http://localhost:8002/xiaozhi/ota/' WHERE param_code = 'server.ota';"
  echo "UPDATE $TMP.sys_params SET param_value = 'http://localhost:8002' WHERE param_code = 'server.fronted_url';"
  # defaults = the models of the oldest live agent (the server preloads default models at
  # start; upstream's default FunASR would need the 900 MB SenseVoice model.pt)
  echo "UPDATE $TMP.ai_model_config SET is_default = 0
        WHERE model_type IN ('ASR','LLM','TTS','VAD','Memory','Intent')
          AND EXISTS (SELECT 1 FROM $DB.ai_agent);"
  echo "UPDATE $TMP.ai_model_config m
          JOIN (SELECT * FROM $DB.ai_agent ORDER BY created_at LIMIT 1) a
            ON m.id IN (a.asr_model_id, a.llm_model_id, a.tts_model_id, a.vad_model_id,
                        a.mem_model_id, a.intent_model_id)
        SET m.is_default = 1;"
  # 3) turn the live agent(s) into templates so a fresh console can create the same robot
  echo "INSERT INTO $TMP.ai_agent_template
          (id, agent_code, agent_name, asr_model_id, vad_model_id, llm_model_id, vllm_model_id,
           tts_model_id, tts_voice_id, tts_language, tts_volume, tts_rate, tts_pitch, mem_model_id,
           intent_model_id, system_prompt, summary_memory, chat_history_conf, lang_code, language,
           sort, creator, created_at, updater, updated_at)
        SELECT MD5(CONCAT('tpl-', id)), agent_code, agent_name, asr_model_id, vad_model_id, llm_model_id,
           vllm_model_id, tts_model_id, tts_voice_id, tts_language, tts_volume, tts_rate, tts_pitch,
           mem_model_id, intent_model_id, system_prompt, NULL, chat_history_conf, lang_code, language,
           0, NULL, NOW(), NULL, NOW()
        FROM $DB.ai_agent;"
} | mysql

# 4) dump the scrubbed rows (replace whatever Liquibase seeded)
{
  echo "SET NAMES utf8mb4;"
  echo "SET FOREIGN_KEY_CHECKS = 0;"
  for t in $CONFIG_TABLES; do echo "DELETE FROM \`$t\`;"; done
  mysqldump --no-create-info --complete-insert "$TMP" $CONFIG_TABLES
  echo "SET FOREIGN_KEY_CHECKS = 1;"
} > "$OUT/02-config.sql"

mysql -e "DROP DATABASE $TMP;"

# 5) safety check: list any remaining long random-looking strings in config_json (names only)
#    Values that ship publicly in upstream's Liquibase changelogs (placeholders, the demo
#    weather key) are allowed.
python3 - "$OUT/02-config.sql" "$HERE/../main/manager-api/src/main/resources/db/changelog" <<'PY'
import pathlib, re, sys
text = open(sys.argv[1], encoding="utf-8").read()
upstream = "".join(p.read_text(encoding="utf-8", errors="ignore")
                   for p in pathlib.Path(sys.argv[2]).rglob("*") if p.is_file())
pat = r'\\"([a-z_]*(?:key|secret|token|auth)[a-z_]*)\\":\s*\\"([^"\\]{12,})\\"'
hits = sorted({k for k, v in re.findall(pat, text, re.I)
               if k != "key" and "你的" not in v and v not in upstream})
if hits:
    print("WARNING: possible secrets left in 02-config.sql under keys:", hits)
    sys.exit(1)
print("02-config.sql: no credential values found")
PY
echo "Wrote $OUT/01-schema.sql and $OUT/02-config.sql"
