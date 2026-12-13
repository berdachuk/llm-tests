#!/bin/bash
set -uo pipefail
export TMPDIR=/mnt/nvme1n1p1/tmp TMP=/mnt/nvme1n1p1/tmp TEMP=/mnt/nvme1n1p1/tmp
mkdir -p "$TMPDIR"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$(cd "$(dirname "$0")" && pwd)"
URL="${AGENTBENCH_URL:-http://192.168.0.175:8080}"
MODEL="${AGENTBENCH_MODEL:-qwen4-35b-a3b-ud-q4_k_xl}"
KEY_FILE="${QUALBENCH_API_KEY_FILE:-$HOME/projects-avroflex/avroflex-infra/k8s/secrets/strata-api-key.txt}"
KEY=$(tr -d '\n' < "$KEY_FILE")
export QUALBENCH_API_KEY="$KEY" OPENAI_API_KEY="$KEY" OPENAI_KEY="$KEY" AGENTBENCH_API_KEY="$KEY"
export AGENTBENCH_URL="$URL" AGENTBENCH_MODEL="$MODEL" OPENAI_BASE_URL="${URL%/}/v1" OPENAI_MODEL="$MODEL"
export PYTHONUNBUFFERED=1
export JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64
export PATH="$JAVA_HOME/bin:$PATH"
unset _JAVA_OPTIONS
export JAVA_TOOL_OPTIONS="-Xms512m -Xmx4096m"
PY="$ROOT/.venv/bin/python"
cd "$ROOT"
rc=0

echo "=== HE eval-only (existing samples) ===" | tee -a "$OUT/suite.log"
SAMPLES=/mnt/nvme1n1p1/llm-tests-data/publicbench/qwen4-q4kxl-mlfix-humaneval-20261213/humaneval-samples-20261213-195240.jsonl
HE_OUT=/mnt/nvme1n1p1/llm-tests-data/publicbench/qwen4-q4kxl-mlfix-humaneval-20261213
set +e
"$PY" - <<PY | tee "$OUT/humaneval-eval.log"
from human_eval.evaluation import evaluate_functional_correctness
import json
from pathlib import Path
samples = "$SAMPLES"
pass_at = evaluate_functional_correctness(samples, n_workers=2, k=[1], ignore_incomplete=False)
summary = {"samples_path": samples, "pass_at": pass_at, "model": "$MODEL"}
Path("$HE_OUT/humaneval-summary-eval-only.json").write_text(json.dumps(summary, indent=2)+"\n")
print(json.dumps(summary, indent=2))
PY
herc=${PIPESTATUS[0]}; set -e
echo "humaneval_eval_exit=$herc" | tee -a "$OUT/suite.log"
[[ $herc -eq 0 ]] || rc=$herc

docker start qualbench-pg >/dev/null 2>&1 || true
echo "=== retry java-spring + sql-migrations (JDK21) ===" | tee -a "$OUT/suite.log"
TAG="qwen4-q4kxl-mlfix-loop-retry-$(date +%Y%m%d%H%M)"
set +e
"$PY" -u qualbench/harness/run_all.py --url "$URL" --model "$MODEL" \
  --tag "$TAG" --categories java-spring,sql-migrations \
  | tee "$OUT/qualbench-java-sql-retry.log"
jrc=${PIPESTATUS[0]}; set -e
echo "java_sql_retry_exit=$jrc" | tee -a "$OUT/suite.log"
[[ $jrc -eq 0 ]] || rc=$jrc

echo "=== LiveCodeBench release_v5 ===" | tee -a "$OUT/suite.log"
LCB_ROOT="${LCB_ROOT:-$HOME/src/LiveCodeBench}"
LCB_VENV="${LCB_VENV:-/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/venv}"
LCB_SAVE_NAME="Qwen4-Q4KXL-mlfix-20261213"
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
  # also copy to nvme archive
  mkdir -p "/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/output/${LCB_SAVE_NAME}"
  cp -a "$LCB_SAFE"/. "/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/output/${LCB_SAVE_NAME}/" 2>/dev/null || true
  echo "lcb_copied_to=$LCB_SAFE" | tee -a "$OUT/suite.log"
else
  echo "LCB_VENV missing" | tee "$OUT/lcb-v5.log"; lrc=1
fi
set -e
echo "lcb_exit=$lrc" | tee -a "$OUT/suite.log"
[[ $lrc -eq 0 ]] || rc=$lrc

export QUALBENCH_MM_MEDIA_ROOT="${QUALBENCH_MM_MEDIA_ROOT:-/mnt/nvme1n1p1/llm-tests-data/mm-eval/media}"
"$ROOT/qualbench/fixtures/multimodal/restore-videomme-clips.sh" || true
TAG_MM="qwen4-q4kxl-mlfix-loop-$(date +%Y%m%d%H%M)"
run_mm() {
  local suite=$1 tag_suffix=$2 log=$3
  echo "=== multimodal suite=${suite} ===" | tee -a "$OUT/suite.log"
  set +e
  QUALBENCH_MM_SUITE="$suite" \
    "$PY" -u qualbench/harness/run_all.py --url "$URL" --model "$MODEL" \
      --tag "${TAG_MM}-${tag_suffix}" --categories multimodal --notes "vision+mlfix" \
    | tee "$log"
  local erc=${PIPESTATUS[0]}
  set -e
  echo "${tag_suffix}_exit=$erc" | tee -a "$OUT/suite.log"
  [[ $erc -eq 0 ]] || rc=$erc
}
run_mm smoke mm-smoke "$OUT/mm-smoke.log"
run_mm mmmu-subset mmmu "$OUT/mmmu.log"
run_mm video mm-video "$OUT/mm-video.log"

echo "RESUME_DONE $(date -Is) suite_rc=$rc" | tee "$OUT/FULL_SUITE_DONE" | tee -a "$OUT/suite.log"
exit "$rc"
