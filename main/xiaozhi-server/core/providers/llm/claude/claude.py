"""Claude (Anthropic Messages API) LLM provider for xiaozhi-server.

xiaozhi keeps its dialogue in OpenAI chat format (system / user / assistant with
tool_calls / tool). This provider converts that history to Messages API format,
streams text back sentence-by-sentence, and returns tool calls in the shape
connection.py expects (objects with .index, .id, .function.name, .function.arguments).

Thinking: current Claude models always think (adaptive). xiaozhi rebuilds the system
prompt every minute (it embeds the clock) and does not store thinking blocks, so:
  * thinking blocks from earlier user turns are dropped (removing all of them is allowed);
  * the assistant turns of the tool round in progress are replayed verbatim (with their
    thinking blocks) from a per-instance cache keyed by tool_use id;
  * `prefix_mismatch_behavior: "drop_block"` makes the API drop, never reject, a block
    whose prefix changed (e.g. the minute rolled over mid tool round).
Config keys (console): api_key, model_name, effort (low|medium|high|xhigh|max),
max_tokens, base_url (optional).
"""

import json
from collections import OrderedDict
from types import SimpleNamespace

import anthropic

from config.logger import setup_logging
from core.providers.llm.base import LLMProviderBase

TAG = __name__
logger = setup_logging()

DEFAULT_MODEL = "claude-opus-5-5"
THINKING_BINDING_BETA = "thinking-binding-controls-2026-08-01"
FALLBACK_BETA = "server-side-fallback-2026-07-01"
# Models that accept server-side refusal fallbacks (fallbacks: "default")
FALLBACK_MODELS = {
    "claude-fable-5-2",
    "claude-fable-5-1",
    "claude-opus-5-5",
    "claude-opus-5",
    "claude-sonnet-5-5",
}
MAX_CACHED_ROUNDS = 64


