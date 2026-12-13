# INTERIM — mlfix без Loop (2026-12-13)

Serve: `.175:8080`, native `trunk40-mlfix-v32-q6head.gguf`, MTP-1207 `--spec 3`, **нет** `--loop-adapter`.

| Метрика | 05.12 Q4+MTP | 13.12 Loop T=2 | 13.12 Loop OFF |
|---|---|---|---|
| smoke fib (client, до LCB) | ~214–251 | **144** | **172.7** (ct=79, 0.46 s) |
| engine decode (лог, длинный) | ~251 | — | **232.9** tok/s (1333 gen) |
| LCB v5 | 0.595 | 0.572 | **идёт** |

Loop снят с LIVE argv. LCB: `~/src/LiveCodeBench` save `Qwen4-Q4KXL-mlfix-noloop-20261213`.
