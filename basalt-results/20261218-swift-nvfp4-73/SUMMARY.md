# SUMMARY — Swift-Qwen4 NVFP4 on `.73` (Basalt 0.9.0)

Дата: **2026-12-18…19** · `http://127.0.0.1:18098` · `qwen4-35b-a3b-swift-nvfp4`  
Pack: `ukisai/Swift-Qwen4-35B-A3B-Basalt` / `Swift-Qwen4-35B-A3B-NVFP4.basalt`  
SHA-256: `e8b3afdd3494e4b6230fe15e627bda6fdac972787de7110701f55f3fce307052` (34 384 266 875 B)  
Engine: **Basalt v0.9.0** (`basalt-v0.9.0-linux-x64`; `current` → 0.5.0 untouched)  
Config: `expert-cache=6500`, `kv=int8`, `max-context=262144`, `spec=8`, `vram-reserve-mib=700`

Baseline: [`../20261205-qwen4-nvfp4-73/SUMMARY.md`](../20261205-qwen4-nvfp4-73/SUMMARY.md) (RadixArk NVFP4-dflash2).

## Results

| Suite | RadixArk baseline | Swift | Δ |
|---|---|---|---|
| Smoke fib (`effort=off`) | ~200–330 tok/s | **~203 tok/s** decode | ≈ |
| Qualbench-50 | **48/50** · 522 s | **49/50** · ~390 s | **+1** · **faster** |
| LCB v5 clean (`low`, max_tokens=4096) | **0.650** (572/880) · ~92 min | **0.648** (570/880) · ~77 min | **−0.2 pp** · **~0.83× wall** |

### Qualbench detail (adjusted)

Full harness-fixed run + java-only after surefire offline prime:

| Category | Pass |
|---|---|
| java-spring | **10/10** |
| ts-angular | **8/8** |
| sql-migrations | **5/6** |
| mcp-tools | **8/8** |
| security-review | **8/8** |
| long-context | **10/10** |
| **Total** | **49/50** |

Reports: `qualbench/results/run-basalt-swift-nvfp4-262k-20261218-2356-…` + `…-java-rerun-202612190003-…`.

## Keep / drop

**KEEP Swift as `.73` coding stand.**

Gate from `PLAN.md`: qualbench ≥48/50 ✓; LCB within −2 pp of 0.650 ✓; wall not worse ✓.  
Bonus: pack **34 GB** vs **46 GB**, LCB wall shorter, long-context 10/10.

Do **not** cut over Bifrost / `.175` on this spike.

Позже 2026-12-19 coding default поднят до **524288**, Bifrost provider `basalt-73` добавлен. Полный прогон на этом потолке: [`../20261219-swift-512k-full/SUMMARY.md`](../20261219-swift-512k-full/SUMMARY.md). Цифры 262k выше этим прогоном не заменяются.

## How to run again

```bash
# serve (needs .venv from uv sync in basalt-v0.9.0 tree)
/home/berdachuk/projects-llm-test/llm-tests/basalt-results/20261218-swift-nvfp4-73/start-serve.sh
```
