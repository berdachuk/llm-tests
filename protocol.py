"""Shared request/response protocol for comparable LLM suite runs.

Profiles:
  legacy  — historical .175 limits, so old tables can be reproduced.
  compare — default. Same larger reply budget for every model.

LLM_TEST_PROFILE=legacy|compare
LLM_TEST_ENGINE=llama.cpp|strata   optional override; otherwise detected
LLM_TEST_THINK=default|off         default keeps the model template
"""
from __future__ import annotations

import os
from dataclasses import dataclass
from typing import Any

import requests

PROFILES = ("legacy", "compare")
ENGINES = ("llama.cpp", "strata")
THINK_MODES = ("default", "off")

# kind -> (legacy, compare)
_MAX_TOKENS = {
    "smoke": (256, 2048),
    "agent_basic": (300, 2048),
    "agent_generous": (400, 2048),
    "mcp": (1024, 8192),
    "long_context": (3000, 8192),
    "java": (4000, 8192),
    "sql": (4000, 8192),
    "ts": (6000, 8192),
    "security": (8192, 8192),
    "humaneval": (2048, 8192),
    "lcb": (2000, 8192),
}

_LCB_TIMEOUT = {"legacy": 90, "compare": 300}


class ProtocolError(RuntimeError):
    pass


class TruncatedResponseError(RuntimeError):
    pass


class EmptyAnswerError(RuntimeError):
    pass


@dataclass(frozen=True)
class FinalAnswer:
    text: str
    finish_reason: str | None
    content_len: int
    reasoning_len: int
    completion_tokens: int | None
    used_reasoning_fallback: bool


def profile_name() -> str:
    raw = os.environ.get("LLM_TEST_PROFILE", "compare").strip().lower() or "compare"
    if raw not in PROFILES:
        raise ProtocolError(f"LLM_TEST_PROFILE must be one of {PROFILES}, got {raw!r}")
    return raw


def think_mode() -> str:
    raw = os.environ.get("LLM_TEST_THINK", "default").strip().lower() or "default"
    if raw not in THINK_MODES:
        raise ProtocolError(f"LLM_TEST_THINK must be one of {THINK_MODES}, got {raw!r}")
    return raw


def max_tokens(kind: str) -> int:
    if kind not in _MAX_TOKENS:
        raise ProtocolError(f"unknown max_tokens kind {kind!r}")
    legacy, compare = _MAX_TOKENS[kind]
    return legacy if profile_name() == "legacy" else compare


def lcb_timeout_s() -> int:
    return _LCB_TIMEOUT[profile_name()]


def advertised_context(entry: dict[str, Any]) -> int:
    """Return the context window advertised by /v1/models.

    Order: max_model_len, meta.n_ctx, context_length. Missing is an error,
    not zero.
    """
    if not isinstance(entry, dict):
        raise ProtocolError("model entry is not an object")
    candidates: list[Any] = [entry.get("max_model_len")]
    meta = entry.get("meta")
    if isinstance(meta, dict):
        candidates.append(meta.get("n_ctx"))
    candidates.append(entry.get("context_length"))
    for value in candidates:
        if value is None or value == "":
            continue
        try:
            n = int(value)
        except (TypeError, ValueError) as exc:
            raise ProtocolError(f"advertised context is not an integer: {value!r}") from exc
        if n > 0:
            return n
    raise ProtocolError(
        "model entry advertises no context field "
        "(looked for max_model_len, meta.n_ctx, context_length)"
    )


def detect_engine(entry: dict[str, Any]) -> str:
    override = os.environ.get("LLM_TEST_ENGINE", "").strip().lower()
    if override:
        if override not in ENGINES:
            raise ProtocolError(f"LLM_TEST_ENGINE must be one of {ENGINES}, got {override!r}")
        return override
    owned = str(entry.get("owned_by") or "").lower()
    meta = entry.get("meta") if isinstance(entry.get("meta"), dict) else {}
    if owned == "llamacpp" or (meta.get("n_ctx") and not entry.get("max_model_len")):
        return "llama.cpp"
    if entry.get("max_model_len"):
        return "strata"
    raise ProtocolError(
        "cannot detect engine from /v1/models; set LLM_TEST_ENGINE=llama.cpp|strata"
    )


