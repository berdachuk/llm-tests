#!/usr/bin/env python3
"""Minimal HumanEval runner against an OpenAI-compatible chat endpoint.

Compares locally measured pass@1 to published HumanEval numbers (same
protocol family: generate Python, execute official tests). Does NOT call
frontier APIs.

Usage:
  export OPENAI_BASE_URL=http://192.168.0.175:8080/v1
  export OPENAI_API_KEY="$(tr -d '\\n' < ~/projects-avroflex/avroflex-infra/k8s/secrets/strata-api-key.txt)"
  .venv/bin/python publicbench/humaneval_openai.py --model qwen3.8-flash-next-iq3_s --limit 5
  .venv/bin/python publicbench/humaneval_openai.py --model qwen3.8-flash-next-iq3_s   # full 164

Requires: pip install human-eval openai  (or use repo .venv after installing).
Code execution runs locally — use a sandbox for untrusted hosts.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
import time
from pathlib import Path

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


def generate_one(
    client: OpenAI, model: str, prompt: str, max_tokens: int, reasoning_effort: str
) -> str:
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
    resp = client.chat.completions.create(
        **kwargs, extra_body={"reasoning_effort": reasoning_effort}
    )
    msg = resp.choices[0].message
    content = msg.content or ""
    if not content.strip() and getattr(msg, "reasoning_content", None):
        content = msg.reasoning_content or ""
    return extract_code(content)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", default=os.environ.get("OPENAI_MODEL", "qwen3.8-flash-next-iq3_s"))
    ap.add_argument("--base-url", default=os.environ.get("OPENAI_BASE_URL", "http://127.0.0.1:8080/v1"))
    ap.add_argument("--api-key", default=os.environ.get("OPENAI_API_KEY") or os.environ.get("OPENAI_KEY") or "EMPTY")
    ap.add_argument("--limit", type=int, default=0, help="If >0, only first N problems (smoke).")
    ap.add_argument("--max-tokens", type=int, default=2048)
    ap.add_argument(
        "--reasoning-effort",
        default="low",
        help="Sent as extra_body.reasoning_effort. Default low keeps the previous protocol.",
    )
    ap.add_argument("--out-dir", type=Path, default=Path("publicbench/results"))
    ap.add_argument("--n-workers", type=int, default=4)
    args = ap.parse_args()

    client = OpenAI(base_url=args.base_url.rstrip("/"), api_key=args.api_key)
    problems = read_problems()
    task_ids = sorted(problems.keys())
    if args.limit and args.limit > 0:
        task_ids = task_ids[: args.limit]

    args.out_dir.mkdir(parents=True, exist_ok=True)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    samples_path = args.out_dir / f"humaneval-samples-{stamp}.jsonl"

    samples = []
    t0 = time.time()
    for i, tid in enumerate(task_ids, 1):
        prompt = problems[tid]["prompt"]
        print(f"[{i}/{len(task_ids)}] {tid}", flush=True)
        try:
            completion = generate_one(
                client, args.model, prompt, args.max_tokens, args.reasoning_effort
            )
        except Exception as exc:  # noqa: BLE001
            print(f"  ERROR: {exc}", flush=True)
            raise
        samples.append({"task_id": tid, "completion": completion})
    write_jsonl(str(samples_path), samples)
    print(f"wrote {samples_path} in {time.time() - t0:.1f}s", flush=True)

    # Full HumanEval asserts all 164 tasks; --limit smokes need ignore_incomplete.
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
        "max_tokens": args.max_tokens,
        "reasoning_effort": args.reasoning_effort,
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
