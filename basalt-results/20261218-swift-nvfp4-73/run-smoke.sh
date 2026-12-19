#!/usr/bin/env bash
set -euo pipefail
RES=/home/berdachuk/projects-llm-test/llm-tests/basalt-results/20261218-swift-nvfp4-73
URL=http://127.0.0.1:18098
MODEL=qwen4-35b-a3b-swift-nvfp4
KEY=local
mkdir -p "$RES"
{
  echo "=== SMOKE $(date -Iseconds) ==="
  curl -fsS -m 10 -H "Authorization: Bearer $KEY" "$URL/v1/models"
  echo
  curl -fsS -m 120 -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' \
    "$URL/v1/chat/completions" \
    -d "{\"model\":\"$MODEL\",\"reasoning_effort\":\"off\",\"max_tokens\":128,\"messages\":[{\"role\":\"user\",\"content\":\"Write a Python function fib(n) returning the n-th Fibonacci number. Reply with code only.\"}]}"
  echo
} | tee "$RES/smoke.log"
