# A/B Loop off — тот же mlfix (2026-12-13)

Цель: вернуть прежний LCB/скорость. Loop T=2 снят; mlfix Q6_K + MTP-1207 `--spec 3` без изменений.

База с Loop: [`../20261213-qwen4-mlfix-loop/RESULTS.md`](../20261213-qwen4-mlfix-loop/RESULTS.md)  
База 05.12 без Loop/mlfix: [`../20261205-qwen4-full-suite/RESULTS.md`](../20261205-qwen4-full-suite/RESULTS.md)

| Suite | Критерий |
|---|---|
| smoke fib | tok/s ближе к 214–251, чем к 144 |
| LCB v5 | ближе к 0.595 (524/880), чем к 0.572 |

Serve: `.175:8080`, native `trunk40-mlfix-v32-q6head.gguf`, argv без `--loop-adapter`.
