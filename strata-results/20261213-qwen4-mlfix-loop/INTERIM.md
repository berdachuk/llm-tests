# INTERIM — Qwen4 UD-Q4_K_XL mlfix+Loop vs прошлая неделя

Сравнение с [`../20261205-qwen4-full-suite/RESULTS.md`](../20261205-qwen4-full-suite/RESULTS.md)
(2026-12-05: Q4+MTP `--spec 4`, **без** Loop, **без** mlfix, `:18080`).

Этот прогон (2026-12-13): `:8080`, MTP-1207 `--spec 3`, **Loop T=2**, **mlfix-v3.2 Q6_K head**.

Статус: **полный suite закрыт** (MM после восстановления `.venv`). Итог: [`RESULTS.md`](./RESULTS.md).

| Suite | 2026-12-05 | 2026-12-13 mlfix+Loop | Δ |
|---|---|---|---|
| smoke tok/s | ~214–251 (vision/coding probe) | **144.2** (fib smoke) | ниже (Loop/MTP-1207/vision mix) |
| qualbench-50 | **48/50** (sql 5/6, security 7/8) | **49/50** reconstructed | **+1** |
| ↳ java-spring | 10/10 | 10/10 (после Maven cache; 1-й проход 0/10 = harness) | = |
| ↳ ts-angular | 10? wait 8/8 | 8/8 | = |
| ↳ sql-migrations | 5/6 | 5/6 | = |
| ↳ mcp-tools | 8/8 | 8/8 | = |
| ↳ security-review | 7/8 | **8/8** | **+1** |
| ↳ long-context | 10/10 | 10/10 | = |
| agentbench default | 49p / 6f | 49p / 6f | = |
| agentbench full | 57p / 6f | **58p / 5f** | +1 pass |
| HumanEval pass@1 | **0.951** (156/164) | **0.945** (155/164) | −0.006 |
| LiveCodeBench v5 | **0.595** (524/880; e 92.8 / m 66.2 / h 17.0) | **0.572** (503/880; e 93.6 / m 59.5 / h 16.7) | **−2.3 pp** |
| MM smoke / MMMU / Video | 16/16, 50/60, 10/15 | **16/16**, **51/60 (85%)**, **9/15 (60%)** | MM +1.7 pp / video −6.7 pp |

## Qual 49/50 — как считали

Первый `run_all` дал 34/50 из‑за инфраструктуры: java Maven offline (surefire 3.5.5), sql без `qualbench-pg`.
После прогрева `.m2` и Postgres: java **10/10**, sql **5/6**. Combined с нетронутыми категориями первого прогона = **49/50**.

## Замечания

- Java 0/10 в первом прогоне **не модель** (`mvn -o` + отсутствующий surefire).
- Корень `/` был 100% full (Cursor `state.vscdb` 78 GiB); HE eval и LCB идут с `TMPDIR=/mnt/nvme1n1p1/tmp`.
- На `:8080` параллельно крутится чужой LCB `Qwen4-IQ4XS-87` (pid 20742) — может делить GPU с этим прогоном.
