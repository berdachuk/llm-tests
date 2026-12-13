# Baseline для сравнения

Прогон прошлой недели: [`../20261205-qwen4-full-suite/RESULTS.md`](../20261205-qwen4-full-suite/RESULTS.md)

| | 2026-12-05 | 2026-12-13 (этот) |
|---|---|---|
| Quant | UD-Q4_K_XL | UD-Q4_K_XL |
| MTP | on (`--spec 4`) | MTP-1207 (`--spec 3`) |
| Loop | off | **T=2 on** |
| mlfix | off | **v3.2 Q6_K head** |
| Port | :18080 | :8080 |
| Model id | qwen4-35b-a3b-ud-q4_k_xl | same |

Целевые цифры baseline: qual **48/50**, HE **0.951**, LCB **0.595**, agent 49p/6f, MMMU 50/60, Video 10/15.
