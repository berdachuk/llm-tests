from __future__ import annotations

import os

import pytest

import protocol


def test_compare_is_default(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("LLM_TEST_PROFILE", raising=False)
    assert protocol.profile_name() == "compare"
    assert protocol.max_tokens("smoke") == 2048
    assert protocol.max_tokens("lcb") == 8192
    assert protocol.lcb_timeout_s() == 300


def test_legacy_keeps_historical_limits(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("LLM_TEST_PROFILE", "legacy")
    assert protocol.max_tokens("smoke") == 256
    assert protocol.max_tokens("long_context") == 3000
    assert protocol.max_tokens("java") == 4000
    assert protocol.max_tokens("lcb") == 2000
    assert protocol.lcb_timeout_s() == 90


def test_unknown_profile_fails(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("LLM_TEST_PROFILE", "cascade")
    with pytest.raises(protocol.ProtocolError, match="LLM_TEST_PROFILE"):
        protocol.profile_name()


def test_advertised_context_reads_llama_cpp_meta() -> None:
    assert protocol.advertised_context({"id": "m", "meta": {"n_ctx": 262144}}) == 262144


def test_advertised_context_prefers_max_model_len() -> None:
    entry = {"max_model_len": 131072, "meta": {"n_ctx": 262144}, "context_length": 4096}
    assert protocol.advertised_context(entry) == 131072


def test_missing_context_is_error() -> None:
    with pytest.raises(protocol.ProtocolError, match="no context field"):
        protocol.advertised_context({"id": "m"})


def test_detect_llama_cpp_from_meta() -> None:
    assert protocol.detect_engine({"owned_by": "llamacpp", "meta": {"n_ctx": 8}}) == "llama.cpp"


def test_reasoning_map(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("LLM_TEST_THINK", "default")
    assert protocol.reasoning_fields("llama.cpp") == {}
    assert protocol.reasoning_fields("strata") == {"reasoning_effort": "low"}
    monkeypatch.setenv("LLM_TEST_THINK", "off")
    assert protocol.reasoning_fields("llama.cpp") == {"reasoning_effort": "none"}
    assert protocol.reasoning_fields("strata") == {"reasoning_effort": "off"}


def test_length_is_truncation_even_if_reasoning_has_code() -> None:
    choice = {
        "finish_reason": "length",
        "message": {"content": "", "reasoning_content": "def fib(n):\n    return n"},
    }
    with pytest.raises(protocol.TruncatedResponseError, match="truncated"):
        protocol.extract_final_answer(choice)


def test_empty_content_does_not_grade_reasoning_as_code() -> None:
    choice = {
        "finish_reason": "stop",
        "message": {"content": "", "reasoning_content": "SELECT 1"},
    }
    with pytest.raises(protocol.EmptyAnswerError):
        protocol.extract_final_answer(choice)


def test_security_may_use_finished_reasoning() -> None:
    choice = {
        "finish_reason": "stop",
        "message": {"content": "  ", "reasoning_content": "SQL injection in login"},
    }
    answer = protocol.extract_final_answer(choice, allow_reasoning_fallback=True)
    assert answer.used_reasoning_fallback is True
    assert "SQL injection" in answer.text


def test_content_wins_over_reasoning() -> None:
    choice = {
        "finish_reason": "stop",
        "message": {"content": "needle-1", "reasoning_content": "thinking"},
    }
    answer = protocol.extract_final_answer(choice, {"completion_tokens": 12})
    assert answer.text == "needle-1"
    assert answer.completion_tokens == 12
    assert answer.used_reasoning_fallback is False
