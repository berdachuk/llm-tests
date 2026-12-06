#!/bin/bash
# Full Looped-parity suite against prod Qwen4 UD-Q4_K_XL MTP-off on :8080.
# Order: smoke → qualbench-50 → agentbench default → agentbench full →
#        HumanEval → LiveCodeBench v5 → multimodal smoke+MMMU+Video (vision required).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$(cd "$(dirname "$0")" && pwd)"
# Local :8080 is often taken on the workstation; tunnel via :18080 -> .175:8080.
URL="${AGENTBENCH_URL:-http://127.0.0.1:18080}"
MODEL="${AGENTBENCH_MODEL:-qwen4-35b-a3b-ud-q4_k_xl}"
KEY_FILE="${QUALBENCH_API_KEY_FILE:-$HOME/projects-avroflex/avroflex-infra/k8s/secrets/strata-api-key.txt}"
KEY=$(tr -d '\n' < "$KEY_FILE")
export QUALBENCH_API_KEY="$KEY" OPENAI_API_KEY="$KEY" AGENTBENCH_API_KEY="$KEY" OPENAI_KEY="$KEY"
export AGENTBENCH_URL="$URL" AGENTBENCH_MODEL="$MODEL" OPENAI_BASE_URL="${URL%/}/v1" OPENAI_MODEL="$MODEL"
export PYTHONUNBUFFERED=1
TAG="qwen4-q4kxl-nomtp-$(date +%Y%m%d%H%M)"
cd "$ROOT"
PY="${ROOT}/.venv/bin/python"
[[ -x "$PY" ]] || { echo "missing $PY"; exit 1; }
LCB_ROOT="${LCB_ROOT:-$HOME/src/LiveCodeBench}"
LCB_VENV="${LCB_VENV:-/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/venv}"
LCB_SAVE_NAME="${LCB_SAVE_NAME:-Qwen4-Q4KXL-NoMTP}"
HE_OUT="/mnt/nvme1n1p1/llm-tests-data/publicbench/qwen4-q4kxl-nomtp-humaneval"
mkdir -p "$OUT" "$HE_OUT"

if [[ "$URL" == *"127.0.0.1:18080"* ]] || [[ "$URL" == *"localhost:18080"* ]]; then
  if ! ss -lntp 2>/dev/null | grep -q '127.0.0.1:18080'; then
    echo "Opening SSH tunnel 127.0.0.1:18080 -> 192.168.0.175:8080 ..."
    ssh -o BatchMode=yes -f -N -L 127.0.0.1:18080:127.0.0.1:8080 berda@192.168.0.175 || exit 1
  fi
fi

echo "Waiting for $URL model=$MODEL ..."
for i in $(seq 1 120); do
  if curl -fsS -m 3 -H "Authorization: Bearer $KEY" "$URL/v1/models" 2>/dev/null | grep -q "$MODEL"; then
    echo UP; break
  fi
  sleep 5
  [[ $i -eq 120 ]] && { echo TIMEOUT; exit 1; }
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

docker start qualbench-pg >/dev/null 2>&1 || true
echo "=== qualbench-50 ===" | tee -a "$OUT/suite.log"
set +e
"$PY" -u qualbench/harness/run_all.py --url "$URL" --model "$MODEL" --tag "${TAG}-qual" \
  | tee "$OUT/qualbench.log"
qrc=${PIPESTATUS[0]}; set -e
echo "qualbench_exit=$qrc" | tee -a "$OUT/suite.log"
[[ $qrc -eq 0 ]] || rc=$qrc

echo "=== agentbench default ===" | tee -a "$OUT/suite.log"
set +e
.venv/bin/pytest agentbench/tests -q --tb=line -m 'not slow and not concurrency and not large_context' \
  | tee "$OUT/agentbench-default.log"
arc=${PIPESTATUS[0]}; set -e
echo "agentbench_default_exit=$arc" | tee -a "$OUT/suite.log"
[[ $arc -eq 0 ]] || rc=$arc