class LLMProvider(LLMProviderBase):
    def __init__(self, config):
        self.model_name = (config.get("model_name") or DEFAULT_MODEL).strip()
        self.effort = (config.get("effort") or "low").strip()
        max_tokens = config.get("max_tokens")
        self.max_tokens = int(max_tokens) if max_tokens else 16000
        client_kwargs = {"api_key": config.get("api_key"), "timeout": 30.0, "max_retries": 1}
        if config.get("base_url"):
            client_kwargs["base_url"] = config["base_url"]
        self.client = anthropic.Anthropic(**client_kwargs)
        # tool_use id -> full assistant content (thinking + text + tool_use blocks)
        self._round_cache: "OrderedDict[str, list]" = OrderedDict()

    # ------------------------------------------------------------------ conversion
    @staticmethod
    def _build_tools(functions):
        tools = []
        for f in functions or []:
            fn = f.get("function", f)
            schema = fn.get("parameters") or {"type": "object", "properties": {}}
            if schema.get("type") != "object":
                schema = {"type": "object", "properties": {}}
            tools.append(
                {
                    "name": fn["name"],
                    "description": fn.get("description", "") or fn["name"],
                    "input_schema": schema,
                    "eager_input_streaming": True,
                }
            )
        return tools

    @staticmethod
    def _parse_args(arguments):
        if isinstance(arguments, dict):
            return arguments
        try:
            value = json.loads(arguments or "{}")
            return value if isinstance(value, dict) else {}
        except (TypeError, ValueError):
            return {}

    def _convert(self, dialogue):
        """OpenAI-format dialogue -> (system, messages) for the Messages API."""
        system_parts, messages = [], []
        # Index of the last real user message: assistant turns after it belong to the
        # tool round in progress and are replayed with their thinking blocks.
        last_user = max(
            (i for i, m in enumerate(dialogue) if m.get("role") == "user"), default=-1
        )
        for i, m in enumerate(dialogue):
            role = m.get("role")
            content = m.get("content")
            if role == "system":
                if content:
                    system_parts.append(content)
            elif role == "user":
                if content:
                    messages.append({"role": "user", "content": content})
            elif role == "assistant":
                tool_calls = m.get("tool_calls") or []
                cached = None
                if tool_calls and i > last_user:
                    cached = self._round_cache.get(tool_calls[0].get("id"))
                if cached is not None:
                    messages.append({"role": "assistant", "content": cached})
                    continue
                blocks = []
                if content:
                    blocks.append({"type": "text", "text": content})
                for tc in tool_calls:
                    fn = tc.get("function", {})
                    blocks.append(
                        {
                            "type": "tool_use",
                            "id": tc.get("id"),
                            "name": fn.get("name"),
                            "input": self._parse_args(fn.get("arguments")),
                        }
                    )
                if blocks:
                    messages.append({"role": "assistant", "content": blocks})
            elif role == "tool":
                result = {
                    "type": "tool_result",
                    "tool_use_id": m.get("tool_call_id"),
                    "content": content if content else "(empty)",
                }
                # All results of one round go back in a single user message
                prev = messages[-1] if messages else None
                if (
                    prev
                    and prev["role"] == "user"
                    and isinstance(prev["content"], list)
                    and all(b.get("type") == "tool_result" for b in prev["content"])
                ):
                    prev["content"].append(result)
                else:
                    messages.append({"role": "user", "content": [result]})
        while messages and messages[0]["role"] != "user":
            messages.pop(0)
        return "\n\n".join(system_parts), messages

    def _remember_round(self, message):
        tool_ids = [b.id for b in message.content if b.type == "tool_use"]
        if not tool_ids:
            return
        blocks = [b.to_dict() for b in message.content if b.type != "fallback"]
        for tid in tool_ids:
            self._round_cache[tid] = blocks
        while len(self._round_cache) > MAX_CACHED_ROUNDS:
            self._round_cache.popitem(last=False)

    # ------------------------------------------------------------------ requests
    def _stream(self, dialogue, functions):
        """Yield text deltas; return the final Message (via StopIteration value)."""
        system, messages = self._convert(dialogue)
        betas = [THINKING_BINDING_BETA]
        extra_body = {
            "thinking": {
                "type": "adaptive",
                "block_binding": {"prefix_mismatch_behavior": "drop_block"},
            }
        }
        if self.model_name in FALLBACK_MODELS:
            betas.append(FALLBACK_BETA)
            extra_body["fallbacks"] = "default"
        params = {
            "model": self.model_name,
            "max_tokens": self.max_tokens,
            "messages": messages,
            "output_config": {"effort": self.effort},
            "cache_control": {"type": "ephemeral"},
            "betas": betas,
            "extra_body": extra_body,
        }
        if system:
            params["system"] = system
        tools = self._build_tools(functions)
        if tools:
            params["tools"] = tools

        with self.client.beta.messages.stream(**params) as stream:
            for event in stream:
                if event.type == "content_block_delta" and event.delta.type == "text_delta":
                    yield event.delta.text
            final = stream.get_final_message()

        u = final.usage
        logger.bind(tag=TAG).info(
            f"Claude {final.model} stop={final.stop_reason} tokens: input {u.input_tokens}, "
            f"cache_read {u.cache_read_input_tokens}, cache_write {u.cache_creation_input_tokens}, "
            f"output {u.output_tokens}"
        )
        if final.stop_reason == "refusal":
            details = getattr(final, "stop_details", None)
            logger.bind(tag=TAG).warning(
                f"Claude declined the request: {getattr(details, 'category', None)}"
            )
        return final

    def response(self, session_id, dialogue, **kwargs):
        gen = self._stream(dialogue, None)
        try:
            while True:
                yield next(gen)
        except StopIteration:
            return

    def response_with_functions(self, session_id, dialogue, functions=None, **kwargs):
        gen = self._stream(dialogue, functions)
        try:
            while True:
                yield next(gen), None
        except StopIteration as stop:
            final = stop.value

        if final is None or final.stop_reason in ("refusal", "max_tokens"):
            # Refused, or a tool input may be truncated: run nothing.
            return
        tool_uses = [b for b in final.content if b.type == "tool_use"]
        if not tool_uses:
            return
        self._remember_round(final)
        yield None, [
            SimpleNamespace(
                index=idx,
                id=b.id,
                type="function",
                function=SimpleNamespace(
                    name=b.name,
                    arguments=json.dumps(b.input if isinstance(b.input, dict) else {}, ensure_ascii=False),
                ),
            )
            for idx, b in enumerate(tool_uses)
        ]
