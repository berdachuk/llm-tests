#!/usr/bin/env bash
set -euo pipefail
cd /home/berdachuk/projects-llm-test/llm-tests
RES=/home/berdachuk/projects-llm-test/llm-tests/basalt-results/20261218-swift-nvfp4-73
URL=http://127.0.0.1:18098
MODEL=qwen4-35b-a3b-swift-nvfp4
TAG=basalt-swift-nvfp4-262k-$(date +%Y%m%d-%H%M)
export PYTHONUNBUFFERED=1 QUALBENCH_API_KEY=local OPENAI_API_KEY=local
mkdir -p "$RES"
echo "=== QUALBENCH START $(date -Iseconds) ===" | tee -a "$RES/suites.log"
set +e
.venv/bin/python -u qualbench/harness/run_all.py \
  --url "$URL" \
  --model "$MODEL" \
  --tag "$TAG" \
  --notes "Basalt 0.9.0 Swift-Qwen4 NVFP4 on 5060 Ti; ctx=262144 expert-cache=6500; parity vs 20261205 RadixArk; harness: qualbench-pg + maven offline cache + angular npm ci" \
  2>&1 | tee "$RES/qualbench.log"
qrc=${PIPESTATUS[0]}
set -e
echo "=== QUALBENCH DONE exit=$qrc $(date -Iseconds) ===" | tee -a "$RES/suites.log"
exit "$qrc"
