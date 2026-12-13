#!/bin/bash
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$(cd "$(dirname "$0")" && pwd)"
URL="${AGENTBENCH_URL:-http://192.168.0.175:8080}"
MODEL="${AGENTBENCH_MODEL:-qwen4-35b-a3b-ud-q4_k_xl}"
KEY_FILE="${QUALBENCH_API_KEY_FILE:-$HOME/projects-avroflex/avroflex-infra/k8s/secrets/strata-api-key.txt}"
KEY=$(tr -d '\n' < "$KEY_FILE")
export QUALBENCH_API_KEY="$KEY" OPENAI_API_KEY="$KEY" OPENAI_KEY="$KEY"
export JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64
export PATH="$JAVA_HOME/bin:$PATH"
unset _JAVA_OPTIONS
# keep heap sane for j21
export JAVA_TOOL_OPTIONS="-Xms512m -Xmx4096m"
docker start qualbench-pg >/dev/null 2>&1 || true
cd "$ROOT"
PY="$ROOT/.venv/bin/python"
TAG="qwen4-q4kxl-mlfix-loop-retry-$(date +%Y%m%d%H%M)"
echo "JAVA=$(java -version 2>&1 | head -1)"
echo "=== retry java-spring + sql-migrations ==="
"$PY" -u qualbench/harness/run_all.py --url "$URL" --model "$MODEL" \
  --tag "$TAG" --categories java-spring,sql-migrations \
  | tee "$OUT/qualbench-java-sql-retry.log"
echo "retry_exit=${PIPESTATUS[0]}" | tee -a "$OUT/suite.log"