def reasoning_fields(engine: str, think: str | None = None) -> dict[str, Any]:
    """Map one think mode onto the field the engine actually honors."""
    mode = think_mode() if think is None else think
    if mode not in THINK_MODES:
        raise ProtocolError(f"think must be one of {THINK_MODES}, got {mode!r}")
    if engine not in ENGINES:
        raise ProtocolError(f"engine must be one of {ENGINES}, got {engine!r}")
    if mode == "default":
        if engine == "strata":
            return {"reasoning_effort": "low"}
        return {}
    if engine == "llama.cpp":
        return {"reasoning_effort": "none"}
    return {"reasoning_effort": "off"}


def extract_final_answer(
    choice: dict[str, Any],
    usage: dict[str, Any] | None = None,
    *,
    allow_reasoning_fallback: bool = False,
) -> FinalAnswer:
    """Return the gradable answer.

    finish_reason=length is truncation. Raw reasoning is not treated as code,
    SQL, or a needle. Security review may opt into reasoning fallback only
    when the reply actually finished.
    """
    message = choice.get("message") or {}
    content = message.get("content") or ""
    reasoning = message.get("reasoning_content") or ""
    finish = choice.get("finish_reason")
    completion_tokens = None
    if isinstance(usage, dict) and usage.get("completion_tokens") is not None:
        completion_tokens = int(usage["completion_tokens"])
    meta = dict(
        finish_reason=finish,
        content_len=len(content),
        reasoning_len=len(reasoning),
        completion_tokens=completion_tokens,
    )
    if finish == "length":
        snippet = content.strip()[:200]
        raise TruncatedResponseError(
            "truncated: finish_reason=length "
            f"(content_len={len(content)} reasoning_len={len(reasoning)} "
            f"content={snippet!r})"
        )
    if content.strip():
        return FinalAnswer(text=content, used_reasoning_fallback=False, **meta)
    if allow_reasoning_fallback and reasoning.strip():
        return FinalAnswer(text=reasoning, used_reasoning_fallback=True, **meta)
    raise EmptyAnswerError(
        "empty content "
        f"(finish_reason={finish!r} reasoning_len={len(reasoning)})"
    )


def answer_artifact(answer: FinalAnswer) -> dict[str, Any]:
    return {
        "finish_reason": answer.finish_reason,
        "content_len": answer.content_len,
        "reasoning_len": answer.reasoning_len,
        "completion_tokens": answer.completion_tokens,
        "used_reasoning_fallback": answer.used_reasoning_fallback,
    }


_ENGINE_CACHE: dict[str, tuple[str, dict[str, Any]]] = {}


def resolve_model_entry(base_url: str, model: str, timeout: float = 30.0) -> dict[str, Any]:
    key = base_url.rstrip("/")
    cached = _ENGINE_CACHE.get(key)
    if cached and cached[1].get("id") == model:
        return cached[1]
    endpoint = f"{key}/v1/models"
    headers = {"Content-Type": "application/json"}
    token = os.environ.get("QUALBENCH_API_KEY") or os.environ.get("OPENAI_API_KEY") or os.environ.get("AGENTBENCH_API_KEY")
    if token and token != "EMPTY":
        headers["Authorization"] = f"Bearer {token}"
    resp = requests.get(endpoint, headers=headers, timeout=timeout)
    resp.raise_for_status()
    payload = resp.json()
    for item in payload.get("data") or []:
        if isinstance(item, dict) and item.get("id") == model:
            engine = detect_engine(item)
            _ENGINE_CACHE[key] = (engine, item)
            return item
    raise ProtocolError(f"model {model!r} not advertised by {endpoint}")


def resolve_engine(base_url: str, model: str, timeout: float = 30.0) -> str:
    resolve_model_entry(base_url, model, timeout)
    return _ENGINE_CACHE[base_url.rstrip("/")][0]


def chat_payload(
    base_url: str,
    model: str,
    messages: list[dict[str, Any]],
    *,
    kind: str,
    max_tokens_override: int | None = None,
    extra: dict[str, Any] | None = None,
) -> dict[str, Any]:
    engine = resolve_engine(base_url, model)
    payload: dict[str, Any] = {
        "model": model,
        "messages": messages,
        "temperature": 0,
        "max_tokens": max_tokens(kind) if max_tokens_override is None else max_tokens_override,
    }
    payload.update(reasoning_fields(engine))
    if extra:
        payload.update(extra)
    return payload
