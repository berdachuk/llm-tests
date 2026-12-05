# Qwen4-35B-A3B test window (2026-12-04…05)

Acceptance / runbook for the Strata A/B on `.175` GPU0 (4090).  
Plan (IaC): `avroflex-infra/docs/qwen4-35b-a3b-175-deployment-plan.md`.  
Numbers: [`COMPARE.md`](COMPARE.md).

## Spec (what “done” means)

| Check | Pass criteria | Result |
|---|---|---|
| Serve | `:18080` advertises model; OpenAI chat works | OK |
| Ctx | `262144` advertised; long-context category run | **10/10** |
| Qualbench-50 | coding+sql+mcp+sec+long | **Q4_K_XL+MTP 48/50**; IQ4+MTP 47/50 |
| Agentbench default | `not slow/concurrency/large_context` | **49 passed / 6 failed** (same profile) |
| Smoke decode | fib memoization, non-empty code | Q4 ~251 tok/s; IQ4 ~263 tok/s |
| GGUF integrity | HF LFS SHA of shard1 | Q4 shard1 **`c70ce391…`** (required) |
| Prod safety | Bifrost / `:8080` Flash-Next id unchanged | OK |

## Models / units (host `.175`)

| Profile | `model_name` | Unit | Flags |
|---|---|---|---|
| Quality | `qwen4-35b-a3b-ud-q4_k_xl` | `strata-qwen4-ud-q4_k_xl-18080` | `--mtp …/mtp-rt --spec 4` |
| Speed | `qwen4-35b-a3b-ud-iq4_xs` | `strata-qwen4-ud-iq4_xs-18080` | same MTP |
| Control | Flash-Next IQ3_S | `strata-iq3_s` | `:8080` (stop while window owns GPU0) |

MTP sidecar: Unsloth `MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf` → `mtp_qwen4_rt.py` → `/mnt/data/qwen4/gguf/staging-ud-iq4_xs/mtp-rt`.

## Re-run tests (workstation)

Firewall blocks WS→`.175:18080`. Always tunnel:

```bash
ssh -f -N -L 127.0.0.1:18080:127.0.0.1:18080 berda@192.168.0.175
cd ~/projects-llm-test/llm-tests
# Quality (default model qwen4-35b-a3b-ud-q4_k_xl):
AGENTBENCH_URL=http://127.0.0.1:18080 ./strata-results/20261204-qwen4-window/run-q4-mtp.sh
# Speed (IQ4):
AGENTBENCH_URL=http://127.0.0.1:18080 ./strata-results/20261204-qwen4-window/run-mtp-on.sh
```

API key: `QUALBENCH_API_KEY_FILE` → `avroflex-infra/k8s/secrets/strata-api-key.txt` (never commit / print).

## Host ops

```bash
# switch to Q4+MTP (after prepare)
/mnt/data/qwen4/scripts/switch-to-q4-mtp.sh
# restore Flash-Next
systemctl --user stop strata-qwen4-ud-q4_k_xl-18080 strata-qwen4-ud-iq4_xs-18080
systemctl --user start strata-iq3_s
```

## Known traps

1. **SHA ≠ size:** parallel CDN can assemble correct *size* with wrong bytes → Strata NaN `#879` / qualbench 0/50. Verify shard1 SHA before prepare.  
2. Native pack needs `--spec ≥2` even if you drop `--mtp`.  
3. Do not give Flash-Next Bifrost id to this window.

## Artifacts

| File | Role |
|---|---|
| `COMPARE.md` | canonical scoreboard |
| `run-q4-mtp.sh` / `run-mtp-on.sh` | qualbench + agentbench wrappers (auto-tunnel + smoke `def fib`) |
| `verify-q4-shard1.sh` | HF LFS SHA check for Q4 shard1 (via SSH) |
| `qualbench/results/run-qwen4-q4kxl-262k-mtp-202612051054-*` | Q4 pass report |
| `qualbench/results/run-qwen4-iq4xs-262k-mtp-202612042349-*` | IQ4 MTP pass report |

Host copy: `/mnt/data/qwen4/scripts/verify-q4-shard1-local.sh`.
