#!/usr/bin/env python3
"""Unified qualbench runner.

Invokes each category's own `check.py --all` as a subprocess against a
given server/model, parses the `[PASS]`/`[FAIL]` lines every harness
already prints, and aggregates everything into one report (JSON +
Markdown) under `results/`.

This intentionally does NOT reimplement any category's grading logic --
each category's check.py remains the single source of truth for how its
own tasks are graded. This script is purely an aggregator/reporter.

Usage:
    python3 harness/run_all.py --url http://127.0.0.1:8000 --model qwen3.6-35b-a3b --tag fp8
    python3 harness/run_all.py --tag nvfp4 --categories java-spring,ts-angular

QUALBENCH_OUTPUT_TOKENS, when set, asks the server for that many output
tokens before the categories run and records the cap the slot accepted.
The probe reads GET /slots and cancels the stream. A short cap fails the run.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

import requests

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parents[1]))
from http_auth import auth_headers  # noqa: E402
from protocol import ProtocolError, advertised_context, detect_engine, profile_name  # noqa: E402

QUALBENCH_ROOT = HERE.parent
FIXTURES = QUALBENCH_ROOT / "fixtures"
RESULTS = QUALBENCH_ROOT / "results"

# category id -> (fixtures subdir, extra timeout override in seconds or None)
CATEGORIES = {
    "java-spring": {"dir": "java-spring", "timeout": 180},
    "ts-angular": {"dir": "ts-angular", "timeout": 300},
    "sql-migrations": {"dir": "sql-migrations", "timeout": 300},
    "mcp-tools": {"dir": "mcp-tools", "timeout": 300},
    "security-review": {"dir": "security-review", "timeout": 180},
    "long-context": {"dir": "long-context", "timeout": 600},
    # One "task" here is a visual-domain bucket of many images, so the
    # per-task budget covers a whole bucket rather than a single prompt.
    # Opt-in (see OPT_IN_CATEGORIES): it needs a vision-enabled server and
    # media staged outside git, so it must not silently join the default
    # 50-task text run that every historical baseline is measured against.
    "multimodal": {"dir": "multimodal", "timeout": 900},
}

# Categories excluded from the default "run everything" selection. Request
# them explicitly with --categories.
OPT_IN_CATEGORIES = {"multimodal"}

TASK_LINE_RE = re.compile(r"^\[(PASS|FAIL)\]\s+(\S+)(?:\s+\(([\d.]+)s\))?\s*$")
ARTIFACT_LINE_RE = re.compile(r"^\[ARTIFACT\]\s+(\S+)\s+(.+)$")


def parse_reason_line(line: str) -> str | None:
    if not line.startswith("    "):
        return None
    stripped = line.strip()
    if not stripped:
        return None
    if stripped.startswith("- "):
        return stripped[2:].strip()
    return stripped


def preflight_server(url: str, model: str, timeout_s: float) -> dict:
    endpoint = f"{url.rstrip('/')}/v1/models"
    checked_at = datetime.now(timezone.utc).isoformat()
    try:
        resp = requests.get(endpoint, headers=auth_headers(), timeout=timeout_s)
        resp.raise_for_status()
    except Exception as exc:  # noqa: BLE001
        raise RuntimeError(f"failed to query {endpoint}: {exc}") from exc

    try:
        payload = resp.json()
    except ValueError as exc:
        raise RuntimeError(f"{endpoint} returned non-JSON data") from exc

    data = payload.get("data")
    if not isinstance(data, list):
        raise RuntimeError(f"{endpoint} response missing 'data' list")

    available_model_ids: list[str] = []
    selected_model_entry: dict | None = None
    for item in data:
        if not isinstance(item, dict):
            continue
        model_id = item.get("id")
        if not isinstance(model_id, str):
            continue
        available_model_ids.append(model_id)
        if model_id == model and selected_model_entry is None:
            selected_model_entry = item

    if selected_model_entry is None:
        preview = ", ".join(available_model_ids[:8])
        if len(available_model_ids) > 8:
            preview += ", ..."
        raise RuntimeError(
            f"requested model '{model}' not advertised by server at {endpoint}. "
            f"Available model ids: {preview or '(none)'}"
        )

    try:
        advertised_context(selected_model_entry)
        detect_engine(selected_model_entry)
    except ProtocolError as exc:
        raise RuntimeError(str(exc)) from exc

    return {
        "checked_at": checked_at,
        "models_url": endpoint,
        "requested_model": model,
        "requested_model_found": True,
        "available_model_ids": available_model_ids,
        "selected_model_entry": selected_model_entry,
    }


def probe_output_cap(url: str, model: str, asked: int, timeout_s: float) -> dict:
    """Ask for `asked` output tokens and read the cap the slot accepted.

    Basalt does not publish the output budget on `/v1/models`. The live cap
    is on `GET /slots` while a stream is open. The stream is cancelled as
    soon as the cap is visible, so the probe does not generate the reply.
    """
    root = url.rstrip("/")
    headers = {"Content-Type": "application/json", **auth_headers()}
    payload = {
        "model": model,
        "stream": True,
        "temperature": 0,
        "reasoning_effort": "off",
        "max_tokens": asked,
        "messages": [{
            "role": "user",
            "content": "Output the integers from 1 upward, one per line. Do not stop.",
        }],
    }
    response = requests.post(
        f"{root}/v1/chat/completions",
        headers=headers,
        json=payload,
        timeout=timeout_s,
        stream=True,
    )
    try:
        if response.status_code != 200:
            raise RuntimeError(
                f"output-cap probe returned HTTP {response.status_code}: {response.text[:400]}"
            )
        deadline = time.time() + min(timeout_s, 60)
        seen = None
        while time.time() < deadline:
            slots = requests.get(f"{root}/slots", headers=auth_headers(), timeout=5)
            if slots.status_code != 200:
                raise RuntimeError(
                    f"GET {root}/slots returned HTTP {slots.status_code}; "
                    "QUALBENCH_OUTPUT_TOKENS needs the slot cap"
                )
            rows = slots.json()
            if not isinstance(rows, list):
                raise RuntimeError(("unexpected /slots payload: " + repr(rows))[:400])
            row = next((item for item in rows if item.get("is_processing")), None)
            if row and row.get("prompt_tokens") and row.get("max_tokens"):
                seen = row
                break
            time.sleep(0.2)
        if seen is None:
            raise RuntimeError("slot never reported a running output cap")
        settled = int(seen["max_tokens"])
        if settled < asked:
            raise RuntimeError(
                f"asked max_tokens={asked}, slot accepted {settled} "
                f"at prompt_tokens={seen.get('prompt_tokens')}"
            )
        return {
            "asked": asked,
            "settled": settled,
            "prompt_tokens": int(seen["prompt_tokens"]),
        }
    finally:
        response.close()
        idle_deadline = time.time() + 20
        while time.time() < idle_deadline:
            try:
                rows = requests.get(f"{root}/slots", headers=auth_headers(), timeout=5).json()
            except requests.RequestException as exc:
                raise RuntimeError(f"output-cap probe could not re-read /slots: {exc}") from exc
            if isinstance(rows, list) and not any(item.get("is_processing") for item in rows):
                break
            time.sleep(0.2)
        else:
            raise RuntimeError("slot stayed busy after the output-cap probe was cancelled")


def read_git_metadata(repo_dir: Path) -> dict:
    commit = None
    dirty = None
    try:
        cp = subprocess.run(
            ["git", "rev-parse", "HEAD"],
            cwd=repo_dir,
            capture_output=True,
            text=True,
            check=True,
        )
        commit = cp.stdout.strip() or None

        dp = subprocess.run(
            ["git", "status", "--porcelain"],
            cwd=repo_dir,
            capture_output=True,
            text=True,
            check=True,
        )
        dirty = bool(dp.stdout.strip())
    except Exception:  # noqa: BLE001
        pass

    return {
        "repo": str(repo_dir),
        "commit": commit,
        "dirty": dirty,
    }


def run_category(cat_id: str, cfg: dict, url: str, model: str, extra_timeout: int | None) -> dict:
    cat_dir = FIXTURES / cfg["dir"]
    check_py = cat_dir / "check.py"
    timeout_s = extra_timeout or cfg["timeout"]

    cmd = [
        sys.executable, str(check_py), "--all",
        "--url", url, "--model", model,
        "--timeout", str(timeout_s),
        "--emit-artifacts",
    ]

    print(f"\n=== Running category: {cat_id} (per-task timeout {timeout_s}s) ===")
    t0 = time.time()
    try:
        # Give the whole category run generous wall-clock room: worst case
        # is every task individually timing out back-to-back.
        proc = subprocess.run(
            cmd, cwd=cat_dir, capture_output=True, text=True,
            timeout=timeout_s * 20 + 120,
        )
        stdout = proc.stdout
        stderr = proc.stderr
        returncode = proc.returncode
        category_timed_out = False
    except subprocess.TimeoutExpired as e:
        stdout = (e.stdout or b"").decode() if isinstance(e.stdout, bytes) else (e.stdout or "")
        stderr = (e.stderr or b"").decode() if isinstance(e.stderr, bytes) else (e.stderr or "")
        returncode = -1
        category_timed_out = True
    elapsed = time.time() - t0

    tasks = []
    artifact_by_task: dict[str, dict] = {}
    category_logs: list[str] = []
    current_task: dict | None = None
    for line in stdout.splitlines():
        m = TASK_LINE_RE.match(line)
        if m:
            status, task_id, task_elapsed = m.groups()
            current_task = {
                "id": task_id,
                "passed": status == "PASS",
                "elapsed_s": float(task_elapsed) if task_elapsed else None,
                "reasons": [],
            }
            tasks.append(current_task)
            continue

        art = ARTIFACT_LINE_RE.match(line)
        if art:
            task_id, payload = art.groups()
            try:
                artifact_by_task[task_id] = json.loads(payload)
            except json.JSONDecodeError as exc:
                category_logs.append(f"artifact parse failed for {task_id}: {exc}")
                print(f"    artifact parse failed for {task_id}: {exc}")
            continue

        reason = parse_reason_line(line)
        if reason is not None and current_task is not None:
            current_task["reasons"].append(reason)
            continue

        if line.strip():
            category_logs.append(line)
            print(f"    {line}")

    n_pass = sum(1 for t in tasks if t["passed"])
    n_total = len(tasks)
    n_truncated = 0

    for task in tasks:
        artifact = artifact_by_task.get(task["id"])
        if artifact is not None:
            task["artifact"] = artifact
        truncated = bool((artifact or {}).get("truncated")) or any(
            str(reason).startswith("truncated:") for reason in task.get("reasons") or []
        )
        task["truncated"] = truncated
        if truncated:
            n_truncated += 1

    print(
        f"--- {cat_id}: {n_pass}/{n_total} passed, {n_truncated} truncated "
        f"({elapsed:.1f}s wall) ---"
    )
    if returncode not in (0, 1) or category_timed_out:
        print(f"    WARNING: harness exited abnormally (code={returncode}, timed_out={category_timed_out})")
        if stderr.strip():
            print("    stderr tail:")
            for line in stderr.strip().splitlines()[-15:]:
                print(f"    {line}")

    return {
        "category": cat_id,
        "n_pass": n_pass,
        "n_total": n_total,
        "n_truncated": n_truncated,
        "wall_s": elapsed,
        "returncode": returncode,
        "timed_out": category_timed_out,
        "tasks": tasks,
        "artifact_count": len(artifact_by_task),
        "logs": category_logs,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--url", default="http://127.0.0.1:8000")
    parser.add_argument("--model", default="qwen3.6-35b-a3b")
    parser.add_argument("--notes", default="", help="Optional free-form notes to store in the run report.")
    parser.add_argument("--tag", required=True,
                         help="Short label for this run, e.g. 'fp8' or 'nvfp4' -- used in the output filename.")
    parser.add_argument("--categories", default=None,
                         help="Comma-separated subset of category ids to run "
                              f"(default: all except opt-in {sorted(OPT_IN_CATEGORIES)}).")
    parser.add_argument("--timeout", type=int, default=None,
                         help="Override every category's per-task --timeout.")
    parser.add_argument("--preflight-timeout", type=float, default=30.0,
                         help="Timeout (seconds) for the /v1/models preflight check.")
    args = parser.parse_args()

    if args.categories:
        selected = [c.strip() for c in args.categories.split(",")]
        unknown = [c for c in selected if c not in CATEGORIES]
        if unknown:
            parser.error(f"unknown category id(s): {unknown}. Known: {list(CATEGORIES)}")
    else:
        selected = [c for c in CATEGORIES if c not in OPT_IN_CATEGORIES]

    if "long-context" in selected:
        try:
            import tiktoken  # noqa: F401
        except ImportError:
            print(
                "ERROR: long-context requires tiktoken in this interpreter "
                f"({sys.executable}). Use the repo venv "
                "(.venv/bin/python) or: python -m pip install -r requirements.txt",
                file=sys.stderr,
            )
            return 2

    print("=== Preflight: checking server model list ===", flush=True)
    try:
        preflight = preflight_server(args.url, args.model, args.preflight_timeout)
    except RuntimeError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2
    print(
        f"Preflight OK: model '{args.model}' is advertised "
        f"({len(preflight['available_model_ids'])} model(s) total)."
    )

    output_probe = None
    output_asked = os.environ.get("QUALBENCH_OUTPUT_TOKENS", "").strip()
    if output_asked:
        try:
            asked = int(output_asked)
        except ValueError:
            print(f"ERROR: QUALBENCH_OUTPUT_TOKENS must be an integer, got {output_asked!r}", file=sys.stderr)
            return 2
        if asked <= 0:
            print("ERROR: QUALBENCH_OUTPUT_TOKENS must be > 0", file=sys.stderr)
            return 2
        print(f"=== Output cap: asking max_tokens={asked} ===", flush=True)
        try:
            output_probe = probe_output_cap(args.url, args.model, asked, args.preflight_timeout)
        except RuntimeError as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 2
        print(
            f"Output cap OK: asked {output_probe['asked']}, "
            f"slot accepted {output_probe['settled']} "
            f"at prompt_tokens={output_probe['prompt_tokens']}."
        )

    RESULTS.mkdir(parents=True, exist_ok=True)

    run_started_at = datetime.now(timezone.utc).isoformat()
    t0 = time.time()
    git_meta = read_git_metadata(QUALBENCH_ROOT.parent)

    category_results = []
    for cat_id in selected:
        result = run_category(cat_id, CATEGORIES[cat_id], args.url, args.model, args.timeout)
        category_results.append(result)

    total_wall = time.time() - t0
    total_pass = sum(r["n_pass"] for r in category_results)
    total_tasks = sum(r["n_total"] for r in category_results)
    total_truncated = sum(r.get("n_truncated", 0) for r in category_results)

    report = {
        "tag": args.tag,
        "url": args.url,
        "model": args.model,
        "notes": args.notes,
        "selected_categories": selected,
        "timeout_override_s": args.timeout,
        "runner_python": sys.version.split()[0],
        "suite_git_commit": git_meta["commit"],
        "suite_git_dirty": git_meta["dirty"],
        "preflight": preflight,
        "profile": profile_name(),
        "engine": detect_engine(preflight["selected_model_entry"]),
        "output_cap": output_probe,
        "started_at": run_started_at,
        "finished_at": datetime.now(timezone.utc).isoformat(),
        "total_wall_s": total_wall,
        "total_pass": total_pass,
        "total_tasks": total_tasks,
        "total_truncated": total_truncated,
        "categories": category_results,
    }

    timestamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    json_path = RESULTS / f"run-{args.tag}-{timestamp}.json"
    json_path.write_text(json.dumps(report, indent=2))

    md_path = RESULTS / f"run-{args.tag}-{timestamp}.md"
    md_path.write_text(render_markdown(report))

    print(
        f"\n=== TOTAL: {total_pass}/{total_tasks} passed, "
        f"{total_truncated} truncated ({total_wall:.1f}s wall) ==="
    )
    print(f"Report written to:\n  {json_path}\n  {md_path}")

    return 0 if total_pass == total_tasks else 1


def render_markdown(report: dict) -> str:
    preflight = report.get("preflight") or {}
    selected_entry = preflight.get("selected_model_entry") or {}
    try:
        advertised_ctx = advertised_context(selected_entry) if selected_entry else None
    except ProtocolError:
        advertised_ctx = None

    lines = [
        f"# qualbench run: {report['tag']}",
        "",
        f"- Server: `{report['url']}`",
        f"- Model: `{report['model']}`",
        f"- Selected categories: `{', '.join(report.get('selected_categories') or [])}`",
        f"- Started: {report['started_at']}",
        f"- Finished: {report['finished_at']}",
        f"- Total wall time: {report['total_wall_s']:.1f}s",
        f"- **Total: {report['total_pass']}/{report['total_tasks']} passed**",
        f"- Truncated: `{report.get('total_truncated', 0)}`",
        "",
        "| Category | Pass | Total | Wall (s) |",
        "|---|---|---|---|",
    ]

    if report.get("notes"):
        lines.insert(5, f"- Notes: {report['notes']}")
    if report.get("suite_git_commit"):
        lines.insert(5, f"- Suite commit: `{report['suite_git_commit']}`")
    if report.get("suite_git_dirty") is not None:
        lines.insert(6, f"- Suite git dirty: `{report['suite_git_dirty']}`")
    if preflight.get("requested_model_found"):
        lines.insert(7, "- Preflight: requested model present in `/v1/models`")
    if advertised_ctx is not None:
        lines.insert(8, f"- Advertised context length: `{advertised_ctx}`")
    if report.get("profile"):
        lines.insert(9, f"- Profile: `{report['profile']}`")
    if report.get("engine"):
        lines.insert(10, f"- Engine: `{report['engine']}`")
    output_cap = report.get("output_cap")
    if output_cap:
        table_at = lines.index("| Category | Pass | Total | Wall (s) |")
        lines.insert(
            table_at,
            "- Output cap: asked `{asked}`, slot accepted `{settled}` "
            "at prompt `{prompt}`".format(
                asked=output_cap["asked"],
                settled=output_cap["settled"],
                prompt=output_cap["prompt_tokens"],
            ),
        )

    for r in report["categories"]:
        flag = "" if r["returncode"] in (0, 1) and not r["timed_out"] else " ⚠️"
        lines.append(f"| {r['category']} | {r['n_pass']} | {r['n_total']} | {r['wall_s']:.1f}{flag} |")

    lines.append("")
    lines.append("## Task-level detail")
    for r in report["categories"]:
        lines.append("")
        lines.append(f"### {r['category']} ({r['n_pass']}/{r['n_total']})")
        for t in r["tasks"]:
            status = "PASS" if t["passed"] else "FAIL"
            elapsed = f" ({t['elapsed_s']:.1f}s)" if t["elapsed_s"] is not None else ""
            lines.append(f"- [{status}] {t['id']}{elapsed}")
            for reason in t.get("reasons") or []:
                lines.append(f"  - {reason}")

    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    sys.exit(main())
