#!/usr/bin/env python3
"""Minimal HumanEval runner against an OpenAI-compatible chat endpoint.

Compares locally measured pass@1 to published HumanEval numbers (same
protocol family: generate Python, execute official tests). Does NOT call
frontier APIs.

Usage:
  export OPENAI_BASE_URL=http://192.168.0.175:8080/v1
  export OPENAI_API_KEY=EMPTY
  .venv/bin/python publicbench/humaneval_openai.py --model qwen3.8-flash-next-iq3_s --limit 5
  .venv/bin/python publicbench/humaneval_openai.py --model qwen3.8-flash-next-iq3_s   # full 164

Requires: human-eval openai in the repo venv.
Code execution runs locally — use a sandbox for untrusted hosts.

Reply budget comes from LLM_TEST_PROFILE (compare=8192, legacy=2048)
unless --max-tokens is set. Truncated or reasoning-only replies are not
graded as code.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from protocol import (  # noqa: E402
    EmptyAnswerError,
    TruncatedResponseError,
    extract_final_answer,
    max_tokens as profile_max_tokens,
    profile_name,
    reasoning_fields,
    resolve_engine,
    think_mode,
)

try:
    from human_eval.data import read_problems, write_jsonl
    from human_eval.evaluation import evaluate_functional_correctness
except ImportError:
    print(
        "ERROR: human-eval package missing. Install with:\n"
        "  .venv/bin/pip install human-eval openai",
        file=sys.stderr,
    )
    sys.exit(2)

try:
    from openai import OpenAI
except ImportError:
    print("ERROR: openai package missing. .venv/bin/pip install openai", file=sys.stderr)
    sys.exit(2)

FENCE_RE = re.compile(r"```(?:python)?\s*([\s\S]*?)```", re.IGNORECASE)


def extract_code(text: str) -> str:
    text = (text or "").strip()
    fences = FENCE_RE.findall(text)
    if fences:
        return fences[0].strip()
    return text


def generate_one(client: OpenAI, model: str, prompt: str, max_tokens: int, engine: str) -> tuple[str, dict]:
    messages = [
        {
            "role": "user",
            "content": (
                "Complete the following Python function. "
                "Return only the full function implementation in a ```python``` fence.\n\n"
                f"{prompt}"
            ),
        }
    ]
    kwargs = {
        "model": model,
        "messages": messages,
        "temperature": 0,
        "max_tokens": max_tokens,
    }
    extra = reasoning_fields(engine)
    if extra:
        kwargs["extra_body"] = extra
    resp = client.chat.completions.create(**kwargs)
    choice = resp.choices[0]
    msg = choice.message
    payload = {
        "finish_reason": choice.finish_reason,
        "message": {
            "content": msg.content or "",
            "reasoning_content": getattr(msg, "reasoning_content", None) or "",
        },
    }
    usage = None
    if resp.usage is not None:
        usage = {"completion_tokens": getattr(resp.usage, "completion_tokens", None)}
    try:
        answer = extract_final_answer(payload, usage, allow_reasoning_fallback=False)
    except TruncatedResponseError as exc:
        return "", {"truncated": True, "error": str(exc), "finish_reason": choice.finish_reason}
    except EmptyAnswerError as exc:
        return "", {"truncated": False, "error": str(exc), "finish_reason": choice.finish_reason}
    return extract_code(answer.text), {
        "truncated": False,
        "finish_reason": answer.finish_reason,
        "content_len": answer.content_len,
        "reasoning_len": answer.reasoning_len,
        "completion_tokens": answer.completion_tokens,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", default=os.environ.get("OPENAI_MODEL", "qwen3.8-flash-next-iq3_s"))
    ap.add_argument("--base-url", default=os.environ.get("OPENAI_BASE_URL", "http://127.0.0.1:8080/v1"))
    ap.add_argument("--api-key", default=os.environ.get("OPENAI_API_KEY") or os.environ.get("OPENAI_KEY") or "EMPTY")
    ap.add_argument("--limit", type=int, default=0, help="If >0, only first N problems (smoke).")
    ap.add_argument(
        "--max-tokens",
        type=int,
        default=0,
        help="Override profile reply budget. 0 uses LLM_TEST_PROFILE.",
    )
    ap.add_argument("--out-dir", type=Path, default=Path("publicbench/results"))
    ap.add_argument("--n-workers", type=int, default=4)
    args = ap.parse_args()

    budget = args.max_tokens if args.max_tokens > 0 else profile_max_tokens("humaneval")
    base = args.base_url.rstrip("/")
    models_root = base[:-3] if base.endswith("/v1") else base
    engine = resolve_engine(models_root, args.model)

    client = OpenAI(base_url=base, api_key=args.api_key)
    problems = read_problems()
    task_ids = sorted(problems.keys())
    if args.limit and args.limit > 0:
        task_ids = task_ids[: args.limit]

    args.out_dir.mkdir(parents=True, exist_ok=True)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    samples_path = args.out_dir / f"humaneval-samples-{stamp}.jsonl"

    samples = []
    truncated = 0
    empty = 0
    t0 = time.time()
    for i, tid in enumerate(task_ids, 1):
        prompt = problems[tid]["prompt"]
        print(f"[{i}/{len(task_ids)}] {tid}", flush=True)
        try:
            completion, meta = generate_one(client, args.model, prompt, budget, engine)
        except Exception as exc:  # noqa: BLE001
            print(f"  ERROR: {exc}", flush=True)
            raise
        if meta.get("truncated"):
            truncated += 1
            print(f"  truncated: {meta.get('error')}", flush=True)
        elif meta.get("error"):
            empty += 1
            print(f"  empty: {meta.get('error')}", flush=True)
        samples.append({"task_id": tid, "completion": completion})
    write_jsonl(str(samples_path), samples)
    print(f"wrote {samples_path} in {time.time() - t0:.1f}s", flush=True)

    pass_at = evaluate_functional_correctness(
        str(samples_path),
        n_workers=args.n_workers,
        k=[1],
        ignore_incomplete=bool(args.limit and args.limit > 0),
    )
    summary = {
        "model": args.model,
        "base_url": args.base_url,
        "n_problems": len(task_ids),
        "limit": args.limit,
        "profile": profile_name(),
        "engine": engine,
        "think": think_mode(),
        "max_tokens": budget,
        "truncated": truncated,
        "empty": empty,
        "samples_path": str(samples_path),
        "pass_at": pass_at,
        "wall_s": time.time() - t0,
    }
    summary_path = args.out_dir / f"humaneval-summary-{stamp}.json"
    summary_path.write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps(summary, indent=2))
    print(f"summary: {summary_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
