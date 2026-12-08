"""Measure what the robot feels: time to first token (TTFT) and decode speed, streaming,
through Ollama's OpenAI-compatible endpoint, with a realistic Vietnamese system prompt and
the tool list the agent sends (function calling).

  .venv\\Scripts\\python.exe bench_llm.py qwen3.5:4b [gemma4:e4b ...]
"""
import json
import sys
import time
import urllib.request

BASE = "http://127.0.0.1:11434/v1/chat/completions"
SYSTEM = (
    "Bạn là Tâm, một robot trợ lý thân thiện nói tiếng Việt. Trả lời ngắn gọn, tự nhiên như "
    "đang nói chuyện (1-3 câu), không dùng markdown, không dùng emoji, không liệt kê gạch đầu dòng. "
    "Nếu người dùng hỏi thời tiết, tin tức hoặc muốn nghe nhạc thì gọi đúng công cụ."
)
TOOLS = [
    {"type": "function", "function": {"name": "get_weather", "description": "Lấy thời tiết của một thành phố",
     "parameters": {"type": "object", "properties": {"location": {"type": "string"}}, "required": ["location"]}}},
    {"type": "function", "function": {"name": "play_music", "description": "Phát nhạc theo tên bài hát",
     "parameters": {"type": "object", "properties": {"song_name": {"type": "string"}}, "required": ["song_name"]}}},
    {"type": "function", "function": {"name": "get_news", "description": "Đọc tin tức mới nhất",
     "parameters": {"type": "object", "properties": {"category": {"type": "string"}}}}},
]
PROMPTS = [
    "Chào Tâm, hôm nay bạn thế nào?",
    "Giải thích ngắn gọn vì sao bầu trời có màu xanh.",
    "Thời tiết Đà Nẵng hôm nay ra sao?",
    "Mở bài Nối vòng tay lớn cho mình nghe với.",
    "Kể cho mình một câu chuyện cười ngắn đi.",
]


def run(model: str, prompt: str, extra: dict):
    body = {"model": model, "stream": True, "temperature": 0.7, "max_tokens": 300, "tools": TOOLS,
            "messages": [{"role": "system", "content": SYSTEM}, {"role": "user", "content": prompt}], **extra}
    req = urllib.request.Request(BASE, json.dumps(body).encode(), {"Content-Type": "application/json"})
    t0 = time.time(); ttft = None; text = ""; tools = []; n = 0
    with urllib.request.urlopen(req, timeout=300) as r:
        for line in r:
            line = line.decode().strip()
            if not line.startswith("data: ") or line == "data: [DONE]":
                continue
            ch = json.loads(line[6:])
            if not ch.get("choices"):
                continue
            d = ch["choices"][0].get("delta", {})
            piece = d.get("content") or ""
            if d.get("tool_calls"):
                tools += [tc.get("function", {}) for tc in d["tool_calls"]]
            if (piece or d.get("tool_calls")) and ttft is None:
                ttft = time.time() - t0
            if piece:
                text += piece; n += 1
            if d.get("reasoning") or d.get("reasoning_content"):
                n += 0  # thinking tokens: counted as latency, not shown
    total = time.time() - t0
    tps = n / (total - ttft) if ttft and total > ttft and n > 1 else 0
    return ttft or total, total, tps, text.strip(), tools


if __name__ == "__main__":
    extra = {"reasoning_effort": "none"}
    for model in sys.argv[1:]:
        print(f"\n===== {model}")
        run(model, "Xin chào", extra)  # load + warm the system-prompt cache
        for p in PROMPTS:
            ttft, total, tps, text, tools = run(model, p, extra)
            call = "; ".join(f"{t.get('name')}({t.get('arguments')})" for t in tools if t.get("name"))
            print(f"[TTFT {ttft:5.2f}s | total {total:5.2f}s | ~{tps:4.1f} tok/s] {p}\n    -> {text[:220]}{'  TOOL: ' + call if call else ''}")
