#!/usr/bin/env bash
# Start Basalt 0.9.0 with Swift NVFP4 on :18098. Does not touch current→0.5.0.
set -euo pipefail
BIN=/mnt/nvme1n1p1/basalt/basalt-v0.9.0-linux-x64/bin/basalt
CFG=/mnt/nvme1n1p1/basalt/configs/qwen4-35b-a3b-swift-nvfp4-coding.json
PACK=/mnt/nvme1n1p1/models/basalt/Swift-Qwen4-35B-A3B-NVFP4.basalt
LOG=/mnt/nvme1n1p1/basalt/logs/serve-swift-nvfp4.log
STATUS=/mnt/nvme1n1p1/models/basalt/STATUS-swift-nvfp4.txt
PIDF=/mnt/nvme1n1p1/basalt/logs/serve-swift-nvfp4.pid

[ -x "$BIN" ] || { echo "missing basalt bin: $BIN"; exit 1; }
[ -f "$CFG" ] || { echo "missing config: $CFG"; exit 1; }
[ -f "$PACK" ] || { echo "missing pack: $PACK"; exit 1; }
grep -q '^status=ok' "$STATUS" 2>/dev/null || { echo "pack status not ok: $(cat "$STATUS" 2>/dev/null)"; exit 1; }

if ss -lntp 2>/dev/null | grep -q ':18098'; then
  echo "port 18098 already listening — refuse to double-serve"
  ss -lntp | grep 18098 || true
  exit 1
fi

mkdir -p "$(dirname "$LOG")"
KEYF=/home/berdachuk/.config/opencode/secrets/basalt-local.token
[ -f "$KEYF" ] || { echo "missing api key file: $KEYF"; exit 1; }
nohup "$BIN" serve --config "$CFG" --api-key-file "$KEYF" >>"$LOG" 2>&1 &
echo $! >"$PIDF"
echo "started pid=$(cat "$PIDF") log=$LOG"
