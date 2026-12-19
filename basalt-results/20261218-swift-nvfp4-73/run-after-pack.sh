#!/usr/bin/env bash
# Wait for Swift pack STATUS=ok, then serve + smoke + qualbench-50 + LCB (parity protocol).
set -uo pipefail
RES=/home/berdachuk/projects-llm-test/llm-tests/basalt-results/20261218-swift-nvfp4-73
OUT=/mnt/nvme1n1p1/models/basalt
STATUS=$OUT/STATUS-swift-nvfp4.txt
LOG=$RES/pipeline.log
URL=http://127.0.0.1:18098
MODEL=qwen4-35b-a3b-swift-nvfp4
mkdir -p "$RES"
exec >>"$LOG" 2>&1

echo "=== PIPELINE START $(date -Iseconds) ==="

echo "waiting for pack status=ok ..."
for i in $(seq 1 240); do  # up to ~4h at 60s
  if grep -q '^status=ok' "$STATUS" 2>/dev/null; then
    echo "pack ok $(date -Iseconds)"
    cat "$STATUS"
    break
  fi
  if grep -q '^status=sha_mismatch' "$STATUS" 2>/dev/null; then
    echo "FATAL sha_mismatch"; cat "$STATUS"; exit 2
  fi
  # incomplete only fatal if downloader dead
  if grep -q '^status=incomplete' "$STATUS" 2>/dev/null; then
    pid=$(cat "$OUT/download-swift-nvfp4.pid" 2>/dev/null || true)
    if [ -n "${pid:-}" ] && ! ps -p "$pid" >/dev/null 2>&1; then
      echo "FATAL incomplete and downloader dead"; cat "$STATUS"; exit 3
    fi
  fi
  sleep 60
  [[ $i -eq 240 ]] && { echo "FATAL pack wait timeout"; exit 4; }
done

echo "=== START SERVE $(date -Iseconds) ==="
# free port if stale
if ss -lntp 2>/dev/null | grep -q ':18098'; then
  echo "port 18098 busy — attempting stop of prior serve-swift pid"
  old=$(cat /mnt/nvme1n1p1/basalt/logs/serve-swift-nvfp4.pid 2>/dev/null || true)
  if [ -n "${old:-}" ] && ps -p "$old" >/dev/null 2>&1; then
    kill -INT "$old" || true
    sleep 5
  fi
fi
bash "$RES/start-serve.sh" || { echo "FATAL start-serve"; exit 5; }

echo "waiting for model $MODEL ..."
for i in $(seq 1 180); do
  if curl -fsS -m 3 -H 'Authorization: Bearer local' "$URL/v1/models" 2>/dev/null | grep -q "$MODEL"; then
    echo "UP $(date -Iseconds)"
    break
  fi
  sleep 10
  [[ $i -eq 180 ]] && { echo "FATAL serve timeout"; exit 6; }
done

echo "=== SMOKE $(date -Iseconds) ==="
bash "$RES/run-smoke.sh" || { echo "FATAL smoke"; exit 7; }

echo "=== QUALBENCH $(date -Iseconds) ==="
bash "$RES/run-qualbench.sh" || echo "WARN qualbench exit=$?"

echo "=== LCB CLEAN $(date -Iseconds) ==="
bash "$RES/run-lcb-clean.sh" || echo "WARN lcb exit=$?"

echo "=== PIPELINE DONE $(date -Iseconds) ===" | tee "$RES/PIPELINE_DONE"
