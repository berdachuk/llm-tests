#!/usr/bin/env bash
# Probe serve: Swift NVFP4, kv nvfp4, max-context 1048576. Does not touch current→0.5.0
# and does not overwrite the coding config.
set -euo pipefail
BIN=/mnt/nvme1n1p1/basalt/basalt-v0.9.0-linux-x64/bin/basalt
CFG=/home/berdachuk/projects-llm-test/llm-tests/basalt-results/20261219-swift-ctx-ceiling-73/qwen4-35b-a3b-swift-nvfp4-ctx1m.json
PACK=/mnt/nvme1n1p1/models/basalt/Swift-Qwen4-35B-A3B-NVFP4.basalt
LOG=/mnt/nvme1n1p1/basalt/logs/serve-swift-ctx1m.log
PIDF=/mnt/nvme1n1p1/basalt/logs/serve-swift-ctx1m.pid

[ -x "$BIN" ] || { echo "missing basalt bin: $BIN"; exit 1; }
[ -f "$CFG" ] || { echo "missing config: $CFG"; exit 1; }
[ -f "$PACK" ] || { echo "missing pack: $PACK"; exit 1; }

if ss -lntp 2>/dev/null | grep -q ':18098'; then
  echo "port 18098 already listening — refuse to double-serve"
  ss -lntp | grep 18098 || true
  exit 1
fi

mkdir -p "$(dirname "$LOG")"
: >"$LOG"
nohup "$BIN" serve --config "$CFG" >>"$LOG" 2>&1 &
echo $! >"$PIDF"
echo "started pid=$(cat "$PIDF") log=$LOG"
