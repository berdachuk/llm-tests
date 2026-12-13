#!/bin/bash
# A/B: same mlfix Q6_K + MTP-1207 spec 3, Loop OFF. Smoke tok/s + LiveCodeBench v5.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$(cd "$(dirname "$0")" && pwd)"
URL="${AGENTBENCH_URL:-http://192.168.0.175:8080}"
MODEL="${AGENTBENCH_MODEL:-qwen4-35b-a3b-ud-q4_k_xl}"
KEY_FILE="${QUALBENCH_API_KEY_FILE:-$HOME/projects-avroflex/avroflex-infra/k8s/secrets/strata-api-key.txt}"
KEY=$(tr -d '\n' < "$KEY_FILE")
export QUALBENCH_API_KEY="$KEY" OPENAI_API_KEY="$KEY" AGENTBENCH_API_KEY="$KEY" OPENAI_KEY="$KEY"
export AGENTBENCH_URL="$URL" AGENTBENCH_MODEL="$MODEL" OPENAI_BASE_URL="${URL%/}/v1" OPENAI_MODEL="$MODEL"
export PYTHONUNBUFFERED=1
cd "$ROOT"
PY="${ROOT}/.venv/bin/python"
[[ -x "$PY" ]] || { echo "missing $PY"; exit 1; }
LCB_ROOT="${LCB_ROOT:-$HOME/src/LiveCodeBench}"
LCB_VENV="${LCB_VENV:-/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/venv}"
LCB_SAVE_NAME="${LCB_SAVE_NAME:-Qwen4-Q4KXL-mlfix-noloop-20261213}"
mkdir -p "$OUT"

echo "Waiting for $URL model=$MODEL ..."
for i in $(seq 1 60); do
  if curl -fsS -m 3 -H "Authorization: Bearer $KEY" "$URL/v1/models" 2>/dev/null | grep -q "$MODEL"; then
    echo UP; break
  fi
  sleep 5
  [[ $i -eq 60 ]] && { echo TIMEOUT; exit 1; }
done

rc=0
echo "=== smoke ===" | tee "$OUT/suite.log"
set +e
"$PY" - <<'PY' | tee -a "$OUT/suite.log" | tee "$OUT/smoke.log"
import os, time, json, urllib.request, urllib.error, sys
url = os.environ["AGENTBENCH_URL"].rstrip("/") + "/v1/chat/completions"
key = os.environ["OPENAI_API_KEY"]
body = json.dumps({
  "model": os.environ["AGENTBENCH_MODEL"],
  "messages": [{"role": "user", "content": "Write a Python function fib(n) with memoization. Only code."}],
  "max_tokens": 256, "temperature": 0,
}).encode()
req = urllib.request.Request(url, data=body, headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"})
t0 = time.time()
try:
  with urllib.request.urlopen(req, timeout=180) as r:
    data = json.load(r)
except urllib.error.HTTPError as e:
  print(f"smoke_FAIL http={e.code}"); sys.exit(1)
dt = time.time() - t0
comp = (data.get("usage") or {}).get("completion_tokens") or 0
content = ((data.get("choices") or [{}])[0].get("message") or {}).get("content") or ""
if "def fib" not in content:
  print(f"smoke_FAIL content={content[:160]!r}"); sys.exit(1)
print(f"smoke_ok ct={comp} wall={dt:.2f} tok_s={comp/dt if dt else 0:.1f}")
PY
[[ $? -eq 0 ]] || rc=1
set -e

echo "=== LiveCodeBench release_v5 ===" | tee -a "$OUT/suite.log"
set +e
if [[ -x "$LCB_VENV/bin/python" ]]; then
  (
    cd "$LCB_ROOT"
    export OPENAI_BASE_URL="${URL%/}/v1" OPENAI_KEY="$KEY" OPENAI_API_KEY="$KEY" OPENAI_MODEL="$MODEL"
    "$LCB_VENV/bin/python" -m lcb_runner.runner.main \
      --model qwen3.8-flash-next-iq3_s \
      --scenario codegeneration \
      --evaluate \
      --release_version release_v5 \
      --n 1 --temperature 0.2 \
      --custom_output_save_name "$LCB_SAVE_NAME"
  ) | tee "$OUT/lcb-v5.log"
  lrc=${PIPESTATUS[0]}
  LCB_SAFE="${LCB_ROOT}/output/${LCB_SAVE_NAME}"
  mkdir -p "$LCB_SAFE"
  for f in Scenario.codegeneration_1_0.2.json \
           Scenario.codegeneration_1_0.2_eval.json \
           Scenario.codegeneration_1_0.2_eval_all.json; do
    src=$(find "${LCB_ROOT}/output" -maxdepth 2 -name "$f" -printf '%T@ %p\n' 2>/dev/null \
      | sort -nr | head -1 | cut -d' ' -f2-)
    [[ -n "$src" && -f "$src" ]] && cp -a "$src" "$LCB_SAFE/$f"
  done
  echo "lcb_copied_to=$LCB_SAFE" | tee -a "$OUT/suite.log"
else
  echo "LCB_VENV missing: $LCB_VENV" | tee "$OUT/lcb-v5.log"
  lrc=1
fi
set -e
echo "lcb_exit=$lrc" | tee -a "$OUT/suite.log"
[[ $lrc -eq 0 ]] || rc=$lrc
echo "AB_DONE $(date -Is) suite_rc=$rc" | tee "$OUT/AB_DONE" | tee -a "$OUT/suite.log"
exit "$rc"
