#!/bin/bash
# Run full llm-tests against Qwen4 on :18080 once service is up.
# Qualbench/agentbench non-zero exits must not abort the rest of the suite.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$(cd "$(dirname "$0")" && pwd)"
URL="${AGENTBENCH_URL:-http://192.168.0.175:18080}"
MODEL="${AGENTBENCH_MODEL:-qwen4-35b-a3b-ud-iq4_xs}"
KEY_FILE="${QUALBENCH_API_KEY_FILE:-$HOME/projects-avroflex/avroflex-infra/k8s/secrets/strata-api-key.txt}"
KEY=$(tr -d '\n' < "$KEY_FILE")
export QUALBENCH_API_KEY="$KEY" OPENAI_API_KEY="$KEY" AGENTBENCH_API_KEY="$KEY"
export AGENTBENCH_URL="$URL" AGENTBENCH_MODEL="$MODEL" PYTHONUNBUFFERED=1
cd "$ROOT"
PY="${ROOT}/.venv/bin/python"
[[ -x "$PY" ]] || { echo "missing $PY"; exit 1; }
echo "Waiting for $URL/v1/models ..."
for i in $(seq 1 180); do
  if curl -fsS -m 3 -H "Authorization: Bearer $KEY" "$URL/v1/models" >/dev/null 2>&1; then
    echo UP; break
  fi
  sleep 10
  [[ $i -eq 180 ]] && { echo TIMEOUT; exit 1; }
done
docker start qualbench-pg >/dev/null 2>&1 || true
rc=0
if [[ "${SKIP_QUALBENCH:-0}" != 1 ]]; then
  echo "=== qualbench full ==="
  set +e
  "$PY" -u qualbench/harness/run_all.py --url "$URL" --model "$MODEL" --tag "qwen4-iq4xs-full50-$(date +%Y%m%d)" \
    | tee "$OUT/qualbench-full.log"
  qrc=${PIPESTATUS[0]}
  set -e
  echo "qualbench_exit=$qrc" | tee -a "$OUT/qualbench-full.log"
  [[ $qrc -eq 0 ]] || rc=$qrc
else
  echo "=== qualbench skipped (SKIP_QUALBENCH=1) ==="
fi
echo "=== agentbench default ==="
set +e
.venv/bin/pytest agentbench/tests -q --tb=line -m 'not slow and not concurrency and not large_context' \
  | tee "$OUT/agentbench-default.log"
arc=${PIPESTATUS[0]}
set -e
echo "agentbench_default_exit=$arc" | tee -a "$OUT/agentbench-default.log"
[[ $arc -eq 0 ]] || rc=$arc
echo "=== agentbench slow ==="
set +e
.venv/bin/pytest agentbench/tests -q --tb=line --run-slow \
  | tee "$OUT/agentbench-slow.log"
src=${PIPESTATUS[0]}
set -e
echo "agentbench_slow_exit=$src" | tee -a "$OUT/agentbench-slow.log"
[[ $src -eq 0 ]] || rc=$src
echo "ALL_TESTS_DONE $(date -Is) suite_rc=$rc" | tee "$OUT/TESTS_DONE"
exit "$rc"
