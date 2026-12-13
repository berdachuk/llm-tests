#!/bin/bash
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$(cd "$(dirname "$0")" && pwd)"
URL=http://192.168.0.175:8080
MODEL=qwen4-35b-a3b-ud-q4_k_xl
KEY=$(tr -d '\n' < "$HOME/projects-avroflex/avroflex-infra/k8s/secrets/strata-api-key.txt")
export QUALBENCH_API_KEY="$KEY" OPENAI_API_KEY="$KEY" OPENAI_KEY="$KEY"
export QUALBENCH_MM_MEDIA_ROOT=/mnt/nvme1n1p1/llm-tests-data/mm-eval/media
export TMPDIR=/mnt/nvme1n1p1/tmp PYTHONUNBUFFERED=1
PY="$ROOT/.venv/bin/python"
cd "$ROOT"
TAG="qwen4-q4kxl-mlfix-loop-mm-$(date +%Y%m%d%H%M)"
rc=0
run_mm() {
  local suite=$1 suffix=$2 log=$3
  echo "=== multimodal suite=${suite} ===" | tee -a "$OUT/suite.log"
  set +e
  QUALBENCH_MM_SUITE="$suite" "$PY" -u qualbench/harness/run_all.py \
    --url "$URL" --model "$MODEL" --tag "${TAG}-${suffix}" --categories multimodal \
    | tee "$log"
  local erc=${PIPESTATUS[0]}
  set -e
  echo "${suffix}_exit=$erc" | tee -a "$OUT/suite.log"
  [[ $erc -eq 0 ]] || rc=$erc
}
run_mm smoke mm-smoke "$OUT/mm-smoke.log"
run_mm mmmu-subset mmmu "$OUT/mmmu.log"
run_mm video mm-video "$OUT/mm-video.log"
echo "MM_DONE $(date -Is) rc=$rc" | tee "$OUT/MM_DONE" | tee -a "$OUT/suite.log"
exit $rc
