"""Qualbench chat helper built on the shared protocol."""
from __future__ import annotations

import sys
from pathlib import Path

import requests

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parents[1]))

from http_auth import auth_headers  # noqa: E402
from protocol import (  # noqa: E402
    EmptyAnswerError,
    FinalAnswer,
    TruncatedResponseError,
    answer_artifact,
    chat_payload,
    extract_final_answer,
)

__all__ = [
    "EmptyAnswerError",
    "TruncatedResponseError",
    "artifact_fields",
    "complete_raw",
    "complete_text",
    "FinalAnswer",
]


def complete_text(
    base_url: str,
    model: str,
    messages: list[dict],
    timeout: int,
    *,
    kind: str,
    max_tokens_override: int | None = None,
    allow_reasoning_fallback: bool = False,
) -> FinalAnswer:
    payload = chat_payload(
        base_url,
        model,
        messages,
        kind=kind,
        max_tokens_override=max_tokens_override,
    )
    resp = requests.post(
        f"{base_url.rstrip('/')}/v1/chat/completions",
        headers=auth_headers(),
        json=payload,
        timeout=timeout,
    )
    resp.raise_for_status()
    try:
        data = resp.json()
    except ValueError as exc:
        raise EmptyAnswerError(f"API response was not JSON: {exc}") from exc
    choices = data.get("choices")
    if not choices:
        raise EmptyAnswerError("API response contained no choices")
    choice = choices[0]
    return extract_final_answer(
        choice,
        data.get("usage") if isinstance(data.get("usage"), dict) else None,
        allow_reasoning_fallback=allow_reasoning_fallback,
    )


def complete_raw(
    base_url: str,
    model: str,
    messages: list[dict],
    timeout: int,
    *,
    kind: str,
    extra: dict | None = None,
) -> dict:
    payload = chat_payload(base_url, model, messages, kind=kind, extra=extra)
    resp = requests.post(
        f"{base_url.rstrip('/')}/v1/chat/completions",
        headers=auth_headers(),
        json=payload,
        timeout=timeout,
    )
    resp.raise_for_status()
    try:
        data = resp.json()
    except ValueError as exc:
        raise EmptyAnswerError(f"API response was not JSON: {exc}") from exc
    if not data.get("choices"):
        raise EmptyAnswerError("API response contained no choices")
    return data


def artifact_fields(answer: FinalAnswer) -> dict:
    return answer_artifact(answer)
