# publicbench — локальные прогоны с публичной шкалой

См. корневой [`FRONTIER_PUBLIC_COMPARE_PLAN.md`](../FRONTIER_PUBLIC_COMPARE_PLAN.md).

| Suite | Где | vs published |
|---|---|---|
| MMMU-subset | `qualbench` multimodal | `public_benchmarks.json` |
| HumanEval | `publicbench/humaneval_openai.py` | model cards / papers pass@1 |
| LiveCodeBench | `publicbench/run_lcb.sh` → `~/src/LiveCodeBench` | [LCB leaderboard](https://livecodebench.github.io/leaderboard.html) |

Reply budget and truncation rules: [`PROTOCOL.md`](../PROTOCOL.md).
`LLM_TEST_PROFILE=legacy` keeps HumanEval 2048 and LCB 2000/90s.

`run_lcb.sh` sets `--model` from `OPENAI_MODEL`. That value must exist in
LiveCodeBench `LanguageModelStore`. For a served id that is not in the
store, call the runner with a store alias and pass the served id in
`OPENAI_MODEL`. A compare run grades `content` only.

The same `LCB_SAVE_NAME` resumes from `generations.jsonl`. A new save name
starts a new run. The final evaluator input is still the Scenario JSON.

Ключи и media — только вне git.
