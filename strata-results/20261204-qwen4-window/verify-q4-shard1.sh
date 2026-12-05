#!/bin/bash
# Verify Unsloth UD-Q4_K_XL shard1 on .175 matches HF LFS SHA.
# Size-only checks are NOT enough (2026-12-05 NaN #879 incident).
set -euo pipefail
HOST="${QWEN4_HOST:-berda@192.168.0.175}"
EXPECT_SHA="${QWEN4_Q4_SHARD1_SHA:-c70ce391c1a6bb464837e52c5c5648292cb48b7ab38fb01b2238ed0676b97cb8}"
EXPECT_SIZE="${QWEN4_Q4_SHARD1_SIZE:-24719106144}"
REMOTE_PATH="${QWEN4_Q4_SHARD1_PATH:-/mnt/data/qwen4/gguf/unsloth/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf}"

ssh -o BatchMode=yes "$HOST" "bash -s" <<EOF
set -euo pipefail
p='$REMOTE_PATH'
expect_sha='$EXPECT_SHA'
expect_size='$EXPECT_SIZE'
[[ -f "\$p" ]] || { echo "MISSING \$p"; exit 1; }
sz=\$(stat -c%s "\$p")
echo "size=\$sz expect=\$expect_size"
[[ "\$sz" -eq "\$expect_size" ]] || { echo SIZE_FAIL; exit 1; }
got=\$(sha256sum "\$p" | awk '{print \$1}')
echo "sha=\$got"
echo "expect=\$expect_sha"
[[ "\$got" == "\$expect_sha" ]] || { echo SHA_FAIL; exit 1; }
echo SHA_OK
EOF
