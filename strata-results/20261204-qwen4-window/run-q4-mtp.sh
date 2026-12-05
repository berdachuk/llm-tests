#!/bin/bash
# Qualbench + agentbench against Qwen4 UD-Q4_K_XL @262k with MTP.
# Spec: README.md / COMPARE.md — expect ~48/50 after good GGUF SHA.
# From workstation use tunnel (firewall): AGENTBENCH_URL=http://127.0.0.1:18080
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$(cd "$(dirname "$0")" && pwd)"
URL="${AGENTBENCH_URL:-http://192.168.0.175:18080}"
MODEL="${AGENTBENCH_MODEL:-qwen4-35b-a3b-ud-q4_k_xl}"
KEY_FILE="${QUALBENCH_API_KEY_FILE:-$HOME/projects-avroflex/avroflex-infra/k8s/secrets/strata-api-key.txt}"
KEY=$(tr -d '\n' < "$KEY_FILE")
export QUALBENCH_API_KEY="$KEY" OPENAI_API_KEY="$KEY" AGENTBENCH_API_KEY="$KEY"
export AGENTBENCH_URL="$URL" AGENTBENCH_MODEL="$MODEL" PYTHONUNBUFFERED=1
TAG="qwen4-q4kxl-262k-mtp-$(date +%Y%m%d%H%M)"
cd "$ROOT"
PY="${ROOT}/.venv/bin/python"
[[ -x "$PY" ]] || { echo "missing $PY"; exit 1; }

# Auto SSH tunnel when targeting localhost:18080 and nothing listens
if [[ "$URL" == *"127.0.0.1:18080"* ]] || [[ "$URL" == *"localhost:18080"* ]]; then
  if ! ss -lntp 2>/dev/null | grep -q ':18080'; then
    echo "Opening SSH tunnel 127.0.0.1:18080 -> berda@192.168.0.175:18080"
    ssh -o BatchMode=yes -f -N -L 127.0.0.1:18080:127.0.0.1:18080 berda@192.168.0.175 \
      || { echo "tunnel failed"; exit 1; }
  fi
fi

echo "Waiting for $URL model=$MODEL ..."
for i in $(seq 1 240); do
  if curl -fsS -m 3 -H "Authorization: Bearer $KEY" "$URL/v1/models" 2>/dev/null | grep -q "$MODEL"; then
    echo UP; break
  fi
  sleep 5
  [[ $i -eq 240 ]] && { echo TIMEOUT; exit 1; }
done
ssh -o BatchMode=yes berda@192.168.0.175 \
  'pgrep -af "strata --serve" | head -2; test -f /mnt/data/qwen4/runs/Q4_SERVE_READY && echo Q4_SERVE_READY' \
  | tee "$OUT/q4-serve-check.log"
docker start qualbench-pg >/dev/null 2>&1 || true
rc=0
echo "=== smoke ==="
set +e
"$PY" - <<'PY' | tee "$OUT/q4-mtp-smoke.log"
import os, time, json, urllib.request, urllib.error, sys
url = os.environ["AGENTBENCH_URL"].rstrip("/") + "/v1/chat/completions"
key = os.environ["OPENAI_API_KEY"]
body = json.dumps({
  "model": os.environ["AGENTBENCH_MODEL"],
  "messages": [{"role": "user", "content": "Write a Python function fib(n) with memoization. Only code."}],
  "max_tokens": 256, "temperature": 0,
}).encode()
req = urllib.request.Request(
  url, data=body,
  headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"},
)
t0 = time.time()
try:
  with urllib.request.urlopen(req, timeout=180) as r:
    data = json.load(r)
except urllib.error.HTTPError as e:
  detail = e.read()[:300]
  print(f"smoke_FAIL http={e.code} body={detail!r}")
  sys.exit(1)
dt = time.time() - t0
usage = data.get("usage") or {}
comp = usage.get("completion_tokens") or 0
msg = (data.get("choices") or [{}])[0].get("message") or {}
content = msg.get("content") or ""
if "def fib" not in content:
  print(f"smoke_FAIL missing def fib content={content[:200]!r}")
  sys.exit(1)
print(f"smoke_ok completion_tokens={comp} wall_s={dt:.2f} tok_s={(comp / dt) if dt else 0:.1f}")
PY
sm=$?; set -e
echo "smoke_exit=$sm" | tee -a "$OUT/q4-mtp-smoke.log"
[[ $sm -eq 0 ]] || rc=$sm
echo "=== qualbench ==="
set +e
"$PY" -u qualbench/harness/run_all.py --url "$URL" --model "$MODEL" --tag "$TAG" \
  | tee "$OUT/qualbench-q4-mtp.log"
qrc=${PIPESTATUS[0]}; set -e
echo "qualbench_exit=$qrc" | tee -a "$OUT/qualbench-q4-mtp.log"
[[ $qrc -eq 0 ]] || rc=$qrc
echo "=== agentbench default ==="
set +e
.venv/bin/pytest agentbench/tests -q --tb=line -m 'not slow and not concurrency and not large_context' \
  | tee "$OUT/agentbench-q4-mtp-default.log"
arc=${PIPESTATUS[0]}; set -e
echo "agentbench_default_exit=$arc" | tee -a "$OUT/agentbench-q4-mtp-default.log"
[[ $arc -eq 0 ]] || rc=$arc
echo "Q4_MTP_TESTS_DONE $(date -Is) suite_rc=$rc tag=$TAG" | tee "$OUT/Q4_MTP_TESTS_DONE"
exit "$rc"
