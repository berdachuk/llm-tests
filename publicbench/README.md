# publicbench — локальные прогоны с публичной шкалой

См. корневой [`FRONTIER_PUBLIC_COMPARE_PLAN.md`](../FRONTIER_PUBLIC_COMPARE_PLAN.md).

| Suite | Где | vs published |
|---|---|---|
| MMMU-subset | `qualbench` multimodal | `public_benchmarks.json` |
| HumanEval | `publicbench/humaneval_openai.py` | model cards / papers pass@1 |
| LiveCodeBench | `publicbench/run_lcb.sh` → `~/src/LiveCodeBench` | [LCB leaderboard](https://livecodebench.github.io/leaderboard.html) |

Reply budget and truncation rules: [`PROTOCOL.md`](../PROTOCOL.md).
`LLM_TEST_PROFILE=legacy` keeps HumanEval 2048 and LCB 2000/90s.

Ключи и media — только вне git.
