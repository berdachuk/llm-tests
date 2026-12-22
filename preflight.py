#!/usr/bin/env python3
"""Fail the suite before scoring if the stand or protocol contract is broken."""
from __future__ import annotations

import argparse
import json
import os
import shutil
import socket
import subprocess
import sys
from pathlib import Path

import requests

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "qualbench" / "harness"))

from http_auth import auth_headers  # noqa: E402
from protocol import (  # noqa: E402
    EmptyAnswerError,
    ProtocolError,
    TruncatedResponseError,
    advertised_context,
    detect_engine,
    extract_final_answer,
    profile_name,
    reasoning_fields,
    think_mode,
)

REQUIRED_IMPORTS = ("pytest", "tiktoken", "requests", "jsonschema")
OPTIONAL_HE = ("human_eval", "openai")


def fail(message: str) -> None:
    raise SystemExit(f"PREFLIGHT FAIL: {message}")


def check_imports(require_he: bool) -> None:
    missing = []
    for name in REQUIRED_IMPORTS + (OPTIONAL_HE if require_he else ()):
        try:
            __import__(name)
        except ImportError:
            missing.append(name)
    if missing:
        fail(f"interpreter {sys.executable} missing: {', '.join(missing)}")


def check_pg() -> None:
    try:
        with socket.create_connection(("127.0.0.1", 15432), timeout=2):
            return
    except OSError as exc:
        fail(f"qualbench-pg is not accepting connections on 127.0.0.1:15432 ({exc})")


def check_java() -> None:
    java_home = os.environ.get("JAVA_HOME", "")
    java = Path(java_home) / "bin" / "java" if java_home else Path(shutil.which("java") or "")
    if not java or not Path(java).exists():
        fail("java not found; set JAVA_HOME to a JDK 21")
    proc = subprocess.run([str(java), "-version"], capture_output=True, text=True)
    text = (proc.stderr or "") + (proc.stdout or "")
    if 'version "21' not in text and "version \"21" not in text:
        fail(f"JAVA_HOME must be JDK 21, got: {text.splitlines()[0] if text else 'no version'}")
    mvn = shutil.which("mvn")
    if not mvn:
        fail("mvn not on PATH")
    fixture = ROOT / "qualbench" / "fixtures" / "java-spring" / "base"
    try:
        proc = subprocess.run(
            [mvn, "-o", "-q", "-DskipTests", "compile"],
            cwd=fixture,
            capture_output=True,
            text=True,
            timeout=180,
        )
    except subprocess.TimeoutExpired:
        fail("mvn -o compile timed out for java-spring fixture")
    if proc.returncode != 0:
        tail = "\n".join((proc.stdout + proc.stderr).splitlines()[-20:])
        fail(f"mvn -o compile failed for java-spring fixture:\n{tail}")


def check_node_modules() -> None:
    path = ROOT / "qualbench" / "fixtures" / "ts-angular" / "base" / "node_modules"
    if not path.is_dir():
        fail(f"missing {path}")


def fetch_model(url: str, model: str, timeout: float) -> dict:
    endpoint = f"{url.rstrip('/')}/v1/models"
    try:
        resp = requests.get(endpoint, headers=auth_headers(), timeout=timeout)
        resp.raise_for_status()
        payload = resp.json()
    except Exception as exc:  # noqa: BLE001
        fail(f"cannot read {endpoint}: {exc}")
    for item in payload.get("data") or []:
        if isinstance(item, dict) and item.get("id") == model:
            return item
    fail(f"model {model!r} not advertised by {endpoint}")
    raise AssertionError("unreachable")


def chat(url: str, payload: dict, timeout: float) -> dict:
    resp = requests.post(
        f"{url.rstrip('/')}/v1/chat/completions",
        headers={"Content-Type": "application/json", **auth_headers()},
        json=payload,
        timeout=timeout,
    )
    if resp.status_code != 200:
        fail(f"chat probe HTTP {resp.status_code}: {resp.text[:300]}")
    try:
        data = resp.json()
    except ValueError as exc:
        fail(f"chat probe returned non-JSON: {exc}")
    if not data.get("choices"):
        fail("chat probe returned no choices")
    return data


def check_think(url: str, model: str, engine: str, timeout: float) -> None:
    prompt = [{"role": "user", "content": "Reply with exactly: pong"}]
    default_payload = {
        "model": model,
        "messages": prompt,
        "temperature": 0,
        "max_tokens": 256,
    }
    default_payload.update(reasoning_fields(engine, "default"))
    data = chat(url, default_payload, timeout)
    choice = data["choices"][0]
    message = choice.get("message") or {}
    content = message.get("content") or ""
    reasoning = message.get("reasoning_content") or ""
    if not content.strip() and not reasoning.strip():
        fail("think=default probe returned empty content and empty reasoning")

    off_payload = {
        "model": model,
        "messages": prompt,
        "temperature": 0,
        "max_tokens": 64,
    }
    off_payload.update(reasoning_fields(engine, "off"))
    off = chat(url, off_payload, timeout)
    off_choice = off["choices"][0]
    try:
        answer = extract_final_answer(off_choice, off.get("usage"))
    except (TruncatedResponseError, EmptyAnswerError) as exc:
        fail(f"think=off probe failed: {exc}")
    if "pong" not in answer.text.lower():
        fail(f"think=off probe content was {answer.text[:160]!r}, expected pong")
    if answer.reasoning_len > 80:
        fail(
            "think=off probe still produced long reasoning_content "
            f"({answer.reasoning_len} chars); engine map did not disable thinking"
        )


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", default=os.environ.get("AGENTBENCH_URL", "http://127.0.0.1:8080"))
    ap.add_argument("--model", default=os.environ.get("AGENTBENCH_MODEL", "qwen3.6-35b-a3b"))
    ap.add_argument("--timeout", type=float, default=60.0)
    ap.add_argument("--require-humaneval", action="store_true")
    ap.add_argument("--skip-stand", action="store_true", help="Skip local java/pg/node checks.")
    args = ap.parse_args()

    check_imports(args.require_humaneval)
    if not args.skip_stand:
        check_pg()
        check_java()
        check_node_modules()

    entry = fetch_model(args.url, args.model, args.timeout)
    try:
        ctx = advertised_context(entry)
        engine = detect_engine(entry)
    except ProtocolError as exc:
        fail(str(exc))
    check_think(args.url, args.model, engine, args.timeout)
    print(json.dumps({
        "ok": True,
        "profile": profile_name(),
        "think": think_mode(),
        "engine": engine,
        "context": ctx,
        "model": args.model,
    }))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
