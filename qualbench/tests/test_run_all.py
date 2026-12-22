from __future__ import annotations

import subprocess

import pytest

from qualbench.harness import run_all


def test_parse_reason_line() -> None:
    assert run_all.parse_reason_line("    - failed schema validation") == "failed schema validation"
    assert run_all.parse_reason_line("    request failed: timeout") == "request failed: timeout"
    assert run_all.parse_reason_line("not indented") is None


def test_run_category_parses_reasons_and_artifacts(monkeypatch: pytest.MonkeyPatch) -> None:
    stdout = "\n".join(
        [
            "[PASS] 01-alpha (0.4s)",
            "    - first reason",
            "[ARTIFACT] 01-alpha {\"candidate\": \"ok\"}",
            "[FAIL] 02-beta (1.0s)",
            "    second reason",
            "[ARTIFACT] 02-beta {\"error\": \"bad output\"}",
            "diagnostic line",
        ]
    )

    calls: list[list[str]] = []

    def fake_run(cmd, **kwargs):  # noqa: ANN001
        calls.append(cmd)
        return subprocess.CompletedProcess(cmd, 1, stdout=stdout, stderr="")

    monkeypatch.setattr(run_all.subprocess, "run", fake_run)

    result = run_all.run_category(
        "mcp-tools",
        run_all.CATEGORIES["mcp-tools"],
        "http://127.0.0.1:8000",
        "qwen3.6-35b-a3b",
        None,
    )

    assert calls
    assert "--emit-artifacts" in calls[0]
    assert result["n_total"] == 2
    assert result["artifact_count"] == 2

    t1 = result["tasks"][0]
    assert t1["id"] == "01-alpha"
    assert t1["reasons"] == ["first reason"]
    assert t1["artifact"] == {"candidate": "ok"}

    t2 = result["tasks"][1]
    assert t2["id"] == "02-beta"
    assert t2["reasons"] == ["second reason"]
    assert t2["artifact"] == {"error": "bad output"}

    assert result["logs"] == ["diagnostic line"]


def test_preflight_server_accepts_llama_cpp_context(monkeypatch: pytest.MonkeyPatch) -> None:
    class FakeResponse:
        def raise_for_status(self) -> None:
            return None

        def json(self) -> dict:
            return {
                "data": [
                    {
                        "id": "nemotron-cascade-3",
                        "owned_by": "llamacpp",
                        "meta": {"n_ctx": 262144},
                    }
                ]
            }

    monkeypatch.setattr(
        run_all.requests,
        "get",
        lambda *args, **kwargs: FakeResponse(),
    )
    result = run_all.preflight_server("http://127.0.0.1:18080", "nemotron-cascade-3", 5.0)
    assert result["requested_model_found"] is True


def test_preflight_server_requires_requested_model(monkeypatch: pytest.MonkeyPatch) -> None:
    class FakeResponse:
        def raise_for_status(self) -> None:
            return None

        def json(self) -> dict:
            return {
                "data": [
                    {"id": "different-model"},
                ]
            }

    monkeypatch.setattr(run_all.requests, "get", lambda *args, **kwargs: FakeResponse())

    with pytest.raises(RuntimeError, match="requested model"):
        run_all.preflight_server("http://127.0.0.1:8000", "qwen3.6-35b-a3b", 5.0)


def test_render_markdown_includes_task_reasons() -> None:
    report = {
        "tag": "sample",
        "url": "http://127.0.0.1:8000",
        "model": "qwen3.6-35b-a3b",
        "notes": "offline test",
        "selected_categories": ["mcp-tools"],
        "suite_git_commit": "abc123",
        "suite_git_dirty": False,
        "preflight": {
            "requested_model_found": True,
            "selected_model_entry": {"max_model_len": 262144},
        },
        "started_at": "2026-09-05T00:00:00+00:00",
        "finished_at": "2026-09-05T00:01:00+00:00",
        "total_wall_s": 60.0,
        "total_pass": 0,
        "total_tasks": 1,
        "categories": [
            {
                "category": "mcp-tools",
                "n_pass": 0,
                "n_total": 1,
                "wall_s": 60.0,
                "returncode": 1,
                "timed_out": False,
                "tasks": [
                    {
                        "id": "06-missing-info-no-premature-call",
                        "passed": False,
                        "elapsed_s": 2.3,
                        "reasons": ["expected no tool call"],
                    }
                ],
            }
        ],
    }

    markdown = run_all.render_markdown(report)
    assert "expected no tool call" in markdown
    assert "Preflight: requested model present" in markdown


def test_multimodal_is_registered_but_opt_in() -> None:
    """Vision tasks must not silently join the default text-only run.

    Every historical baseline in results/ is a 50-task text-only number;
    adding vision to the default selection would make new totals
    incomparable to old ones, and would fail wherever media/vision is
    absent.
    """
    assert "multimodal" in run_all.CATEGORIES
    assert "multimodal" in run_all.OPT_IN_CATEGORIES

    default_selection = [c for c in run_all.CATEGORIES if c not in run_all.OPT_IN_CATEGORIES]
    assert "multimodal" not in default_selection
    assert len(default_selection) == 6, default_selection


def test_every_registered_category_has_a_checker() -> None:
    for cat_id, cfg in run_all.CATEGORIES.items():
        check_py = run_all.FIXTURES / cfg["dir"] / "check.py"
        assert check_py.is_file(), f"{cat_id}: missing {check_py}"
        assert cfg["timeout"] > 0
