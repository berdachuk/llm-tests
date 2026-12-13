# RESULTS — Qwen4 UD-Q4_K_XL + MTP-1207 + Loop T=2 + mlfix Q6_K (2026-12-13)

Serve: `.175:8080` / `qwen4-35b-a3b-ud-q4_k_xl` / native `trunk40-mlfix-v32-q6head.gguf`  
Baseline: [`../20261205-qwen4-full-suite/RESULTS.md`](../20261205-qwen4-full-suite/RESULTS.md) (Q4+MTP, без Loop/mlfix).

| Suite | 2026-12-05 | 2026-12-13 | Δ |
|---|---|---|---|
| smoke tok/s | ~214–251 | **144** (fib) | ниже |
| qualbench-50 | **48/50** (sql 5/6, security 7/8) | **49/50** | **+1** |
| agentbench default | 49p / 6f | 49p / 6f | = |
| agentbench full | 57p / 6f | **58p / 5f** | +1 |
| HumanEval pass@1 | **0.951** (156/164) | **0.945** (155/164) | −0.6 pp |
| LiveCodeBench v5 | **0.595** (524/880) | **0.572** (503/880) | **−2.3 pp** |
| ↳ easy / med / hard | 92.8 / 66.2 / 17.0 | 93.6 / 59.5 / 16.7 | medium |
| MM smoke | 16/16 | **16/16** (4/4 домена) | = |
| MMMU-subset | **50/60 = 83.3%** | **51/60 = 85.0%** | +1.7 pp |
| Video-MME subset | **10/15 = 66.7%** | **9/15 = 60.0%** | −6.7 pp |

Qual 49/50: java 10/10 (первый проход 0/10 — Maven `-o` без surefire, не модель), ts 8/8, sql 5/6, mcp 8/8, security **8/8**, long-ctx 10/10.

LCB json: `~/src/LiveCodeBench/output/Qwen4-Q4KXL-mlfix-20261213/`.  
Qualbench: `qualbench/results/run-qwen4-q4kxl-mlfix-loop-*`.
