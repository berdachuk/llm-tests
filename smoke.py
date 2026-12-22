#!/usr/bin/env python3
"""Transport smoke: fib must land in content, not only in reasoning."""
from __future__ import annotations

import argparse
import os
import sys
import time
from pathlib import Path

import requests

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "qualbench" / "harness"))

from http_auth import auth_headers  # noqa: E402
from protocol import (  # noqa: E402
    EmptyAnswerError,
    TruncatedResponseError,
    chat_payload,
    extract_final_answer,
    max_tokens,
    profile_name,
    resolve_engine,
    think_mode,
)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", default=os.environ.get("AGENTBENCH_URL", "http://127.0.0.1:8080"))
    ap.add_argument("--model", default=os.environ.get("AGENTBENCH_MODEL", "qwen3.6-35b-a3b"))
    ap.add_argument("--timeout", type=int, default=180)
    args = ap.parse_args()

    messages = [{
        "role": "user",
        "content": "Write a Python function fib(n) with memoization. Only code.",
    }]
    payload = chat_payload(args.url, args.model, messages, kind="smoke")
    t0 = time.time()
    resp = requests.post(
        f"{args.url.rstrip('/')}/v1/chat/completions",
        headers=auth_headers(),
        json=payload,
        timeout=args.timeout,
    )
    resp.raise_for_status()
    data = resp.json()
    wall = time.time() - t0
    choices = data.get("choices") or []
    if not choices:
        print("smoke_FAIL API response contained no choices")
        return 1
    try:
        answer = extract_final_answer(choices[0], data.get("usage"))
    except (TruncatedResponseError, EmptyAnswerError) as exc:
        print(f"smoke_FAIL {exc}")
        return 1
    if "def fib" not in answer.text:
        print(f"smoke_FAIL content={answer.text[:160]!r} finish={answer.finish_reason}")
        return 1
    tokens = answer.completion_tokens or 0
    print(
        f"smoke_ok profile={profile_name()} think={think_mode()} "
        f"engine={resolve_engine(args.url, args.model)} "
        f"max_tokens={max_tokens('smoke')} ct={tokens} wall={wall:.2f} "
        f"tok_s={tokens / wall if wall else 0:.1f}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
