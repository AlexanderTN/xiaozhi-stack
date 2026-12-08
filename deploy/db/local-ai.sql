-- Offline AI fallback: model configs that point at deploy/local-ai (Windows host, reached by the
-- containers as http://local-ai:8090, see docker-compose.yml extra_hosts).
-- Applied (idempotently) by scripts/setup.sh and scripts/ai-mode.sh; api_key is filled in by them
-- from deploy/local-ai/.api_key. Not in db/init on purpose: the robot's defaults stay cloud.
SET NAMES utf8mb4;

INSERT INTO `ai_model_config` (`id`,`model_type`,`model_code`,`model_name`,`is_default`,`is_enabled`,`config_json`,`doc_link`,`remark`,`sort`,`creator`,`create_date`,`updater`,`update_date`) VALUES
('ASR_LocalZipformer','ASR','LocalZipformer','Local Zipformer Vietnamese (offline)',0,1,
 '{"type": "openai", "base_url": "http://local-ai:8090/v1/audio/transcriptions", "model_name": "zipformer-vi", "language": "vi", "api_key": "", "output_dir": "tmp/"}',
 NULL,'Offline: sherpa-onnx Zipformer-RNNT (70k h Vietnamese) served by deploy/local-ai on the host. ~0.1 s per utterance on CPU.',20,NULL,NOW(),NULL,NOW()),
('LLM_LocalQwen','LLM','LocalQwen','Local Qwen3 4B Instruct (offline)',0,1,
 '{"type": "openai", "base_url": "http://local-ai:8090/v1", "model_name": "qwen3:4b-instruct", "api_key": "", "temperature": "0.5", "max_tokens": "400", "top_p": "", "top_k": "", "frequency_penalty": ""}',
 NULL,'Offline: Qwen3-4B-Instruct-2507 in Ollama on the host (Intel Arc iGPU), proxied by deploy/local-ai. Function calling supported.',20,NULL,NOW(),NULL,NOW()),
('TTS_LocalVieNeu','TTS','LocalVieNeu','Local VieNeu-TTS v3 Turbo (offline)',0,1,
 '{"type": "openai", "api_url": "http://local-ai:8090/v1/audio/speech", "model": "vieneu-v3-turbo", "voice": "Trúc Ly", "format": "wav", "speed": 1, "api_key": "", "output_dir": "tmp/"}',
 NULL,'Offline: VieNeu-TTS v3 Turbo (ONNX int8, CPU) served by deploy/local-ai on the host. Voices: GET /v1/voices.',20,NULL,NOW(),NULL,NOW()),
('VLLM_LocalGemma','VLLM','LocalGemma','Local Gemma3 4B vision (offline)',0,1,
 '{"type": "openai", "base_url": "http://local-ai:8090/v1", "model_name": "gemma3:4b", "api_key": ""}',
 NULL,'Offline: Gemma 3 4B (vision) in Ollama on the host. Swaps with the chat model (one model in RAM): the first answer after a photo takes ~10 s longer.',20,NULL,NOW(),NULL,NOW())
ON DUPLICATE KEY UPDATE `model_name`=VALUES(`model_name`), `remark`=VALUES(`remark`), `is_enabled`=1,
  -- keep a key already written by the scripts; refresh everything else
  `config_json`=JSON_SET(VALUES(`config_json`), '$.api_key', COALESCE(JSON_UNQUOTE(JSON_EXTRACT(`config_json`, '$.api_key')), ''));

INSERT INTO `ai_tts_voice` (`id`,`tts_model_id`,`name`,`tts_voice`,`languages`,`voice_demo`,`remark`,`sort`,`create_date`) VALUES
('LOCALVIENEU_01','TTS_LocalVieNeu','Trúc Ly (Bắc)','Trúc Ly','Vietnamese','','Nữ, Bắc, tự nhiên',1,NOW()),
('LOCALVIENEU_02','TTS_LocalVieNeu','Ngọc Huyền (Bắc)','Ngọc Huyền','Vietnamese','','Nữ, Bắc, tự nhiên',2,NOW()),
('LOCALVIENEU_03','TTS_LocalVieNeu','Đoan Trang (Bắc)','Đoan Trang','Vietnamese','','Nữ, Bắc, tự nhiên',3,NOW()),
('LOCALVIENEU_04','TTS_LocalVieNeu','Mai Anh (Bắc)','Mai Anh','Vietnamese','','Nữ, Bắc, tin tức',4,NOW()),
('LOCALVIENEU_05','TTS_LocalVieNeu','Thùy Dung (Nam)','Thùy Dung','Vietnamese','','Nữ, Nam, tin tức',5,NOW()),
('LOCALVIENEU_06','TTS_LocalVieNeu','Thục Đoan (Nam)','Thục Đoan','Vietnamese','','Nữ, Nam, kể chuyện',6,NOW()),
('LOCALVIENEU_07','TTS_LocalVieNeu','Ngọc Trân (Trung)','Ngọc Trân','Vietnamese','','Nữ, Trung, tự nhiên',7,NOW()),
('LOCALVIENEU_08','TTS_LocalVieNeu','Hải Đăng (Bắc)','Hải Đăng','Vietnamese','','Nam, Bắc, tự nhiên',8,NOW()),
('LOCALVIENEU_09','TTS_LocalVieNeu','Thiện Minh (Bắc)','Thiện Minh','Vietnamese','','Nam, Bắc, kể chuyện',9,NOW()),
('LOCALVIENEU_10','TTS_LocalVieNeu','Quang Sơn (Trung)','Quang Sơn','Vietnamese','','Nam, Trung, tự nhiên',10,NOW()),
('LOCALVIENEU_11','TTS_LocalVieNeu','Adam (Nam)','Adam','Vietnamese','','Nam, Nam, tự nhiên',11,NOW())
ON DUPLICATE KEY UPDATE `name`=VALUES(`name`), `tts_voice`=VALUES(`tts_voice`), `remark`=VALUES(`remark`), `sort`=VALUES(`sort`);

-- Agent template: TamAgent with every model local (create a new agent from it in the console).
INSERT INTO `ai_agent_template` (`id`,`agent_code`,`agent_name`,`asr_model_id`,`vad_model_id`,`llm_model_id`,`vllm_model_id`,
  `tts_model_id`,`tts_voice_id`,`tts_language`,`tts_volume`,`tts_rate`,`tts_pitch`,`mem_model_id`,`intent_model_id`,
  `system_prompt`,`summary_memory`,`chat_history_conf`,`lang_code`,`language`,`sort`,`created_at`,`updated_at`)
SELECT 'b36f2e10dc835fb5b7c9471eedoff1ne','AGT_OFFLINE_TAM','TamAgent Offline','ASR_LocalZipformer',`vad_model_id`,
  'LLM_LocalQwen','VLLM_LocalGemma','TTS_LocalVieNeu','LOCALVIENEU_01',`tts_language`,`tts_volume`,`tts_rate`,`tts_pitch`,
  'Memory_mem_report_only',`intent_model_id`,`system_prompt`,`summary_memory`,`chat_history_conf`,`lang_code`,`language`,
  `sort`+1,NOW(),NOW()
FROM `ai_agent_template` WHERE `agent_name`='TamAgent' LIMIT 1
ON DUPLICATE KEY UPDATE `system_prompt`=VALUES(`system_prompt`), `updated_at`=NOW();