echo "=== agentbench full (slow+concurrency) ===" | tee -a "$OUT/suite.log"
set +e
.venv/bin/pytest agentbench/tests -q --tb=line --run-slow --run-concurrency \
  | tee "$OUT/agentbench-full.log"
afc=${PIPESTATUS[0]}; set -e
echo "agentbench_full_exit=$afc" | tee -a "$OUT/suite.log"
[[ $afc -eq 0 ]] || rc=$afc

echo "=== HumanEval full ===" | tee -a "$OUT/suite.log"
set +e
"$PY" publicbench/humaneval_openai.py --model "$MODEL" --base-url "${URL%/}/v1" \
  --out-dir "$HE_OUT" \
  | tee "$OUT/humaneval.log"
herc=${PIPESTATUS[0]}; set -e
echo "humaneval_exit=$herc" | tee -a "$OUT/suite.log"
[[ $herc -eq 0 ]] || rc=$herc

echo "=== LiveCodeBench release_v5 ===" | tee -a "$OUT/suite.log"
set +e
if [[ -x "$LCB_VENV/bin/python" ]]; then
  (
    cd "$LCB_ROOT"
    export OPENAI_BASE_URL="${URL%/}/v1" OPENAI_KEY="$KEY" OPENAI_API_KEY="$KEY" OPENAI_MODEL="$MODEL"
    # CLI --model must exist in lm_styles; OPENAI_MODEL overrides served id
    "$LCB_VENV/bin/python" -m lcb_runner.runner.main \
      --model qwen3.8-flash-next-iq3_s \
      --scenario codegeneration \
      --evaluate \
      --release_version release_v5 \
      --n 1 --temperature 0.2 \
      --custom_output_save_name "$LCB_SAVE_NAME"
  ) | tee "$OUT/lcb-v5.log"
  lrc=${PIPESTATUS[0]}
  # lcb_runner keys output dir off --model (lm_styles), not OPENAI_MODEL /
  # --custom_output_save_name alone. Copy away so we never clobber a prior
  # Flash-Next Looped tree again (incident 2026-12-05).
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
  echo "LCB_VENV missing: $LCB_VENV" | tee -a "$OUT/lcb-v5.log"
  lrc=1
fi
set -e
echo "lcb_exit=$lrc" | tee -a "$OUT/suite.log"
[[ $lrc -eq 0 ]] || rc=$lrc

# Multimodal is mandatory when measuring "all capabilities": smoke → MMMU → Video-MME.
# Requires vision-enabled serve + media root (not in git).
export QUALBENCH_MM_MEDIA_ROOT="${QUALBENCH_MM_MEDIA_ROOT:-/mnt/nvme1n1p1/llm-tests-data/mm-eval/media}"
# Video-MME clips: replace broken /mnt/data symlinks with real mp4s from .175 if needed.
"$ROOT/qualbench/fixtures/multimodal/restore-videomme-clips.sh"
run_mm() {
  local suite=$1 tag_suffix=$2 log=$3
  echo "=== multimodal suite=${suite} ===" | tee -a "$OUT/suite.log"
  set +e
  QUALBENCH_MM_SUITE="$suite" \
    "$PY" -u qualbench/harness/run_all.py --url "$URL" --model "$MODEL" \
      --tag "${TAG}-${tag_suffix}" --categories multimodal --notes "vision required" \
    | tee "$log"
  local erc=${PIPESTATUS[0]}
  set -e
  echo "${tag_suffix}_exit=$erc" | tee -a "$OUT/suite.log"
  [[ $erc -eq 0 ]] || rc=$erc
}
run_mm smoke mm-smoke "$OUT/mm-smoke.log"
run_mm mmmu-subset mmmu "$OUT/mmmu.log"
run_mm video mm-video "$OUT/mm-video.log"

echo "FULL_SUITE_DONE $(date -Is) suite_rc=$rc tag=$TAG" | tee "$OUT/FULL_SUITE_DONE" | tee -a "$OUT/suite.log"
exit "$rc"
