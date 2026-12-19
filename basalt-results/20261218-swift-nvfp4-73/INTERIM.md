# INTERIM — Swift NVFP4 spike (before LCB)

| | RadixArk baseline `20261205` | Swift (this run) |
|---|---|---|
| Engine | Basalt main ~0.6.2 | **0.9.0** |
| Pack | NVFP4-dflash2 46.2 GB | **Swift NVFP4 34.4 GB** SHA `e8b3afdd…` |
| Qualbench-50 | **48/50** · 522 s | **49/50** adjusted · ~390 s |
| Smoke decode | ~200–330 tok/s | **~203 tok/s** (fib, effort=off) |

## Qualbench breakdown (adjusted)

Harness-fixed full run `…2356…` + java-only rerun after surefire offline prime:

| Category | Score |
|---|---|
| java-spring | **10/10** (rerun) |
| ts-angular | **8/8** |
| sql-migrations | **5/6** |
| mcp-tools | **8/8** |
| security-review | **8/8** |
| long-context | **10/10** |
| **Total** | **49/50** |

First full attempt 26/50 discarded (maven offline cache empty, no angular `node_modules`, no `qualbench-pg`).

## Next

LCB release_v5 clean: `LCB_REASONING_EFFORT=low`, `--max_tokens 4096`, save `Basalt-Swift-Qwen4-NVFP4` (parity with baseline 0.650).
