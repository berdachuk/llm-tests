# PLAN — Spike: Swift-Qwen4 NVFP4 on `.73` Basalt

Goal: A/B vs current RadixArk `Qwen4-35B-A3B-NVFP4-dflash2` coding stand.
Baseline: [`../20261205-qwen4-nvfp4-73/SUMMARY.md`](../20261205-qwen4-nvfp4-73/SUMMARY.md)

## Scope

| | |
|---|---|
| Host | `berdachuk-pc` / `192.168.0.73` |
| Engine | Basalt **≥0.7** (prefer release **0.9.0** or latest stable ≥0.7.0; current `basalt-main` = 0.6.2 — insufficient) |
| Pack | `ukisai/Swift-Qwen4-35B-A3B-Basalt` → `Swift-Qwen4-35B-A3B-NVFP4.basalt` (~34.4 GB) |
| SHA-256 | `e8b3afdd3494e4b6230fe15e627bda6fdac972787de7110701f55f3fce307052` |
| Listen | `127.0.0.1:18098` (same as current NVFP4 stand) |
| Alias | `qwen4-35b-a3b-swift-nvfp4` (do not reuse `qwen4-35b-a3b-nvfp4`) |
| Out of scope | `.175` Strata cutover, Bifrost, mlfix merge |

## Config (target)

File: `/mnt/nvme1n1p1/basalt/configs/qwen4-35b-a3b-swift-nvfp4-coding.json`

Mirror current coding knobs where possible:

- `max-context`: **262144**
- `kv`: int8
- `max-running`: 1
- `vision`: dynamic
- `fit-max-tokens`: true
- `expert-cache`: **6500** (same VRAM ceiling as RadixArk pack)
- `spec`: 8
- `vram-reserve-mib`: 700
- `ple-io`: direct
- port: **18098**

## Protocol parity (must match baseline)

| Suite | Protocol |
|---|---|
| Smoke | `GET /v1/models` + fib coding probe, `reasoning_effort=off` |
| Qualbench-50 | `http://127.0.0.1:18098`, model alias above, same harness as 20261205 |
| LCB release_v5 | `LCB_REASONING_EFFORT=low`, `--max_tokens 4096`, clean cache (no Flash reuse), save name `Basalt-Swift-Qwen4-NVFP4` |

Optional after gate: agentbench default, HumanEval (same flags as `run-he-lcb.sh`).

## Steps

1. **Download pack** (in progress, curl) → `/mnt/nvme1n1p1/models/basalt/Swift-Qwen4-35B-A3B-NVFP4.basalt` + sha verify
2. **Install Basalt ≥0.7** — **DONE**: `basalt-v0.9.0-linux-x64` (`bin/basalt` → v0.9.0). `current` still → 0.5.0
3. Config ready: `configs/qwen4-35b-a3b-swift-nvfp4-coding.json` + `start-serve.sh`
4. Smoke → Qualbench-50 → LCB clean (`run-*.sh` in this dir)
5. Write `SUMMARY.md` + Δ vs `20261205-qwen4-nvfp4-73`
6. Decision: keep Swift as coding stand / keep RadixArk / park

## Keep/drop gate

Keep Swift if **any** of:

- Qualbench-50 ≥ **48/50** and LCB pass@1 ≥ baseline **0.650** at same protocol, **or**
- Qualbench flat and LCB wall time ≤ **~0.75×** baseline (~92 min) with score within −2 pp

Drop / park if smoke fails, ctx 262k breaks, or quality regresses without wall win.

### Decision (2026-12-19)

**KEEP.** Qualbench **49/50**, LCB **0.648** (−0.2 pp vs 0.650), wall ~77 min (~0.83×). See `SUMMARY.md`.

## Artifacts

- Pack/status: `/mnt/nvme1n1p1/models/basalt/STATUS-swift-nvfp4.txt`
- Download log: `/mnt/nvme1n1p1/models/basalt/download-swift-nvfp4.log`
- Results dir: this folder
