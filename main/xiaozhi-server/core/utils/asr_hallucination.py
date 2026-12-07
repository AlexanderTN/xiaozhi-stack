"""Drop ASR results that are known Whisper hallucinations.

Whisper (Groq whisper-large-v3) was trained on subtitled YouTube videos, so on
silence, breathing or background noise it often "hears" a channel outro such as
"Cảm ơn các bạn đã theo dõi và hẹn gặp lại". Passed to the LLM, those phrases
look like a farewell and end the conversation (handle_exit_intent).

A result is dropped when its normalized text contains one of the phrases below.
Phrases are lowercase, without punctuation. Keep them specific to video/subtitle
language so real user speech ("hẹn gặp lại", "cảm ơn nha") is never dropped.
"""

import re
import unicodedata

HALLUCINATION_PHRASES = (
    # Vietnamese YouTube outros / subtitle credits
    "cảm ơn các bạn đã theo dõi",
    "cám ơn các bạn đã theo dõi",
    "cảm ơn các bạn đã xem",
    "cám ơn các bạn đã xem",
    "các bạn đã theo dõi video",
    "hẹn gặp lại các bạn trong",
    "hẹn gặp lại các bạn ở",
    "đăng ký kênh",
    "đăng kí kênh",
    "subscribe cho kênh",
    "ghiền mì gõ",
    "like share và subscribe",
    "nhấn like",
    "bấm chuông",
    "phụ đề bởi",
    "phụ đề được thực hiện",
    "vietsub",
    # English / Chinese equivalents Whisper also produces on noise
    "thanks for watching",
    "thank you for watching",
    "please subscribe",
    "like and subscribe",
    "subtitles by",
    "请不吝点赞",
    "订阅转发",
    "字幕由",
    "明镜与点点",
)


def _normalize(text: str) -> str:
    text = unicodedata.normalize("NFC", text or "").lower()
    text = re.sub(r"[^\w\s]", " ", text)
    return re.sub(r"\s+", " ", text).strip()


_PHRASES = tuple(_normalize(p) for p in HALLUCINATION_PHRASES)


def is_asr_hallucination(text: str) -> bool:
    normalized = _normalize(text)
    return bool(normalized) and any(p in normalized for p in _PHRASES)
