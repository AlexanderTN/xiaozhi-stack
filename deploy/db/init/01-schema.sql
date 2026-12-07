
/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!50503 SET NAMES utf8mb4 */;
/*!40103 SET @OLD_TIME_ZONE=@@TIME_ZONE */;
/*!40103 SET TIME_ZONE='+00:00' */;
/*!40014 SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0 */;
/*!40014 SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0 */;
/*!40101 SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='NO_AUTO_VALUE_ON_ZERO' */;
/*!40111 SET @OLD_SQL_NOTES=@@SQL_NOTES, SQL_NOTES=0 */;
DROP TABLE IF EXISTS `DATABASECHANGELOG`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `DATABASECHANGELOG` (
  `ID` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL,
  `AUTHOR` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL,
  `FILENAME` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL,
  `DATEEXECUTED` datetime NOT NULL,
  `ORDEREXECUTED` int NOT NULL,
  `EXECTYPE` varchar(10) COLLATE utf8mb4_unicode_ci NOT NULL,
  `MD5SUM` varchar(35) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `DESCRIPTION` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `COMMENTS` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `TAG` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `LIQUIBASE` varchar(20) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `CONTEXTS` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `LABELS` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `DEPLOYMENT_ID` varchar(10) COLLATE utf8mb4_unicode_ci DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `DATABASECHANGELOGLOCK`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `DATABASECHANGELOGLOCK` (
  `ID` int NOT NULL,
  `LOCKED` bit(1) NOT NULL,
  `LOCKGRANTED` datetime DEFAULT NULL,
  `LOCKEDBY` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  PRIMARY KEY (`ID`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent` (
  `id` varchar(32) NOT NULL COMMENT '智能体唯一标识',
  `user_id` bigint DEFAULT NULL COMMENT '所属用户 ID',
  `agent_code` varchar(36) DEFAULT NULL COMMENT '智能体编码',
  `agent_name` varchar(64) DEFAULT NULL COMMENT '智能体名称',
  `asr_model_id` varchar(32) DEFAULT NULL COMMENT '语音识别模型标识',
  `vad_model_id` varchar(64) DEFAULT NULL COMMENT '语音活动检测标识',
  `llm_model_id` varchar(32) DEFAULT NULL COMMENT '大语言模型标识',
  `slm_model_id` varchar(255) DEFAULT NULL COMMENT '小模型ID',
  `vllm_model_id` varchar(32) DEFAULT 'VLLM_ChatGLMVLLM' COMMENT '视觉模型标识',
  `tts_model_id` varchar(32) DEFAULT NULL COMMENT '语音合成模型标识',
  `tts_voice_id` varchar(32) DEFAULT NULL COMMENT '音色标识',
  `tts_language` varchar(50) DEFAULT NULL COMMENT '音色语言',
  `tts_volume` int DEFAULT NULL COMMENT 'TTS音量',
  `tts_rate` int DEFAULT NULL COMMENT 'TTS语速',
  `tts_pitch` int DEFAULT NULL COMMENT 'TTS音调',
  `mem_model_id` varchar(32) DEFAULT NULL COMMENT '记忆模型标识',
  `intent_model_id` varchar(32) DEFAULT NULL COMMENT '意图模型标识',
  `system_prompt` text COMMENT '角色设定参数',
  `summary_memory` text COMMENT '总结记忆',
  `chat_history_conf` tinyint NOT NULL DEFAULT '0' COMMENT '聊天记录配置（0不记录 1仅记录文本 2记录文本和语音）',
  `lang_code` varchar(10) DEFAULT NULL COMMENT '语言编码',
  `language` varchar(10) DEFAULT NULL COMMENT '交互语种',
  `sort` int unsigned DEFAULT '0' COMMENT '排序权重',
  `creator` bigint DEFAULT NULL COMMENT '创建者 ID',
  `created_at` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者 ID',
  `updated_at` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_ai_agent_user_id` (`user_id`) COMMENT '创建用户的索引，用于快速查找用户下的智能体信息'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='智能体配置表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent_chat_audio`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent_chat_audio` (
  `id` varchar(32) NOT NULL COMMENT '主键ID',
  `audio` longblob COMMENT '音频opus数据',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='智能体聊天音频数据表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent_chat_history`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent_chat_history` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `mac_address` varchar(50) DEFAULT NULL COMMENT 'MAC地址',
  `agent_id` varchar(32) DEFAULT NULL COMMENT '智能体id',
  `session_id` varchar(50) DEFAULT NULL COMMENT '会话ID',
  `chat_type` tinyint DEFAULT NULL COMMENT '消息类型: 1-用户, 2-智能体',
  `content` text COMMENT '聊天内容',
  `audio_id` varchar(32) DEFAULT NULL COMMENT '音频ID',
  `created_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间',
  `updated_at` datetime(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_ai_agent_chat_history_mac` (`mac_address`),
  KEY `idx_ai_agent_chat_history_session_id` (`session_id`),
  KEY `idx_ai_agent_chat_history_agent_id` (`agent_id`),
  KEY `idx_ai_agent_chat_history_agent_session_created` (`agent_id`,`session_id`,`created_at`),
  KEY `idx_ai_agent_chat_history_audio_id` (`audio_id`)
) ENGINE=InnoDB AUTO_INCREMENT=672 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='智能体聊天记录表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent_chat_title`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent_chat_title` (
  `id` varchar(32) NOT NULL COMMENT '主键ID',
  `session_id` varchar(255) NOT NULL COMMENT '会话ID',
  `title` varchar(255) DEFAULT NULL COMMENT '聊天标题',
  `created_at` datetime DEFAULT NULL COMMENT '创建时间',
  `updated_at` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_session_id` (`session_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='智能体聊天标题表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent_context_provider`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent_context_provider` (
  `id` varchar(32) NOT NULL COMMENT '主键',
  `agent_id` varchar(32) NOT NULL COMMENT '智能体ID',
  `context_providers` json DEFAULT NULL COMMENT '上下文源配置',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `created_at` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者',
  `updated_at` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_agent_id` (`agent_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='智能体上下文源配置表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent_correct_word_file`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent_correct_word_file` (
  `id` varchar(32) NOT NULL,
  `file_name` varchar(256) NOT NULL COMMENT '原始文件名',
  `word_count` int NOT NULL DEFAULT '0' COMMENT '替换词数量',
  `content` text COMMENT '文件原始内容',
  `creator` bigint DEFAULT NULL,
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `updater` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_creator` (`creator`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='替换词文件';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent_correct_word_item`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent_correct_word_item` (
  `id` varchar(32) NOT NULL,
  `file_id` varchar(32) NOT NULL COMMENT '所属文件ID',
  `source_word` varchar(128) NOT NULL COMMENT '原词',
  `target_word` varchar(128) NOT NULL COMMENT '替换词',
  PRIMARY KEY (`id`),
  KEY `idx_file_id` (`file_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='替换词词条';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent_correct_word_mapping`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent_correct_word_mapping` (
  `id` varchar(32) NOT NULL,
  `agent_id` varchar(32) NOT NULL,
  `file_id` varchar(32) NOT NULL,
  `creator` bigint DEFAULT NULL,
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP,
  `updater` bigint DEFAULT NULL,
  `updated_at` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_agent_file` (`agent_id`,`file_id`),
  KEY `idx_agent_id` (`agent_id`),
  KEY `idx_file_id` (`file_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='智能体替换词文件关联';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent_plugin_mapping`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent_plugin_mapping` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键',
  `agent_id` varchar(32) NOT NULL COMMENT '智能体ID',
  `plugin_id` varchar(32) NOT NULL COMMENT '插件ID',
  `param_info` json NOT NULL COMMENT '参数信息',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_agent_provider` (`agent_id`,`plugin_id`)
) ENGINE=InnoDB AUTO_INCREMENT=2112214409192747010 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='Agent与插件的唯一映射表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent_snapshot`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent_snapshot` (
  `id` varchar(32) NOT NULL COMMENT '快照ID',
  `agent_id` varchar(32) NOT NULL COMMENT '智能体ID',
  `user_id` bigint DEFAULT NULL COMMENT '所属用户ID',
  `version_no` int unsigned NOT NULL COMMENT '版本号',
  `snapshot_data` json NOT NULL DEFAULT (json_object()) COMMENT '快照数据',
  `changed_fields` json DEFAULT NULL COMMENT '变更字段',
  `source` varchar(32) DEFAULT 'config' COMMENT '快照来源',
  `restore_from_snapshot_id` varchar(32) DEFAULT NULL COMMENT '恢复来源快照ID',
  `restore_from_version_no` int unsigned DEFAULT NULL COMMENT '恢复来源版本号',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `created_at` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `redaction_version` tinyint unsigned NOT NULL DEFAULT '0' COMMENT '快照脱敏规则版本',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_agent_version` (`agent_id`,`version_no`),
  KEY `idx_agent_created_at` (`agent_id`,`created_at`),
  KEY `idx_snapshot_user_created_at` (`user_id`,`created_at`),
  KEY `idx_snapshot_redaction_version_id` (`redaction_version`,`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='智能体配置快照表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent_tag`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent_tag` (
  `id` varchar(32) NOT NULL COMMENT '主键',
  `tag_name` varchar(64) NOT NULL COMMENT '标签名称',
  `sort` int unsigned DEFAULT '0' COMMENT '排序',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `created_at` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者',
  `updated_at` datetime DEFAULT NULL COMMENT '更新时间',
  `deleted` tinyint DEFAULT '0' COMMENT '删除标记',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_tag_name` (`tag_name`),
  KEY `idx_sort` (`sort`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='智能体标签表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent_tag_relation`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent_tag_relation` (
  `id` varchar(32) NOT NULL COMMENT '主键',
  `agent_id` varchar(32) NOT NULL COMMENT '智能体ID',
  `tag_id` varchar(32) NOT NULL COMMENT '标签ID',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `created_at` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者',
  `updated_at` datetime DEFAULT NULL COMMENT '更新时间',
  `sort` int unsigned DEFAULT '0' COMMENT '排序',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_agent_tag` (`agent_id`,`tag_id`),
  KEY `idx_agent_id` (`agent_id`),
  KEY `idx_tag_id` (`tag_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='智能体标签关联表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent_template`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent_template` (
  `id` varchar(32) NOT NULL COMMENT '智能体唯一标识',
  `agent_code` varchar(36) DEFAULT NULL COMMENT '智能体编码',
  `agent_name` varchar(64) DEFAULT NULL COMMENT '智能体名称',
  `asr_model_id` varchar(32) DEFAULT NULL COMMENT '语音识别模型标识',
  `vad_model_id` varchar(64) DEFAULT NULL COMMENT '语音活动检测标识',
  `llm_model_id` varchar(32) DEFAULT NULL COMMENT '大语言模型标识',
  `vllm_model_id` varchar(32) DEFAULT 'VLLM_ChatGLMVLLM' COMMENT '视觉模型标识',
  `tts_model_id` varchar(32) DEFAULT NULL COMMENT '语音合成模型标识',
  `tts_voice_id` varchar(32) DEFAULT NULL COMMENT '音色标识',
  `tts_language` varchar(50) DEFAULT NULL COMMENT '音色语言',
  `tts_volume` int DEFAULT NULL COMMENT 'TTS音量',
  `tts_rate` int DEFAULT NULL COMMENT 'TTS语速',
  `tts_pitch` int DEFAULT NULL COMMENT 'TTS音调',
  `mem_model_id` varchar(32) DEFAULT NULL COMMENT '记忆模型标识',
  `intent_model_id` varchar(32) DEFAULT NULL COMMENT '意图模型标识',
  `system_prompt` text COMMENT '角色设定参数',
  `summary_memory` text COMMENT '总结记忆',
  `chat_history_conf` tinyint NOT NULL DEFAULT '0' COMMENT '聊天记录配置（0不记录 1仅记录文本 2记录文本和语音）',
  `lang_code` varchar(10) DEFAULT NULL COMMENT '语言编码',
  `language` varchar(10) DEFAULT NULL COMMENT '交互语种',
  `sort` int unsigned DEFAULT '0' COMMENT '排序权重',
  `creator` bigint DEFAULT NULL COMMENT '创建者 ID',
  `created_at` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者 ID',
  `updated_at` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='智能体配置模板表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_agent_voice_print`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_agent_voice_print` (
  `id` varchar(32) NOT NULL COMMENT '声纹ID',
  `agent_id` varchar(32) NOT NULL COMMENT '关联的智能体ID',
  `source_name` varchar(50) NOT NULL COMMENT '声纹来源的人的姓名',
  `introduce` varchar(200) DEFAULT NULL COMMENT '描述声纹来源的这个人',
  `create_date` datetime DEFAULT NULL COMMENT '创建时间',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `update_date` datetime DEFAULT NULL COMMENT '修改时间',
  `updater` bigint DEFAULT NULL COMMENT '修改者',
  `audio_id` varchar(32) NOT NULL COMMENT '音频ID',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='智能体声纹表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_device`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_device` (
  `id` varchar(32) NOT NULL COMMENT '设备唯一标识',
  `user_id` bigint DEFAULT NULL COMMENT '关联用户 ID',
  `mac_address` varchar(50) DEFAULT NULL COMMENT 'MAC 地址',
  `last_connected_at` datetime DEFAULT NULL COMMENT '最后连接时间',
  `auto_update` tinyint unsigned DEFAULT '0' COMMENT '自动更新开关(0 关闭/1 开启)',
  `board` varchar(50) DEFAULT NULL COMMENT '设备硬件型号',
  `alias` varchar(64) DEFAULT NULL COMMENT '设备别名',
  `agent_id` varchar(32) DEFAULT NULL COMMENT '智能体 ID',
  `app_version` varchar(20) DEFAULT NULL COMMENT '固件版本号',
  `sort` int unsigned DEFAULT '0' COMMENT '排序',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `create_date` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者',
  `update_date` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_ai_device_created_at` (`mac_address`) COMMENT '创建mac的索引，用于快速查找设备信息'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='设备信息表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_device_address_book`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_device_address_book` (
  `mac_address` varchar(64) NOT NULL COMMENT '本设备MAC地址',
  `target_mac` varchar(64) NOT NULL COMMENT '对方设备MAC地址',
  `alias` varchar(64) DEFAULT NULL COMMENT '别名',
  `has_permission` tinyint(1) DEFAULT '1' COMMENT '是否有权限呼叫',
  `creator` bigint DEFAULT NULL COMMENT '创建人',
  `create_date` datetime DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新人',
  `update_date` datetime DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  PRIMARY KEY (`mac_address`,`target_mac`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='设备通讯录表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_model_config`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_model_config` (
  `id` varchar(32) NOT NULL COMMENT '主键',
  `model_type` varchar(20) DEFAULT NULL COMMENT '模型类型(Memory/ASR/VAD/LLM/TTS)',
  `model_code` varchar(50) DEFAULT NULL COMMENT '模型编码(如AliLLM、DoubaoTTS)',
  `model_name` varchar(50) DEFAULT NULL COMMENT '模型名称',
  `is_default` tinyint(1) DEFAULT '0' COMMENT '是否默认配置(0否 1是)',
  `is_enabled` tinyint(1) DEFAULT '0' COMMENT '是否启用',
  `config_json` json DEFAULT NULL COMMENT '模型配置(JSON格式)',
  `doc_link` varchar(200) DEFAULT NULL COMMENT '官方文档链接',
  `remark` text COMMENT '备注',
  `sort` int unsigned DEFAULT '0' COMMENT '排序',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `create_date` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者',
  `update_date` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_ai_model_config_model_type` (`model_type`) COMMENT '创建模型类型的索引，用于快速查找特定类型下的所有配置信息'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='模型配置表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_model_provider`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_model_provider` (
  `id` varchar(32) NOT NULL COMMENT '主键',
  `model_type` varchar(20) DEFAULT NULL COMMENT '模型类型(Memory/ASR/VAD/LLM/TTS)',
  `provider_code` varchar(50) DEFAULT NULL COMMENT '供应器类型',
  `name` varchar(50) DEFAULT NULL COMMENT '供应器名称',
  `fields` json DEFAULT NULL COMMENT '供应器字段列表(JSON格式)',
  `sort` int unsigned DEFAULT '0' COMMENT '排序',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `create_date` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者',
  `update_date` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_ai_model_provider_model_type` (`model_type`) COMMENT '创建模型类型的索引，用于快速查找特定类型下的所有供应器信息'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='模型配置表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_ota`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_ota` (
  `id` varchar(32) NOT NULL COMMENT 'ID',
  `firmware_name` varchar(100) DEFAULT NULL COMMENT '固件名称',
  `type` varchar(50) DEFAULT NULL COMMENT '固件类型',
  `version` varchar(50) DEFAULT NULL COMMENT '版本号',
  `size` bigint DEFAULT NULL COMMENT '文件大小(字节)',
  `remark` varchar(500) DEFAULT NULL COMMENT '备注/说明',
  `firmware_path` varchar(255) DEFAULT NULL COMMENT '固件路径',
  `sort` int unsigned DEFAULT '0' COMMENT '排序',
  `updater` bigint DEFAULT NULL COMMENT '更新者',
  `update_date` datetime DEFAULT NULL COMMENT '更新时间',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `create_date` datetime DEFAULT NULL COMMENT '创建时间',
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='固件信息表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_rag_dataset`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_rag_dataset` (
  `id` varchar(32) NOT NULL COMMENT '唯一标识',
  `dataset_id` varchar(64) NOT NULL COMMENT '知识库ID',
  `rag_model_id` varchar(64) DEFAULT NULL COMMENT 'RAG模型配置ID',
  `name` varchar(100) NOT NULL COMMENT '知识库名称',
  `description` text COMMENT '知识库描述',
  `status` tinyint(1) DEFAULT '1' COMMENT '状态：0停用 1启用',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `created_at` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者',
  `updated_at` datetime DEFAULT NULL COMMENT '更新时间',
  `tenant_id` varchar(32) DEFAULT NULL COMMENT '租户ID',
  `avatar` text COMMENT '知识库头像 (Base64)',
  `embedding_model` varchar(50) DEFAULT NULL COMMENT '嵌入模型名称',
  `permission` varchar(20) DEFAULT 'me' COMMENT '权限设置：me/team',
  `chunk_method` varchar(50) DEFAULT NULL COMMENT '分块方法',
  `parser_config` text COMMENT '解析器配置 (JSON)',
  `chunk_count` bigint DEFAULT '0' COMMENT '分块总数',
  `document_count` bigint DEFAULT '0' COMMENT '文档总数',
  `token_num` bigint DEFAULT '0' COMMENT '总 Token 数',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_dataset_id` (`dataset_id`),
  KEY `idx_ai_rag_dataset_status` (`status`),
  KEY `idx_ai_rag_dataset_creator` (`creator`),
  KEY `idx_ai_rag_dataset_created_at` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='知识库表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_rag_knowledge_document`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_rag_knowledge_document` (
  `id` varchar(36) NOT NULL COMMENT '本地唯一ID',
  `dataset_id` varchar(36) NOT NULL COMMENT '知识库ID (关联 ai_rag_dataset)',
  `document_id` varchar(64) NOT NULL COMMENT 'RAGFlow文档ID (远程ID)',
  `name` varchar(255) DEFAULT NULL COMMENT '文档名称',
  `size` bigint DEFAULT NULL COMMENT '文件大小(Bytes)',
  `type` varchar(20) DEFAULT NULL COMMENT '文件类型',
  `chunk_method` varchar(50) DEFAULT NULL COMMENT '分块方法',
  `parser_config` text COMMENT '解析配置(JSON)',
  `status` varchar(10) DEFAULT '1' COMMENT '可用状态 (1:启用 0:禁用)',
  `run` varchar(32) DEFAULT 'UNSTART' COMMENT '运行状态 (UNSTART/RUNNING/CANCEL/DONE/FAIL)',
  `progress` double DEFAULT '0' COMMENT '解析进度 (0.0 ~ 1.0)',
  `thumbnail` mediumtext COMMENT '缩略图 (Base64 或 URL)',
  `process_duration` double DEFAULT '0' COMMENT '解析耗时 (单位: 秒)',
  `meta_fields` text COMMENT '自定义元数据 (JSON)',
  `source_type` varchar(32) DEFAULT 'local' COMMENT '来源类型 (local, s3, url 等)',
  `error` text COMMENT '错误信息',
  `chunk_count` int DEFAULT '0' COMMENT '分块数量',
  `token_count` bigint DEFAULT '0' COMMENT 'Token数量',
  `enabled` tinyint(1) DEFAULT '1' COMMENT '启用状态',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `created_at` datetime DEFAULT NULL COMMENT '创建时间',
  `updated_at` datetime DEFAULT NULL COMMENT '更新时间',
  `last_sync_at` datetime DEFAULT NULL COMMENT '最后同步时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_doc_id` (`document_id`),
  KEY `idx_dataset_id` (`dataset_id`),
  KEY `idx_status` (`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='知识库文档表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_tts_voice`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_tts_voice` (
  `id` varchar(32) NOT NULL COMMENT '主键',
  `tts_model_id` varchar(32) DEFAULT NULL COMMENT '对应 TTS 模型主键',
  `name` varchar(20) DEFAULT NULL COMMENT '音色名称',
  `tts_voice` varchar(50) DEFAULT NULL COMMENT '音色编码',
  `languages` varchar(50) DEFAULT NULL COMMENT '语言',
  `voice_demo` varchar(500) DEFAULT NULL COMMENT '音色 Demo',
  `remark` varchar(255) DEFAULT NULL COMMENT '备注',
  `reference_audio` varchar(500) DEFAULT NULL COMMENT '参考音频路径',
  `reference_text` varchar(500) DEFAULT NULL COMMENT '参考文本',
  `sort` int unsigned DEFAULT '0' COMMENT '排序',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `create_date` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者',
  `update_date` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  KEY `idx_ai_tts_voice_tts_model_id` (`tts_model_id`) COMMENT '创建 TTS 模型主键的索引，用于快速查找对应模型的音色信息'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='TTS 音色表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `ai_voice_clone`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ai_voice_clone` (
  `id` varchar(32) NOT NULL COMMENT '唯一标识',
  `name` varchar(64) DEFAULT NULL COMMENT '声音名称',
  `model_id` varchar(32) DEFAULT NULL COMMENT '模型id',
  `voice_id` varchar(32) DEFAULT NULL COMMENT '声音id',
  `languages` varchar(50) DEFAULT NULL COMMENT '语言',
  `user_id` bigint DEFAULT NULL COMMENT '用户 ID（关联用户表）',
  `voice` longblob COMMENT '声音',
  `train_status` tinyint(1) DEFAULT '0' COMMENT '训练状态：0待训练 1训练中 2训练成功 3训练失败',
  `train_error` varchar(255) DEFAULT NULL COMMENT '训练错误原因',
  `creator` bigint DEFAULT NULL COMMENT '创建者 ID',
  `create_date` datetime DEFAULT NULL COMMENT '创建时间',
  PRIMARY KEY (`id`),
  KEY `idx_ai_voice_clone_user_id_model_id_train_status` (`model_id`,`user_id`,`train_status`),
  KEY `idx_ai_voice_clone_voice_id` (`voice_id`),
  KEY `idx_ai_voice_clone_user_id` (`user_id`),
  KEY `idx_ai_voice_clone_model_id_voice_id` (`model_id`,`voice_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='声音克隆表';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `sys_dict_data`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_dict_data` (
  `id` bigint NOT NULL COMMENT 'id',
  `dict_type_id` bigint NOT NULL COMMENT '字典类型ID',
  `dict_label` varchar(255) NOT NULL COMMENT '字典标签',
  `dict_value` varchar(255) DEFAULT NULL COMMENT '字典值',
  `remark` varchar(255) DEFAULT NULL COMMENT '备注',
  `sort` int unsigned DEFAULT NULL COMMENT '排序',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `create_date` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者',
  `update_date` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_dict_type_value` (`dict_type_id`,`dict_value`),
  KEY `idx_sort` (`sort`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='字典数据';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `sys_dict_type`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_dict_type` (
  `id` bigint NOT NULL COMMENT 'id',
  `dict_type` varchar(100) NOT NULL COMMENT '字典类型',
  `dict_name` varchar(255) NOT NULL COMMENT '字典名称',
  `remark` varchar(255) DEFAULT NULL COMMENT '备注',
  `sort` int unsigned DEFAULT NULL COMMENT '排序',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `create_date` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者',
  `update_date` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `dict_type` (`dict_type`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='字典类型';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `sys_params`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_params` (
  `id` bigint NOT NULL COMMENT 'id',
  `param_code` varchar(100) DEFAULT NULL COMMENT '参数编码',
  `param_value` varchar(2000) DEFAULT NULL COMMENT '参数值',
  `value_type` varchar(20) DEFAULT 'string' COMMENT '值类型：string-字符串，number-数字，boolean-布尔，array-数组',
  `param_type` tinyint unsigned DEFAULT '1' COMMENT '类型   0：系统参数   1：非系统参数',
  `remark` varchar(200) DEFAULT NULL COMMENT '备注',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `create_date` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者',
  `update_date` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_param_code` (`param_code`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='参数管理';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `sys_user`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_user` (
  `id` bigint NOT NULL COMMENT 'id',
  `username` varchar(50) NOT NULL COMMENT '用户名',
  `password` varchar(100) DEFAULT NULL COMMENT '密码',
  `super_admin` tinyint unsigned DEFAULT NULL COMMENT '超级管理员   0：否   1：是',
  `status` tinyint DEFAULT NULL COMMENT '状态  0：停用   1：正常',
  `create_date` datetime DEFAULT NULL COMMENT '创建时间',
  `updater` bigint DEFAULT NULL COMMENT '更新者',
  `creator` bigint DEFAULT NULL COMMENT '创建者',
  `update_date` datetime DEFAULT NULL COMMENT '更新时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_username` (`username`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='系统用户';
/*!40101 SET character_set_client = @saved_cs_client */;
DROP TABLE IF EXISTS `sys_user_token`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `sys_user_token` (
  `id` bigint NOT NULL COMMENT 'id',
  `user_id` bigint NOT NULL COMMENT '用户id',
  `token` varchar(100) NOT NULL COMMENT '用户token',
  `expire_date` datetime DEFAULT NULL COMMENT '过期时间',
  `update_date` datetime DEFAULT NULL COMMENT '更新时间',
  `create_date` datetime DEFAULT NULL COMMENT '创建时间',
  PRIMARY KEY (`id`),
  UNIQUE KEY `user_id` (`user_id`),
  UNIQUE KEY `token` (`token`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='系统用户Token';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!40103 SET TIME_ZONE=@OLD_TIME_ZONE */;

/*!40101 SET SQL_MODE=@OLD_SQL_MODE */;
/*!40014 SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS */;
/*!40014 SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS */;
/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
/*!40111 SET SQL_NOTES=@OLD_SQL_NOTES */;


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!50503 SET NAMES utf8mb4 */;
/*!40103 SET @OLD_TIME_ZONE=@@TIME_ZONE */;
/*!40103 SET TIME_ZONE='+00:00' */;
/*!40014 SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0 */;
/*!40014 SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0 */;
/*!40101 SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='NO_AUTO_VALUE_ON_ZERO' */;
/*!40111 SET @OLD_SQL_NOTES=@@SQL_NOTES, SQL_NOTES=0 */;

/*!40000 ALTER TABLE `DATABASECHANGELOG` DISABLE KEYS */;
INSERT INTO `DATABASECHANGELOG` VALUES ('202503141335','John','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:57',1,'EXECUTED','8:b4fbec3e255c2346b7f7e5d9d2a94c92','sqlFile path=classpath:db/changelog/202503141335.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202503141346','czc','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:57',2,'EXECUTED','8:7993b7f1c75bd2756af1743f40d99b28','sqlFile path=classpath:db/changelog/202503141346.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202504082211','John','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',3,'EXECUTED','8:0bcd525affca7bde4c8e09294ac63010','sqlFile path=classpath:db/changelog/202504082211.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202504092335','John','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',4,'EXECUTED','8:0f7875c364e8fd37991d5fc205cc57b9','sqlFile path=classpath:db/changelog/202504092335.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202504112044','John','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',5,'EXECUTED','8:a5d919e82988097ba3e013874929c70b','sqlFile path=classpath:db/changelog/202504112044.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202504112058','John','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',6,'EXECUTED','8:e4ed26efe97fa23b3ae50266f7f381a5','sqlFile path=classpath:db/changelog/202504112058.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202504151206','John','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',7,'EXECUTED','8:9b27f8011741fa7c60701453e70c2d54','sqlFile path=classpath:db/changelog/202504151206.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202504181536','John','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',8,'EXECUTED','8:6cf9afba7e9e47a57a4d22d29598cca2','sqlFile path=classpath:db/changelog/202504181536.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202504221135','John','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',9,'EXECUTED','8:e06c4bd7463e5e5851ffb9087e11bc47','sqlFile path=classpath:db/changelog/202504221135.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202504221555','John','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',10,'EXECUTED','8:9b6e5a7e6f7e77b66575f4883a3d2859','sqlFile path=classpath:db/changelog/202504221555.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202504251422','jiangkunyin','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',11,'EXECUTED','8:6eeed09ceda7ee70395962cd8dfa12ed','sqlFile path=classpath:db/changelog/202504251422.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202504291043','jiangkunyin','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',12,'EXECUTED','8:9bf953239c5e783afcaef2dda0424662','sqlFile path=classpath:db/changelog/202504291043.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202504301341','Goody','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',13,'EXECUTED','8:efcb651f85c6f10a918f40ede372a586','sqlFile path=classpath:db/changelog/202504301341.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202505022134','Goody','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',14,'EXECUTED','8:fa26a6b896306cd94379e22346c779ed','sqlFile path=classpath:db/changelog/202505022134.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202505081146','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',15,'EXECUTED','8:542c79b3efb96c46918f4425ead0b5b2','sqlFile path=classpath:db/changelog/202505081146.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202505091555','whosmyqueen','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',16,'EXECUTED','8:627cbb41c02028dd1f40571421e3db18','sqlFile path=classpath:db/changelog/202505091555.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202505111914','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:58',17,'EXECUTED','8:88ed16b5fee2e7542e266779bd9cf413','sqlFile path=classpath:db/changelog/202505111914.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202505122348','ljwwd2','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',18,'EXECUTED','8:7476055ac927e3c1094e76048a21af3c','sqlFile path=classpath:db/changelog/202505122348.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202505142037','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',19,'EXECUTED','8:ff568dd1f479eefa653e30c97e3c1c3f','sqlFile path=classpath:db/changelog/202505142037.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202505182234','amen','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',20,'EXECUTED','8:5b3d672410299fe6537cabce5692c6a9','sqlFile path=classpath:db/changelog/202505182234.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202505201744','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',21,'EXECUTED','8:e6d24f4ee593d104d2ddbe3b3dd3c31a','sqlFile path=classpath:db/changelog/202505201744.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202505151451','hsoftxl','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',22,'EXECUTED','8:05b2de43a944b368074f9b9af5cdeba6','sqlFile path=classpath:db/changelog/202505151451.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202505271414','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',23,'EXECUTED','8:b41fba77cccd41adb1b820a8b3471ce3','sqlFile path=classpath:db/changelog/202505271414.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202505292203','CAIXYPROMISE','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',24,'EXECUTED','8:bc5f16f9cba4c7d621e36cf666dea5a7','sqlFile path=classpath:db/changelog/202505292203.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202506010920','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',25,'EXECUTED','8:274d761f4be55ce08d71cdb86a87011d','sqlFile path=classpath:db/changelog/202506010920.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202506031639','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',26,'EXECUTED','8:e77561d1265d94dcb92a348828c5cc60','sqlFile path=classpath:db/changelog/202506031639.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202506032232','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',27,'EXECUTED','8:9a9e5ac7ab41509a6d42c27d1c721b32','sqlFile path=classpath:db/changelog/202506032232.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202506051538','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',28,'EXECUTED','8:035f65e143df9eacd7b3916080593326','sqlFile path=classpath:db/changelog/202506051538.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202506080955','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',29,'EXECUTED','8:90dae9820d7ec106f43ac68fe520df55','sqlFile path=classpath:db/changelog/202506080955.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202506091720','shane0411','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',30,'EXECUTED','8:66f6ea6d5fa14ebbdb596c7dc5a02608','sqlFile path=classpath:db/changelog/202506091720.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202506161101','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',31,'EXECUTED','8:5219b433874bfb549c0d400f7e23c3fb','sqlFile path=classpath:db/changelog/202506161101.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202506191643','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',32,'EXECUTED','8:70296825736367254aa3a793f6672b28','sqlFile path=classpath:db/changelog/202506191643.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202506251620','Tink','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',33,'EXECUTED','8:43c71be7cb9a303bde92cdccc8f79b10','sqlFile path=classpath:db/changelog/202506251620.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202506261637','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',34,'EXECUTED','8:641a0f6805a9df2945a066f40e1ea6c8','sqlFile path=classpath:db/changelog/202506261637.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202507101203','luruxian','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',35,'EXECUTED','8:7507a790bede0fa51a34c7230a0f3e8a','sqlFile path=classpath:db/changelog/202507101203.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202507071130','cgd','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',36,'EXECUTED','8:ee8a0111a3d35bf36fd9d70979df5542','sqlFile path=classpath:db/changelog/202507071130.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202507071530','cgd','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',37,'EXECUTED','8:ddcedbc393d98a3a6a977f6f3a96036f','sqlFile path=classpath:db/changelog/202507071530.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202507031602','zjy','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',38,'EXECUTED','8:0dc98565a323978c509a6775cfba694a','sqlFile path=classpath:db/changelog/202507031602.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202507041018','zjy','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',39,'EXECUTED','8:cf01f8c7092819d24ba5df79a2c326cb','sqlFile path=classpath:db/changelog/202507041018.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202507081646','zjy','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',40,'EXECUTED','8:f4fd0fc20e8149393e601cfe210abb2f','sqlFile path=classpath:db/changelog/202507081646.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202508081701','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',41,'EXECUTED','8:268561dddcd56982cd3310e923f63d62','sqlFile path=classpath:db/changelog/202508081701.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202508111734','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',42,'EXECUTED','8:ea0e6df6bfb8f1b7851cf183d841bcef','sqlFile path=classpath:db/changelog/202508111734.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202508131557','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',43,'EXECUTED','8:c2a601698f5d4778d2077842f73d0a63','sqlFile path=classpath:db/changelog/202508131557.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202508271113','cgd','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',44,'EXECUTED','8:9a7d416608c012882baddf127e4788cf','sqlFile path=classpath:db/changelog/202508271113.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202509051745','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',45,'EXECUTED','8:d1549f7c1c8ffb2ef9931279e3176e97','sqlFile path=classpath:db/changelog/202509051745.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202509081140','cgd','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',46,'EXECUTED','8:3f4a23f9fcc3929cdd99ec9e22f3b7fd','sqlFile path=classpath:db/changelog/202509081140.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202509091042','cgd','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',47,'EXECUTED','8:6f9c5f2789974e686fafe55f2dd82f98','sqlFile path=classpath:db/changelog/202509091042.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202509091633','fyb','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',48,'EXECUTED','8:ec9fd25c9a75fef843fc989dcda3490a','sqlFile path=classpath:db/changelog/202509091633.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202509080922','fyb','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',49,'EXECUTED','8:9f72a9f0931a7d41c7a83bc04e4deadd','sqlFile path=classpath:db/changelog/202509080922.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202509161610','fyb','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',50,'EXECUTED','8:f87edd75547d54c9a8473068eb3b0479','sqlFile path=classpath:db/changelog/202509161610.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202509161701','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:53:59',51,'EXECUTED','8:1a000a4ffce636106756d5632c5d3b11','sqlFile path=classpath:db/changelog/202509161701.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202509221530','cgd','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',52,'EXECUTED','8:37dc261d99d1cf65ee5407bba2fec2e5','sqlFile path=classpath:db/changelog/202509221530.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202509191545','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',53,'EXECUTED','8:19cb3cddc9b2d8ad1c53adf235a374c5','sqlFile path=classpath:db/changelog/202509191545.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202509220926','fyb','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',54,'EXECUTED','8:ad3f53e9887c7a9018606751c9658acc','sqlFile path=classpath:db/changelog/202509220926.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202509220958','fyb','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',55,'EXECUTED','8:5c636e2d359d05b835cf461b8f75726e','sqlFile path=classpath:db/changelog/202509220958.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202510071522','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',56,'EXECUTED','8:bae07ace7f7a5916eff9340b6098257f','sqlFile path=classpath:db/changelog/202510071522.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202510191042','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',57,'EXECUTED','8:2abb6bf5ff691ca774456afd766147b4','sqlFile path=classpath:db/changelog/202510191042.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202510250956','rainv123','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',58,'EXECUTED','8:425a4ccc1f9c1e85694628773f7b73cd','sqlFile path=classpath:db/changelog/202510250956.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202510251150','rainv123','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',59,'EXECUTED','8:d7a3459cb40d5baa462b09dbb1be5833','sqlFile path=classpath:db/changelog/202510251150.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202511131023','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',60,'EXECUTED','8:4822afdbecdea136763cbabeaa4e2ca0','sqlFile path=classpath:db/changelog/202511131023.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202511221450','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',61,'EXECUTED','8:9cc2aeb3b80c0f0f410eba101ef07c8d','sqlFile path=classpath:db/changelog/202511221450.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202512031517','rainv123','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',62,'EXECUTED','8:b15a4a0862448f17894fac499e349d8e','sqlFile path=classpath:db/changelog/202512031517.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202512041515','cgd','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',63,'EXECUTED','8:a5771ee326f580f7dbc52b0e3871a9e5','sqlFile path=classpath:db/changelog/202512041515.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202512131453','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',64,'EXECUTED','8:96a516b9c6cb934fc5d7fca40002cea9','sqlFile path=classpath:db/changelog/202512131453.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202512161529','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',65,'EXECUTED','8:a3bcaabd088c186a35bc6cc795741f39','sqlFile path=classpath:db/changelog/202512161529.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202512192245','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',66,'EXECUTED','8:39c413f165f7f4971ef1d3e3f941a479','sqlFile path=classpath:db/changelog/202512192245.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202512221117','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',67,'EXECUTED','8:8f2eba07d968833b3e6ce2fce63b12eb','sqlFile path=classpath:db/changelog/202512221117.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202512301430','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',68,'EXECUTED','8:ac4b3dbfd805a69803bd1353ed73aba3','sqlFile path=classpath:db/changelog/202512301430.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202601051433','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',69,'EXECUTED','8:e359eaa9257b28f258773c3d72180047','sqlFile path=classpath:db/changelog/202601051433.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202601141645','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',70,'EXECUTED','8:5f7f7b5458de01db2caeef717f45d9c3','sqlFile path=classpath:db/changelog/202601141645.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202601231530','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',71,'EXECUTED','8:39af0e21fdd80e70c0fd9f781f994c34','sqlFile path=classpath:db/changelog/202601231530.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202601261730','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',72,'EXECUTED','8:680308bb6f9a602a7dd72df681721558','sqlFile path=classpath:db/changelog/202601261730.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202602021555','shengzhou1216','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',73,'EXECUTED','8:4fb9dc2d6a11ca33e7fa63aec01d1146','sqlFile path=classpath:db/changelog/202602021555.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202602051017','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',74,'EXECUTED','8:012d96a0591f260f0112c575f5524193','sqlFile path=classpath:db/changelog/202602051017.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202602051125','DaGou12138','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',75,'EXECUTED','8:e0b4fad07d5bc337bc098e5e129cdcb2','sqlFile path=classpath:db/changelog/202602051125.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202602061650','DaGou12138','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',76,'EXECUTED','8:4bcbcc6f5a3339388905f168cc90869f','sqlFile path=classpath:db/changelog/202602061650.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202602271137','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',77,'EXECUTED','8:44e33b206e109fea1cc79f2a3d702ccb','sqlFile path=classpath:db/changelog/202602271137.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202602281000','rainv123','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',78,'EXECUTED','8:2f54d90d9a3679d1b3597a2c4e0f0299','sqlFile path=classpath:db/changelog/202602281000.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202603091051','rainv123','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:00',79,'EXECUTED','8:14473d782147e2f3553dd2f515873636','sqlFile path=classpath:db/changelog/202603091051.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202603101723','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:01',80,'EXECUTED','8:ebe0418a55fc462652adaa69223481fe','sqlFile path=classpath:db/changelog/202603101723.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202603111131','DaGou12138','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:01',81,'EXECUTED','8:7307aeb7050454bf6dd688b6f749fe12','sqlFile path=classpath:db/changelog/202603111131.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202603231037','rainv123','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:01',82,'EXECUTED','8:e54fda291dc6bd1077deb60135d2e183','sqlFile path=classpath:db/changelog/202603231037.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202603311200','cgd','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:01',83,'EXECUTED','8:711ce214a937e752cd9647ab9017b991','sqlFile path=classpath:db/changelog/202603311200.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202604010930','rainv123','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:01',84,'EXECUTED','8:3e2b32b956003d7e3b8a7e94376e26f1','sqlFile path=classpath:db/changelog/202604010930.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202604011035','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:01',85,'EXECUTED','8:f3ee4129e57367ea8fa07ca9af56357e','sqlFile path=classpath:db/changelog/202604011035.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202604011545','rainv123','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:01',86,'EXECUTED','8:9b2314a19e6f0b2d93817515b0c12b53','sqlFile path=classpath:db/changelog/202604011545.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202604161357','hrz','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:01',87,'EXECUTED','8:f9f34ae18f64ddf8a4eab64d8352c793','sqlFile path=classpath:db/changelog/202604161357.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202604201719','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:01',88,'EXECUTED','8:a9165a90b07ce1d2f3ec01af939a26ff','sqlFile path=classpath:db/changelog/202604201719.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202604211515','rainv123','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:01',89,'EXECUTED','8:185f306dcae48c66be9a7e3dadf3dbf1','sqlFile path=classpath:db/changelog/202604211515.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202604211700','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:01',90,'EXECUTED','8:c4b33935dd5a8be9e6b4cbc7d745714a','sqlFile path=classpath:db/changelog/202604211700.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202604300930','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:01',91,'EXECUTED','8:3d219937647e41484e49488417103174','sqlFile path=classpath:db/changelog/202604300930.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202605071037','fyb','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',92,'EXECUTED','8:06e5a57ce7d70c18f8b819d8e3525961','sqlFile path=classpath:db/changelog/202605071037.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202605071120','fyb','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',93,'EXECUTED','8:c3763f7d69a1ef4394a86b06e2c3ae13','sqlFile path=classpath:db/changelog/202605071120.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202605081008','fyb','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',94,'EXECUTED','8:7d26f75e1da72a5052113c2fda12bfd0','sqlFile path=classpath:db/changelog/202605081008.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202605121509','DaGou12138','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',95,'EXECUTED','8:ae56e1deec4f293de4363b72c0313e80','sqlFile path=classpath:db/changelog/202605121509.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202605251426','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',96,'EXECUTED','8:3b15ad72eb35000bc03bfce122de4728','sqlFile path=classpath:db/changelog/202605251426.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202606231030','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',97,'EXECUTED','8:882278ca929587da8263479a87e5bb8d','sqlFile path=classpath:db/changelog/202606231030.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202606261131','RanChen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',98,'EXECUTED','8:eccdd3cb95991032d338c2a6f6ba0d98','sqlFile path=classpath:db/changelog/202606261131.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202607011405','LauraGPT','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',99,'EXECUTED','8:a01b039534841e70a032b954f5b684d8','sqlFile path=classpath:db/changelog/202607011405.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202607071530','tykechen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',100,'EXECUTED','8:832f784f34f0420ed1a65bcc6459fbf3','sqlFile path=classpath:db/changelog/202607071530.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202607101200','tykechen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',101,'EXECUTED','8:aeb7245e4a6b73184c13a4c670a7c570','sqlFile path=classpath:db/changelog/202607101200.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202607290930','cgd','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',102,'EXECUTED','8:1b98f7facbd5e49fa94667b083b8510b','sqlFile path=classpath:db/changelog/202607290930.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202608061000','cgd','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',103,'EXECUTED','8:a9311353b0f34368dd6abf0170ff72e0','sqlFile path=classpath:db/changelog/202608061030.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202608061800','cgd','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',104,'EXECUTED','8:c3c2a00dfb500eafc44ce49ed3b2a7b8','sqlFile path=classpath:db/changelog/202608061800.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202608131030','tykechen','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',105,'EXECUTED','8:11315efaf360e67cd0395b18e56def2b','sqlFile path=classpath:db/changelog/202608131030.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202609021000','JacobNg1','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',106,'EXECUTED','8:19dd8fd9218bd82485b640f548b4b914','sqlFile path=classpath:db/changelog/202609021000.sql','',NULL,'4.20.0',NULL,NULL,'2425237164'),('202609172100','googio','db/changelog/db.changelog-master.yaml','2026-10-19 22:54:02',107,'EXECUTED','8:a8a15926cd56d36c1eaa53cf5c48a6d7','sqlFile path=classpath:db/changelog/202609172100.sql','',NULL,'4.20.0',NULL,NULL,'2425237164');
/*!40000 ALTER TABLE `DATABASECHANGELOG` ENABLE KEYS */;
/*!40103 SET TIME_ZONE=@OLD_TIME_ZONE */;

/*!40101 SET SQL_MODE=@OLD_SQL_MODE */;
/*!40014 SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS */;
/*!40014 SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS */;
/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
/*!40111 SET SQL_NOTES=@OLD_SQL_NOTES */;

