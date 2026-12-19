#!/usr/bin/env bash
# Same protocol as 20261205 RadixArk baseline: LCB_REASONING_EFFORT=low, max_tokens=4096, clean save name.
set -uo pipefail
RES=/home/berdachuk/projects-llm-test/llm-tests/basalt-results/20261218-swift-nvfp4-73
LCB_ROOT=$HOME/src/LiveCodeBench
LCB_VENV=/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/venv
LCB_SAVE=Basalt-Swift-Qwen4-NVFP4
export OPENAI_BASE_URL=http://127.0.0.1:18098/v1
export OPENAI_KEY=local OPENAI_API_KEY=local
export OPENAI_MODEL=qwen4-35b-a3b-swift-nvfp4
export LCB_REASONING_EFFORT=low
export PYTHONUNBUFFERED=1
mkdir -p "$RES"
cd "$LCB_ROOT"
echo "=== LCB CLEAN $(date -Is) (Swift; no Flash cache) ===" | tee -a "$RES/suite-parity.log"
set +e
"$LCB_VENV/bin/python" -m lcb_runner.runner.main \
  --model qwen3.8-flash-next-iq3_s \
  --scenario codegeneration \
  --evaluate \
  --release_version release_v5 \
  --n 1 --temperature 0.2 \
  --max_tokens 4096 \
  --use_cache \
  --custom_output_save_name "$LCB_SAVE" \
  | tee "$RES/lcb-v5-clean.log"
lrc=${PIPESTATUS[0]}
set -e
LCB_SAFE="${LCB_ROOT}/output/${LCB_SAVE}"
LCB_MIRROR=/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/output/${LCB_SAVE}-clean
mkdir -p "$LCB_MIRROR"
if [[ -d "$LCB_SAFE" ]]; then
  cp -a "$LCB_SAFE"/. "$LCB_MIRROR"/ || true
fi
pass=$(python3 -c "import json; d=json.load(open('$LCB_SAFE/Scenario.codegeneration_1_0.2_eval.json')); print(d[0].get('pass@1') if isinstance(d,list) else d.get('pass@1'))" 2>/dev/null || echo '?')
echo "lcb_clean_exit=$lrc pass@1=$pass $(date -Is)" | tee -a "$RES/suite-parity.log" | tee "$RES/LCB_CLEAN_DONE"
exit $lrc
