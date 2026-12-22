#!/usr/bin/env bash
# LiveCodeBench v5 wrapper. Reply budget and timeout come from protocol.py
# so compare runs are not stuck on the historical 2000 / 90s ceiling.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PY="${ROOT}/.venv/bin/python"
[[ -x "$PY" ]] || { echo "missing $PY" >&2; exit 1; }

URL="${OPENAI_BASE_URL:-http://127.0.0.1:8080/v1}"
MODEL="${OPENAI_MODEL:?set OPENAI_MODEL to the served model id}"
SAVE_NAME="${LCB_SAVE_NAME:?set LCB_SAVE_NAME}"
LCB_ROOT="${LCB_ROOT:-$HOME/src/LiveCodeBench}"
LCB_VENV="${LCB_VENV:-/mnt/nvme1n1p1/llm-tests-data/LiveCodeBench/venv}"
[[ -x "$LCB_VENV/bin/python" ]] || { echo "missing $LCB_VENV/bin/python" >&2; exit 1; }

models_root="${URL%/}"
models_root="${models_root%/v1}"

read -r MAX_TOKENS TIMEOUT ENGINE EFFORT < <(
  ROOT="$ROOT" MODEL="$MODEL" URL="$models_root" "$PY" - <<'PY'
import os, sys
sys.path.insert(0, os.environ["ROOT"])
from protocol import lcb_timeout_s, max_tokens, reasoning_fields, resolve_engine
engine = resolve_engine(os.environ["URL"], os.environ["MODEL"])
effort = reasoning_fields(engine).get("reasoning_effort", "")
print(max_tokens("lcb"), lcb_timeout_s(), engine, effort)
PY
)

export OPENAI_BASE_URL="${URL%/}"
export OPENAI_KEY="${OPENAI_KEY:-EMPTY}"
export OPENAI_API_KEY="${OPENAI_API_KEY:-EMPTY}"
export OPENAI_MODEL="$MODEL"
if [[ -n "${EFFORT}" ]]; then
  export LCB_REASONING_EFFORT="$EFFORT"
else
  unset LCB_REASONING_EFFORT || true
fi

echo "lcb max_tokens=$MAX_TOKENS timeout=$TIMEOUT engine=$ENGINE effort=${EFFORT:-none}"
echo "lcb resume journal: output/${SAVE_NAME}/generations.jsonl"
cd "$LCB_ROOT"
"$LCB_VENV/bin/python" -m lcb_runner.runner.main \
  --model "$MODEL" \
  --scenario codegeneration \
  --evaluate \
  --release_version release_v5 \
  --n 1 --temperature 0.2 \
  --max_tokens "$MAX_TOKENS" \
  --openai_timeout "$TIMEOUT" \
  --custom_output_save_name "$SAVE_NAME"
