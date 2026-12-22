"""Resume checks for the local LiveCodeBench generation journal."""
from __future__ import annotations

import json
import sys
from pathlib import Path

import pytest

LCB_ROOT = Path.home() / "src" / "LiveCodeBench"
if not (LCB_ROOT / "lcb_runner" / "runner" / "journal.py").exists():
    pytest.skip("local LiveCodeBench journal is not installed", allow_module_level=True)

sys.path.insert(0, str(LCB_ROOT))

from lcb_runner.runner.journal import (  # noqa: E402
    JournalError,
    append_record,
    check_protocol,
    load_journal,
    save_results_from_journal,
)


def _record(qid: str, code: str = "print(1)", finish: str = "stop") -> dict:
    return {
        "question_title": qid,
        "question_content": "q",
        "platform": "leetcode",
        "question_id": qid,
        "contest_id": "1",
        "contest_date": "2026-01-01T00:00:00",
        "starter_code": "",
        "difficulty": "easy",
        "output_list": [code],
        "code_list": [code],
        "finish_reason": finish,
        "content_len": len(code),
        "reasoning_len": 0,
        "completion_tokens": 8,
        "max_tokens": 8192,
        "temperature": 0.2,
        "model": "nemotron-cascade-3",
        "profile": "compare",
    }


def test_resume_keeps_finished_ids_including_truncated(tmp_path: Path) -> None:
    path = tmp_path / "generations.jsonl"
    append_record(str(path), _record("a"))
    append_record(str(path), _record("b", code="", finish="length"))
    records = load_journal(str(path))
    done = {record["question_id"] for record in records}
    remaining = [qid for qid in ("a", "b", "c") if qid not in done]
    assert remaining == ["c"]
    assert records[1]["code_list"] == [""]
    assert records[1]["finish_reason"] == "length"


def test_protocol_mismatch_fails(tmp_path: Path) -> None:
    path = tmp_path / "generations.jsonl"
    append_record(str(path), _record("a"))
    records = load_journal(str(path))
    with pytest.raises(JournalError, match="max_tokens"):
        check_protocol(
            records,
            {
                "max_tokens": 2000,
                "temperature": 0.2,
                "model": "nemotron-cascade-3",
                "profile": "compare",
            },
        )


def test_truncated_last_line_fails(tmp_path: Path) -> None:
    path = tmp_path / "generations.jsonl"
    append_record(str(path), _record("a"))
    path.write_text(path.read_text(encoding="utf-8") + '{"question_id": "b"', encoding="utf-8")
    with pytest.raises(JournalError, match="mid-line"):
        load_journal(str(path))


def test_final_json_keeps_evaluator_fields(tmp_path: Path) -> None:
    path = tmp_path / "generations.jsonl"
    append_record(str(path), _record("a"))
    saved = save_results_from_journal(load_journal(str(path)))
    assert "finish_reason" not in saved[0]
    assert saved[0]["question_id"] == "a"
    assert saved[0]["code_list"] == ["print(1)"]
    json.dumps(saved)
